// 기구 제보 공유 — 우리 서버(네이버클라우드, N4) 구현.
//
//   POST   /auth/anonymous            기기 ID → 익명 사용자 + 토큰(30일)
//   GET    /gear-reports              모든 회원의 제보 (다른 사람의 사용자 ID는 오지 않고 mine만)
//   PUT    /gear-reports/{gym}/{gear} 내 제보 (같은 헬스장·기구면 덮어씀)
//   DELETE /gear-reports/mine         내 제보 모두 지우기
//
// NCP API Gateway는 요청 경로를 함수에 넘기지 않아 경로를 X-Gymvia-Path 머리글로도 보낸다 (server/src/http.ts).
// 서버는 헬스장을 고정 ID(Gym.id)로, 앱 안 저장은 아직 이름으로 다루므로 여기서 바꿔 준다.
// Firestore처럼 실시간으로 밀어 주지 않으므로 [refresh]마다, 그리고 내가 쓰거나 지운 직후에 다시 받는다.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../data/mock_data.dart' show Gym, gyms;
import 'gear_cloud.dart';

/// API Gateway 주소 (스테이지까지). 빌드 때 --dart-define=GYMVIA_API=... 로 바꿀 수 있다.
/// 공개 주소다 — 요청은 익명 토큰으로 보호되고, 비밀값은 서버(액션 디폴트 파라미터)에만 있다.
const gymviaApiBase = String.fromEnvironment('GYMVIA_API', defaultValue: 'https://16s2mnfh9s.apigw.ntruss.com/gymvia/dev');

/// 서버 오류 `{code, message}`
class GymviaApiException implements Exception {
  final int status;
  final String code, message;
  const GymviaApiException(this.status, this.code, this.message);
  @override
  String toString() => 'GymviaApiException($status $code: $message)';
}

/// 서버가 기기 ID로 받는 형식 (server/src/app-api.ts devicePattern)
final deviceIdPattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

/// 새 기기 ID — 무작위 32자 (기기에 한 번 저장해 계속 쓴다. 서버에는 해시만 저장됨)
String newDeviceId([Random? random]) {
  final r = random ?? Random.secure();
  const hex = '0123456789abcdef';
  return List.generate(32, (_) => hex[r.nextInt(16)]).join();
}

/// 회원 토큰 보관 (N5) — 앱은 SharedPreferences, 시험은 메모리
abstract class TokenStore {
  Future<String?> load();
  Future<void> save(String? token);
}

class MemoryTokenStore implements TokenStore {
  String? token;
  MemoryTokenStore([this.token]);
  @override
  Future<String?> load() async => token;
  @override
  Future<void> save(String? t) async => token = t;
}

/// 앱 API를 부르는 작은 클라이언트 — 토큰이 만료되면(401) 한 번 다시 받는다.
/// 회원으로 로그인했으면(N5) 회원 토큰을 [tokens]에 두고 앱을 열 때마다 새로 받는다 (30일).
/// 회원 토큰이 거절되면(탈퇴 등) 버리고 익명으로 돌아간 뒤 [onMemberLost]를 부른다.
class GymviaApi {
  final String base;
  final String deviceId;
  final http.Client _client;
  final Duration timeout;
  final TokenStore? tokens;
  void Function()? onMemberLost;
  String? _token;
  String? userId;
  bool member = false;

  GymviaApi(this.base, this.deviceId, {http.Client? client, this.timeout = const Duration(seconds: 20), this.tokens}) : _client = client ?? http.Client();

  Future<String> signIn() async {
    final saved = await tokens?.load();
    if (saved != null) {
      _token = saved;
      try {
        final r = await _send('POST', '/auth/refresh');
        await _member(r);
        return userId!;
      } on GymviaApiException catch (e) {
        if (e.status != 401) rethrow;
        await tokens?.save(null);
        member = false;
        onMemberLost?.call();
      }
    }
    final r = await _send('POST', '/auth/anonymous', body: {'deviceId': deviceId}, authed: false);
    _token = r['token'] as String;
    member = false;
    return userId = r['userId'] as String;
  }

  Future<void> _member(Map<String, dynamic> r) async {
    _token = r['token'] as String;
    userId = r['userId'] as String;
    member = true;
    await tokens?.save(_token);
  }

  /// 카카오 ID 토큰으로 로그인 → 회원 정보(profile). 지금 익명 사용자에 연결되거나 기존 회원으로 들어간다.
  Future<Map<String, dynamic>> loginKakao(String idToken, {String? nonce}) async {
    final r = await call('POST', '/auth/kakao', body: {'idToken': idToken, 'nonce': ?nonce});
    await _member(r);
    return Map<String, dynamic>.from(r['profile'] as Map);
  }

  /// 로그아웃 — 회원 토큰을 버리고 이 기기의 새 익명 사용자로
  Future<void> logout() async {
    await tokens?.save(null);
    member = false;
    _token = null;
    await signIn();
  }

  /// 탈퇴 — 서버의 내 정보·기록·제보를 지우고 익명으로
  Future<void> withdraw() async {
    await call('DELETE', '/me');
    await logout();
  }

  Future<Map<String, dynamic>> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    if (_token == null) await signIn();
    try {
      return await _send(method, path, body: body, query: query);
    } on GymviaApiException catch (e) {
      if (e.status != 401) rethrow;
      await signIn();
      return _send(method, path, body: body, query: query);
    }
  }

  Future<Map<String, dynamic>> _send(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query, bool authed = true}) async {
    final root = base.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$root$path');
    final req = http.Request(method, query == null || query.isEmpty ? uri : uri.replace(queryParameters: query))
      ..headers['X-Gymvia-Path'] = path
      ..headers['Accept'] = 'application/json';
    if (authed && _token != null) req.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final res = await http.Response.fromStream(await _client.send(req).timeout(timeout));
    Object? data;
    try {
      data = res.bodyBytes.isEmpty ? const <String, dynamic>{} : jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      data = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300 && data is Map<String, dynamic>) return data;
    final m = data is Map ? data : const {};
    throw GymviaApiException(res.statusCode, '${m['code'] ?? 'http-${res.statusCode}'}', '${m['message'] ?? '서버 응답을 읽지 못했어요.'}');
  }

  void close() => _client.close();
}

class NcpGearCloud implements GearCloud {
  final GymviaApi api;
  final Duration refresh;
  final List<Gym> _gyms;
  /// 내 사용자 ID — 로그인·로그아웃하면 바뀐다
  @override
  String get uid => api.userId ?? '';

  NcpGearCloud(this.api, {this.refresh = const Duration(minutes: 5), List<Gym>? gymList}) : _gyms = gymList ?? gyms;

  /// 익명 로그인 후 연결. 실패하면 예외 (호출하는 쪽에서 기기 저장만 쓰도록 처리).
  static Future<NcpGearCloud> connect({required String deviceId, String base = gymviaApiBase, http.Client? client, Duration refresh = const Duration(minutes: 5), List<Gym>? gymList, TokenStore? tokens}) async {
    if (!deviceIdPattern.hasMatch(deviceId)) throw ArgumentError.value(deviceId, 'deviceId');
    final api = GymviaApi(base, deviceId, client: client, tokens: tokens);
    await api.signIn();
    return NcpGearCloud(api, refresh: refresh, gymList: gymList);
  }

  String? _idOf(String name) {
    for (final g in _gyms) {
      if (g.name == name) return g.id;
    }
    return null;
  }

  String? _nameOf(String id) {
    for (final g in _gyms) {
      if (g.id == id) return g.name;
    }
    return null;
  }

  final _out = StreamController<List<CloudReport>>.broadcast();
  Timer? _timer;
  var _listeners = 0;

  @override
  Stream<List<CloudReport>> watch() {
    // 듣는 쪽이 있을 때만 주기적으로 받는다 (첫 구독 때 바로 한 번)
    StreamSubscription<List<CloudReport>>? sub;
    late final StreamController<List<CloudReport>> c;
    c = StreamController<List<CloudReport>>(
      onListen: () {
        sub = _out.stream.listen(c.add, onError: c.addError);
        _listeners++;
        _timer ??= Timer.periodic(refresh, (_) => unawaited(pull()));
        unawaited(pull());
      },
      onCancel: () async {
        await sub?.cancel();
        if (--_listeners == 0) {
          _timer?.cancel();
          _timer = null;
        }
      },
    );
    return c.stream;
  }

  /// 서버에서 전체 제보를 받아 [watch]로 보낸다. 실패하면 이전 목록을 그대로 둔다.
  Future<void> pull() async {
    try {
      final r = await api.call('GET', '/gear-reports');
      final list = <CloudReport>[
        for (final x in (r['reports'] as List? ?? const []))
          if (x case {'gym': final String gymId, 'gear': final String gear, 'present': final bool present})
            if (_nameOf(gymId) case final String gym)
              (uid: x['mine'] == true ? uid : 'other', gym: gym, gear: gear, present: present, at: DateTime.tryParse('${x['at']}')),
      ];
      if (!_out.isClosed) _out.add(list);
    } catch (_) {
      // 네트워크가 끊기면 다음 주기에 다시
    }
  }

  @override
  Future<void> report(String gym, String gear, {required bool present}) async {
    final id = _idOf(gym);
    if (id == null) throw ArgumentError.value(gym, 'gym', '서버에 없는 헬스장');
    await api.call('PUT', '/gear-reports/${Uri.encodeComponent(id)}/${Uri.encodeComponent(gear)}', body: {'present': present});
    unawaited(pull());
  }

  @override
  Future<int> deleteMine() async {
    final r = await api.call('DELETE', '/gear-reports/mine');
    unawaited(pull());
    return (r['deleted'] as num?)?.toInt() ?? 0;
  }

  void dispose() {
    _timer?.cancel();
    _out.close();
    api.close();
  }
}
