import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymvia_admin/api.dart';
import 'package:gymvia_admin/csv_import.dart';
import 'package:gymvia_admin/screens/ai_usage.dart';
import 'package:gymvia_admin/screens/community.dart';
import 'package:gymvia_admin/screens/operators.dart';
import 'package:gymvia_admin/screens/pt.dart';
import 'package:gymvia_admin/main.dart';
import 'package:gymvia_admin/screens/import.dart';
import 'package:gymvia_admin/screens/login_settings.dart';
import 'package:gymvia_admin/screens/members.dart';
import 'package:gymvia_admin/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 한글이 든 JSON 응답 (http.Response(String)은 기본이 latin1이라 bytes로)
http.Response res(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

String readData(String name) => File('../data/$name').readAsStringSync();

Map<String, String> realCsv() => {
  for (final n in ['gear_catalog.csv', 'gyms.csv', 'gym_gear.csv', 'exercises.csv']) n: readData(n),
};

/// 가짜 서버 — 요청을 기록하고 경로별로 답한다
class FakeServer {
  final requests = <http.Request>[];
  final Map<String, Object Function(http.Request r)> routes;
  FakeServer(this.routes);

  late final client = MockClient((req) async {
    requests.add(req);
    final key = '${req.method} ${req.url.path.replaceFirst('/dev', '')}';
    final h = routes[key];
    if (h == null) return res({'code': 'not-found', 'message': '없는 주소예요.'}, 404);
    final out = h(req);
    if (out is http.Response) return out;
    return res(out);
  });
}

void main() {
  group('CSV → 가져오기 형식', () {
    test('저장소의 data/*.csv 4개 → 헬스장 ID로 보유 기구, 종류는 한글 이름', () {
      final r = csvToImport(realCsv());
      expect(r.errors, isEmpty);
      final b = r.body!;
      final gyms = (b['gyms'] as List).cast<Json>();
      expect(gyms.first['id'], 'steelfit-gangnam');
      expect((b['gymGear'] as Map).keys, contains('steelfit-gangnam'));
      expect((b['gymGear'] as Map).keys.every((k) => RegExp(r'^[a-z0-9-]+$').hasMatch(k as String)), isTrue);
      expect(((b['gear'] as List).first as Json)['category'], '랫풀다운');
      expect(((b['exercises'] as List).first as Json)['needs'], isA<List>());
    });

    test('파일이 빠지거나 앱 규칙에 어긋나면 오류', () {
      expect(csvToImport({'gyms.csv': readData('gyms.csv')}).errors.single, contains('gear_catalog.csv'));
      final broken = {...realCsv(), 'gyms.csv': '${readData('gyms.csv').trim()}\n새 헬스장,abc,127.0,100,4.5,24시간,샤워실,,new-1\n'};
      expect(csvToImport(broken).errors, contains(startsWith('gyms.csv')));
    });
  });

  group('API 호출', () {
    test('오류는 {code, message}, 연결 실패는 network', () async {
      final api = AdminApi('https://api.test/dev', client: MockClient((_) async => res({'code': 'forbidden', 'message': '권한이 없어요.'}, 403)));
      await expectLater(api.get('/admin/me'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'forbidden').having((e) => e.message, 'message', '권한이 없어요.')));
      final down = AdminApi('https://api.test/dev', client: MockClient((_) async => throw const SocketException('down')));
      await expectLater(down.get('/admin/me'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')));
      await expectLater(AdminApi('').get('/admin/me'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'no-server')));
    });

    test('401이면 로그아웃', () async {
      final s = Session(AdminApi('https://api.test/dev', client: MockClient((_) async => res({'code': 'unauthenticated', 'message': '다시 로그인해 주세요.'}, 401))));
      s.signIn('t', const Admin('1', 'a@b.kr', 'full'));
      await expectLater(s.call((api) => api.get('/admin/me')), throwsA(isA<ApiException>()));
      expect(s.signedIn, isFalse);
    });
  });

  testWidgets('로그인 — 비밀번호 → OTP 등록(QR) → 코드 → 대시보드, 메뉴는 권한대로', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer({
      'POST /admin/login': (r) => {'ticket': 'ticket-1', 'next': 'enroll'},
      'POST /admin/totp/enroll': (r) => {'otpauthUri': 'otpauth://totp/x?secret=ABC', 'secret': 'ABC'},
      'POST /admin/totp/verify': (r) => {
        'token': 'session-1',
        'admin': {'id': 'a1', 'email': 'ops@gymvia.kr', 'role': 'ops'},
      },
      'GET /admin/dashboard': (r) => {'users': 12, 'active1d': 3, 'active7d': 8, 'reports': 5, 'reports7d': 2, 'gyms': 7, 'gear': 9, 'catalogVersion': 4},
      'GET /admin/catalog': (r) => {
        'version': 4,
        'gyms': [
          {'id': 'steelfit-gangnam', 'name': '스틸핏 강남점', 'lat': 37.5, 'lng': 127.03, 'area': 150, 'rating': 4.8, 'hours': '24시간', 'perk': '', 'chain': '스틸핏'},
        ],
        'gear': <Object>[],
        'exercises': <Object>[],
        'gymGear': {'steelfit-gangnam': <String>[]},
      },
    });
    await tester.pumpWidget(AdminApp.withClient(server.client));

    await tester.enterText(find.widgetWithText(TextField, '이메일'), 'ops@gymvia.kr');
    await tester.enterText(find.widgetWithText(TextField, '비밀번호'), 'long-enough-password');
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('OTP 앱 등록 (처음 한 번)'), findsOneWidget);
    expect(find.textContaining('키: ABC'), findsOneWidget);
    expect(server.requests.last.headers['Authorization'], 'Bearer ticket-1'); // 등록은 티켓으로
    expect(server.requests.last.headers['X-Gymvia-Path'], '/admin/totp/enroll'); // 경로를 머리글로도

    await tester.enterText(find.widgetWithText(TextField, 'OTP 6자리'), '123456');
    await tester.tap(find.text('등록하고 로그인'));
    await tester.pumpAndSettle();
    expect(find.text('대시보드'), findsWidgets);
    expect(find.text('12'), findsOneWidget);
    expect(server.requests.last.headers['Authorization'], 'Bearer session-1');
    expect(jsonDecode(server.requests.firstWhere((r) => r.url.path.endsWith('/admin/login')).body), {'email': 'ops@gymvia.kr', 'password': 'long-enough-password'});

    // 운영 권한: 관리자 계정 메뉴는 없음, 감사 기록·CSV 가져오기는 있음
    expect(find.text('관리자 계정'), findsNothing);
    expect(find.text('감사 기록'), findsOneWidget);
    expect(find.text('CSV 가져오기'), findsOneWidget);

    await tester.tap(find.text('헬스장 · 기구'));
    await tester.pumpAndSettle();
    expect(find.text('스틸핏 강남점  ·  steelfit-gangnam'), findsOneWidget);

    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(find.text('GYMFIND 관리자'), findsOneWidget);
  });

  testWidgets('CSV 가져오기 — 검사 → 미리 보기(dryRun) → 사유 → 적용', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final summary = {
      'gyms': 7,
      'gear': 12,
      'exercises': 5,
      'gymGear': 27,
      'removed': {'gyms': 0, 'gear': 0, 'exercises': 0},
      'reportsRemoved': 0,
    };
    final server = FakeServer({
      'POST /admin/catalog/import': (r) => {...summary, 'dryRun': (jsonDecode(r.body) as Json)['dryRun'] == true},
    });
    final session = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'ops@gymvia.kr', 'ops'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportScreen(session: session, pick: () async => realCsv()),
        ),
      ),
    );

    await tester.tap(find.text('CSV 파일 고르기'));
    await tester.pumpAndSettle();
    expect(find.text('미리 보기 — 아직 바뀌지 않았어요'), findsOneWidget);
    expect((jsonDecode(server.requests.single.body) as Json)['dryRun'], true);

    await tester.tap(find.text('적용하기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '제휴 헬스장 데이터 반영');
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    expect(find.text('적용했어요'), findsOneWidget);
    final applied = jsonDecode(server.requests.last.body) as Json;
    expect(applied['reason'], '제휴 헬스장 데이터 반영');
    expect(applied.containsKey('dryRun'), isFalse);
  });

  testWidgets('회원 — 개수만 표시, 탈퇴 처리는 사유와 함께 (full)', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const id = '6f1c2a5e-0000-4000-8000-000000000abc';
    final server = FakeServer({
      'GET /admin/members': (r) => {
        'members': [
          {'id': id, 'nickname': '스쿼트퀸', 'providers': ['kakao'], 'createdAt': '2026-12-12T01:00:00Z', 'lastSeen': '2026-12-12T02:00:00Z', 'recordsConsent': true, 'records': 12, 'reports': 3},
        ],
      },
      'DELETE /admin/members/$id': (r) => {'ok': true},
    });
    final session = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'full@gymvia.kr', 'full'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MembersScreen(session: session))));
    await tester.pumpAndSettle();
    expect(find.text('스쿼트퀸 · $id'), findsOneWidget);
    expect(find.textContaining('기록 보관 동의 · 기록 12줄 · 기구 제보 3건'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '스쿼트퀸');
    await tester.tap(find.text('찾기'));
    await tester.pumpAndSettle();
    expect(server.requests.last.url.queryParameters['q'], '스쿼트퀸');

    await tester.tap(find.byTooltip('탈퇴 처리'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '본인 요청 (문의 12-12)');
    await tester.tap(find.widgetWithText(FilledButton, '탈퇴 처리'));
    await tester.pumpAndSettle();
    expect(find.text('탈퇴 처리했어요'), findsOneWidget);
    final del = server.requests.firstWhere((r) => r.method == 'DELETE');
    expect((jsonDecode(del.body) as Json)['reason'], '본인 요청 (문의 12-12)');
  });

  testWidgets('커뮤니티 — 신고 목록(닉네임·사유), 되돌리기·지우기(사유)·이용 제한, view는 보기만', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const pid = '11111111-0000-4000-8000-000000000001';
    const cid = '22222222-0000-4000-8000-000000000002';
    final server = FakeServer({
      'GET /admin/community': (r) => {
        'items': [
          {'kind': 'post', 'id': pid, 'postId': null, 'tag': '꿀팁', 'text': '광고 글이에요', 'createdAt': '2026-12-20T01:00:00Z', 'hidden': 'reports', 'nickname': '철봉왕', 'reports': 3, 'reasons': {'spam': 2, 'abuse': 1}, 'authorBannedUntil': null},
          {'kind': 'comment', 'id': cid, 'postId': pid, 'tag': null, 'text': '나쁜 댓글', 'createdAt': '2026-12-20T02:00:00Z', 'hidden': null, 'nickname': '스쿼트퀸', 'reports': 1, 'reasons': {'abuse': 1}, 'authorBannedUntil': null},
        ],
      },
      'PUT /admin/community/post/$pid': (r) => {'ok': true},
      'DELETE /admin/community/comment/$cid': (r) => {'ok': true},
      'PUT /admin/community/comment/$cid/ban': (r) => {'bannedUntil': '2026-12-27T02:00:00Z'},
    });
    final ops = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'ops@gymvia.kr', 'ops'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CommunityScreen(session: ops))));
    await tester.pumpAndSettle();
    expect(find.text('광고 글이에요'), findsOneWidget);
    expect(find.text('신고로 자동 숨김'), findsOneWidget);
    expect(find.textContaining('신고 3건 — 광고·도배 2 · 욕설·비방 1'), findsOneWidget);
    expect(server.requests.first.url.queryParameters['filter'], 'reported');

    await tester.tap(find.text('되돌리기 (문제 없음)'));
    await tester.pumpAndSettle();
    final put = server.requests.firstWhere((r) => r.method == 'PUT');
    expect((jsonDecode(put.body) as Json)['hidden'], false);

    await tester.tap(find.text('댓글 지우기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '욕설');
    await tester.tap(find.widgetWithText(FilledButton, '지우기'));
    await tester.pumpAndSettle();
    expect((jsonDecode(server.requests.firstWhere((r) => r.method == 'DELETE').body) as Json)['reason'], '욕설');

    await tester.tap(find.text('작성자 이용 제한').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7일'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '욕설 반복');
    await tester.tap(find.widgetWithText(FilledButton, '제한하기'));
    await tester.pumpAndSettle();
    final ban = server.requests.lastWhere((r) => r.url.path.endsWith('/ban'));
    expect(jsonDecode(ban.body), {'days': 7, 'reason': '욕설 반복'});

    final view = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-2', const Admin('a2', 'view@gymvia.kr', 'view'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CommunityScreen(session: view, key: const ValueKey('v')))));
    await tester.pumpAndSettle();
    expect(find.text('광고 글이에요'), findsOneWidget);
    expect(find.text('숨기기'), findsNothing);
    expect(find.textContaining('지우기'), findsNothing);
  });

  testWidgets('운영자 — 신청 승인·거절(사유), 보유 기구 기록·확인 필요·되돌리기, view는 기록만', (tester) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const id1 = '33333333-0000-4000-8000-000000000001';
    const id2 = '33333333-0000-4000-8000-000000000002';
    final server = FakeServer({
      'GET /admin/catalog': (r) => {
        'gear': [
          {'id': 'g1', 'brand': 'Hammer', 'nameKo': '랫풀다운'},
          {'id': 'g2', 'brand': 'Hammer', 'nameKo': '레그프레스'},
        ],
      },
      'GET /admin/operators': (r) => {
        'items': [
          {'id': id1, 'gym': 'gym1', 'gymName': '스틸핏 강남점', 'status': 'pending', 'businessNo': '220-81-62517', 'contact': '김대표 010-1234-5678', 'note': '대표', 'reason': null, 'nickname': null, 'createdAt': '2026-12-22T01:00:00Z', 'decidedAt': null, 'gear': null},
          {'id': id2, 'gym': 'gym2', 'gymName': '바디스퀘어', 'status': 'pending', 'businessNo': '220-81-62517', 'contact': '010-9999-0000', 'note': '', 'reason': null, 'nickname': '철봉왕', 'createdAt': '2026-12-22T02:00:00Z', 'decidedAt': null, 'gear': null},
        ],
      },
      'PUT /admin/operators/$id1': (r) => {'id': id1, 'gym': 'gym1', 'status': 'approved'},
      'PUT /admin/operators/$id2': (r) => {'id': id2, 'gym': 'gym2', 'status': 'rejected'},
      'GET /admin/operator-gear': (r) => {
        'gyms': [
          {'gym': 'gym1', 'name': '스틸핏 강남점', 'gear': ['g1'], 'updatedAt': '2026-12-22T03:00:00Z', 'by': '철봉왕'},
        ],
        'log': [
          {'id': 7, 'gym': 'gym1', 'name': '스틸핏 강남점', 'prev': null, 'gear': ['g1'], 'at': '2026-12-22T03:00:00Z', 'by': '운영자'},
        ],
        'check': [
          {'gym': 'gym1', 'name': '스틸핏 강남점', 'gear': 'g1', 'missing': 2, 'present': 0},
        ],
      },
      'POST /admin/operator-gear/7/revert': (r) => {'gym': 'gym1', 'gear': null},
    });
    final ops = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'ops@gymvia.kr', 'ops'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperatorsScreen(session: ops))));
    await tester.pumpAndSettle();
    expect(find.text('스틸핏 강남점'), findsOneWidget);
    expect(find.textContaining('사업자등록번호 220-81-62517 · 연락처 김대표 010-1234-5678'), findsOneWidget);

    await tester.tap(find.text('승인').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '승인').last);
    await tester.pumpAndSettle();
    expect(jsonDecode(server.requests.firstWhere((r) => r.method == 'PUT').body), {'status': 'approved'});

    await tester.tap(find.text('거절').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '운영자 확인 안 됨');
    await tester.tap(find.widgetWithText(FilledButton, '거절'));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.requests.lastWhere((r) => r.method == 'PUT').body), {'status': 'rejected', 'reason': '운영자 확인 안 됨'});

    await tester.tap(find.text('보유 기구 기록'));
    await tester.pumpAndSettle();
    expect(find.text('스틸핏 강남점 · 랫풀다운 (Hammer)'), findsOneWidget); // 확인 필요
    expect(find.textContaining('회원 "없어요" 2명'), findsOneWidget);
    expect(find.textContaining('전: 기본 목록'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '되돌리기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '운영자 실수');
    await tester.tap(find.widgetWithText(FilledButton, '되돌리기'));
    await tester.pumpAndSettle();
    expect(server.requests.any((r) => r.method == 'POST' && r.url.path.endsWith('/admin/operator-gear/7/revert')), isTrue); // 되돌린 뒤 목록을 다시 불러옴

    final view = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-2', const Admin('a2', 'view@gymvia.kr', 'view'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperatorsScreen(session: view, key: const ValueKey('v')))));
    await tester.pumpAndSettle();
    expect(find.text('확인 대기'), findsNothing); // 신청서(연락처)는 ops 이상
    expect(find.textContaining('전: 기본 목록'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '되돌리기'), findsNothing);
  });

  testWidgets('PT 예약 — 헬스장별 요청 수·트레이너, 숨기기(사유), view는 보기만', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tid = '44444444-0000-4000-8000-000000000001';
    final server = FakeServer({
      'GET /admin/pt': (r) => {
        'gyms': [
          {'gym': 'gym1', 'name': '스틸핏 강남점', 'pending': 2, 'accepted': 1, 'rejected': 0, 'canceled': 1},
        ],
        'trainers': [
          {'id': tid, 'gym': 'gym1', 'gymName': '스틸핏 강남점', 'name': '박강현', 'specialties': ['웨이트', '근비대'], 'price': 55000, 'intro': '근비대 전문', 'hidden': false, 'updatedAt': '2026-12-22T01:00:00Z', 'requests30d': 4},
        ],
      },
      'PUT /admin/pt/trainers/$tid': (r) => {'id': tid, 'hidden': true},
    });
    final ops = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'ops@gymvia.kr', 'ops'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PtScreen(session: ops))));
    await tester.pumpAndSettle();
    expect(find.text('기다림 2 · 수락 1 · 거절 0 · 회원 취소 1'), findsOneWidget);
    expect(find.textContaining('웨이트 · 근비대 · 회당 55,000원'), findsOneWidget);
    expect(find.textContaining('010'), findsNothing); // 회원 연락처 없음
    await tester.tap(find.widgetWithText(OutlinedButton, '숨기기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '사유 (감사 기록에 남아요)'), '이름 확인 필요');
    await tester.tap(find.widgetWithText(FilledButton, '숨기기'));
    await tester.pumpAndSettle();
    expect(jsonDecode(server.requests.firstWhere((r) => r.method == 'PUT').body), {'hidden': true, 'reason': '이름 확인 필요'});

    final view = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-2', const Admin('a2', 'view@gymvia.kr', 'view'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PtScreen(session: view, key: const ValueKey('v')))));
    await tester.pumpAndSettle();
    expect(find.textContaining('박강현'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '숨기기'), findsNothing);
  });

  testWidgets('AI 사용량 — 횟수·토큰만, 설정 저장 (ops 이상)', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer({
      'GET /admin/ai-usage': (r) => {
        'today': '2026-12-14',
        'settings': {
          'coach': {'on': true, 'perUser': 5, 'dailyCap': 1000},
          'inbody': {'on': true, 'perUser': 3, 'dailyCap': 300},
          'gear': {'on': false, 'perUser': 10, 'dailyCap': 500},
        },
        'days': [
          {'day': '2026-12-14', 'feature': 'coach', 'calls': 42, 'failures': 1, 'promptTokens': 51000, 'completionTokens': 9000},
          {'day': '2026-12-13', 'feature': 'inbody', 'calls': 7, 'failures': 0, 'promptTokens': 0, 'completionTokens': 0},
        ],
        'usersToday': [
          {'feature': 'coach', 'users': 12, 'reachedLimit': 3},
        ],
      },
      'PUT /admin/config/ai': (r) => {'ok': true},
    });
    final session = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'ops@gymvia.kr', 'ops'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AiUsageScreen(session: session))));
    await tester.pumpAndSettle();
    expect(find.textContaining('오늘 42 / 1000회 (실패 1)'), findsOneWidget);
    expect(find.textContaining('쓴 사람 12명 · 한도까지 쓴 사람 3명'), findsOneWidget);
    expect(find.text('51000'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '사람별 하루').first, '7');
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    final put = server.requests.firstWhere((r) => r.method == 'PUT');
    expect((jsonDecode(put.body) as Json)['value'], {
      'coach': {'on': true, 'perUser': 7, 'dailyCap': 1000},
      'inbody': {'on': true, 'perUser': 3, 'dailyCap': 300},
      'gear': {'on': false, 'perUser': 10, 'dailyCap': 500},
    });

    await tester.enterText(find.widgetWithText(TextField, '전체 하루 상한').first, '-1');
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0~100000으로'), findsOneWidget);
  });

  testWidgets('로그인 설정 — 키 교체 알림, 앱 키·공개키 붙여 넣기', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer({
      'GET /admin/login-settings': (r) => {
        'kakao': null,
        'kakaoKeyMiss': {'kid': 'kid-new', 'at': '2026-12-12T01:00:00Z'},
      },
      'PUT /admin/login-settings/kakao': (r) => {'ok': true},
    });
    final session = Session(AdminApi('https://api.test/dev', client: server.client))..signIn('session-1', const Admin('a1', 'full@gymvia.kr', 'full'));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginSettingsScreen(session: session))));
    await tester.pumpAndSettle();
    expect(find.textContaining('공개키를 바꾼 것 같아요'), findsOneWidget);
    expect(find.textContaining('kid-new'), findsOneWidget);

    await tester.tap(find.text('카카오 설정 넣기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '앱 키 (영문 소문자·숫자 32자)'), '0123456789abcdef0123456789abcdef');
    await tester.enterText(find.widgetWithText(TextField, '카카오 공개키 ({"keys":[ … ]})'), 'not json');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.textContaining('글 전체를 붙여 넣어 주세요'), findsOneWidget);
    expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);

    await tester.enterText(find.widgetWithText(TextField, '카카오 공개키 ({"keys":[ … ]})'), '{"keys":[{"kid":"k1","kty":"RSA","n":"abc","e":"AQAB"}]}');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    final put = jsonDecode(server.requests.firstWhere((r) => r.method == 'PUT').body) as Json;
    expect((put['value'] as Json)['appKeys'], ['0123456789abcdef0123456789abcdef']);
    expect((((put['value'] as Json)['jwks'] as Json)['keys'] as List).single['kid'], 'k1');
    expect(parseJwks('{"keys":[]}'), isNull);
  });
}
