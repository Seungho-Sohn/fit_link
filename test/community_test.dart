import 'dart:async';
// N7-1 커뮤니티 공유 — AppState(가짜 서버) · ServerCommunity(가짜 HTTP) · 화면(쓰기 자격 → 닉네임 → 글쓰기 · 신고)
import 'dart:convert';

import 'package:fit_link/screens/community_screen.dart';
import 'package:fit_link/services/community_service.dart';
import 'package:fit_link/services/gear_cloud_ncp.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 메모리 가짜 서버 — 실제 서버 규칙 중 앱이 기대는 것만 (닉네임 중복, 신고하면 내 피드에서 빠짐, 쪽 나누기)
class FakeCommunity implements CommunityService {
  final stored = <CommunityPost>[];
  final replies = <String, List<CommunityComment>>{};
  final taken = {'철봉왕'};
  int seq = 0, pageSize = 2;
  bool fail = false;
  DateTime clock = DateTime(2026, 12, 20, 9);

  void _check() {
    if (fail) throw const CommunityException('network', '인터넷 연결을 확인해 주세요');
  }

  @override
  bool get ready => true;

  @override
  Future<PostPage> posts({DateTime? before}) async {
    _check();
    final all = [for (final p in stored) if (!blocked.any((b) => b.nickname == p.nickname)) p]..sort((a, b) => b.at.compareTo(a.at));
    final from = before == null ? all : all.where((p) => p.at.isBefore(before)).toList();
    final page = from.take(pageSize).toList();
    return (posts: page, next: page.length == pageSize ? page.last.at : null);
  }

  CommunityPost add(String nickname, String text, {bool mine = false}) {
    clock = clock.add(const Duration(minutes: 1));
    final p = CommunityPost(id: 'p${seq++}', nickname: nickname, tag: '꿀팁', text: text, at: clock, mine: mine);
    stored.add(p);
    return p;
  }

  @override
  Future<CommunityPost> create(String tag, String text) async {
    _check();
    return add('나', text, mine: true);
  }

  @override
  Future<void> deletePost(String id) async {
    _check();
    stored.removeWhere((p) => p.id == id);
  }

  @override
  Future<({bool liked, int likes})> like(String id, bool liked) async {
    _check();
    return (liked: liked, likes: liked ? 1 : 0);
  }

  @override
  Future<List<CommunityComment>> comments(String postId) async {
    _check();
    return [...?replies[postId]];
  }

  @override
  Future<CommunityComment> comment(String postId, String text) async {
    _check();
    final c = CommunityComment(id: 'c${seq++}', nickname: '나', text: text, at: clock, mine: true);
    (replies[postId] ??= []).add(c);
    return c;
  }

  @override
  Future<void> deleteComment(String id) async {
    for (final l in replies.values) {
      l.removeWhere((c) => c.id == id);
    }
  }

  final reported = <String>[];
  @override
  Future<bool> report(String kind, String id, String reason) async {
    _check();
    reported.add('$kind:$id:$reason');
    return false;
  }

  @override
  Future<String> setNickname(String nickname) async {
    if (taken.contains(nickname)) throw const CommunityException('nickname-taken', '이미 쓰고 있는 닉네임이에요.');
    return nickname;
  }

  /// 차단 — 서버처럼 그 회원의 글·댓글을 다음 받기부터 뺌
  final blocked = <CommunityBlock>[];
  @override
  Future<CommunityBlock> block(String kind, String id) async {
    _check();
    final name = kind == 'post'
        ? stored.firstWhere((p) => p.id == id).nickname
        : replies.values.expand((l) => l).firstWhere((c) => c.id == id).nickname;
    final b = blocked.where((x) => x.nickname == name).firstOrNull ?? CommunityBlock(id: 'b${seq++}', nickname: name, at: clock);
    if (!blocked.contains(b)) blocked.add(b);
    return b;
  }

  @override
  Future<void> unblock(String blockId) async {
    _check();
    blocked.removeWhere((b) => b.id == blockId);
  }

  @override
  Future<List<CommunityBlock>> blocks() async {
    _check();
    return [...blocked];
  }
}

http.Response _json(int status, Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppState — 서버 글', () {
    late AppState s;
    late FakeCommunity server;
    setUp(() {
      server = FakeCommunity();
      s = AppState.fresh()..community = server;
    });

    test('받기 · 다음 쪽 · 글쓰기는 맨 위 · 지우기', () async {
      for (var i = 0; i < 3; i++) {
        server.add('회원$i', '글 $i');
      }
      await s.loadCommunity();
      expect(s.communityPosts.map((p) => p.text), ['글 2', '글 1']);
      expect(s.communityNext, isNotNull);
      await s.loadCommunity(more: true);
      expect(s.communityPosts.map((p) => p.text), ['글 2', '글 1', '글 0']);
      expect(s.communityNext, isNull);
      await s.loadCommunity(more: true); // 끝이면 부르지 않음
      expect(s.communityPosts.length, 3);

      expect(await s.postCommunity('꿀팁', '새 글'), isTrue);
      expect(s.communityPosts.first.text, '새 글');
      expect(await s.deleteCommunityPost(s.communityPosts.first), isTrue);
      expect(s.communityPosts.first.text, '글 2');
    });

    test('연결 실패 — 안내 문구, 글은 기기에 저장하지 않음', () async {
      server.fail = true;
      await s.loadCommunity();
      expect(s.communityError, contains('인터넷'));
      expect(s.communityLoaded, isFalse);
      expect(await s.postCommunity('꿀팁', '안 올라감'), isFalse);
      expect(s.myPosts, isEmpty);
      expect(s.toJson().toString(), isNot(contains('안 올라감')));
    });

    test('좋아요는 먼저 반영, 실패하면 되돌림', () async {
      server.add('회원', '좋아요 글');
      await s.loadCommunity();
      await s.likeCommunity(s.communityPosts.first);
      expect((s.communityPosts.first.liked, s.communityPosts.first.likes), (true, 1));
      server.fail = true;
      await s.likeCommunity(s.communityPosts.first);
      expect((s.communityPosts.first.liked, s.communityPosts.first.likes), (true, 1));
    });

    test('신고한 글은 바로 빠지고, 댓글 수는 받은 댓글로 맞춤', () async {
      final p = server.add('회원', '광고');
      final q = server.add('회원', '좋은 글');
      await s.loadCommunity();
      expect(await s.reportCommunity('post', p.id, 'spam'), isTrue);
      expect(server.reported, ['post:${p.id}:spam']);
      expect(s.communityPosts.map((x) => x.id), [q.id]);

      final c = await s.addCommunityComment(s.communityPosts.first, '댓글');
      expect(c, isNotNull);
      expect(s.communityPosts.first.comments, 1);
      expect(await s.deleteCommunityComment(s.communityPosts.first, c!), isTrue);
      expect(s.communityPosts.first.comments, 0);
      server.replies[q.id] = [CommunityComment(id: 'x', nickname: '남', text: '서버에 있던 댓글', at: DateTime(2026))];
      expect((await s.loadComments(s.communityPosts.first))!.single.text, '서버에 있던 댓글');
      expect(s.communityPosts.first.comments, 1);
    });

    test('차단 — 그 회원의 글이 바로 빠지고, 목록에서 풀면 피드를 다시 받음, 실패하면 그대로', () async {
      final p = server.add('귀찮은사람', '도배 1');
      server.add('귀찮은사람', '도배 2');
      final q = server.add('보통회원', '좋은 글');
      server.pageSize = 10;
      await s.loadCommunity();
      expect(s.communityPosts.length, 3);

      expect(await s.blockCommunity('post', p.id), '귀찮은사람');
      expect(s.communityPosts.map((x) => x.id), [q.id]);
      expect(s.communityBlocks!.single.nickname, '귀찮은사람');
      expect(s.toJson().toString(), isNot(contains('귀찮은사람'))); // 기기에 저장하지 않음

      await s.loadBlocks();
      expect(s.communityBlocks!.length, 1);
      expect(await s.unblockCommunity(s.communityBlocks!.single), isTrue);
      expect(s.communityBlocks, isEmpty);
      await pumpEventQueue();
      expect(s.communityPosts.length, 3);

      server.fail = true;
      expect(await s.blockCommunity('post', p.id), isNull);
      expect(s.communityPosts.length, 3);
    });

    test('닉네임 — 앱 규칙 먼저, 서버 거절 이유 그대로', () async {
      expect(await s.setNickname('a'), contains('2~12자'));
      expect(await s.setNickname('철봉왕'), '이미 쓰고 있는 닉네임이에요.');
      expect(s.nickname, isNull);
      expect(await s.setNickname(' 스쿼트퀸 '), isNull);
      expect(s.nickname, '스쿼트퀸');
    });
  });

  test('ServerCommunity — 주소·본문, 응답 읽기, 오류 코드', () async {
    final sent = <(String, String, Map)>[];
    late http.Response Function(String path) reply;
    final client = MockClient((req) async {
      final path = req.headers['X-Gymvia-Path']!;
      if (path == '/auth/anonymous') return _json(200, {'token': 't1', 'userId': 'u1'});
      sent.add((req.method, path, req.body.isEmpty ? {} : jsonDecode(req.body) as Map));
      return reply(path);
    });
    final c = ServerCommunity(GymviaApi('https://api.example/gymvia/dev', 'device-0123456789abcdef', client: client));
    final post = {'id': 'p1', 'nickname': '철봉왕', 'tag': '꿀팁', 'text': '안녕', 'at': '2026-12-20T00:00:00.000Z', 'likes': 2, 'comments': 1, 'liked': true, 'mine': false, 'hidden': false};

    reply = (_) => _json(200, {'posts': [post, {'broken': true}], 'next': '2026-12-19T00:00:00.000Z'});
    final page = await c.posts();
    expect(page.posts.single.nickname, '철봉왕'); // 깨진 줄은 버림
    expect(page.posts.single.likes, 2);
    expect(page.next, DateTime.utc(2026, 12, 19));
    await c.posts(before: DateTime.utc(2026, 12, 19));
    expect(sent.last.$2, '/community/posts');

    reply = (_) => _json(200, {'post': post});
    expect((await c.create('꿀팁', '안녕')).id, 'p1');
    expect((sent.last.$1, sent.last.$2), ('POST', '/community/posts'));
    expect(sent.last.$3, {'tag': '꿀팁', 'text': '안녕'});

    reply = (_) => _json(200, {'liked': true, 'likes': 3});
    expect(await c.like('p1', true), (liked: true, likes: 3));
    expect(sent.last.$2, '/community/posts/p1/like');

    reply = (_) => _json(200, {'reported': true, 'hidden': true});
    expect(await c.report('comment', 'c9', 'abuse'), isTrue);
    expect(sent.last.$2, '/community/comments/c9/report');
    expect(sent.last.$3, {'reason': 'abuse'});

    reply = (_) => _json(200, {'block': {'id': 'b1', 'nickname': '귀찮은사람', 'at': '2026-12-29T00:00:00.000Z'}});
    expect((await c.block('comment', 'c9')).nickname, '귀찮은사람');
    expect((sent.last.$1, sent.last.$2), ('PUT', '/community/blocks'));
    expect(sent.last.$3, {'comment': 'c9'});
    await c.block('post', 'p1');
    expect(sent.last.$3, {'post': 'p1'});
    reply = (_) => _json(200, {'removed': true});
    await c.unblock('b1');
    expect((sent.last.$1, sent.last.$2), ('PUT', '/community/blocks'));
    expect(sent.last.$3, {'id': 'b1', 'remove': true});
    reply = (_) => _json(200, {'blocks': [{'id': 'b1', 'nickname': '귀찮은사람', 'at': '2026-12-29T00:00:00.000Z'}, {'bad': 1}]});
    expect((await c.blocks()).single.id, 'b1');
    expect((sent.last.$1, sent.last.$2), ('GET', '/community/blocks'));

    reply = (_) => _json(409, {'code': 'nickname-taken', 'message': '이미 쓰고 있는 닉네임이에요.'});
    await expectLater(c.setNickname('철봉왕'), throwsA(isA<CommunityException>().having((e) => e.code, 'code', 'nickname-taken')));
    reply = (_) => _json(403, {'code': 'banned', 'message': '커뮤니티 이용이 제한돼 있어요 (2026-12-27까지).'});
    await expectLater(c.create('꿀팁', 'x'), throwsA(isA<CommunityException>().having((e) => e.code, 'code', 'banned')));
  });

  testWidgets('화면 — 비회원은 로그인 안내, 회원은 닉네임 → 글쓰기 → 맨 위, 남의 글 신고하면 사라짐', (t) async {
    final s = AppState.I;
    final server = FakeCommunity()..add('스쿼트퀸', '하체 루틴 공유해요');
    final before = (s.community, s.member, s.nickname);
    s
      ..community = server
      ..member = false
      ..nickname = null
      ..communityPosts = []
      ..communityLoaded = false;
    addTearDown(() {
      s
        ..community = before.$1
        ..member = before.$2
        ..nickname = before.$3
        ..communityPosts = []
        ..communityLoaded = false;
    });
    t.view.physicalSize = const Size(430 * 3, 1800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => CommunityScreen()))));
    await t.pumpAndSettle();
    expect(find.text('하체 루틴 공유해요'), findsOneWidget);
    expect(find.textContaining('김철봉'), findsNothing); // 예시 글은 없음

    await t.tap(find.text('글쓰기'));
    await t.pumpAndSettle();
    expect(find.text('회원만 쓸 수 있어요'), findsOneWidget);
    await t.tapAt(const Offset(10, 10)); // 닫기
    await t.pumpAndSettle();

    s.member = true;
    await t.tap(find.text('글쓰기'));
    await t.pumpAndSettle();
    expect(find.text('닉네임 정하기'), findsOneWidget);
    await t.enterText(find.byType(TextField), '철봉왕');
    await t.tap(find.text('저장'));
    await t.pumpAndSettle();
    expect(find.text('이미 쓰고 있는 닉네임이에요.'), findsOneWidget);
    await t.enterText(find.byType(TextField), '벤치왕');
    await t.tap(find.text('저장'));
    await t.pumpAndSettle();
    expect(s.nickname, '벤치왕');

    expect(find.text('인증 · 글쓰기'), findsOneWidget); // 닉네임을 정하면 바로 글쓰기
    expect(find.bySemanticsLabel('커뮤니티 운영 정책 보기'), findsOneWidget);
    await t.enterText(find.byType(TextField), '오늘 등 운동 완료');
    await t.tap(find.text('게시하기'));
    await t.pumpAndSettle();
    expect(s.communityPosts.first.text, '오늘 등 운동 완료');
    expect(find.text('오늘 등 운동 완료'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('글 메뉴 (신고 · 차단)'));
    await t.pumpAndSettle();
    await t.tap(find.text('신고하기'));
    await t.pumpAndSettle();
    await t.tap(find.text(reportReasons['spam']!));
    await t.pumpAndSettle();
    expect(find.text('하체 루틴 공유해요'), findsNothing);
    expect(server.reported.single, startsWith('post:p0:spam'));

    // 차단 — 확인 창 → 그 회원 글이 사라짐 → 마이의 차단 목록과 같은 창에서 풀기
    server.add('도배왕', '광고 글');
    await s.loadCommunity();
    await t.pumpAndSettle();
    expect(find.text('광고 글'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('글 메뉴 (신고 · 차단)'));
    await t.pumpAndSettle();
    await t.tap(find.text('이 회원 차단하기'));
    await t.pumpAndSettle();
    expect(find.text('도배왕님을 차단할까요?'), findsOneWidget);
    await t.tap(find.text('차단하기'));
    await t.pumpAndSettle();
    expect(find.text('광고 글'), findsNothing);
    expect(server.blocked.single.nickname, '도배왕');

    unawaited(openBlockedUsers(t.element(find.byType(CommunityScreen))));
    await t.pumpAndSettle();
    expect(find.text('차단한 회원'), findsOneWidget);
    expect(find.text('도배왕'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('도배왕 차단 풀기'));
    await t.pumpAndSettle();
    expect(server.blocked, isEmpty);
    expect(find.text('차단한 회원이 없어요.'), findsOneWidget);
    expect(find.text('광고 글'), findsOneWidget); // 피드를 다시 받아 보임
  });
}
