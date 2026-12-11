// 우리 서버(NCP) 기구 제보 구현 — 가짜 서버(MockClient)로 요청 형식과 이름↔ID 변환을 확인한다.
import 'dart:convert';

import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/services/gear_cloud_ncp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 서버 흉내: 토큰 발급, 제보 저장(사용자·헬스장ID·기구 → 있어요/없어요)
class FakeServer {
  final reports = <String, ({String user, String gym, String gear, bool present})>{};
  final requests = <http.Request>[];
  var tokens = 0;
  var expireNext = false; // 다음 요청에 401 (토큰 만료 흉내)

  http.Response _json(int status, Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

  late final client = MockClient((req) async {
    requests.add(req);
    final path = req.headers['X-Gymvia-Path']!;
    expect(req.url.path, endsWith(path)); // 주소와 머리글이 같은 경로
    if (path == '/auth/anonymous') {
      final device = (jsonDecode(req.body) as Map)['deviceId'];
      tokens++;
      return _json(200, {'token': 't$tokens', 'userId': 'u-$device', 'expiresAt': '2027-01-01T00:00:00Z'});
    }
    if (expireNext) {
      expireNext = false;
      return _json(401, {'code': 'unauthenticated', 'message': '로그인 정보가 없거나 만료됐어요.'});
    }
    expect(req.headers['Authorization'], 'Bearer t$tokens');
    const me = 'u-device-0123456789abcdef';
    if (req.method == 'GET' && path == '/gear-reports') {
      return _json(200, {
        'reports': [
          for (final r in reports.values) {'gym': r.gym, 'gear': r.gear, 'present': r.present, 'at': '2026-12-11T00:00:00Z', 'mine': r.user == me},
        ],
      });
    }
    if (req.method == 'PUT' && path.startsWith('/gear-reports/')) {
      final [_, _, gym, gear] = path.split('/');
      reports['$me|$gym|$gear'] = (user: me, gym: Uri.decodeComponent(gym), gear: Uri.decodeComponent(gear), present: (jsonDecode(req.body) as Map)['present'] as bool);
      return _json(200, {'ok': true});
    }
    if (req.method == 'DELETE' && path == '/gear-reports/mine') {
      final n = reports.keys.where((k) => k.startsWith('$me|')).length;
      reports.removeWhere((k, _) => k.startsWith('$me|'));
      return _json(200, {'deleted': n});
    }
    return _json(404, {'code': 'not-found', 'message': '없는 주소예요.'});
  });
}

void main() {
  const device = 'device-0123456789abcdef';
  final gym = gyms.first;

  test('기기 ID — 서버 형식에 맞는 무작위 32자', () {
    final a = newDeviceId(), b = newDeviceId();
    expect(deviceIdPattern.hasMatch(a), isTrue);
    expect(a.length, 32);
    expect(a, isNot(b));
    expect(deviceIdPattern.hasMatch('short'), isFalse);
  });

  test('연결 → 제보 쓰기(이름 → 고정 ID) → 받기(ID → 이름, 내 것 구분) → 지우기', () async {
    final s = FakeServer();
    s.reports['other|${gym.id}|x-gear'] = (user: 'someone', gym: gym.id, gear: 'x-gear', present: false);
    s.reports['other|unknown-gym|x-gear'] = (user: 'someone', gym: 'unknown-gym', gear: 'x-gear', present: false); // 앱에 없는 헬스장은 건너뜀
    final cloud = await NcpGearCloud.connect(deviceId: device, base: 'https://api.test/gymvia/dev/', client: s.client);
    expect(cloud.uid, 'u-$device');

    final got = <List<({String uid, String gym, String gear, bool present, DateTime? at})>>[];
    final sub = cloud.watch().listen(got.add);
    await pumpEventQueue();
    expect(got.last.map((r) => (r.uid, r.gym, r.gear, r.present)), [('other', gym.name, 'x-gear', false)]);

    await cloud.report(gym.name, 'hs-pl-chest', present: true);
    await pumpEventQueue();
    final put = s.requests.firstWhere((r) => r.method == 'PUT');
    expect(put.url.toString(), 'https://api.test/gymvia/dev/gear-reports/${gym.id}/hs-pl-chest');
    expect(jsonDecode(put.body), {'present': true});
    expect(got.last.where((r) => r.uid == cloud.uid).map((r) => (r.gym, r.gear, r.present)), [(gym.name, 'hs-pl-chest', true)]);

    expect(await cloud.deleteMine(), 1);
    await pumpEventQueue();
    expect(got.last.where((r) => r.uid == cloud.uid), isEmpty);
    await sub.cancel();
    cloud.dispose();
  });

  test('토큰이 만료되면(401) 다시 받아 한 번 더 보낸다', () async {
    final s = FakeServer();
    final cloud = await NcpGearCloud.connect(deviceId: device, base: 'https://api.test', client: s.client);
    s.expireNext = true;
    await cloud.report(gym.name, 'hs-pl-chest', present: false);
    expect(s.tokens, 2);
    expect(s.reports.values.single.present, isFalse);
    cloud.dispose();
  });

  test('앱에 없는 헬스장 이름은 보내지 않는다 · 서버 오류는 code와 message로', () async {
    final s = FakeServer();
    final cloud = await NcpGearCloud.connect(deviceId: device, base: 'https://api.test', client: s.client);
    await expectLater(cloud.report('없는 헬스장', 'g', present: true), throwsArgumentError);
    await expectLater(
      cloud.api.call('GET', '/nope'),
      throwsA(isA<GymviaApiException>().having((e) => e.code, 'code', 'not-found').having((e) => e.message, 'message', '없는 주소예요.')),
    );
    expect(() => NcpGearCloud.connect(deviceId: 'bad id', client: s.client), throwsArgumentError);
    cloud.dispose();
  });
}
