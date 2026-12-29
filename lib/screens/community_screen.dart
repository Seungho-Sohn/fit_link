import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/challenge.dart' show ddayLabel;
import '../data/comm_challenge.dart';
import '../data/mock_data.dart';
import '../services/community_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

AppState get _s => AppState.I;

// 피드: 서버 글(N7-1, AppState.community — 회원끼리 공유). 챌린지 참여·인증, 그룹 참여는 기기에 저장 (AppState).

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  String view = 'feed';
  static const tabs = [(id: 'feed', label: '피드'), (id: 'chal', label: '챌린지'), (id: 'group', label: '그룹'), (id: 'rank', label: '랭킹')];

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('COMMUNITY', style: F.serif(size: 13, w: FontWeight.w600, color: C.goldBright, ls: .2)),
          const SizedBox(height: 6),
          const Text('커뮤니티', style: TextStyle(fontFamily: 'Pretendard', fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.4, color: Color(0xFFF2EDE4))),
          const SizedBox(height: 6),
          const Text('같이 운동하는 사람들과 인증하고, 챌린지로 경쟁해요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim, height: 1.5)),
        ]),
      ),
      // 2026-12-11: 탭을 둥근 버튼으로 (선택된 탭은 금색 채움)
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
        child: Row(children: [
          for (final t in tabs)
            Semantics(
              button: true,
              selected: view == t.id,
              label: t.label,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(() => view = t.id),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: view == t.id ? C.goldBright : null,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: view == t.id ? C.goldBright : const Color(0xFF3A3222)),
                  ),
                  child: Text(t.label, style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w600, color: view == t.id ? const Color(0xFF121110) : C.textDim)),
                ),
              ),
            ),
        ]),
      ),
      Expanded(
        child: ListView(
          key: ValueKey(view),
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          children: switch (view) {
            'chal' => _chal(),
            'group' => _group(),
            'rank' => _rank(),
            _ => _feed(),
          },
        ),
      ),
    ]);
  }

  /* ---------------- 피드 (N7-1: 서버 글 · 회원끼리 공유) ---------------- */
  @override
  void initState() {
    super.initState();
    // 들어올 때마다 새로 받기 (빌드 중 알림을 피하려고 다음 프레임에)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _s.loadCommunity();
    });
  }

  static const _card = Color(0xFF17150F), _cardLine = Color(0xFF3A3222);
  static const _body = TextStyle(fontFamily: 'Pretendard', fontSize: 15, height: 1.6, color: Color(0xFFECE4D3));
  static const _small = TextStyle(fontFamily: 'Pretendard', fontSize: 12, color: Color(0xFF8A7F66));

  List<Widget> _feed() => [
        Box(
          onTap: _compose,
          margin: const EdgeInsets.only(top: 14, bottom: 2),
          border: _cardLine,
          color: _card,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Avatar(_s.nickname == null ? 'G' : _s.nickname!.characters.first, size: 42, border: C.goldDim, serif: true),
            const SizedBox(width: 12),
            Expanded(child: Text(_s.member ? '오늘 운동 인증하기' : '로그인하면 글을 쓸 수 있어요', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim))),
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: goldGradient),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.edit_outlined, size: 18, color: Color(0xFF121110)),
                SizedBox(width: 5),
                Text('글쓰기', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF121110))),
              ]),
            ),
          ]),
        ),
        if (_s.communityError != null && _s.communityPosts.isEmpty)
          _notice(_s.communityError!, action: ('다시 시도', () => _s.loadCommunity()))
        else if (!_s.communityLoaded && _s.communityLoading)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold, strokeWidth: 2)))
        else if (_s.communityLoaded && _s.communityPosts.isEmpty)
          _notice('아직 글이 없어요. 첫 인증글을 남겨 보세요!'),
        for (final p in _s.communityPosts) _post(p),
        if (_s.communityNext != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: TapArea(
                onTap: () => _s.loadCommunity(more: true),
                label: '글 더 보기',
                minSize: 40,
                child: Text(_s.communityLoading ? '불러오는 중…' : '더 보기', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w600, color: C.goldBright)),
              ),
            ),
          ),
        if (_s.myPosts.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text('이 기기에만 있는 내 글', style: TextStyle(fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w700, color: C.ivory)),
          const SizedBox(height: 4),
          const Text('커뮤니티 공유 전에 쓴 글이에요. 이 휴대폰에서만 보이고, 다른 회원에게는 보이지 않아요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 12.5, height: 1.5, color: C.textDim)),
          for (final p in _s.myPosts) _devicePost(p),
        ],
      ];

  Widget _notice(String text, {(String, VoidCallback)? action}) => Box(
        margin: const EdgeInsets.only(top: 12),
        border: _cardLine,
        color: _card,
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, height: 1.5, color: C.textDim)),
          if (action != null) ...[
            const SizedBox(height: 8),
            TapArea(onTap: action.$2, label: action.$1, minSize: 40, child: Text(action.$1, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w700, color: C.goldBright))),
          ],
        ]),
      );

  Widget _head(String name, String time, String tag, {Widget? trailing}) => Row(children: [
        Avatar(name.isEmpty ? '?' : name.characters.first, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w700, color: C.ivory)),
            const SizedBox(height: 2),
            Text(time, style: _small),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: C.goldDim)),
          child: Text(tag, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 12, fontWeight: FontWeight.w600, color: C.goldBright)),
        ),
        ?trailing,
      ]);

  // 2026-12-11: 글마다 둥근 카드로 구분
  Widget _post(CommunityPost p) => Box(
        margin: const EdgeInsets.only(top: 12),
        border: _cardLine,
        color: _card,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _head(p.nickname, agoLabel(p.at, _s.now()), p.tag,
              trailing: TapArea(onTap: () => _postMenu(p), label: p.mine ? '내 글 메뉴' : '글 메뉴 (신고 · 차단)', minSize: 36, child: const Icon(Icons.more_vert, size: 20, color: C.textDim))),
          if (p.hidden)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('신고가 접수돼 다른 회원에게는 숨겨진 글이에요. 운영팀이 확인하고 있어요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 12.5, height: 1.5, color: C.live.op(.9))),
            ),
          const SizedBox(height: 12),
          Text(p.text, style: _body),
          const SizedBox(height: 12),
          Row(children: [
            _act(p.liked ? Icons.favorite : Icons.favorite_border, '${p.likes}', p.liked ? C.live : C.textDim, label: '좋아요 ${p.likes}개', selected: p.liked, () async {
              if (await _canWrite(needNickname: false)) _s.likeCommunity(p);
            }),
            _act(Icons.chat_bubble_outline, '${p.comments}', C.textDim, label: '댓글 ${p.comments}개', () => _openComments(p)),
          ]),
        ]),
      );

  /// 예전에 이 기기에만 저장한 글 (보기만)
  Widget _devicePost(Post p) {
    final cs = _s.myComments[p.id] ?? const <Comment>[];
    return Box(
      margin: const EdgeInsets.only(top: 12),
      border: _cardLine,
      color: _card,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head('내 글 (이 기기)', p.timeLabel(_s.now()), p.tag),
        const SizedBox(height: 12),
        Text(p.txt, style: _body),
        for (final c in cs) Padding(padding: const EdgeInsets.only(top: 6), child: Text('└ ${c.text}', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 13, height: 1.5, color: C.textDim))),
      ]),
    );
  }

  Widget _act(IconData ic, String t, Color c, VoidCallback f, {required String label, bool? selected}) => TapArea(
        onTap: f,
        label: label,
        selected: selected,
        minSize: 36,
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(right: 18),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(ic, size: 20, color: c), const SizedBox(width: 6), Text(t, style: TextStyle(fontFamily: 'Pretendard', fontSize: 13.5, fontWeight: FontWeight.w500, color: c))]),
        ),
      );

  /* ---------------- 쓰기 자격: 서버 연결 → 회원 → 이용 제한 → 닉네임 ---------------- */
  Future<bool> _canWrite({bool needNickname = true}) async {
    if (!_s.community.ready) {
      _s.toast('커뮤니티 서버에 연결되지 않았어요. 인터넷 연결을 확인해 주세요');
      return false;
    }
    if (!_s.member) {
      await _askLogin();
      if (!_s.member || !mounted) return false;
    }
    if (_s.communityBanned) {
      _s.toast('커뮤니티 이용이 제한돼 있어요 (${_s.bannedUntil!.toLocal().toString().substring(0, 10)}까지)');
      return false;
    }
    if (needNickname && _s.nickname == null) {
      await editNickname(context);
      return _s.nickname != null && mounted;
    }
    return true;
  }

  Future<void> _askLogin() => showGoldSheet(
        context,
        title: '회원만 쓸 수 있어요',
        body: (ctx, setS) => const Text(
          '글·댓글·좋아요·신고는 카카오로 로그인한 회원만 할 수 있어요. 글을 보는 건 로그인 없이도 돼요.',
          style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, height: 1.6, color: C.textDim),
        ),
        foot: (ctx, setS) => GoldButton(_s.kakao.available ? '카카오로 로그인' : '확인', upper: false, onTap: () async {
          Navigator.pop(ctx);
          if (_s.kakao.available) {
            await _s.loginKakao();
          } else {
            _s.toast('카카오 로그인은 앱(안드로이드)에서 할 수 있어요');
          }
        }),
      );

  void _postMenu(CommunityPost p) => showGoldSheet(
        context,
        title: p.mine ? '내 글' : '글 메뉴',
        body: (ctx, setS) => Column(children: [
          if (p.mine)
            _menuItem(Icons.delete_outline, '글 지우기', () async {
              Navigator.pop(ctx);
              await _s.deleteCommunityPost(p);
            })
          else ...[
            _menuItem(Icons.flag_outlined, '신고하기', () async {
              Navigator.pop(ctx);
              if (await _canWrite(needNickname: false) && mounted) _report('post', p.id);
            }),
            _menuItem(Icons.block, '이 회원 차단하기', () async {
              Navigator.pop(ctx);
              await _block('post', p.id, p.nickname);
            }),
          ],
        ]),
      );

  /// 차단 — 회원만 (이용 제한 중이어도 가능), 확인 후 서버에. 차단했으면 그 닉네임
  Future<String?> _block(String kind, String id, String name) async {
    if (!_s.member) {
      await _askLogin();
      return null;
    }
    final ok = await showGoldSheet<bool>(
      context,
      title: '$name님을 차단할까요?',
      body: (ctx, setS) => const Text(
        '차단하면 이 회원의 글과 댓글이 내 화면에 보이지 않고, 이 회원이 내 글에 댓글을 달아도 알림이 오지 않아요. 상대에게는 알리지 않아요.\n\n마이 → 차단한 회원에서 언제든 풀 수 있어요.',
        style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, height: 1.6, color: C.textDim),
      ),
      foot: (ctx, setS) => GoldButton('차단하기', upper: false, onTap: () => Navigator.pop(ctx, true)),
    );
    if (ok != true || !mounted) return null;
    return _s.blockCommunity(kind, id);
  }

  /// 남의 댓글 메뉴 — 신고 · 차단. 신고했으면 drop, 차단했으면 그 닉네임
  Future<({bool drop, String? blocked})> _commentMenu(CommunityComment c) async {
    const none = (drop: false, blocked: null);
    final pick = await showGoldSheet<String>(
      context,
      title: '댓글 메뉴',
      body: (ctx, setS) => Column(children: [
        _menuItem(Icons.flag_outlined, '신고하기', () => Navigator.pop(ctx, 'report')),
        _menuItem(Icons.block, '이 회원 차단하기', () => Navigator.pop(ctx, 'block')),
      ]),
    );
    if (!mounted) return none;
    if (pick == 'report') {
      if (!await _canWrite(needNickname: false) || !mounted) return none;
      await _report('comment', c.id);
      return (drop: true, blocked: null);
    }
    if (pick == 'block') {
      final name = await _block('comment', c.id, c.nickname);
      return (drop: name != null, blocked: name);
    }
    return none;
  }

  Widget _menuItem(IconData icon, String label, VoidCallback onTap) => TapArea(
        onTap: onTap,
        label: label,
        minSize: 48,
        alignment: Alignment.centerLeft,
        child: Row(children: [Icon(icon, size: 22, color: C.goldBright), const SizedBox(width: 12), Text(label, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, color: C.ivory))]),
      );

  Future<void> _report(String kind, String id) async {
    final reason = await showGoldSheet<String>(
      context,
      title: '신고 사유',
      body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('신고한 글은 내 화면에서 바로 사라지고, 여러 회원이 신고하면 모두에게 숨겨져요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, height: 1.5, color: C.textDim)),
        const SizedBox(height: 6),
        for (final e in reportReasons.entries) _menuItem(Icons.chevron_right, e.value, () => Navigator.pop(ctx, e.key)),
      ]),
    );
    if (reason != null) await _s.reportCommunity(kind, id, reason);
  }

  /* ---------------- 댓글 ---------------- */
  void _openComments(CommunityPost p) {
    final input = TextEditingController();
    final list = ValueNotifier<List<CommunityComment>?>(null);
    _s.loadComments(p).then((v) => list.value = v ?? const []);
    showGoldSheet(
      context,
      title: '댓글',
      disposables: [input, list],
      body: (ctx, setS) => ValueListenableBuilder(
        valueListenable: list,
        builder: (ctx, cs, _) {
          if (cs == null) return const SizedBox(height: 140, child: Center(child: CircularProgressIndicator(color: C.gold, strokeWidth: 2)));
          if (cs.isEmpty) return SizedBox(height: 140, child: Center(child: Text('첫 댓글을 남겨보세요.', style: F.inter(size: 12, color: C.textFaint))));
          return Column(children: [
            for (final c in cs)
              Divided(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Avatar(c.nickname.characters.first, size: 30, border: C.goldDim, serif: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text.rich(TextSpan(children: [
                        TextSpan(text: c.nickname, style: F.inter(size: 11, w: FontWeight.w500)),
                        TextSpan(text: '  ${agoLabel(c.at, _s.now())}', style: F.inter(size: 9, color: C.textFaint, w: FontWeight.w300)),
                      ])),
                      const SizedBox(height: 4),
                      Text(c.hidden ? '(신고로 숨겨진 댓글 — 나에게만 보여요) ${c.text}' : c.text, style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300, h: 1.5)),
                    ]),
                  ),
                  TapArea(
                    onTap: () async {
                      if (c.mine) {
                        if (await _s.deleteCommunityComment(p, c)) list.value = [for (final x in list.value ?? const <CommunityComment>[]) if (x.id != c.id) x];
                      } else {
                        // 신고한 댓글은 바로 빼고, 차단했으면 그 회원의 댓글을 모두 뺌
                        final r = await _commentMenu(c);
                        if (r.drop) list.value = [for (final x in list.value ?? const <CommunityComment>[]) if (x.id != c.id && (x.mine || x.nickname != r.blocked)) x];
                      }
                    },
                    label: c.mine ? '내 댓글 지우기' : '댓글 메뉴 (신고 · 차단)',
                    minSize: 32,
                    child: Icon(c.mine ? Icons.close : Icons.more_horiz, size: 16, color: C.textFaint),
                  ),
                ]),
              ),
          ]);
        },
      ),
      foot: (ctx, setS) {
        Future<void> post() async {
          final v = input.text.trim();
          if (v.isEmpty || !await _canWrite()) return;
          final c = await _s.addCommunityComment(p, v);
          if (c == null) return;
          input.clear();
          list.value = [...?list.value, c];
        }

        return Row(children: [
          Expanded(
            child: TextField(
              controller: input,
              maxLength: maxCommentChars,
              onSubmitted: (_) => post(),
              style: F.inter(size: 12),
              decoration: InputDecoration(
                hintText: '댓글 남기기...',
                counterText: '',
                hintStyle: F.inter(size: 12, color: C.textFaint),
                isDense: true,
                contentPadding: const EdgeInsets.all(12),
                enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
                focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          TapArea(
            onTap: post,
            label: '댓글 등록',
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13), decoration: const BoxDecoration(gradient: goldGradient), child: Text('등록', style: F.inter(size: 12, color: C.ink, w: FontWeight.w500))),
          ),
        ]);
      },
    );
  }

  /* ---------------- 글쓰기 ---------------- */
  Future<void> _compose() async {
    if (!await _canWrite() || !mounted) return;
    final ta = TextEditingController();
    String tag = postTags.first;
    var sending = false;
    await showGoldSheet(
      context,
      title: '인증 · 글쓰기',
      disposables: [ta],
      body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 7, runSpacing: 7, children: [
          for (final t in postTags) SelChip(t, on: tag == t, onTap: () => setS(() => tag = t)),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: ta,
          maxLines: 5,
          maxLength: maxPostChars,
          style: F.inter(size: 12.5, h: 1.6),
          decoration: InputDecoration(
            hintText: '오늘의 운동·식단을 인증해 보세요 (예: 오운완, 등 운동 완료)',
            hintStyle: F.inter(size: 12.5, color: C.textFaint),
            contentPadding: const EdgeInsets.all(13),
            enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
            focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
          ),
        ),
        Text('${_s.nickname} 이름으로 모든 회원에게 보여요. 다른 사람의 개인정보·비방·광고는 신고되면 숨겨지고, 이용이 제한될 수 있어요. 사진 첨부는 준비 중이에요.',
            style: const TextStyle(fontFamily: 'Pretendard', fontSize: 12, height: 1.5, color: C.textDim)),
        TapArea(
          onTap: openCommunityPolicy,
          label: '커뮤니티 운영 정책 보기',
          minSize: 36,
          alignment: Alignment.centerLeft,
          child: Text('커뮤니티 운영 정책 보기 ›', style: F.inter(size: 11, color: C.goldBright)),
        ),
      ]),
      foot: (ctx, setS) => GoldButton(sending ? '올리는 중…' : '게시하기', upper: false, onTap: () async {
        final v = ta.text.trim();
        if (v.isEmpty) return _s.toast('내용을 적어 주세요');
        if (sending) return;
        setS(() => sending = true);
        final ok = await _s.postCommunity(tag, v);
        if (!ctx.mounted) return;
        setS(() => sending = false);
        if (ok) {
          Navigator.pop(ctx);
          _s.toast('글을 올렸어요');
        }
      }),
    );
  }

  /* ---------------- 챌린지 (혼자 하는 챌린지 · 내 기록으로 인증) ---------------- */
  List<Widget> _chal() => [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 12),
          child: Text('혼자 하는 챌린지예요. 운동·식단·물 기록으로 자동 인증되고(아침 운동은 직접), 참여 기록은 이 기기에 저장돼요. 다른 회원과 함께하는 순위·보상은 준비 중이에요.',
              style: F.inter(size: 10, color: C.textFaint, w: FontWeight.w300, h: 1.55)),
        ),
        for (final c in commChallenges) _chalCard(c),
      ];

  Widget _chalCard(CommChallenge c) {
    final st = _s.commStatus(c);
    final active = st != null && !st.over && !st.finished;
    // 오늘 전까지 지나간 날 중 인증하지 못한 날 (매일 인증이 목표라 하루라도 놓치면 완주는 못 한다)
    final missed = st == null ? 0 : (c.days - st.daysLeft) - (st.done - (st.todayDone ? 1 : 0));
    final String badge, meta, action;
    VoidCallback onTap;
    if (st == null) {
      badge = '${c.days}일';
      meta = '오늘 시작하면 ${c.days}일 모두 인증이 목표예요';
      action = '챌린지 참여하기';
      onTap = () {
        _s.joinComm(c);
        _s.toast('챌린지에 참여했어요 · 오늘부터 ${c.days}일');
      };
    } else if (st.finished || st.over) {
      badge = st.finished ? '완주' : '종료';
      meta = st.finished ? '${c.days}일 모두 인증했어요' : '${st.done} / ${c.days}일 인증하고 끝났어요';
      action = '다시 도전하기';
      onTap = () {
        _s.joinComm(c);
        _s.toast('오늘부터 다시 ${c.days}일 도전해요');
      };
    } else {
      badge = ddayLabel(st.daysLeft);
      meta = '${st.done} / ${c.days}일 인증${missed > 0 ? ' · 놓친 날 $missed일' : ''}';
      if (c.manual) {
        final late = _s.now().hour >= morningBefore;
        action = st.todayDone ? '✓ 오늘 아침 인증 완료' : (late ? '내일 오전 $morningBefore시 전에 인증해요' : '오늘 아침 운동 인증하기');
        onTap = () {
          if (st.todayDone) return _s.toast('오늘은 이미 인증했어요');
          if (_s.checkMorning()) return _s.toast('오늘 아침 운동 인증 완료');
          _s.toast('아침 인증은 오전 $morningBefore시 전에만 할 수 있어요');
        };
      } else {
        action = st.todayDone ? '✓ 오늘 자동 인증됨' : '오늘은 아직 · ${_hint(c)}';
        onTap = () => _s.toast(st.todayDone ? '오늘 기록으로 인증됐어요' : _hint(c));
      }
    }
    return Box(
      margin: const EdgeInsets.only(bottom: 14),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title, style: F.inter(size: 14, w: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(c.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
              ]),
            ),
            active
                ? Container(color: C.gold, padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), child: Text(badge, style: F.inter(size: 8.5, w: FontWeight.w700, color: C.ink)))
                : Tag(badge, color: st?.finished == true ? C.goldBright : C.textFaint, border: C.hairlineSoft, size: 8.5),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(children: [
            if (st != null) ...[Bar(st.done / c.days, color: null), const SizedBox(height: 9)],
            Row(children: [
              Expanded(child: Text(st == null ? '' : '진행률', style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300))),
              Flexible(flex: 3, child: Text(meta, textAlign: TextAlign.right, style: F.inter(size: 9.5, color: st == null ? C.textFaint : C.goldBright, w: FontWeight.w500))),
            ]),
            const SizedBox(height: 10),
            Semantics(
              button: true,
              label: '${c.title}, $action',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(onTap),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border.all(color: active ? C.goldDim : C.hairline)),
                  child: Text(action, textAlign: TextAlign.center, style: F.inter(size: 11, color: active ? C.textDim : C.goldBright, ls: .05)),
                ),
              ),
            ),
            if (active)
              Align(
                alignment: Alignment.centerRight,
                child: TapArea(
                  label: '${c.title} 그만두기',
                  minSize: 36,
                  alignment: Alignment.centerRight,
                  onTap: () => setState(() {
                    _s.quitComm(c);
                    _s.toast('챌린지를 그만뒀어요');
                  }),
                  child: Text('그만두기', style: F.inter(size: 9.5, color: C.textDim)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  String _hint(CommChallenge c) => switch (c.check) {
        CommCheck.squat => '스쿼트 세트를 기록하면 인증돼요',
        CommCheck.protein => '식단 기록에서 단백질 ${_s.nutrition.protein}g을 채우면 인증돼요',
        CommCheck.water => '물 ${AppState.waterGoal}잔을 채우면 인증돼요',
        CommCheck.morning => '오전 $morningBefore시 전에 인증해요',
      };

  /* ---------------- 그룹 ---------------- */
  List<Widget> _group() => [
        const SectHead('내 주변 운동 그룹', more: '강남구', top: 14),
        for (final g in seedGroups)
          Builder(builder: (_) {
            final joined = _s.groupsJoined.contains(g.name);
            return Box(
              margin: const EdgeInsets.only(bottom: 11),
              child: Row(children: [
                EmojiTile(g.em, size: 46, font: 23),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.name, style: F.inter(size: 13, w: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(g.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
                    const SizedBox(height: 6),
                    Text('멤버 ${comma(g.members + (joined ? 1 : 0))}명', style: F.inter(size: 9, color: C.goldBright)),
                  ]),
                ),
                LineButton(joined ? '참여중' : '참여', done: joined, size: 10.5, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), onTap: () {
                  setState(() => _s.toggleGroup(g.name));
                  _s.toast(joined ? '그룹을 나갔어요' : '그룹에 참여했어요');
                }),
              ]),
            );
          }),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('그룹 멤버 수는 예시예요 · 그룹 게시판은 커뮤니티 서버가 생기면 열려요', style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
        ),
      ];

  /* ---------------- 랭킹 ---------------- */
  List<Widget> _rank() => [
        Box(
          margin: const EdgeInsets.only(top: 14, bottom: 16),
          border: C.goldDim,
          color: C.goldA(.07),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: _rankRow('7', 'F', '회원님 (나)', '이번 주 운동 5일 · 640pt', '640', gold: true),
        ),
        const SectHead('이번 주 랭킹 · 강남구', more: '전체'),
        for (final r in rankList)
          Divided(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: _rankRow(r.rank, r.name.substring(0, 1), r.name, r.meta, r.score, gold: r.top),
          ),
      ];

  Widget _rankRow(String rk, String av, String name, String meta, String sc, {bool gold = false}) => Row(children: [
        SizedBox(width: 26, child: Text(rk, textAlign: TextAlign.center, style: F.serif(size: 16, color: gold ? C.goldBright : C.textDim))),
        const SizedBox(width: 14),
        Avatar(av, size: 34),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: F.inter(size: 12.5, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(meta, style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
          ]),
        ),
        Text(sc, style: F.gnum(size: 15)),
      ]);
}

/// 닉네임 정하기·바꾸기 (커뮤니티 글쓰기 전, 마이 → 닉네임) — 서버가 중복·금지어를 최종 확인
/// 커뮤니티 운영 정책 (web/community.html 을 GitHub Pages로 게시)
final communityPolicyUrl = Uri.parse('https://seungho-sohn.github.io/fit_link/community.html');

Future<void> openCommunityPolicy() async {
  if (!await launchUrl(communityPolicyUrl, mode: LaunchMode.externalApplication)) _s.toast('페이지를 열지 못했어요');
}

/// 마이 → 차단한 회원 — 목록을 받아 보여 주고 하나씩 풀기
Future<void> openBlockedUsers(BuildContext context) async {
  _s.communityBlocks = null;
  unawaited(_s.loadBlocks());
  await showGoldSheet(
    context,
    title: '차단한 회원',
    body: (ctx, setS) => ListenableBuilder(
      listenable: _s,
      builder: (ctx, _) {
        final list = _s.communityBlocks;
        if (list == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(color: C.gold, strokeWidth: 2)));
        if (list.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(child: Text('차단한 회원이 없어요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim))),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('차단한 회원의 글과 댓글은 보이지 않고, 내 글에 댓글을 달아도 알림이 오지 않아요. 닉네임을 바꿔도 차단은 그대로예요.',
              style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, height: 1.55, color: C.textDim)),
          const SizedBox(height: 8),
          for (final b in list)
            Divided(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(b.nickname, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, color: C.ivory)),
                    const SizedBox(height: 2),
                    Text('${agoLabel(b.at, _s.now())} 차단', style: F.inter(size: 11, color: C.textFaint)),
                  ]),
                ),
                TapArea(
                  onTap: () => _s.unblockCommunity(b),
                  label: '${b.nickname} 차단 풀기',
                  minSize: 40,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(border: Border.all(color: C.goldDim), borderRadius: BorderRadius.circular(10)),
                    child: const Text('차단 풀기', style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: C.goldBright)),
                  ),
                ),
              ]),
            ),
        ]);
      },
    ),
  );
}

Future<void> editNickname(BuildContext context) async {
  final input = TextEditingController(text: _s.nickname ?? '');
  String? error;
  var saving = false;
  await showGoldSheet(
    context,
    title: _s.nickname == null ? '닉네임 정하기' : '닉네임 바꾸기',
    disposables: [input],
    body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('커뮤니티 글과 댓글에 보이는 이름이에요. 한글·영문·숫자·밑줄(_)로 2~12자, 다른 회원과 같은 이름은 쓸 수 없어요.',
          style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, height: 1.55, color: C.textDim)),
      const SizedBox(height: 12),
      TextField(
        controller: input,
        maxLength: 12,
        style: F.inter(size: 13),
        decoration: InputDecoration(
          hintText: '예: 철봉왕',
          errorText: error,
          hintStyle: F.inter(size: 13, color: C.textFaint),
          contentPadding: const EdgeInsets.all(13),
          enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
          focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
        ),
      ),
    ]),
    foot: (ctx, setS) => GoldButton(saving ? '저장하는 중…' : '저장', upper: false, onTap: () async {
      if (saving) return;
      setS(() => saving = true);
      final err = await _s.setNickname(input.text);
      if (!ctx.mounted) return;
      setS(() {
        saving = false;
        error = err;
      });
      if (err == null) {
        Navigator.pop(ctx);
        _s.toast('닉네임을 저장했어요');
      }
    }),
  );
}
