import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../data/body.dart';
import '../data/catalog.dart';
import '../data/challenge.dart';
import '../data/comm_challenge.dart';
import '../data/meals.dart';
import '../data/program_progress.dart';
import '../data/weekly_report.dart' show weeklyTargetDays;
import '../data/reminders.dart';
import '../data/equipment.dart';
import '../data/record_sync.dart';
import '../services/gear_cloud.dart';
import '../services/ai_service.dart';
import '../services/gear_recognizer.dart';
import '../services/community_service.dart';
import '../services/operator_service.dart';
import '../services/pt_service.dart';
import '../services/inbox_service.dart';
import '../services/push.dart';
import '../services/gear_cloud_ncp.dart' show GymviaApi, GymviaApiException;
import '../services/kakao_auth.dart';
import '../data/mock_data.dart';
import '../data/routine.dart';
import '../data/workout.dart';
import '../theme.dart';
import 'persistence.dart';
import 'routes.dart';

export 'routes.dart';

/// 앱 전체 상태(온보딩·커뮤니티·헬스장 기구 데이터)와 화면 전환(switchTab / openCoach …)을 한 곳에 모은 상태 객체.
/// 마켓·배달·포인트는 범위 조정(2026-11-21)으로 빠졌다 — 보관 태그 archive/store-delivery-points.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  /// 단위 테스트용: 싱글턴과 분리된 초기 상태 인스턴스
  @visibleForTesting
  factory AppState.fresh() => AppState._();

  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// 현재 시각. 테스트에서 날짜를 바꿔 끼울 수 있게 함수로 둔다.
  DateTime Function() now = DateTime.now;

  /* ---------- 온보딩 · 프로필 ---------- */
  bool onboarded = false;
  String goal = goalNames[0];
  int? freq, interest; // 온보딩 2·3단계 보기 번호(0~2). 답하지 않았으면 null

  void finishOnboard(int? goalIdx, {int? freq, int? interest}) {
    _applyProfile(goalIdx, freq, interest);
    onboarded = true;
    page = AppPage.home;
    notifyListeners();
  }

  /// 적용한 운동 프로그램(F-HOME-18)과 시작한 날. 없으면 온보딩 답으로 루틴을 만든다.
  String? program, programStart;

  void applyProgram(String id) {
    if (programById(id) == null) return;
    program = id;
    programStart = dayKey(now());
    notifyListeners();
  }

  void clearProgram() {
    program = programStart = null;
    notifyListeners();
  }

  /// 적용한 프로그램이 정한 기간(예: 8주)을 다 지났는지 — 배지용
  bool get programFinished {
    final p = programById(program);
    if (p == null || p.weeks == null || programStart == null) return false;
    return programWeek(DateTime.parse(programStart!), now()) > p.weeks!;
  }

  /// 적용 중인 프로그램의 진행 상황 (운동 기록으로 계산). 적용한 프로그램이 없으면 null.
  ProgramProgress? get programStatus => switch ((programById(program), programStart)) {
        (final p?, final start?) => programProgress(p, start, workoutLog, now()),
        _ => null,
      };

  /// 주간 목표 운동 일수 — 프로그램을 적용했으면 그 주당 횟수, 아니면 온보딩 빈도
  int get weeklyTarget => programById(program)?.perWeek ?? weeklyTargetDays(freq);

  /// 지금 홈 맞춤 루틴 (프로그램 또는 온보딩 답)
  RoutinePlan get routine =>
      buildRoutine(goal: goal, freq: freq, interest: interest, program: program, programStart: programStart == null ? null : DateTime.parse(programStart!));

  /// 홈 맞춤 루틴의 "설정 바꾸기". 넘긴 값만 바꾼다.
  void setProfile({int? goalIdx, int? freq, int? interest}) {
    _applyProfile(goalIdx, freq, interest);
    notifyListeners();
  }

  void _applyProfile(int? goalIdx, int? freq, int? interest) {
    if (goalIdx != null) goal = goalNames[goalIdx];
    this.freq = freq ?? this.freq;
    this.interest = interest ?? this.interest;
  }

  /* ---------- 화면 전환 ---------- */
  AppPage page = AppPage.home;
  int pageSeq = 0; // 같은 화면으로 다시 들어올 때 상태 초기화용 키

  /* ---------- 주소(URL) 연동 ---------- */
  // 화면 상태가 바뀌면 [notifyListeners]에서 주소를 갱신하고(→ GoRouter),
  // 주소가 바뀌면(딥링크·브라우저 뒤로 가기) [applyLocation]으로 화면 상태를 맞춘다.

  /// 주소를 바꾸는 함수. 앱에서는 GoRouter.go, 단위 테스트에서는 null(주소 연동 없음).
  void Function(String location)? onLocationChanged;
  String _reported = '/';

  /// 지금 화면 상태에 해당하는 주소
  String get location => locationOf(page: page, b2b: b2bPage);

  @override
  void notifyListeners() {
    super.notifyListeners();
    final loc = location;
    if (loc != _reported) {
      _reported = loc;
      onLocationChanged?.call(loc);
    }
  }

  /// 주소를 화면 상태로 해석. 모르는 주소면 null.
  NavTarget? resolveLocation(Uri uri) => parseLocation(uri);

  /// 주소에 맞춰 화면 상태를 바꾼다. 해석할 수 없는 주소면 아무것도 하지 않고 false.
  bool applyLocation(Uri uri) {
    final t = resolveLocation(uri);
    if (t == null) return false;
    if (t.page != page) pageSeq++; // 주소로 다른 화면에 들어오면 새로 시작
    page = t.page;
    b2bPage = t.b2b ?? b2bPage;
    _reported = location; // 주소에서 온 변경이므로 다시 보내지 않음
    notifyListeners();
    return true;
  }

  void go(AppPage p) {
    page = p;
    pageSeq++;
    if (p == AppPage.b2b) b2bPage = B2BPage.home;
    notifyListeners();
  }

  /// 홈 바로가기 "오늘 할 운동으로" — 헬스장 찾기를 운동 고르기(F-SIG-7)부터 연다 (2.20.1). 한 번 쓰면 지워진다.
  bool gearRoutineNext = false;
  void goGearRoutine() {
    gearRoutineNext = true;
    go(AppPage.gear);
  }

  /* ---------- 헬스장 운영자 전용관 ---------- */
  B2BPage b2bPage = B2BPage.home;

  void goB2B(B2BPage v) {
    if (page != AppPage.b2b) {
      page = AppPage.b2b;
      pageSeq++;
    }
    b2bPage = v;
    notifyListeners();
  }

  /* ---------- 토스트 ---------- */
  void toast(String msg) {
    final m = messengerKey.currentState;
    if (m == null) return;
    m.hideCurrentSnackBar();
    // 태블릿·웹에서도 폰 폭(430) 화면 안에 들어오게 좌우 여백을 넓힌다
    final w = MediaQuery.maybeSizeOf(m.context)?.width ?? 430;
    final side = 40 + (w > 430 ? (w - 430) / 2 : 0.0);
    m.showSnackBar(SnackBar(
      content: Text(msg, textAlign: TextAlign.center, style: F.inter(size: 11.5, color: C.goldBright, ls: .04)),
      backgroundColor: const Color(0xF514120C),
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(side, 0, side, 90),
      shape: const RoundedRectangleBorder(side: BorderSide(color: C.goldDim)),
      duration: const Duration(milliseconds: 1600),
      elevation: 0,
    ));
  }

  /* ---------- 커뮤니티 — 이 기기에만 있는 예전 글 (N7-1 전) ---------- */
  // 2.20.x까지 회원이 쓴 글 · 단 댓글 · 좋아요는 기기에만 저장했다 (예시 글 seedPosts 위에).
  // N7-1부터 새 글은 서버(아래 '커뮤니티 공유')로 가고, 예전 글은 지우지 않고 "이 기기에만 있는 내 글"로만 보여 준다 (2026-12-20 결정).
  static const _maxMine = 100; // 저장 용량을 위해 글·댓글은 최근 100개까지

  final List<Post> myPosts = []; // 최신 글이 앞
  final Map<String, List<Comment>> myComments = {}; // 글 id → 회원이 단 댓글
  final Map<String, bool> likeOverrides = {}; // 글 id → 원래와 다른 좋아요 상태

  List<Post> get feed => [...myPosts, ...seedPosts];
  bool isLiked(Post p) => likeOverrides[p.id] ?? p.liked;
  int likeCount(Post p) => p.likes + (isLiked(p) == p.liked ? 0 : (isLiked(p) ? 1 : -1));
  List<Comment> commentsOf(Post p) => [...?seedComments[p.id], ...?myComments[p.id]];
  int commentCount(Post p) => p.comments + (myComments[p.id]?.length ?? 0);

  void toggleLike(Post p) {
    final v = !isLiked(p);
    if (v == p.liked) {
      likeOverrides.remove(p.id);
    } else {
      likeOverrides[p.id] = v;
    }
    notifyListeners();
  }

  void addComment(Post p, String text) {
    final list = myComments[p.id] ??= [];
    list.add(Comment('F', '회원님', text, '', at: now()));
    if (list.length > _maxMine) list.removeAt(0);
    notifyListeners();
  }

  /// 글쓰기
  Post addPost(String tag, String text) {
    final t = now();
    final post = Post('mine-${t.microsecondsSinceEpoch}', 'F', '회원님', '', '', tag, text, tag == '운동 인증' ? '🔥' : '', 0, 0, false, at: t);
    myPosts.insert(0, post);
    if (myPosts.length > _maxMine) {
      final dropped = myPosts.removeLast();
      myComments.remove(dropped.id);
      likeOverrides.remove(dropped.id);
    }
    notifyListeners();
    return post;
  }

  /* ---------- 커뮤니티 공유 (N7-1, 구축계획서 4-18) ---------- */
  // 서버 글은 저장하지 않는다 (열 때마다 받음). 쓰기·좋아요·신고는 카카오 회원 + (글·댓글은) 닉네임.
  CommunityService community = const NoCommunity();
  List<CommunityPost> communityPosts = [];
  DateTime? communityNext; // 다음 쪽 기준 (null = 끝)
  bool communityLoading = false;
  bool communityLoaded = false;
  String? communityError;
  String? nickname; // 서버 /me (회원만)
  DateTime? bannedUntil;
  List<CommunityBlock>? communityBlocks; // 내가 차단한 회원 (null = 아직 안 받음) — 저장하지 않음

  /// 커뮤니티 이용 제한 중인지
  bool get communityBanned => bannedUntil != null && bannedUntil!.isAfter(now());

  String _communityText(Object e, String fallback) => e is CommunityException && e.code != 'bad-response' ? e.message : fallback;

  /// 피드 받기 — more면 다음 쪽을 이어 붙임
  Future<void> loadCommunity({bool more = false}) async {
    if (communityLoading || (more && communityNext == null)) return;
    communityLoading = true;
    communityError = null;
    notifyListeners();
    try {
      final page = await community.posts(before: more ? communityNext : null);
      final seen = more ? {for (final p in communityPosts) p.id} : <String>{};
      communityPosts = [if (more) ...communityPosts, for (final p in page.posts) if (!seen.contains(p.id)) p];
      communityNext = page.next;
      communityLoaded = true;
    } catch (e) {
      communityError = _communityText(e, '글을 불러오지 못했어요. 인터넷 연결을 확인해 주세요');
    } finally {
      communityLoading = false;
      notifyListeners();
    }
  }

  void _replacePost(CommunityPost p) {
    final i = communityPosts.indexWhere((x) => x.id == p.id);
    if (i < 0) return;
    communityPosts = [...communityPosts]..[i] = p;
    notifyListeners();
  }

  void _dropPost(String id) {
    communityPosts = [for (final p in communityPosts) if (p.id != id) p];
    notifyListeners();
  }

  /// 글쓰기 — 성공하면 맨 위에
  Future<bool> postCommunity(String tag, String text) async {
    try {
      final p = await community.create(tag, text);
      communityPosts = [p, ...communityPosts];
      notifyListeners();
      return true;
    } catch (e) {
      toast(_communityText(e, '글을 올리지 못했어요. 잠시 후 다시 시도해 주세요'));
      return false;
    }
  }

  /// 좋아요 — 먼저 화면에 반영하고, 실패하면 되돌림
  Future<void> likeCommunity(CommunityPost p) async {
    final want = !p.liked;
    _replacePost(p.copyWith(liked: want, likes: p.likes + (want ? 1 : -1)));
    try {
      final r = await community.like(p.id, want);
      final cur = communityPosts.where((x) => x.id == p.id).firstOrNull;
      if (cur != null) _replacePost(cur.copyWith(liked: r.liked, likes: r.likes));
    } catch (e) {
      final cur = communityPosts.where((x) => x.id == p.id).firstOrNull;
      if (cur != null) _replacePost(cur.copyWith(liked: p.liked, likes: p.likes));
      toast(_communityText(e, '좋아요를 반영하지 못했어요'));
    }
  }

  Future<bool> deleteCommunityPost(CommunityPost p) async {
    try {
      await community.deletePost(p.id);
      _dropPost(p.id);
      toast('글을 지웠어요');
      return true;
    } catch (e) {
      toast(_communityText(e, '글을 지우지 못했어요'));
      return false;
    }
  }

  /// 신고 — 신고한 글은 내 피드에서 바로 빠진다
  Future<bool> reportCommunity(String kind, String id, String reason) async {
    try {
      await community.report(kind, id, reason);
      if (kind == 'post') _dropPost(id);
      toast('신고했어요. 운영팀이 확인할게요');
      return true;
    } catch (e) {
      toast(_communityText(e, '신고하지 못했어요'));
      return false;
    }
  }

  /// 차단 — 성공하면 그 회원(닉네임)의 글을 피드에서 바로 빼고 차단한 닉네임을 돌려줌 (댓글 창도 같은 닉네임을 뺌)
  /// 닉네임은 서버에서 하나뿐이라 화면에서 빼는 데 쓰고, 다음에 받을 때부터는 서버가 회원 ID로 빼 준다.
  Future<String?> blockCommunity(String kind, String id) async {
    try {
      final b = await community.block(kind, id);
      communityPosts = [for (final p in communityPosts) if (p.mine || p.nickname != b.nickname) p];
      communityBlocks = [b, for (final x in communityBlocks ?? const <CommunityBlock>[]) if (x.id != b.id) x];
      notifyListeners();
      toast('${b.nickname}님을 차단했어요. 이제 이 회원의 글과 댓글이 보이지 않아요');
      return b.nickname;
    } catch (e) {
      toast(_communityText(e, '차단하지 못했어요'));
      return null;
    }
  }

  Future<void> loadBlocks() async {
    try {
      communityBlocks = await community.blocks();
      notifyListeners();
    } catch (e) {
      toast(_communityText(e, '차단 목록을 불러오지 못했어요'));
    }
  }

  /// 차단 풀기 — 그 회원의 글이 다시 보이도록 피드를 새로 받음
  Future<bool> unblockCommunity(CommunityBlock b) async {
    try {
      await community.unblock(b.id);
      communityBlocks = [for (final x in communityBlocks ?? const <CommunityBlock>[]) if (x.id != b.id) x];
      notifyListeners();
      toast('${b.nickname}님 차단을 풀었어요');
      if (communityLoaded) unawaited(loadCommunity());
      return true;
    } catch (e) {
      toast(_communityText(e, '차단을 풀지 못했어요'));
      return false;
    }
  }

  Future<List<CommunityComment>?> loadComments(CommunityPost p) async {
    try {
      final list = await community.comments(p.id);
      final cur = communityPosts.where((x) => x.id == p.id).firstOrNull;
      final visible = list.where((c) => !c.hidden).length;
      if (cur != null && cur.comments != visible) _replacePost(cur.copyWith(comments: visible));
      return list;
    } catch (e) {
      toast(_communityText(e, '댓글을 불러오지 못했어요'));
      return null;
    }
  }

  Future<CommunityComment?> addCommunityComment(CommunityPost p, String text) async {
    try {
      final c = await community.comment(p.id, text);
      final cur = communityPosts.where((x) => x.id == p.id).firstOrNull;
      if (cur != null) _replacePost(cur.copyWith(comments: cur.comments + 1));
      return c;
    } catch (e) {
      toast(_communityText(e, '댓글을 남기지 못했어요'));
      return null;
    }
  }

  Future<bool> deleteCommunityComment(CommunityPost p, CommunityComment c) async {
    try {
      await community.deleteComment(c.id);
      final cur = communityPosts.where((x) => x.id == p.id).firstOrNull;
      if (cur != null && !c.hidden && cur.comments > 0) _replacePost(cur.copyWith(comments: cur.comments - 1));
      return true;
    } catch (e) {
      toast(_communityText(e, '댓글을 지우지 못했어요'));
      return false;
    }
  }

  /// 닉네임 정하기·바꾸기 — 실패하면 그 이유 (null = 성공)
  Future<String?> setNickname(String name) async {
    final err = nicknameError(name);
    if (err != null) return err;
    try {
      nickname = await community.setNickname(name.trim());
      notifyListeners();
      return null;
    } catch (e) {
      return _communityText(e, '닉네임을 저장하지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

  /* ---------- 헬스장 보유 기구 (시그니처 기능 데이터 루프) ---------- */
  // 기본 데이터(gymGear) 위에 운영자 등록과 회원 제보를 얹어 매칭에 쓴다.
  // - 운영자 등록: 이 기기에만 저장 (운영자 인증이 생기기 전까지 공유하지 않음 — gear_cloud.dart)
  // - 회원 제보: 기기에 저장하고, 서버([GearCloud], 네이버클라우드 — N4)가 연결되면 올린다.
  //   다른 회원들의 제보는 서버에서 받아 [sharedReports]에 둔다 (기기에는 저장하지 않음).

  /// B2B 화면을 쓰는 운영자의 헬스장 (데모: 운영 대시보드의 매장)
  static const myGym = '스틸핏 강남점';

  /// 다른 회원들의 "없어요"가 이만큼 모이고 "있어요"보다 많으면 모두의 매칭에서 뺀다
  static const missingQuorum = 2;

  final Map<String, List<String>> operatorGear = {}; // 내가 운영자로 등록한 헬스장 → 기구 id (기본 데이터를 대체)
  final Map<String, bool> gearReports = {}; // 내 제보 '헬스장|기구id' → 있음(true) / 없음(false)
  // 서버 연결 전에 쌓인 내 제보를 올렸는지. 2.15.0(N4)에서 서버를 Firebase → 네이버클라우드로 바꾸며 저장 키를
  // uploadedLocal → uploadedNcp로 바꿨다 — 업데이트한 기기는 처음 연결할 때 내 제보를 새 서버에 한 번 다시 올린다 (A안).
  bool _uploadedLocal = false;

  /* ---------- 내 이용권 (체인 이용권 모드, F-SIG-8) ---------- */
  /// 이용권이 있는 체인. 비어 있으면 모든 헬스장에서 찾는다.
  final Set<String> myChains = {};

  /// 헬스장 찾기에 쓰는 헬스장: 이용권 체인을 골랐으면 그 체인 지점만
  List<Gym> get gymsForMe => myChains.isEmpty ? gyms : [for (final g in gyms) if (myChains.contains(g.chain)) g];

  void toggleChain(String chain) {
    if (!myChains.remove(chain)) myChains.add(chain);
    notifyListeners();
  }

  void clearChains() {
    if (myChains.isEmpty) return;
    myChains.clear();
    notifyListeners();
  }

  GearCloud? _cloud;
  StreamSubscription<List<CloudReport>>? _cloudSub;
  List<CloudReport> sharedReports = const [];
  bool get cloudConnected => _cloud != null;

  /// 서버 연결. 다른 회원들의 제보를 받기 시작하고, 연결 전에 쌓인 내 제보를 올린다.
  void attachCloud(GearCloud cloud) {
    _cloud = cloud;
    _cloudSub?.cancel();
    _cloudSub = cloud.watch().listen((s) {
      sharedReports = s;
      notifyListeners();
    }, onError: (Object e) => debugPrint('공유 데이터를 받지 못했어요: $e'));
    if (!_uploadedLocal) {
      final jobs = [
        for (final e in gearReports.entries) _upload(cloud, e.key, e.value),
      ];
      // 모두 올라가야 표시한다 (실패하면 다음 실행 때 다시 시도)
      Future.wait(jobs).then((ok) {
        if (ok.every((x) => x) && identical(_cloud, cloud)) {
          _uploadedLocal = true;
          notifyListeners();
        }
      });
    }
  }

  /// 내 제보를 서버에 올린다. 올라가면 true, 다시 시도해야 하면 false.
  Future<bool> _upload(GearCloud cloud, String key, bool present) {
    final (gym, id) = _splitKey(key);
    return cloud.report(gym, id, present: present).then((_) => true, onError: (Object e) {
      debugPrint('서버에 올리지 못했어요 (기기에는 저장됨): $e');
      return false;
    });
  }

  static String _reportKey(String gym, String gearId) => '$gym|$gearId';
  static (String, String) _splitKey(String k) {
    final i = k.lastIndexOf('|');
    return (k.substring(0, i), k.substring(i + 1));
  }

  /// 내 제보
  bool? gearReport(String gym, String gearId) => gearReports[_reportKey(gym, gearId)];

  /// 내가 운영자로 등록한 헬스장인지
  bool operatorListed(String gym) => operatorGear.containsKey(gym);

  /// 운영자 등록 → 기본 데이터 순으로 정한 보유 목록
  List<String> listedGear(String gym) {
    final ids = operatorGear[gym] ?? gymGear[gym] ?? const <String>[];
    // 서버 판에서 빠진 기구는 운영자 등록에 남아 있어도 보이지 않게
    return operatorGear.containsKey(gym) ? [for (final id in ids) if (gearCatalog.any((m) => m.id == id)) id] : ids;
  }

  /* ---------- 기준 데이터 (서버 판, N4) ---------- */
  Map<String, dynamic>? _catalogJson; // 서버에서 받은 판 원본 (기기에 저장, 다음 실행에도 씀)

  /// 서버에서 받은 기준 데이터를 쓴다. 지금 판보다 새롭지 않거나 형식이 틀리면 그대로 두고 false.
  /// 이름이 바뀐 헬스장은 앱 안 저장(제보·운영자 등록)의 키도 새 이름으로 옮긴다.
  bool applyCatalog(Map<String, dynamic> json) {
    final Catalog next;
    try {
      next = Catalog.fromServer(json, order: Catalog.current.gyms);
    } catch (e) {
      debugPrint('서버 기준 데이터를 읽지 못했어요: $e');
      return false;
    }
    if (next.version <= Catalog.current.version) return false;
    final renamed = renamedGyms(Catalog.current, next);
    if (renamed.isNotEmpty) {
      String move(String gym) => renamed[gym] ?? gym;
      final reports = {for (final e in gearReports.entries) '${move(_splitKey(e.key).$1)}|${_splitKey(e.key).$2}': e.value};
      final op = {for (final e in operatorGear.entries) move(e.key): e.value};
      gearReports
        ..clear()
        ..addAll(reports);
      operatorGear
        ..clear()
        ..addAll(op);
    }
    Catalog.current = next;
    _catalogJson = json;
    notifyListeners();
    return true;
  }


  /// 기구 하나의 제보 수 (나 + 다른 회원)
  ({int present, int missing}) reportCount(String gym, String gearId) {
    var p = 0, m = 0;
    for (final r in sharedReports) {
      if (r.gym != gym || r.gear != gearId || r.uid == _cloud?.uid) continue;
      r.present ? p++ : m++;
    }
    switch (gearReport(gym, gearId)) {
      case true:
        p++;
      case false:
        m++;
      case null:
    }
    return (present: p, missing: m);
  }

  /// 매칭에서 뺄지: 내가 "없어요"라고 했거나, "없어요"가 [missingQuorum]개 이상이고 "있어요"보다 많을 때.
  /// 내가 운영자로 등록한 헬스장은 내 등록을 그대로 믿는다.
  bool gearMissing(String gym, String gearId) {
    if (gearReport(gym, gearId) == false) return true;
    if (operatorListed(gym) || Catalog.current.operatorGyms.contains(gym)) return false; // 운영자 목록이 이김 (D-035)
    final c = reportCount(gym, gearId);
    return c.missing >= missingQuorum && c.missing > c.present;
  }

  /// 매칭에 쓰는 보유 기구
  Map<String, List<String>> get gymGearNow => {
        for (final g in gyms) g.name: [for (final id in listedGear(g.name)) if (!gearMissing(g.name, id)) id],
      };

  GearSource gearSource(String gym, String gearId) {
    if (operatorListed(gym) || Catalog.current.operatorGyms.contains(gym)) return GearSource.operator;
    if (gearReport(gym, gearId) == true) return GearSource.member;
    final c = reportCount(gym, gearId);
    return c.present > 0 && c.present >= c.missing ? GearSource.member : GearSource.listed;
  }

  /// 헬스장 전체의 회원 제보 수: (있어요, 없어요)
  ({int present, int missing}) gearReportCount(String gym) {
    final ids = {
      for (final r in sharedReports)
        if (r.gym == gym) r.gear,
      for (final k in gearReports.keys)
        if (k.startsWith('$gym|')) _splitKey(k).$2,
    };
    var p = 0, m = 0;
    for (final id in ids) {
      final c = reportCount(gym, id);
      p += c.present;
      m += c.missing;
    }
    return (present: p, missing: m);
  }

  /// 운영자가 보유 기구를 등록·수정한다 (이 기기에만 저장). 내 이전 제보는 정리한다.
  void registerGymGear(String gym, Iterable<String> ids) {
    final set = ids.toSet();
    operatorGear[gym] = [for (final m in gearCatalog) if (set.contains(m.id)) m.id]; // 카탈로그 순서로
    gearReports.removeWhere((k, _) => k.startsWith('$gym|'));
    notifyListeners();
    toast('보유 기구 ${set.length}대를 등록했어요 · 기구 매칭에 바로 반영돼요');
  }

  /* ---------- 헬스장 운영자 (N7-2, D-035) ---------- */
  // 카카오 회원이 운영자 신청 → 운영팀 확인·승인 → 승인된 헬스장의 보유 기구를 서버에 등록 (모든 회원의 검색에 바로).
  // 신청 상태는 서버에서 받아 쓰고 기기에는 저장하지 않는다. 서버 연결 전(웹 데모·테스트)은 예전처럼 이 기기에만 등록.
  OperatorService operators = const NoOperator();
  List<OperatorApplication> operatorApps = const [];
  bool operatorLoading = false, operatorLoaded = false;
  String? operatorError;

  Gym? gymById(String id) => gyms.where((g) => g.id == id).firstOrNull;

  /// 승인된 운영자로서 관리하는 헬스장 (이름)
  List<String> get operatedGyms => [
        for (final a in operatorApps)
          if (a.status == OperatorStatus.approved) ?gymById(a.gymId)?.name,
      ];

  String _operatorText(Object e, String fallback) => e is OperatorException && e.code != 'bad-response' && e.code != 'network' ? e.message : fallback;

  Future<void> loadOperator() async {
    if (!operators.ready || !member || operatorLoading) return;
    operatorLoading = true;
    operatorError = null;
    notifyListeners();
    try {
      operatorApps = await operators.mine();
      operatorLoaded = true;
    } catch (e) {
      operatorError = _operatorText(e, '운영자 정보를 불러오지 못했어요. 인터넷 연결을 확인해 주세요');
    } finally {
      operatorLoading = false;
      notifyListeners();
    }
  }

  /// 운영자 신청 — 성공하면 null, 실패하면 안내 문구
  Future<String?> applyOperator({required String gym, required String businessNo, required String contact, String note = ''}) async {
    final id = gyms.where((g) => g.name == gym).firstOrNull?.id;
    if (id == null) return '헬스장을 골라 주세요';
    try {
      final a = await operators.apply(gymId: id, businessNo: businessNo, contact: contact, note: note);
      operatorApps = [for (final x in operatorApps) if (x.gymId != a.gymId) x, a];
      notifyListeners();
      toast('운영자 신청을 보냈어요 · 짐파인드 운영팀이 확인한 뒤 알려 드려요');
      return null;
    } catch (e) {
      return _operatorText(e, '신청하지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

  /// 승인된 헬스장의 보유 기구를 서버에 등록 → 기준 데이터를 다시 받아 바로 반영. 이 기기에만 있던 등록·내 제보는 정리.
  Future<bool> saveOperatorGear(String gym, Iterable<String> ids) async {
    final id = gyms.where((g) => g.name == gym).firstOrNull?.id;
    if (id == null) return false;
    final set = ids.toSet();
    try {
      final saved = await operators.saveGear(id, [for (final m in gearCatalog) if (set.contains(m.id)) m.id]);
      operatorApps = [
        for (final a in operatorApps) a.gymId == id ? OperatorApplication(gymId: a.gymId, status: a.status, reason: a.reason, at: a.at, gear: saved) : a,
      ];
      operatorGear.remove(gym);
      gearReports.removeWhere((k, _) => k.startsWith('$gym|'));
      await _refreshCatalog();
      notifyListeners();
      toast('보유 기구 ${saved.length}대를 등록했어요 · 모든 회원의 헬스장 찾기에 반영돼요');
      return true;
    } catch (e) {
      toast(_operatorText(e, '등록하지 못했어요. 잠시 후 다시 시도해 주세요'));
      if (e is OperatorException && e.code == 'not-operator') await loadOperator(); // 해제됐으면 신청 화면으로
      return false;
    }
  }

  /* ---------- 알림함 · 푸시 (D-037) ---------- */
  // 서버가 쌓은 알림(PT 결과·운영자 신청 결과·내 글 댓글…)을 알림함에 보이고, 푸시는 FCM으로 받는다. 회원만.

  InboxService inbox = const NoInbox();
  PushChannel push = const NoPush();
  List<InboxItem> notices = const [];
  int unreadNotices = 0;
  bool noticesLoading = false;
  bool noticesLoaded = false;
  String? noticesError;
  /// 푸시 받기 (마이 → 알림 설정, 저장) — 꺼도 알림함에는 쌓인다
  bool pushOn = true;
  String? _pushToken; // 서버에 올린 이 기기의 토큰
  final _openedIds = <int>{}; // 서버 연결 전에 눌러 연 푸시
  final _pushSubs = <StreamSubscription<Object?>>[];

  /// main에서 FcmPush.init 뒤 (서버 연결 전에 — 푸시를 눌러 앱을 연 것도 받으려고)
  void attachPush(PushChannel p) {
    for (final s in _pushSubs) {
      unawaited(s.cancel());
    }
    _pushSubs.clear();
    push = p;
    _pushSubs
      ..add(p.tokenRefresh.listen((t) {
        if (member && pushOn && inbox.ready) unawaited(_putToken(t));
      }))
      ..add(p.received.listen((m) {
        // 앱이 열려 있을 때는 시스템 알림이 안 뜨므로 토스트로
        if (m.title.isNotEmpty) toast(m.title);
        unawaited(loadNotices());
        if (m.target.startsWith('pt')) unawaited(loadPt());
        if (m.target == 'operator') unawaited(loadOperator());
      }))
      ..add(p.opened.listen(openPush));
  }

  /// 푸시를 눌러 앱을 열었을 때 → 알림함
  void openPush(PushTap m) {
    if (m.id != null) _openedIds.add(m.id!);
    go(AppPage.inbox);
    if (inbox.ready && member) unawaited(loadNotices());
  }

  Future<void> loadNotices() async {
    if (!member || !inbox.ready || noticesLoading) return;
    noticesLoading = true;
    notifyListeners();
    try {
      if (_openedIds.isNotEmpty) {
        final ids = _openedIds.toList();
        _openedIds.clear();
        await inbox.markRead(ids);
      }
      final r = await inbox.list();
      notices = r.items;
      unreadNotices = r.unread;
      noticesError = null;
      noticesLoaded = true;
    } catch (e) {
      noticesError = _errorText(e, '알림을 받지 못했어요. 인터넷 연결을 확인해 주세요');
    } finally {
      noticesLoading = false;
      notifyListeners();
    }
  }

  /// 읽음 — [ids]가 없으면 모두
  Future<void> readNotices([List<int>? ids]) async {
    final unread = {for (final n in notices) if (!n.read && (ids == null || ids.contains(n.id))) n.id};
    if (unread.isEmpty && ids == null) return;
    notices = [for (final n in notices) unread.contains(n.id) ? n.copyWith(read: true) : n];
    unreadNotices = ids == null ? 0 : (unreadNotices - unread.length).clamp(0, 1 << 30);
    notifyListeners();
    try {
      await inbox.markRead(ids);
    } catch (e) {
      debugPrint('알림 읽음 표시 실패: $e');
    }
  }

  Future<void> _putToken(String t) async {
    try {
      await inbox.putToken(t);
      _pushToken = t;
    } catch (e) {
      debugPrint('푸시 토큰을 올리지 못했어요: $e');
    }
  }

  /// 로그인·앱 시작(회원)·푸시 켜기 때 이 기기 토큰 올리기 — [ask]면 알림 권한을 묻는다
  Future<void> _syncPush({bool ask = false}) async {
    if (!member || !pushOn || !push.supported || !inbox.ready) return;
    try {
      if (ask) await push.requestPermission();
      final t = await push.token();
      if (t != null) await _putToken(t);
    } catch (e) {
      debugPrint('푸시를 준비하지 못했어요: $e');
    }
  }

  /// 로그아웃·푸시 끄기 — 서버에서 이 기기 토큰만 지움
  Future<void> _dropPushToken() async {
    if (!push.supported || !inbox.ready) return;
    try {
      final t = _pushToken ?? await push.token();
      if (t != null) await inbox.removeToken(t);
      _pushToken = null;
    } catch (e) {
      debugPrint('푸시 토큰을 지우지 못했어요: $e');
    }
  }

  Future<void> setPushOn(bool on) async {
    pushOn = on;
    notifyListeners();
    if (on) {
      await _syncPush(ask: true);
    } else {
      await _dropPushToken();
    }
  }

  /* ---------- PT 예약 요청 (N7-3, D-036) ---------- */
  // 트레이너는 승인된 운영자가 서버에 올린 것만 (평점·리뷰 없음). 회원은 희망 시간 1~3개 + 전화번호로 요청, 결제는 현장.
  // 서버 연결 전(웹 데모·테스트)은 예시 트레이너만 보이고 요청은 보내지 않는다. 기기에 저장하지 않음.
  PtService pt = const NoPt();
  List<PtTrainer> ptTrainers = const [];
  bool ptLoading = false, ptLoaded = false;
  String? ptError;
  List<PtRequest> ptRequests = const []; // 내 요청 (최근 순)
  final Map<String, GymPt> gymPt = {}; // 운영자: 헬스장 이름 → 트레이너·요청
  String? gymPtError;
  bool gymPtLoading = false;

  String _ptText(Object e, String fallback) => e is PtException && e.code != 'bad-response' && e.code != 'network' ? e.message : fallback;

  /// 트레이너 목록 (+ 회원이면 내 요청)
  Future<void> loadPt() async {
    if (!pt.ready || ptLoading) return;
    ptLoading = true;
    ptError = null;
    notifyListeners();
    try {
      ptTrainers = await pt.trainers();
      if (member) ptRequests = await pt.mine();
      ptLoaded = true;
    } catch (e) {
      ptError = _ptText(e, '트레이너 정보를 불러오지 못했어요. 인터넷 연결을 확인해 주세요');
    } finally {
      ptLoading = false;
      notifyListeners();
    }
  }

  /// 예약 요청 — 성공하면 null, 실패하면 안내 문구
  Future<String?> requestPt(PtTrainer t, {required List<DateTime> slots, required String phone, String goal = '', String note = ''}) async {
    try {
      final r = await pt.request(trainerId: t.id, slots: slots, phone: phone, goal: goal, note: note);
      ptRequests = [r, ...ptRequests];
      notifyListeners();
      toast('${t.name} 트레이너에게 예약 요청을 보냈어요 · 헬스장이 확인하면 "내 예약 요청"에 표시돼요');
      return null;
    } catch (e) {
      if (e is PtException && e.code == 'not-found') unawaited(loadPt()); // 내려간 트레이너
      return _ptText(e, '요청하지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

  Future<bool> cancelPt(PtRequest r) async {
    try {
      await pt.cancel(r.id);
      ptRequests = [for (final x in ptRequests) x.id == r.id ? x.copyWith(status: PtStatus.canceled) : x];
      notifyListeners();
      toast('예약 요청을 취소했어요');
      return true;
    } catch (e) {
      toast(_ptText(e, '취소하지 못했어요. 잠시 후 다시 시도해 주세요'));
      if (e is PtException && e.code == 'not-found') unawaited(loadPt()); // 이미 처리된 요청
      return false;
    }
  }

  /// 운영자: 우리 헬스장 PT (트레이너·요청)
  Future<void> loadGymPt(String gym) async {
    final id = gyms.where((g) => g.name == gym).firstOrNull?.id;
    if (id == null || !pt.ready || gymPtLoading) return;
    gymPtLoading = true;
    gymPtError = null;
    notifyListeners();
    try {
      gymPt[gym] = await pt.gym(id);
    } catch (e) {
      gymPtError = _ptText(e, 'PT 정보를 불러오지 못했어요. 인터넷 연결을 확인해 주세요');
      if (e is PtException && e.code == 'not-operator') unawaited(loadOperator());
    } finally {
      gymPtLoading = false;
      notifyListeners();
    }
  }

  /// 운영자가 처리할 요청 수 (불러온 헬스장만)
  int get ptPendingForMe => [for (final g in operatedGyms) gymPt[g]?.pending ?? 0].fold(0, (a, b) => a + b);

  Future<bool> _gymPtWrite(String gym, Future<void> Function(String id) work, String done, String fail) async {
    final id = gyms.where((g) => g.name == gym).firstOrNull?.id;
    if (id == null) return false;
    try {
      await work(id);
      toast(done);
      await Future.wait([loadGymPt(gym), loadPt()]); // 앱 목록도 새로
      return true;
    } catch (e) {
      toast(_ptText(e, fail));
      if (e is PtException && (e.code == 'not-operator' || e.code == 'wrong-status' || e.code == 'not-found')) await loadGymPt(gym);
      if (e is PtException && e.code == 'not-operator') await loadOperator();
      return false;
    }
  }

  Future<bool> saveTrainer(String gym, TrainerForm t, {String? id}) =>
      _gymPtWrite(gym, (g) => pt.saveTrainer(g, t, id: id), id == null ? '${t.name} 트레이너를 올렸어요 · 회원 앱에 바로 보여요' : '트레이너 정보를 고쳤어요', '저장하지 못했어요. 잠시 후 다시 시도해 주세요');

  Future<bool> removeTrainer(String gym, PtTrainer t) =>
      _gymPtWrite(gym, (_) => pt.deleteTrainer(t.id), '${t.name} 트레이너를 내렸어요', '내리지 못했어요. 잠시 후 다시 시도해 주세요');

  /// 수락(slot) 또는 거절(reason)
  Future<bool> decidePt(String gym, PtRequest r, {DateTime? slot, String? reason}) => _gymPtWrite(
        gym,
        (_) => pt.decide(r.id, slot: slot, reason: reason),
        slot != null ? '예약을 수락했어요 · 회원 앱에 확정 시간이 보여요' : '요청을 거절했어요 · 회원 앱에 사유가 보여요',
        '처리하지 못했어요. 잠시 후 다시 시도해 주세요',
      );

  Future<void> _refreshCatalog() async {
    final api = _api;
    if (api == null) return;
    try {
      final c = await api.call('GET', '/catalog', query: {'version': '${Catalog.current.version}'});
      if (c['changed'] == true) applyCatalog(c);
    } catch (e) {
      debugPrint('기준 데이터를 다시 받지 못했어요: $e');
    }
  }

  /// 내 기구 제보 수 (이 기기에 있는 것)
  int get myReportCount => gearReports.length;

  /// 내 기구 제보를 서버와 이 기기에서 모두 지운다 (개인정보 삭제 요청).
  /// 서버에 올린 적이 있는데 지금 연결이 안 되면 지우지 않고 false.
  Future<bool> deleteMyReports() async {
    final cloud = _cloud;
    if (cloud == null && _uploadedLocal) {
      toast('서버에 연결되지 않아 지우지 못했어요. 인터넷 연결을 확인해 주세요');
      return false;
    }
    try {
      final n = cloud == null ? 0 : await cloud.deleteMine();
      final local = gearReports.length;
      gearReports.clear();
      notifyListeners();
      toast('내 기구 제보를 지웠어요 (서버 $n건 · 이 기기 $local건)');
      return true;
    } catch (e) {
      debugPrint('제보 삭제 실패: $e');
      toast('지우지 못했어요. 잠시 후 다시 시도해 주세요');
      return false;
    }
  }

  /// 회원이 헬스장에 그 기구가 실제로 있는지 알려 준다.
  void reportGear(String gym, String gearId, {required bool present}) {
    final key = _reportKey(gym, gearId);
    final first = !gearReports.containsKey(key);
    gearReports[key] = present;
    if (_cloud case final c?) _upload(c, key, present);
    notifyListeners();
    if (first) {
      toast('알려 주셔서 고마워요 · 기구 매칭에 반영됐어요');
    } else {
      toast(present ? '"있어요"로 바꿨어요' : '"없어요"로 바꿨어요 · 매칭에서 빠져요');
    }
  }

  /* ---------- 물 섭취 · 운동 기록 (이 기기에만 저장) ---------- */
  static const waterGoal = 8; // 하루 목표 컵 수
  static const _maxWaterDays = 90, _maxWorkoutDays = 365, _maxBodyDays = 400, _maxMealDays = 180, _maxMealsPerDay = 30; // 저장 용량을 위해 최근 기록만

  final Map<String, int> waterLog = {}; // 날짜 → 컵 수
  final Map<String, Map<String, List<SetLog>>> workoutLog = {}; // 운동 id(logExercises) → 날짜 → 세트
  String logExercise = defaultLogExercise; // 운동 기록에서 마지막으로 고른 종목

  /// 오늘 마신 컵 수 — 날짜가 바뀌면 0부터
  int get waterToday => waterLog[dayKey(now())] ?? 0;

  void setWater(int cups) {
    final day = dayKey(now());
    if (cups <= 0) {
      waterLog.remove(day);
    } else {
      waterLog[day] = cups.clamp(0, waterGoal);
    }
    _keepLatest(waterLog, _maxWaterDays);
    notifyListeners();
  }

  void selectLogExercise(String id) {
    if (!isLogExercise(id) || id == logExercise) return;
    logExercise = id;
    notifyListeners();
  }

  /// 직접 종목 만들기. 이름이 잘못됐으면 null (안내는 [customNameError]).
  /// [cardio]면 부위는 '유산소'로 정해지고 시간·거리로 기록한다.
  LogExercise? addCustomExercise(String name, String part, {required bool bodyweight, bool cardio = false}) {
    if (cardio) (part, bodyweight) = (cardioPart, false);
    if (customNameError(name) != null || !(cardio || customParts.contains(part))) return null;
    var n = now().millisecondsSinceEpoch;
    while (isLogExercise('custom-$n')) {
      n++;
    }
    final e = LogExercise('custom-$n', name.trim(), part, bodyweight: bodyweight, cardio: cardio);
    customLogExercises.add(e);
    logExercise = e.id;
    notifyListeners();
    return e;
  }

  /// 완료한 기록이 없는 직접 만든 종목만 지운다. 지웠으면 true.
  bool removeCustomExercise(String id) {
    if (!customIdPattern.hasMatch(id)) return false;
    final done = workoutLog[id]?.values.any((sets) => sets.any((s) => s.done)) ?? false;
    if (done) return false;
    customLogExercises.removeWhere((e) => e.id == id);
    workoutLog.remove(id);
    if (logExercise == id) logExercise = defaultLogExercise;
    notifyListeners();
    return true;
  }

  /// [day]에 완료한 세트 수
  int doneSets(String exercise, String day) => setsOn(exercise, day)?.where((s) => s.done).length ?? 0;

  List<SetLog>? setsOn(String exercise, String day) => workoutLog[exercise]?[day];

  /// [day]의 세트 전체를 바꿔 저장한다.
  void saveSets(String exercise, String day, List<SetLog> sets) {
    final days = workoutLog[exercise] ??= {};
    days[day] = List.unmodifiable(sets);
    _keepLatest(days, _maxWorkoutDays);
    notifyListeners();
  }

  /// [day]보다 앞선 날 중 가장 최근에 완료한 세트들. 없으면 빈 목록.
  List<SetLog> previousSets(String exercise, String day) {
    final days = workoutLog[exercise] ?? const <String, List<SetLog>>{};
    final before = days.keys.where((d) => d.compareTo(day) < 0).toList()..sort();
    for (final d in before.reversed) {
      final done = days[d]!.where((s) => s.done).toList();
      if (done.isNotEmpty) return done;
    }
    return const [];
  }

  /// [day] 전까지 완료한 세트의 최고 무게. 기록이 없으면 null.
  double? bestBefore(String exercise, String day) {
    double? best;
    for (final e in (workoutLog[exercise] ?? const <String, List<SetLog>>{}).entries) {
      if (e.key.compareTo(day) >= 0) continue;
      for (final s in e.value) {
        if (s.done && (best == null || s.kg > best)) best = s.kg;
      }
    }
    return best;
  }

  /// [day] 전까지 완료한 세트의 최고 횟수 (맨몸 운동의 기준). 기록이 없으면 null.
  int? bestRepsBefore(String exercise, String day) {
    int? best;
    for (final e in (workoutLog[exercise] ?? const <String, List<SetLog>>{}).entries) {
      if (e.key.compareTo(day) >= 0) continue;
      for (final s in e.value) {
        if (s.done && (best == null || s.reps > best)) best = s.reps;
      }
    }
    return best;
  }

  /// 인바디 직접 입력 (F-INB-1): 날짜 → 체성분 기록. 같은 날 다시 적으면 바꾼다.
  final BodyLog bodyLog = {};

  BodyRecord? get latestBody => bodyLog.isEmpty ? null : bodyHistory(bodyLog).last.value;

  /// 저장했으면 true (미래 날짜·범위 밖 값은 거절)
  bool saveBody(String day, BodyRecord r) {
    if (!isDayKey(day) || day.compareTo(dayKey(now())) > 0 || bodyError(r) != null) return false;
    bodyLog[day] = r;
    _keepLatest(bodyLog, _maxBodyDays);
    notifyListeners();
    return true;
  }

  /* ---------- 식단 기록 (F-CAL-3) · 오늘 목표 (F-HOME-2) — 이 기기에만 저장 ---------- */
  final MealLog mealLog = {}; // 날짜 → 먹은 것 (적은 순서)

  /// 직접 정한 하루 목표 칼로리. null이면 체성분 기록·목표로 추정한다.
  int? kcalGoal;

  List<Meal> mealsOn(String day) => mealLog[day] ?? const [];
  List<Meal> get mealsToday => mealsOn(dayKey(now()));
  MealTotals get mealTotalsToday => mealTotals(mealsToday);
  NutritionGoal get nutrition => nutritionGoal(goal: goal, latest: latestBody, customKcal: kcalGoal);

  /// 새 식사 id
  String newMealId() {
    var n = now().microsecondsSinceEpoch;
    while (mealLog.values.any((l) => l.any((m) => m.id == 'meal-$n'))) {
      n++;
    }
    return 'meal-$n';
  }

  /// [day]에 식사를 더하거나(같은 id가 없을 때) 고친다. 저장했으면 true.
  bool saveMeal(String day, Meal m) {
    if (!isDayKey(day) || day.compareTo(dayKey(now())) > 0 || !Meal.idPattern.hasMatch(m.id) || mealError(m) != null) return false;
    final list = [...mealsOn(day)];
    final i = list.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      list[i] = m;
    } else {
      if (list.length >= _maxMealsPerDay) return false;
      list.add(m);
    }
    mealLog[day] = List.unmodifiable(list);
    _keepLatest(mealLog, _maxMealDays);
    notifyListeners();
    return true;
  }

  void removeMeal(String day, String id) {
    final list = mealsOn(day);
    if (!list.any((m) => m.id == id)) return;
    final rest = [for (final m in list) if (m.id != id) m];
    if (rest.isEmpty) {
      mealLog.remove(day);
    } else {
      mealLog[day] = List.unmodifiable(rest);
    }
    notifyListeners();
  }

  /// 하루 목표 칼로리를 직접 정한다. null이면 다시 추정값으로.
  bool setKcalGoal(int? kcal) {
    if (kcal != null && (kcal < minGoalKcal || kcal > maxGoalKcal)) return false;
    kcalGoal = kcal;
    notifyListeners();
    return true;
  }

  /* ---------- 홈 리워드 챌린지 (F-HOME-8) — 인증은 운동 기록으로 자동 ---------- */
  static const _maxChallenges = 50;

  /// 참가한 챌린지의 시작일 (오래된 것부터)
  final List<String> challenges = [];

  /// 가장 최근 챌린지의 진행 상황. 참가한 적이 없으면 null.
  ChallengeProgress? get challenge => challenges.isEmpty ? null : challengeProgress(challenges.last, workoutLog, now());

  /// 진행 중(기간 안·미완주)인 챌린지가 있는지
  bool get challengeActive => switch (challenge) { final c? => !c.over && !c.finished, null => false };

  int get challengesDone => challengesWon(challenges, workoutLog, now());

  /// 오늘부터 새 챌린지. 진행 중인 것이 있으면 false.
  bool joinChallenge() {
    final today = dayKey(now());
    if (challengeActive || challenges.contains(today)) return false;
    challenges.add(today);
    if (challenges.length > _maxChallenges) challenges.removeAt(0);
    notifyListeners();
    return true;
  }

  /// 진행 중인 챌린지 그만두기 (기록에서 뺀다)
  void quitChallenge() {
    if (!challengeActive) return;
    challenges.removeLast();
    notifyListeners();
  }

  /* ---------- 커뮤니티 챌린지·그룹 (F-COMM-2·3) — 이 기기에만 저장 ---------- */
  static const _maxMorning = 60;

  /// 참여한 커뮤니티 챌린지: id → 시작한 날
  final Map<String, String> commJoined = {};

  /// 아침 운동 인증을 누른 날 (최근 [_maxMorning]일)
  final Set<String> morningChecks = {};

  /// 참여한 그룹 이름
  final Set<String> groupsJoined = {};

  CommRecords get commRecords => (
        workouts: workoutLog,
        meals: mealLog,
        water: waterLog,
        morning: morningChecks,
        proteinGoal: nutrition.protein,
        waterGoal: waterGoal,
      );

  CommProgress? commStatus(CommChallenge c) => switch (commJoined[c.id]) { final start? => commProgress(c, start, commRecords, now()), null => null };

  /// 오늘부터 새로 시작 (끝난 챌린지를 다시 할 때도)
  void joinComm(CommChallenge c) {
    commJoined[c.id] = dayKey(now());
    notifyListeners();
  }

  void quitComm(CommChallenge c) {
    if (commJoined.remove(c.id) != null) notifyListeners();
  }

  /// 아침 운동 인증 — 오전 [morningBefore]시 전에만, 하루 한 번. 성공하면 true.
  bool checkMorning() {
    final t = now();
    if (t.hour >= morningBefore || !morningChecks.add(dayKey(t))) return false;
    final keep = morningChecks.toList()..sort();
    if (keep.length > _maxMorning) morningChecks.removeAll(keep.take(keep.length - _maxMorning));
    notifyListeners();
    return true;
  }

  void toggleGroup(String name) {
    if (!groupsJoined.remove(name)) groupsJoined.add(name);
    notifyListeners();
  }

  /// AI (N6) — 서버에 연결되면 ServerAi. 실패하면 화면이 규칙 답·직접 입력으로 돌아간다.
  AiService ai = const NoAi();

  /// 기구 사진 인식 — 서버 AI가 연결되고 관리자 웹에서 gear를 켰을 때만 실제 인식, 아니면 데모 후보
  GearRecognizer get gearRecognizer => ai.ready && (serverConfig.ai['gear']?.on ?? false) ? AiGearRecognizer(ai) : const DemoGearRecognizer();

  /// AI 코치에게 '내 기록' 요약(숫자만)을 함께 보낼지 — 코치 화면에서 끌 수 있다
  bool aiRecords = true;

  void setAiRecords(bool on) {
    aiRecords = on;
    notifyListeners();
  }

  /// 워치 연동 (F-HOME-19): Health Connect 연결을 켰는지. 읽은 기록은 저장하지 않는다.
  bool healthLinked = false;

  /// 서버의 앱 설정·공지 (N4) — 실행할 때마다 받으므로 저장하지 않는다. 닫은 공지 id만 저장.
  ServerConfig serverConfig = ServerConfig.none;
  final Set<int> dismissedNotices = {};

  void applyServerConfig(ServerConfig c) {
    serverConfig = c;
    notifyListeners();
  }

  /// 홈에 보일 공지 (닫은 것 빼고)
  List<AppNotice> get visibleNotices => [for (final n in serverConfig.notices) if (!dismissedNotices.contains(n.id)) n];

  /// 이 앱의 버전 (테스트에서 바꿀 수 있게)
  String currentVersion = appVersion;

  /// 서버가 정한 최소 버전보다 낮은 앱인지
  bool get updateNeeded => needsUpdate(currentVersion, serverConfig.minAppVersion);

  void dismissNotice(int id) {
    dismissedNotices.add(id);
    notifyListeners();
  }

  void setHealthLinked(bool on) {
    healthLinked = on;
    notifyListeners();
  }

  /// 운동·물 알림 설정 (F-HOME-9). 실제 예약은 services/notifications.dart가 한다.
  ReminderSettings reminders = const ReminderSettings();

  void setReminders(ReminderSettings r) {
    reminders = r;
    notifyListeners();
  }

  /// 눈바디 사진 (F-HOME-14): 날짜 → 사진 id. 사진 파일은 기기에만 있다 (services/body_photos.dart).
  final Map<String, String> bodyPhotos = {};
  static final bodyPhotoId = RegExp(r'^photo-\d+$');

  /// [day]의 사진을 [id]로 바꾼다. 바뀌기 전 사진 id를 돌려준다 (파일을 지우도록).
  String? setBodyPhoto(String day, String id) {
    if (!isDayKey(day) || !bodyPhotoId.hasMatch(id)) return null;
    final old = bodyPhotos[day];
    bodyPhotos[day] = id;
    notifyListeners();
    return old == id ? null : old;
  }

  /// 지운 사진 id (없으면 null)
  String? removeBodyPhoto(String day) {
    final id = bodyPhotos.remove(day);
    if (id != null) notifyListeners();
    return id;
  }

  void removeBody(String day) {
    if (bodyLog.remove(day) != null) notifyListeners();
  }

  static void _keepLatest(Map<String, Object?> days, int max) {
    if (days.length <= max) return;
    final old = days.keys.toList()..sort();
    old.take(days.length - max).forEach(days.remove);
  }

  /* ---------- 회원 · 기록 서버 보관 (N5, D-030 · D-031) ---------- */
  // 로그인은 마이에서 (안 해도 모든 기능을 쓸 수 있다). 기록 서버 보관은 따로 동의한 회원만 — 철회하면 서버 기록 삭제.
  // 동기화: 날짜별 줄로 나눠 바뀐 날만 올리고 받는다 (data/record_sync.dart). 이 기기의 기록은 지우지 않는다.

  /// 동의문 판 — 문구를 바꾸면 올린다
  static const recordsConsentVersion = '2026-12';
  GymviaApi? _api;
  KakaoAuth kakao = const NoKakaoAuth();
  bool member = false;
  bool recordsConsent = false;
  String? syncSince;
  Map<String, String> syncBase = {};
  String? lastSyncedAt;
  bool syncing = false;
  Timer? _syncTimer;
  String? _recordsPrint;

  bool get serverReady => _api != null;

  /// 서버 연결 후 (main._connectCloud). 회원이면 동의 상태를 받고, 동의했으면 동기화한다.
  Future<void> attachApi(GymviaApi api) async {
    _api = api;
    ai = ServerAi(api);
    community = ServerCommunity(api);
    operators = ServerOperator(api);
    pt = ServerPt(api);
    inbox = ServerInbox(api);
    api.onMemberLost = () {
      _clearMember();
      toast('로그인이 끝났어요. 기록을 서버에 보관하려면 다시 로그인해 주세요');
    };
    if (member != api.member) {
      member = api.member;
      if (!member) _clearMember();
      notifyListeners();
    }
    unawaited(loadPt());
    if (!member) return;
    unawaited(loadOperator());
    unawaited(loadNotices());
    unawaited(_syncPush());
    try {
      _applyAccount(await api.call('GET', '/me'));
      if (recordsConsent) await syncRecords();
    } catch (e) {
      debugPrint('회원 정보를 받지 못했어요: $e');
    }
  }

  void _applyAccount(Map<String, dynamic> p) {
    member = p['member'] == true;
    final consent = (p['consent'] as Map?)?['records'] == true;
    if (!consent && recordsConsent) {
      syncSince = null;
      syncBase = {};
    }
    recordsConsent = consent;
    nickname = member && p['nickname'] is String ? p['nickname'] as String : null;
    bannedUntil = member && p['bannedUntil'] is String ? DateTime.tryParse(p['bannedUntil'] as String) : null;
    notifyListeners();
  }

  void _clearMember() {
    member = false;
    nickname = null;
    bannedUntil = null;
    communityBlocks = null;
    communityLoaded = false; // 내 글·좋아요 표시가 바뀌므로 다시 받기
    operatorApps = const [];
    operatorLoaded = false;
    ptRequests = const [];
    gymPt.clear();
    notices = const [];
    unreadNotices = 0;
    noticesLoaded = false;
    noticesError = null;
    _pushToken = null;
    recordsConsent = false;
    syncSince = null;
    syncBase = {};
    lastSyncedAt = null;
    _syncTimer?.cancel();
    notifyListeners();
  }

  String _errorText(Object e, String fallback) => e is GymviaApiException && e.status < 500 ? e.message : fallback;

  /// 카카오로 로그인 (지금 익명 사용자에 연결 — 기구 제보는 그대로)
  Future<void> loginKakao() async {
    final api = _api;
    if (api == null) return toast('서버에 연결되지 않았어요. 인터넷 연결을 확인하고 앱을 다시 열어 주세요');
    if (!kakao.available) return toast('카카오 로그인은 준비 중이에요');
    try {
      final r = await kakao.login();
      if (r == null) return;
      _applyAccount(await api.loginKakao(r.idToken, nonce: r.nonce));
      communityLoaded = false;
      if (page == AppPage.comm) unawaited(loadCommunity()); // 내 글·좋아요 표시를 다시
      unawaited(loadOperator());
      unawaited(loadPt()); // 내 예약 요청
      unawaited(loadNotices());
      unawaited(_syncPush(ask: true)); // 처음 로그인하면 알림 권한을 묻는다
      toast(recordsConsent ? '로그인했어요 · 서버의 기록을 받아 올게요' : '로그인했어요');
      if (recordsConsent) await syncRecords();
    } catch (e) {
      toast(_errorText(e, '로그인하지 못했어요. 잠시 후 다시 시도해 주세요'));
    }
  }

  /// 기록 서버 보관 동의 / 철회 (철회하면 서버 기록 삭제, 이 기기 기록은 그대로)
  Future<bool> setRecordsConsent(bool on) async {
    final api = _api;
    if (api == null || !member) return false;
    try {
      final r = await api.call('PUT', '/me/consent', body: {'records': on, if (on) 'version': recordsConsentVersion});
      syncSince = null;
      syncBase = {};
      lastSyncedAt = null;
      _applyAccount(r);
      if (on) {
        await syncRecords();
      } else {
        toast('서버에 보관한 기록을 지웠어요 (이 휴대폰의 기록은 그대로예요)');
      }
      return true;
    } catch (e) {
      toast(_errorText(e, '바꾸지 못했어요. 잠시 후 다시 시도해 주세요'));
      return false;
    }
  }

  /// 기록 동기화: 받기 → (이 기기에서 안 바뀐 날만) 반영 → 바뀐 날 올리기
  Future<bool> syncRecords({bool quiet = true}) async {
    final api = _api;
    if (api == null || !member || !recordsConsent || syncing) return false;
    syncing = true;
    notifyListeners();
    try {
      final got = await api.call('GET', '/me/records', query: {'since': ?syncSince});
      final remote = [
        for (final r in got['records'] as List? ?? const [])
          if (r case {'kind': final String kind, 'key': final String key}) (kind: kind, key: key, data: r['data']),
      ];
      final m = mergeRemote(splitRecords(toJson()), syncBase, remote);
      var base = m.base;
      if (m.changed) {
        final next = applyRecords(toJson(), m.local);
        try {
          _restore(jsonDecode(jsonEncode(next)) as Map<String, dynamic>);
        } catch (e) {
          debugPrint('받은 기록을 반영하지 못했어요: $e');
        }
      }
      final local = splitRecords(toJson());
      final up = pendingUploads(local, base);
      for (var i = 0; i < up.length; i += 500) {
        final chunk = up.sublist(i, i + 500 > up.length ? up.length : i + 500);
        await api.call('PUT', '/me/records', body: {
          'records': [for (final r in chunk) {'kind': r.kind, 'key': r.key, 'data': r.data}],
        });
        base = Map.of(base);
        for (final r in chunk) {
          final k = '${r.kind}|${r.key}';
          if (r.data == null) {
            base.remove(k);
          } else {
            base[k] = fingerprint(r.data);
          }
        }
        syncBase = base;
      }
      syncBase = base;
      syncSince = got['serverTime'] as String?;
      lastSyncedAt = now().toIso8601String();
      if (!quiet) toast('동기화했어요');
      return true;
    } catch (e) {
      debugPrint('기록 동기화 실패: $e');
      if (!quiet) toast(_errorText(e, '동기화하지 못했어요. 인터넷 연결을 확인해 주세요'));
      return false;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// 기록이 바뀌면 잠시 뒤 동기화 (연속 입력은 한 번으로)
  void _scheduleSync() {
    if (!member || !recordsConsent || _api == null) return;
    final print = canonicalJson(splitRecords(toJson()));
    if (print == _recordsPrint) return;
    _recordsPrint = print;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 10), () => syncRecords());
  }

  /// 로그아웃 — 이 휴대폰의 기록은 그대로, 서버 기록은 다시 로그인하면 이어짐
  Future<void> logout() async {
    final api = _api;
    if (api == null) return;
    await _dropPushToken(); // 로그아웃한 기기로는 보내지 않게
    await _kakaoLogout();
    try {
      await api.logout();
    } catch (e) {
      // 회원 토큰은 이미 버렸다 — 새 익명 토큰은 다음에 서버를 쓸 때 받는다 (로그아웃은 인터넷이 안 돼도 이 기기에서 끝남)
      debugPrint('익명 토큰을 바로 받지 못했어요: $e');
    }
    _clearMember();
    toast('로그아웃했어요');
  }

  /// 카카오 쪽 로그아웃 — 실패해도(토큰 없음·만료·인터넷) 우리 로그아웃·탈퇴는 계속
  Future<void> _kakaoLogout() async {
    try {
      await kakao.logout();
    } catch (e) {
      debugPrint('카카오 로그아웃 실패(무시): $e');
    }
  }

  /// 탈퇴 — 서버의 내 정보·보관 기록·기구 제보 삭제 (이 휴대폰의 기록은 그대로)
  Future<void> withdraw() async {
    final api = _api;
    if (api == null) return;
    try {
      await api.withdraw();
      await _kakaoLogout();
      _clearMember();
      toast('탈퇴했어요. 서버의 내 정보와 기록을 지웠어요');
    } catch (e) {
      toast(_errorText(e, '탈퇴하지 못했어요. 인터넷 연결을 확인해 주세요'));
    }
  }

  /* ---------- 저장 · 복원 ---------- */
  // 저장 대상: 사용자가 쌓은 데이터(온보딩·커뮤니티 글·운영자 등록·기구 제보·물 섭취·운동 기록). 화면 위치는 저장하지 않는다.
  // 예전 저장본의 포인트·미션·장바구니·찜 항목은 읽지 않고 버린다 (다음 저장 때 사라짐).
  static const _schema = 1;
  StateStore? _store;
  String? _lastSaved;

  /// [store]에서 상태를 복원하고, 이후 상태가 바뀔 때마다 자동 저장한다.
  /// 저장본이 깨져 있으면 무시하고 초기 상태로 시작한다.
  void attachStore(StateStore store) {
    _store = store;
    final raw = store.read();
    if (raw != null) {
      try {
        _restore(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('저장된 상태를 읽지 못해 초기 상태로 시작합니다: $e');
      }
    }
    _lastSaved = jsonEncode(toJson());
    addListener(_save);
  }

  void _save() {
    final store = _store;
    if (store == null) return;
    final data = jsonEncode(toJson());
    if (data == _lastSaved) return; // 화면 이동 등 저장 대상이 그대로면 건너뜀
    _lastSaved = data;
    store.write(data).catchError((Object e) => debugPrint('상태 저장 실패: $e'));
    _scheduleSync();
  }

  Map<String, Object?> toJson() => {
        'schema': _schema,
        'onboarded': onboarded,
        'goal': goal,
        'freq': freq,
        'program': program,
        'programStart': programStart,
        'interest': interest,
        'posts': [for (final p in myPosts) p.toJson()],
        'comments': {for (final e in myComments.entries) e.key: [for (final c in e.value) c.toJson()]},
        'likes': likeOverrides,
        'operatorGear': operatorGear,
        'gearReports': gearReports,
        'uploadedNcp': _uploadedLocal,
        'myChains': myChains.toList(),
        'logExercise': logExercise,
        'customExercises': [for (final e in customLogExercises) {'id': e.id, 'name': e.name, 'part': e.part, 'bodyweight': e.bodyweight, if (e.cardio) 'cardio': true}],
        'water': waterLog,
        'body': {for (final e in bodyLog.entries) e.key: e.value.toJson()},
        'meals': {for (final e in mealLog.entries) e.key: [for (final m in e.value) m.toJson()]},
        if (kcalGoal != null) 'kcalGoal': kcalGoal,
        'challenges': challenges,
        if (commJoined.isNotEmpty) 'commChallenges': commJoined,
        if (morningChecks.isNotEmpty) 'morningChecks': (morningChecks.toList()..sort()),
        if (groupsJoined.isNotEmpty) 'groups': groupsJoined.toList(),
        'bodyPhotos': bodyPhotos,
        'reminders': reminders.toJson(),
        'healthLinked': healthLinked,
        if (!aiRecords) 'aiRecords': false,
        if (!pushOn) 'push': false,
        if (_catalogJson != null) 'catalog': _catalogJson,
        if (dismissedNotices.isNotEmpty) 'dismissedNotices': dismissedNotices.toList(),
        if (member)
          'account': {
            'member': true,
            'recordsConsent': recordsConsent,
            'syncSince': ?syncSince,
            'syncBase': syncBase,
            'lastSyncedAt': ?lastSyncedAt,
          },
        'workouts': {
          for (final e in workoutLog.entries)
            e.key: {for (final d in e.value.entries) d.key: [for (final s in d.value) s.toJson()]},
        },
      };

  /* ---------- 백업 파일 (서버 없이 기기를 바꿀 때) ---------- */
  static const backupKind = 'gymvia-backup';

  /// 이 기기에만 의미가 있는 항목 — 백업에 넣지 않고, 불러올 때도 지금 값을 그대로 둔다.
  /// 눈바디 사진 파일은 백업에 들어가지 않고, 기구 제보는 서버 계정(익명)과 묶여 있다.
  static const _deviceOnly = ['bodyPhotos', 'gearReports', 'uploadedNcp', 'catalog', 'account'];

  /// 백업 파일 내용
  Map<String, Object?> backupJson() => {
        'kind': backupKind,
        'exportedAt': dayKey(now()),
        'data': toJson()..removeWhere((k, _) => _deviceOnly.contains(k)),
      };

  /// "gymvia-backup-2026-12-04.json"
  String backupFileName() => 'gymvia-backup-${dayKey(now())}.json';

  /// 백업 파일을 읽어 확인용 요약을 만든다. 짐파인드 백업이 아니거나 형식이 다르면 error.
  ({Map<String, dynamic>? data, String? summary, String? error}) readBackup(String text) {
    const notBackup = '짐파인드 백업 파일이 아니에요';
    try {
      final j = jsonDecode(text);
      if (j is! Map || j['kind'] != backupKind || j['data'] is! Map) return (data: null, summary: null, error: notBackup);
      final d = Map<String, dynamic>.from(j['data'] as Map);
      if (d['schema'] != _schema) return (data: null, summary: null, error: '이 앱 버전에서 읽을 수 없는 백업이에요. 앱을 업데이트해 주세요');
      final days = <String>{
        for (final e in (d['workouts'] as Map? ?? const {}).values)
          for (final day in (e as Map).entries)
            if ((day.value as List).any((s) => (s as Map)['done'] == true)) day.key as String,
      };
      int count(String k) => switch (d[k]) { final Map m => m.length, final List l => l.length, _ => 0 };
      final at = j['exportedAt'];
      final summary = [
        if (isDayKey(at)) '${(at as String).replaceAll('-', '.')} 백업',
        '운동한 날 ${days.length}일',
        '인바디 ${count('body')}회',
        '물 기록 ${count('water')}일',
        '식단 기록 ${count('meals')}일',
        '직접 만든 종목 ${count('customExercises')}개',
        '내 글 ${count('posts')}개',
      ].join(' · ');
      return (data: d, summary: summary, error: null);
    } catch (_) {
      return (data: null, summary: null, error: notBackup);
    }
  }

  /// 백업 내용으로 바꾼다. 형식이 틀리면 아무것도 바꾸지 않고 false.
  bool importBackup(Map<String, dynamic> data) {
    final merged = Map<String, dynamic>.from(data)
      ..['bodyPhotos'] = Map<String, String>.from(bodyPhotos)
      ..['gearReports'] = Map<String, bool>.from(gearReports)
      ..['uploadedNcp'] = _uploadedLocal
      ..['catalog'] = _catalogJson
      ..['account'] = toJson()['account'];
    try {
      _restore(jsonDecode(jsonEncode(merged)) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('백업을 불러오지 못했어요: $e');
      return false;
    }
    notifyListeners();
    return true;
  }

  /// 전부 파싱에 성공한 뒤에만 반영한다 (일부만 복원된 어중간한 상태 방지).
  void _restore(Map<String, dynamic> j) {
    if (j['schema'] != _schema) throw FormatException('알 수 없는 저장 형식: ${j['schema']}');
    final posts = [for (final p in j['posts'] as List? ?? const []) Post.mine(p as Map<String, dynamic>)];
    final comments = {
      for (final e in (j['comments'] as Map? ?? const {}).entries)
        e.key as String: [for (final c in e.value as List) Comment.mine(c as Map<String, dynamic>)],
    };
    final likes = (j['likes'] as Map? ?? const {}).cast<String, bool>();
    // 서버에서 받은 기준 데이터(2.15.0~): 읽지 못하면 앱에 넣은 데이터로
    final savedCatalog = j['catalog'] is Map ? Map<String, dynamic>.from(j['catalog'] as Map) : null;
    Catalog? parsed;
    try {
      parsed = savedCatalog == null ? null : Catalog.fromServer(savedCatalog, order: Catalog.bundledCatalog.gyms);
    } catch (_) {
      parsed = null;
    }
    final cat = parsed ?? Catalog.bundledCatalog;
    // 기구 데이터: 예전 저장본에는 없다. 기준 데이터에서 사라진 헬스장·기구는 버린다
    bool knownGym(Object? g) => cat.gyms.any((x) => x.name == g);
    bool knownGear(Object? id) => cat.gear.any((m) => m.id == id);
    final opGear = {
      for (final e in (j['operatorGear'] as Map? ?? const {}).entries)
        if (knownGym(e.key)) e.key as String: [for (final id in e.value as List) if (knownGear(id)) id as String],
    };
    final reports = Map<String, bool>.of((j['gearReports'] as Map? ?? const {}).cast<String, bool>())
      ..removeWhere((k, _) {
        final i = k.indexOf('|');
        return i < 0 || !knownGym(k.substring(0, i)) || !knownGear(k.substring(i + 1));
      });
    final uploaded = j['uploadedNcp'] as bool? ?? false; // 옛 uploadedLocal(Firebase)은 읽지 않음 → 새 서버에 다시 올림
    final chains = [for (final c in j['myChains'] as List? ?? const []) if (cat.gyms.any((g) => g.chain.isNotEmpty && g.chain == c)) c as String]; // 데이터에서 사라진 체인은 버림
    // 온보딩 2·3단계 답: 2.1.0 이하 저장본에는 없다
    int? option(Object? v) => v is int && v >= 0 && v <= 2 ? v : null;
    final savedFreq = option(j['freq']), savedInterest = option(j['interest']);
    // 운동 프로그램: 2.4.1 이하 저장본에는 없다. 모르는 프로그램이나 날짜가 깨졌으면 적용 안 함
    final known = programById(j['program'] as String?) != null && isDayKey(j['programStart']);
    // 직접 만든 종목: 2.5.0 이하 저장본에는 없다. 형식이 맞는 것만, 이름이 겹치면 앞의 것만
    final custom = <LogExercise>[];
    for (final c in j['customExercises'] as List? ?? const []) {
      final m = c as Map;
      final id = m['id'], name = m['name'], part = m['part'], bw = m['bodyweight'], cardio = m['cardio'] ?? false; // cardio: 2.7.0 이하엔 없음
      if (id is! String || !customIdPattern.hasMatch(id) || name is! String || part is! String || bw is! bool || cardio is! bool) continue;
      if (!(cardio ? part == cardioPart && !bw : customParts.contains(part)) || name.trim().isEmpty || name.trim().length > customNameMax) continue;
      if (logExercises.any((e) => e.name == name.trim()) || custom.any((e) => e.id == id || e.name == name.trim())) continue;
      custom.add(LogExercise(id, name.trim(), part, bodyweight: bw, cardio: cardio));
    }
    bool knownExercise(Object? id) => isLogExercise(id) || custom.any((e) => e.id == id);
    // 마지막으로 고른 종목: 2.2.0 이하 저장본에는 없다. 사라진 종목이면 기본값
    final savedExercise = knownExercise(j['logExercise']) ? j['logExercise'] as String : defaultLogExercise;
    // 물 섭취·운동 기록: 2.0.2 이하 저장본에는 없다
    // 인바디 기록: 2.8.0 이하 저장본에는 없다. 날짜·값이 맞는 것만
    final body = <String, BodyRecord>{
      for (final e in (j['body'] as Map? ?? const {}).entries)
        if (isDayKey(e.key) && BodyRecord.fromJson(e.value) != null) e.key as String: BodyRecord.fromJson(e.value)!,
    };
    // 알림 설정: 2.11.0 이하 저장본에는 없다. 형식이 틀리면 기본값(꺼짐)
    final savedReminders = ReminderSettings.fromJson(j['reminders']) ?? const ReminderSettings();
    // 눈바디 사진 id: 2.9.0 이하 저장본에는 없다
    final photos = <String, String>{
      for (final e in (j['bodyPhotos'] as Map? ?? const {}).entries)
        if (isDayKey(e.key) && e.value is String && bodyPhotoId.hasMatch(e.value as String)) e.key as String: e.value as String,
    };
    // 식단 기록·목표 칼로리: 2.13.0 이하 저장본에는 없다. 형식·범위가 맞는 것만
    final meals = <String, List<Meal>>{};
    for (final e in (j['meals'] as Map? ?? const {}).entries) {
      if (!isDayKey(e.key) || e.value is! List) continue;
      final ids = <String>{};
      final list = [
        for (final m in (e.value as List).map(Meal.fromJson))
          if (m != null && ids.add(m.id)) m,
      ];
      if (list.isNotEmpty) meals[e.key as String] = List.unmodifiable(list.take(_maxMealsPerDay));
    }
    // 챌린지 시작일: 2.13.0 이하 저장본에는 없다. 날짜 형식만, 중복 없이 순서대로
    final savedChallenges = <String>{
      for (final d in j['challenges'] as List? ?? const [])
        if (isDayKey(d)) d as String,
    }.toList()
      ..sort();
    // 커뮤니티 챌린지·그룹: 2.18.0 이하 저장본에는 없다. 모르는 챌린지·잘못된 날짜는 버림
    final comm = {
      for (final e in (j['commChallenges'] as Map? ?? const {}).entries)
        if (commChallengeById('${e.key}') != null && isDayKey(e.value)) '${e.key}': e.value as String,
    };
    final morning = {for (final d in j['morningChecks'] as List? ?? const []) if (isDayKey(d)) d as String};
    final groups = {for (final g in j['groups'] as List? ?? const []) if (g is String && seedGroups.any((x) => x.name == g)) g};
    final savedKcal = switch (j['kcalGoal']) { final int k when k >= minGoalKcal && k <= maxGoalKcal => k, _ => null };
    final water = {
      for (final e in (j['water'] as Map? ?? const {}).entries)
        if (isDayKey(e.key) && (e.value as int) > 0) e.key as String: (e.value as int).clamp(0, waterGoal),
    };
    // 회원·동기화 상태: 2.15.0 이하 저장본에는 없다 (회원 토큰은 따로 — 여기에는 없음)
    final acc = j['account'] is Map ? j['account'] as Map : const {};
    final accMember = acc['member'] == true;
    final accBase = accMember && acc['syncBase'] is Map ? {for (final e in (acc['syncBase'] as Map).entries) if (e.value case final String v) '${e.key}': v} : <String, String>{};
    final workouts = {
      for (final e in (j['workouts'] as Map? ?? const {}).entries)
        e.key as String: {
          for (final d in (e.value as Map).entries)
            if (isDayKey(d.key)) d.key as String: [for (final s in d.value as List) SetLog.fromJson(s as Map<String, dynamic>)],
        },
    };

    onboarded = j['onboarded'] as bool;
    goal = j['goal'] as String;
    freq = savedFreq;
    program = known ? j['program'] as String : null;
    programStart = known ? j['programStart'] as String : null;
    customLogExercises
      ..clear()
      ..addAll(custom);
    logExercise = savedExercise;
    interest = savedInterest;
    myPosts
      ..clear()
      ..addAll(posts);
    final ids = {for (final p in [...posts, ...seedPosts]) p.id}; // 없는 글에 달린 기록은 버림
    myComments
      ..clear()
      ..addEntries(comments.entries.where((e) => ids.contains(e.key)));
    likeOverrides
      ..clear()
      ..addEntries(likes.entries.where((e) => ids.contains(e.key)));
    Catalog.current = cat;
    _catalogJson = parsed == null ? null : savedCatalog;
    operatorGear
      ..clear()
      ..addAll(opGear);
    gearReports
      ..clear()
      ..addAll(reports);
    _uploadedLocal = uploaded;
    myChains
      ..clear()
      ..addAll(chains);
    waterLog
      ..clear()
      ..addAll(water);
    workoutLog
      ..clear()
      ..addAll(workouts);
    bodyLog
      ..clear()
      ..addAll(body);
    mealLog
      ..clear()
      ..addAll(meals);
    kcalGoal = savedKcal;
    challenges
      ..clear()
      ..addAll(savedChallenges.length > _maxChallenges ? savedChallenges.sublist(savedChallenges.length - _maxChallenges) : savedChallenges);
    commJoined
      ..clear()
      ..addAll(comm);
    morningChecks
      ..clear()
      ..addAll(morning);
    groupsJoined
      ..clear()
      ..addAll(groups);
    bodyPhotos
      ..clear()
      ..addAll(photos);
    reminders = savedReminders;
    healthLinked = j['healthLinked'] == true; // 2.12.0 이하 저장본에는 없다
    aiRecords = j['aiRecords'] != false; // 2.15.0 이하 저장본에는 없다 (켜짐)
    pushOn = j['push'] != false; // 2.23.0 이하 저장본에는 없다 (켜짐)
    member = accMember;
    recordsConsent = accMember && acc['recordsConsent'] == true;
    syncSince = accMember && acc['syncSince'] is String ? acc['syncSince'] as String : null;
    syncBase = accBase;
    lastSyncedAt = accMember && acc['lastSyncedAt'] is String ? acc['lastSyncedAt'] as String : null;
    dismissedNotices
      ..clear()
      ..addAll([for (final n in j['dismissedNotices'] as List? ?? const []) if (n is int) n]); // 2.14.0 이하 저장본에는 없다
  }
}
