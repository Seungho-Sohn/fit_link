// 알림함 · 푸시 (D-037)
import 'dart:async';
import 'dart:convert';

import 'package:fit_link/screens/inbox_screen.dart';
import 'package:fit_link/services/inbox_service.dart';
import 'package:fit_link/services/push.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeInbox implements InboxService {
  final items = <InboxItem>[];
  final tokens = <String>{};
  final readCalls = <List<int>?>[];
  @override
  bool get ready => true;
  @override
  Future<Inbox> list() async => (items: List.of(items), unread: items.where((n) => !n.read).length);
  @override
  Future<void> markRead([List<int>? ids]) async {
    readCalls.add(ids);
    for (var i = 0; i < items.length; i++) {
      if (ids == null || ids.contains(items[i].id)) items[i] = items[i].copyWith(read: true);
    }
  }
  @override
  Future<void> putToken(String token, {String platform = 'android'}) async => tokens.add(token);
  @override
  Future<void> removeToken(String token) async => tokens.remove(token);
}

class FakePush implements PushChannel {
  String? current = 'device-token-1';
  int asked = 0;
  final refresh = StreamController<String>.broadcast();
  final got = StreamController<PushTap>.broadcast();
  final tapped = StreamController<PushTap>.broadcast();
  @override
  bool get supported => true;
  @override
  Future<bool> requestPermission() async {
    asked++;
    return true;
  }
  @override
  Future<String?> token() async => current;
  @override
  Future<void> deleteToken() async => current = null;
  @override
  Stream<String> get tokenRefresh => refresh.stream;
  @override
  Stream<PushTap> get received => got.stream;
  @override
  Stream<PushTap> get opened => tapped.stream;
}

InboxItem notice(int id, String kind, String title, {String target = '', bool read = false}) =>
    InboxItem(id: id, kind: kind, title: title, target: target, at: DateTime(2026, 12, 22, 9), read: read);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('응답 읽기 — 빠진 값은 건너뜀', () {
    final n = InboxItem.fromJson({'id': 3, 'kind': 'pt.accepted', 'title': 'PT 예약이 확정됐어요', 'body': 'b', 'target': 'pt.mine', 'at': '2026-12-22T00:00:00.000Z', 'read': false})!;
    expect(n.at, DateTime.utc(2026, 12, 22).toLocal());
    expect(n.target, 'pt.mine');
    expect(InboxItem.fromJson({'id': '3', 'kind': 'k', 'title': 't', 'at': '2026-12-22T00:00:00Z'}), isNull);
    expect(InboxItem.fromJson({'id': 3, 'kind': 'k', 'title': 't'}), isNull);
  });

  test('회원만: 알림 받기 · 읽음 · 토큰 올리기/지우기 · 푸시 끄기 저장', () async {
    final inbox = FakeInbox()..items.addAll([notice(2, 'community.comment', '내 글에 댓글이 달렸어요'), notice(1, 'pt.accepted', 'PT 예약이 확정됐어요')]);
    final push = FakePush();
    final s = AppState.fresh()
      ..inbox = inbox
      ..attachPush(push);
    await s.loadNotices();
    expect(s.notices, isEmpty); // 비회원

    s.member = true;
    await s.loadNotices();
    expect(s.unreadNotices, 2);
    await s.readNotices([1]);
    expect(s.unreadNotices, 1);
    expect(inbox.readCalls.last, [1]);
    await s.readNotices();
    expect(s.unreadNotices, 0);
    expect(s.notices.every((n) => n.read), isTrue);

    await s.setPushOn(true);
    expect(push.asked, 1);
    expect(inbox.tokens, {'device-token-1'});
    push.refresh.add('device-token-2'); // 토큰이 바뀌면 다시 올림
    await pumpEventQueue();
    expect(inbox.tokens, containsAll(['device-token-1', 'device-token-2']));

    await s.setPushOn(false);
    expect(inbox.tokens, {'device-token-1'}); // 마지막에 올린 토큰을 지움
    expect(s.toJson()['push'], false);
    expect((AppState.fresh()..attachStore(MemoryStore())).pushOn, isTrue);
    final saved = Map<String, dynamic>.of(s.toJson());
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(saved)))).pushOn, isFalse);
    saved.remove('push'); // 2.23.0 이하 저장본 → 켜짐
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(saved)))).pushOn, isTrue);
  });

  test('앱이 열려 있을 때 받은 푸시 → 알림함 새로 받기, 눌러서 열면 알림함으로 + 읽음', () async {
    final inbox = FakeInbox()..items.add(notice(5, 'operator.approved', '운영자 신청이 승인됐어요', target: 'operator'));
    final push = FakePush();
    final s = AppState.fresh()
      ..inbox = inbox
      ..member = true
      ..attachPush(push);
    push.got.add((id: 5, target: 'operator', title: '운영자 신청이 승인됐어요'));
    await pumpEventQueue();
    expect(s.unreadNotices, 1);

    push.tapped.add((id: 5, target: 'operator', title: ''));
    await pumpEventQueue();
    expect(s.page, AppPage.inbox);
    expect(inbox.readCalls.single, [5]);
    expect(s.unreadNotices, 0);
  });

  testWidgets('알림함 화면: 비회원 안내, 회원은 목록 · 누르면 해당 화면', (t) async {
    final s = AppState.I;
    final before = (s.inbox, s.member, s.notices, s.unreadNotices, s.noticesLoaded);
    addTearDown(() {
      s
        ..inbox = before.$1
        ..member = before.$2
        ..notices = before.$3
        ..unreadNotices = before.$4
        ..noticesLoaded = before.$5;
    });
    t.view.physicalSize = const Size(430 * 3, 1600 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    var seq = 0;
    Future<void> pump() async {
      final key = ValueKey(seq++); // 화면마다 새로 (initState에서 알림을 받음)
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => InboxScreen(key: key))),
      ));
      await t.pumpAndSettle();
    }

    s.member = false;
    await pump();
    expect(find.textContaining('회원 전용이에요', findRichText: true), findsOneWidget);

    final inbox = FakeInbox()..items.addAll([notice(2, 'community.comment', '내 글에 댓글이 달렸어요', target: 'comm:p1'), notice(1, 'pt.request', 'PT 예약 요청이 왔어요', target: 'pt.gym:g1', read: true)]);
    s
      ..inbox = inbox
      ..member = true;
    await pump();
    expect(find.text('안 읽은 알림 1개'), findsOneWidget);
    expect(find.text('내 글에 댓글이 달렸어요'), findsOneWidget);
    await t.tap(find.text('내 글에 댓글이 달렸어요'));
    await t.pumpAndSettle();
    expect(s.page, AppPage.comm);
    expect(s.unreadNotices, 0);
    s.go(AppPage.inbox);
    await pump();
    await t.tap(find.text('PT 예약 요청이 왔어요'));
    await t.pumpAndSettle();
    expect((s.page, s.b2bPage), (AppPage.b2b, B2BPage.pt));
  });
}
