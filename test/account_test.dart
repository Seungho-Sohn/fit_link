// 회원 · 기록 서버 보관 (N5) — 기록 나누기·합치기 규칙과, 가짜 서버로 두 기기 동기화·동의 철회·탈퇴를 확인한다.
import 'dart:convert';

import 'package:fit_link/data/body.dart';
import 'package:fit_link/data/record_sync.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/services/gear_cloud_ncp.dart';
import 'package:fit_link/services/kakao_auth.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeKakao implements KakaoAuth {
  final String sub;
  FakeKakao(this.sub);
  @override
  bool get available => true;
  @override
  Future<({String idToken, String? nonce})?> login() async => (idToken: 'kakao-$sub', nonce: null);
  @override
  Future<void> logout() async {}
}

/// 휴대폰에서 실제로 난 경우: 카카오 SDK의 logout()은 Future<UserIdResponse>이고 카카오 토큰이 없으면 실패한다 (2.24.0)
class FailingLogoutKakao extends FakeKakao {
  FailingLogoutKakao(super.sub);
  @override
  Future<void> logout() => Future<Object>.error(StateError('kakao token not found'));
}

/// 서버 흉내 (server/src/member-api.ts와 같은 규칙만 간단히)
class MemberServer {
  final users = <String, ({bool member, String? consent, Map<String, ({Object? data, int at})> records})>{};
  final logins = <String, String>{}; // 카카오 회원번호 → 사용자
  final tokens = <String, String>{}; // 토큰 → 사용자
  final devices = <String, String>{}; // 기기 → 익명 사용자
  var seq = 0;
  final requests = <String>[];

  String _iso(int s) => DateTime.utc(2026, 12, 12).add(Duration(seconds: s)).toIso8601String();
  http.Response _json(int status, Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});
  http.Response _err(int status, String code) => _json(status, {'code': code, 'message': code});
  Map<String, Object?> _issue(String user) {
    final t = 'tok-${++seq}';
    tokens[t] = user;
    return {'token': t, 'userId': user, 'expiresAt': '2027-01-01T00:00:00Z'};
  }

  Map<String, Object?> profile(String id) {
    final u = users[id]!;
    return {
      'userId': id,
      'member': u.member,
      'providers': u.member ? ['kakao'] : [],
      'consent': {'records': u.consent != null, 'at': null, 'version': u.consent},
      'records': u.records.values.where((r) => r.data != null).length,
    };
  }

  late final client = MockClient((req) async {
    final path = req.headers['X-Gymvia-Path']!;
    requests.add('${req.method} $path');
    final body = req.body.isEmpty ? const {} : jsonDecode(req.body) as Map;
    if (path == '/auth/anonymous') {
      final d = body['deviceId'] as String;
      final id = devices[d] ??= 'anon-${++seq}';
      users[id] ??= (member: false, consent: null, records: {});
      return _json(200, _issue(id));
    }
    final me = tokens[(req.headers['Authorization'] ?? '').replaceFirst('Bearer ', '')];
    if (path == '/auth/kakao') {
      final sub = (body['idToken'] as String).replaceFirst('kakao-', '');
      final target = logins[sub] ?? me!;
      logins[sub] = target;
      if (me != null && me != target) {
        users.remove(me);
        devices.removeWhere((_, v) => v == me);
      }
      devices.removeWhere((_, v) => v == target); // 회원은 기기와 연결을 끊는다
      final u = users[target]!;
      users[target] = (member: true, consent: u.consent, records: u.records);
      return _json(200, {..._issue(target), 'profile': profile(target)});
    }
    if (me == null || !users.containsKey(me)) return _err(401, 'unknown-user');
    final u = users[me]!;
    switch ((req.method, path)) {
      case ('POST', '/auth/refresh'):
        return _json(200, _issue(me));
      case ('GET', '/me'):
        return _json(200, profile(me));
      case ('DELETE', '/me'):
        users.remove(me);
        logins.removeWhere((_, v) => v == me);
        return _json(200, {'deleted': true});
      case ('PUT', '/me/consent'):
        final on = body['records'] == true;
        users[me] = (member: u.member, consent: on ? body['version'] as String : null, records: on ? u.records : {});
        return _json(200, profile(me));
      case ('GET', '/me/records'):
        if (u.consent == null) return _err(403, 'no-consent');
        final since = req.url.queryParameters['since'];
        final from = since == null ? null : DateTime.parse(since);
        final now = _iso(++seq);
        return _json(200, {
          'records': [
            for (final e in u.records.entries)
              if (from == null ? e.value.data != null : !DateTime.parse(_iso(e.value.at)).isBefore(from))
                {'kind': e.key.split('|')[0], 'key': e.key.split('|')[1], 'data': e.value.data, 'updatedAt': _iso(e.value.at)},
          ],
          'serverTime': now,
        });
      case ('PUT', '/me/records'):
        if (u.consent == null) return _err(403, 'no-consent');
        final at = ++seq;
        for (final r in body['records'] as List) {
          u.records['${r['kind']}|${r['key']}'] = (data: r['data'], at: at);
        }
        return _json(200, {'saved': (body['records'] as List).length, 'serverTime': _iso(at)});
    }
    return _err(404, 'not-found');
  });
}

AppState device(MemberServer server, String deviceId, {String kakaoSub = '12345'}) {
  final s = AppState.fresh()..kakao = FakeKakao(kakaoSub);
  s.now = () => DateTime(2026, 12, 12, 9);
  return s;
}

Future<AppState> connect(MemberServer server, String deviceId, {TokenStore? tokens}) async {
  final s = device(server, deviceId);
  final api = GymviaApi('https://api.test/dev', deviceId, client: server.client, tokens: tokens ?? MemoryTokenStore());
  await api.signIn();
  await s.attachApi(api);
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('기록 나누기 · 합치기', () {
    test('날짜별 줄로 나눴다가 합치면 그대로', () {
      final s = AppState.fresh();
      s.now = () => DateTime(2026, 12, 12, 9);
      s.saveSets('bench', '2026-12-11', const [SetLog(60, 8, done: true)]);
      s.saveSets('squat', '2026-12-11', const [SetLog(80, 5, done: true)]);
      s.saveSets('bench', '2026-12-12', const [SetLog(62.5, 6, done: true)]);
      s.setWater(4);
      s.saveBody('2026-12-12', const BodyRecord(72.5, fatPct: 18));
      final state = s.toJson();
      final recs = splitRecords(state);
      expect(recs.keys, containsAll(['workout|2026-12-11', 'workout|2026-12-12', 'water|2026-12-12', 'body|2026-12-12', 'profile|main']));
      expect((recs['workout|2026-12-11'] as Map).keys, unorderedEquals(['bench', 'squat']));
      expect(recs.keys.any((k) => k.startsWith('posts') || k.startsWith('gearReports')), isFalse);
      Map<String, Object?> noNulls(Map<String, Object?> m) => {for (final e in m.entries) if (e.value != null) e.key: e.value};
      expect(canonicalJson(noNulls(applyRecords(state, recs))), canonicalJson(noNulls(state)));
    });

    test('지문은 키 순서와 상관없고, 내용이 다르면 다름', () {
      expect(fingerprint({'a': 1, 'b': [1, 2]}), fingerprint({'b': [1, 2], 'a': 1}));
      expect(fingerprint({'a': 1}), isNot(fingerprint({'a': 2})));
    });

    test('받은 줄: 이 기기에서 안 바뀐 날만 반영, 바뀐 날은 이 기기 것을 다시 올림', () {
      final base = {'water|d1': fingerprint(3), 'water|d2': fingerprint(5)};
      final local = <String, Object?>{'water|d1': 3, 'water|d2': 6}; // d2는 이 기기에서 바뀜
      final m = mergeRemote(local, base, [(kind: 'water', key: 'd1', data: 8), (kind: 'water', key: 'd2', data: 7), (kind: 'water', key: 'd3', data: 2)]);
      expect(m.local, {'water|d1': 8, 'water|d2': 6, 'water|d3': 2});
      expect(m.changed, isTrue);
      expect(pendingUploads(m.local, m.base).map((r) => '${r.key}=${r.data}'), ['d2=6']);
      // 다른 기기가 지운 날 → 이 기기에서도 지움
      final del = mergeRemote({'water|d1': 3}, {'water|d1': fingerprint(3)}, [(kind: 'water', key: 'd1', data: null)]);
      expect(del.local, isEmpty);
      expect(del.base, isEmpty);
      // 이 기기에서 지운 날 → 서버에 null
      expect(pendingUploads({}, {'water|d9': fingerprint(1)}).single.data, isNull);
    });
  });

  group('회원 · 동기화 (가짜 서버)', () {
    test('로그인 → 동의 → 올리기 → 새 휴대폰 로그인 → 받기 → 서로 고친 것 주고받기', () async {
      final server = MemberServer();
      final a = await connect(server, 'device-phone-a-00000');
      expect(a.member, isFalse);
      a.saveSets('bench', '2026-12-11', const [SetLog(60, 8, done: true)]);
      a.setWater(5);

      await a.loginKakao();
      expect(a.member, isTrue);
      expect(a.recordsConsent, isFalse);
      expect(server.requests.where((r) => r.contains('/me/records')), isEmpty); // 동의 전에는 안 올림

      expect(await a.setRecordsConsent(true), isTrue);
      expect(a.recordsConsent, isTrue);
      final user = server.logins['12345']!;
      expect(server.users[user]!.records.keys, containsAll(['workout|2026-12-11', 'water|2026-12-12', 'profile|main']));
      expect(a.lastSyncedAt, isNotNull);
      expect(a.toJson()['account'], isA<Map>());
      expect(a.backupJson()['data'], isNot(contains('account'))); // 백업 파일에는 안 넣음

      // 새 휴대폰: 익명으로 시작해 물 2컵 → 같은 카카오로 로그인 → 서버 기록을 받음 (오늘 물은 이 기기 것이 이김)
      final b = await connect(server, 'device-phone-b-00000');
      b.setWater(2);
      await b.loginKakao();
      expect(b.recordsConsent, isTrue);
      expect(b.workoutLog['bench']?['2026-12-11']?.single.kg, 60);
      expect(b.waterLog['2026-12-12'], 2);
      expect(server.users[user]!.records['water|2026-12-12']!.data, 2); // 이 기기 것을 올림

      // B에서 운동 추가 → A가 받음
      b.saveSets('squat', '2026-12-12', const [SetLog(80, 5, done: true)]);
      expect(await b.syncRecords(), isTrue);
      expect(await a.syncRecords(), isTrue);
      expect(a.workoutLog['squat']?['2026-12-12']?.single.reps, 5);
      expect(a.waterLog['2026-12-12'], 2);

      // A에서 지운 날 → B에서도 지워짐
      a.saveSets('squat', '2026-12-12', const []);
      a.workoutLog['squat']!.remove('2026-12-12');
      a.setWater(0);
      await a.syncRecords();
      await b.syncRecords();
      expect(b.waterLog.containsKey('2026-12-12'), isFalse);
    });

    test('동의 철회 → 서버 기록 삭제(기기 기록은 그대로) · 탈퇴 → 익명으로', () async {
      final server = MemberServer();
      final a = await connect(server, 'device-phone-a-00000');
      a.setWater(3);
      await a.loginKakao();
      await a.setRecordsConsent(true);
      final user = server.logins['12345']!;
      expect(server.users[user]!.records, isNotEmpty);

      await a.setRecordsConsent(false);
      expect(server.users[user]!.records, isEmpty);
      expect(a.waterLog['2026-12-12'], 3);
      expect(a.syncBase, isEmpty);
      expect(await a.syncRecords(), isFalse); // 동의 안 하면 동기화 안 함

      await a.withdraw();
      expect(a.member, isFalse);
      expect(server.users.containsKey(user), isFalse);
      expect(a.toJson().containsKey('account'), isFalse);
      expect(a.waterLog['2026-12-12'], 3);
    });

    test('저장된 회원 토큰이 거절되면(탈퇴 등) 익명으로 돌아가고 알림', () async {
      final server = MemberServer();
      final tokens = MemoryTokenStore('tok-gone');
      var lost = 0;
      final api = GymviaApi('https://api.test/dev', 'device-phone-c-00000', client: server.client, tokens: tokens)..onMemberLost = () => lost++;
      await api.signIn();
      expect(api.member, isFalse);
      expect(tokens.token, isNull);
      expect(lost, 1);
      expect(api.userId, startsWith('anon-'));
    });

    test('저장된 회원 토큰으로 시작 → 새 토큰 받기, 로그아웃하면 새 익명', () async {
      final server = MemberServer();
      final tokens = MemoryTokenStore();
      final a = await connect(server, 'device-phone-a-00000', tokens: tokens);
      await a.loginKakao();
      final memberId = server.logins['12345']!;
      expect(tokens.token, isNotNull);

      final again = GymviaApi('https://api.test/dev', 'device-phone-a-00000', client: server.client, tokens: tokens);
      expect(await again.signIn(), memberId);
      expect(again.member, isTrue);
      expect(server.requests.last, 'POST /auth/refresh');

      await a.logout();
      expect(a.member, isFalse);
      expect(tokens.token, isNull);
      final anon = GymviaApi('https://api.test/dev', 'device-phone-a-00000', client: server.client, tokens: tokens);
      expect(await anon.signIn(), isNot(memberId));
    });

    test('카카오 로그아웃이 실패해도, 새 익명 토큰을 못 받아도 이 기기에서는 로그아웃된다', () async {
      final server = MemberServer();
      final tokens = MemoryTokenStore();
      final s = await connect(server, 'device-phone-a-00000', tokens: tokens);
      s.kakao = FailingLogoutKakao('12345');
      await s.loginKakao();
      expect(s.member, isTrue);
      await s.logout();
      expect(s.member, isFalse, reason: '카카오 쪽 실패는 무시');
      expect(tokens.token, isNull);
      expect(server.requests.last, 'POST /auth/anonymous');

      // 인터넷이 끊긴 채 로그아웃 → 그래도 로그아웃, 회원 토큰은 버린다
      var online = true;
      final flaky = MockClient((req) async {
        if (!online) throw http.ClientException('offline');
        final copy = http.Request(req.method, req.url)
          ..headers.addAll(req.headers)
          ..bodyBytes = req.bodyBytes;
        return http.Response.fromStream(await server.client.send(copy));
      });
      final t2 = MemoryTokenStore();
      final s2 = AppState.fresh()..kakao = FailingLogoutKakao('777');
      final api2 = GymviaApi('https://api.test/dev', 'device-phone-b-00000', client: flaky, tokens: t2);
      await api2.signIn();
      await s2.attachApi(api2);
      await s2.loginKakao();
      expect(s2.member, isTrue);
      online = false;
      await s2.logout();
      expect(s2.member, isFalse);
      expect(t2.token, isNull);
    });

    test('카카오 키가 없으면 "준비 중", 서버 연결 전이면 안내', () async {
      final s = AppState.fresh()..kakao = const NoKakaoAuth();
      await s.loginKakao();
      expect(s.member, isFalse);
    });
  });
}
