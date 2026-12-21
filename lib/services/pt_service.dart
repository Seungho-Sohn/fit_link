// N7-3 PT 예약 요청 (구축 계획서 4-20, D-036) — 서버 server/src/pt-api.ts
// 승인된 헬스장 운영자가 트레이너를 올리고, 카카오 회원이 희망 시간 1~3개 + 전화번호로 요청 → 운영자가 수락(시간 하나)·거절(사유).
// 결제는 현장(D-017). 알림은 아직 없어서 회원은 "내 예약 요청", 운영자는 전용관에서 확인한다.
import 'gear_cloud_ncp.dart' show GymviaApi, GymviaApiException;

class PtException implements Exception {
  final String code, message;
  const PtException(this.code, this.message);
  @override
  String toString() => 'PtException($code): $message';
}

class PtTrainer {
  final String id, gymId, name, intro;
  final List<String> specialties;
  final int? price; // 회당 원, null = 상담 후
  final bool hidden; // 관리자가 숨김 (운영자 화면에만 보임)
  const PtTrainer({required this.id, required this.gymId, required this.name, this.specialties = const [], this.price, this.intro = '', this.hidden = false});

  static PtTrainer? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['gym'] is! String || j['name'] is! String) return null;
    return PtTrainer(
      id: j['id'] as String,
      gymId: j['gym'] as String,
      name: j['name'] as String,
      specialties: [for (final s in j['specialties'] as List? ?? const []) if (s is String) s],
      price: j['price'] is int ? j['price'] as int : null,
      intro: j['intro'] is String ? j['intro'] as String : '',
      hidden: j['hidden'] == true,
    );
  }
}

enum PtStatus {
  pending('답 기다리는 중'),
  accepted('예약 확정'),
  rejected('거절됨'),
  canceled('취소함');

  final String label;
  const PtStatus(this.label);
  bool get open => this == pending || this == accepted;
}

class PtRequest {
  final String id, gymId, trainerId, trainerName, goal, note;
  final List<DateTime> slots; // 희망 시간 (빠른 순, 기기 시간대)
  final String? phone; // 운영자 화면에서만 옴
  final PtStatus status;
  final DateTime? confirmedAt;
  final String? reason;
  final DateTime createdAt;
  const PtRequest({
    required this.id,
    required this.gymId,
    required this.trainerId,
    required this.trainerName,
    required this.slots,
    required this.status,
    required this.createdAt,
    this.goal = '',
    this.note = '',
    this.phone,
    this.confirmedAt,
    this.reason,
  });

  PtRequest copyWith({PtStatus? status, DateTime? confirmedAt, String? reason}) => PtRequest(
        id: id, gymId: gymId, trainerId: trainerId, trainerName: trainerName, slots: slots, goal: goal, note: note, phone: phone,
        status: status ?? this.status, confirmedAt: confirmedAt ?? this.confirmedAt, reason: reason ?? this.reason, createdAt: createdAt,
      );

  static DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

  static PtRequest? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['gym'] is! String || j['trainer'] is! Map) return null;
    final t = j['trainer'] as Map;
    final status = PtStatus.values.where((s) => s.name == j['status']).firstOrNull;
    final created = _t(j['createdAt']);
    if (status == null || created == null || t['id'] is! String) return null;
    return PtRequest(
      id: j['id'] as String,
      gymId: j['gym'] as String,
      trainerId: t['id'] as String,
      trainerName: t['name'] is String ? t['name'] as String : '',
      slots: [for (final s in j['slots'] as List? ?? const []) ?_t(s)],
      goal: j['goal'] is String ? j['goal'] as String : '',
      note: j['note'] is String ? j['note'] as String : '',
      phone: j['phone'] is String ? j['phone'] as String : null,
      status: status,
      confirmedAt: _t(j['confirmedAt']),
      reason: j['reason'] is String ? j['reason'] as String : null,
      createdAt: created,
    );
  }
}

/// 운영자가 보는 우리 헬스장 PT
class GymPt {
  final List<PtTrainer> trainers;
  final List<PtRequest> requests;
  const GymPt({this.trainers = const [], this.requests = const []});
  int get pending => requests.where((r) => r.status == PtStatus.pending).length;
}

/// 트레이너 입력값 (운영자)
typedef TrainerForm = ({String name, List<String> specialties, int? price, String intro});

abstract class PtService {
  bool get ready;
  Future<List<PtTrainer>> trainers();
  Future<PtRequest> request({required String trainerId, required List<DateTime> slots, required String phone, String goal = '', String note = ''});
  Future<List<PtRequest>> mine();
  Future<void> cancel(String id);
  Future<GymPt> gym(String gymId);
  Future<PtTrainer> saveTrainer(String gymId, TrainerForm t, {String? id});
  Future<void> deleteTrainer(String id);
  Future<PtRequest> decide(String id, {DateTime? slot, String? reason});
}

/// 서버 연결 전 (웹 데모·테스트)
class NoPt implements PtService {
  const NoPt();
  static Never _no() => throw const PtException('not-ready', 'PT 예약 요청은 앱에서 서버에 연결되면 쓸 수 있어요');
  @override
  bool get ready => false;
  @override
  Future<List<PtTrainer>> trainers() async => _no();
  @override
  Future<PtRequest> request({required String trainerId, required List<DateTime> slots, required String phone, String goal = '', String note = ''}) async => _no();
  @override
  Future<List<PtRequest>> mine() async => _no();
  @override
  Future<void> cancel(String id) async => _no();
  @override
  Future<GymPt> gym(String gymId) async => _no();
  @override
  Future<PtTrainer> saveTrainer(String gymId, TrainerForm t, {String? id}) async => _no();
  @override
  Future<void> deleteTrainer(String id) async => _no();
  @override
  Future<PtRequest> decide(String id, {DateTime? slot, String? reason}) async => _no();
}

class ServerPt implements PtService {
  final GymviaApi api;
  ServerPt(this.api);

  @override
  bool get ready => true;

  Future<Map<String, dynamic>> _call(String method, String path, {Map<String, dynamic>? body}) async {
    try {
      return await api.call(method, path, body: body);
    } on GymviaApiException catch (e) {
      throw PtException(e.code, e.message);
    } catch (_) {
      throw const PtException('network', '인터넷 연결을 확인해 주세요');
    }
  }

  static Never _bad() => throw const PtException('bad-response', '서버 응답을 읽지 못했어요');
  static String _iso(DateTime t) => t.toUtc().toIso8601String();

  @override
  Future<List<PtTrainer>> trainers() async {
    final r = await _call('GET', '/pt/trainers');
    return [for (final t in r['trainers'] as List? ?? const []) ?PtTrainer.fromJson(t)];
  }

  @override
  Future<PtRequest> request({required String trainerId, required List<DateTime> slots, required String phone, String goal = '', String note = ''}) async {
    final r = await _call('POST', '/pt/requests', body: {'trainer': trainerId, 'slots': [for (final s in slots) _iso(s)], 'phone': phone, 'goal': goal, 'note': note});
    return PtRequest.fromJson(r['request']) ?? _bad();
  }

  @override
  Future<List<PtRequest>> mine() async {
    final r = await _call('GET', '/pt/requests/mine');
    return [for (final x in r['requests'] as List? ?? const []) ?PtRequest.fromJson(x)];
  }

  @override
  Future<void> cancel(String id) => _call('DELETE', '/pt/requests/$id');

  @override
  Future<GymPt> gym(String gymId) async {
    final r = await _call('GET', '/operator/gyms/$gymId/pt');
    return GymPt(
      trainers: [for (final t in r['trainers'] as List? ?? const []) ?PtTrainer.fromJson(t)],
      requests: [for (final x in r['requests'] as List? ?? const []) ?PtRequest.fromJson(x)],
    );
  }

  @override
  Future<PtTrainer> saveTrainer(String gymId, TrainerForm t, {String? id}) async {
    final body = {'name': t.name, 'specialties': t.specialties, 'price': t.price, 'intro': t.intro};
    final r = id == null ? await _call('POST', '/operator/gyms/$gymId/trainers', body: body) : await _call('PUT', '/operator/trainers/$id', body: body);
    return PtTrainer.fromJson(r['trainer']) ?? _bad();
  }

  @override
  Future<void> deleteTrainer(String id) => _call('DELETE', '/operator/trainers/$id');

  @override
  Future<PtRequest> decide(String id, {DateTime? slot, String? reason}) async {
    final r = await _call('PUT', '/operator/pt-requests/$id', body: slot != null ? {'status': 'accepted', 'slot': _iso(slot)} : {'status': 'rejected', 'reason': reason});
    return PtRequest.fromJson(r['request']) ?? _bad();
  }
}
