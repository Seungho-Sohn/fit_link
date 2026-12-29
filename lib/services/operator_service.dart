// N7-2 헬스장 운영자 (구축계획서 4-19, D-035) — 우리 서버의 /operator/* 를 부른다.
// 카카오 회원이 운영자 신청 → 짐파인드 운영팀이 서류·전화로 확인해 승인 → 승인된 헬스장의 보유 기구를 등록하면
// 서버의 기준 데이터(GET /catalog)에 바로 반영돼 모든 회원의 헬스장 찾기에 쓰인다.
// 실패하면 OperatorException(code: 서버 코드 또는 network) — 화면은 안내 문구를 보여 준다.
import 'gear_cloud_ncp.dart' show GymviaApi, GymviaApiException;

class OperatorException implements Exception {
  /// 서버 코드(member-only · already-applied · already-operator · not-operator · too-many · invalid-argument · not-found) 또는 network · bad-response
  final String code;
  final String message;
  const OperatorException(this.code, this.message);
  @override
  String toString() => 'OperatorException($code)';
}

enum OperatorStatus {
  pending('확인 중'),
  approved('승인됨'),
  rejected('거절됨'),
  revoked('해제됨');

  final String label;
  const OperatorStatus(this.label);
}

/// 내 운영자 신청 하나 (헬스장마다)
class OperatorApplication {
  final String gymId;
  final OperatorStatus status;

  /// 거절·해제 사유 (운영팀이 적음)
  final String? reason;
  final DateTime? at;

  /// 승인된 헬스장에 내가(또는 같은 헬스장의 다른 운영자가) 등록한 보유 기구 — 없으면 null
  final List<String>? gear;
  const OperatorApplication({required this.gymId, required this.status, this.reason, this.at, this.gear});

  static OperatorApplication? fromJson(Object? j) {
    if (j is! Map) return null;
    final status = OperatorStatus.values.where((s) => s.name == j['status']).firstOrNull;
    if (j['gym'] is! String || status == null) return null;
    return OperatorApplication(
      gymId: j['gym'] as String,
      status: status,
      reason: j['reason'] is String ? j['reason'] as String : null,
      at: j['at'] is String ? DateTime.tryParse(j['at'] as String) : null,
      gear: j['gear'] is List ? [for (final g in j['gear'] as List) if (g is String) g] : null,
    );
  }
}

abstract class OperatorService {
  /// 서버에 연결됐는지 (아니면 운영자 등록은 이 기기에만 — 예전 방식)
  bool get ready;
  Future<List<OperatorApplication>> mine();
  Future<OperatorApplication> apply({required String gymId, required String businessNo, required String contact, String note = ''});

  /// 승인된 헬스장의 보유 기구를 바꾼다 → 서버가 정리한 목록
  Future<List<String>> saveGear(String gymId, List<String> gear);
}

/// 서버 연결 전 · 웹 데모 · 테스트 기본값
class NoOperator implements OperatorService {
  const NoOperator();
  @override
  bool get ready => false;
  static Never _no() => throw const OperatorException('network', '서버에 연결되지 않았어요');
  @override
  Future<List<OperatorApplication>> mine() async => _no();
  @override
  Future<OperatorApplication> apply({required String gymId, required String businessNo, required String contact, String note = ''}) async => _no();
  @override
  Future<List<String>> saveGear(String gymId, List<String> gear) async => _no();
}

class ServerOperator implements OperatorService {
  final GymviaApi api;
  ServerOperator(this.api);

  @override
  bool get ready => true;

  Future<Map<String, dynamic>> _call(String method, String path, {Map<String, dynamic>? body}) async {
    try {
      return await api.call(method, path, body: body);
    } on GymviaApiException catch (e) {
      throw OperatorException(e.code, e.message);
    } catch (_) {
      throw const OperatorException('network', '인터넷 연결을 확인해 주세요');
    }
  }

  static Never _bad() => throw const OperatorException('bad-response', '서버 응답을 읽지 못했어요');

  @override
  Future<List<OperatorApplication>> mine() async {
    final r = await _call('GET', '/operator/me');
    return [for (final a in r['applications'] as List? ?? const []) ?OperatorApplication.fromJson(a)];
  }

  @override
  Future<OperatorApplication> apply({required String gymId, required String businessNo, required String contact, String note = ''}) async =>
      OperatorApplication.fromJson(await _call('POST', '/operator/apply', body: {'gym': gymId, 'businessNo': businessNo, 'contact': contact, 'note': note})) ?? _bad();

  @override
  Future<List<String>> saveGear(String gymId, List<String> gear) async {
    final r = await _call('PUT', '/operator/gyms/$gymId/gear', body: {'gear': gear});
    return r['gear'] is List ? [for (final g in r['gear'] as List) if (g is String) g] : _bad();
  }
}
