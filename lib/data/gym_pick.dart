// 홈 "오늘 가볼만한 헬스장" 추천 규칙 (F-HOME-6): 영업 중인 곳 먼저, 그다음 거리 또는 보유 기구 수.
// 실시간 인원은 쓰지 않는다 (D-007).
import 'package:latlong2/latlong.dart';

import '../services/location.dart';
import 'equipment.dart';
import 'mock_data.dart';

enum OpenStatus {
  open('영업 중'),
  closingSoon('곧 마감'), // 마감까지 [closingSoonMinutes]분 이하
  closed('영업 종료'),
  unknown('시간 확인 필요'); // 해석할 수 없는 운영 시간 — 열렸다고도 닫혔다고도 하지 않는다

  const OpenStatus(this.label);
  final String label;
}

const closingSoonMinutes = 60;

final _hoursPattern = RegExp(r'^(\d{1,2}):(\d{2})\s*[–\-~]\s*(\d{1,2}):(\d{2})$');

/// 운영 시간 글자('24시간', '06:00–24:00', 자정을 넘기는 '10:00–02:00')로 [at]의 영업 상태를 구한다.
OpenStatus openStatus(String hours, DateTime at) {
  final h = hours.trim();
  if (h == '24시간') return OpenStatus.open;
  final m = _hoursPattern.firstMatch(h);
  if (m == null) return OpenStatus.unknown;
  final [oh, om, ch, cm] = [for (int i = 1; i <= 4; i++) int.parse(m.group(i)!)];
  if (oh > 23 || om > 59 || cm > 59 || ch * 60 + cm > 24 * 60) return OpenStatus.unknown;
  final start = oh * 60 + om;
  var end = ch * 60 + cm;
  if (end == start) return OpenStatus.unknown;
  if (end < start) end += 24 * 60; // 다음 날 마감
  var t = at.hour * 60 + at.minute;
  if (t < start) t += 24 * 60; // 어제 연 영업이 이어지는지 본다
  if (t >= end) return OpenStatus.closed;
  return end - t <= closingSoonMinutes ? OpenStatus.closingSoon : OpenStatus.open;
}

/// 추천 정렬 기준
enum GymSort { near, gear }

typedef GymPick = ({Gym gym, double meters, OpenStatus status, List<GearModel> gear});

/// 추천 순서: 영업 종료가 아닌 곳 먼저 → [sort] 기준 → 거리 → [from] 순서.
List<GymPick> pickGyms(
  GymSort sort, {
  required LatLng here,
  required DateTime at,
  List<Gym>? from,
  Map<String, List<String>>? gear,
}) {
  from ??= gyms;
  gear ??= gymGear;
  final list = <GymPick>[
    for (final g in from)
      (
        gym: g,
        meters: metersBetween(here, g.pos),
        status: openStatus(g.hours, at),
        gear: [for (final id in gear[g.name] ?? const <String>[]) gearById(id)],
      ),
  ];
  final order = {for (final (i, g) in from.indexed) g.name: i};
  int closed(GymPick p) => p.status == OpenStatus.closed ? 1 : 0;
  list.sort((a, b) {
    var c = closed(a).compareTo(closed(b));
    if (c == 0 && sort == GymSort.gear) c = b.gear.length.compareTo(a.gear.length);
    if (c == 0) c = a.meters.compareTo(b.meters);
    return c != 0 ? c : order[a.gym.name]!.compareTo(order[b.gym.name]!);
  });
  return list;
}

/// AI 코치 답변에서 [visitAdvice]로 바꿔 넣을 자리
const visitAdviceSlot = '{헬스장}';

/// "지금 어느 헬스장에 가면 좋은지" 한두 문장. [picks]는 거리순 [pickGyms] 결과.
String visitAdvice(List<GymPick> picks, {required LatLng here, required bool real}) {
  if (picks.isEmpty) return '조건에 맞는 헬스장을 찾지 못했어요.';
  final p = picks.first;
  final where = real ? '내 위치 기준으로' : '강남역 기준으로';
  final name = '${p.gym.name}(${distanceLabel(here, p.gym.pos)})';
  final info = '운영 시간은 ${p.gym.hours}, 등록된 기구는 ${p.gear.length}종이에요.';
  return switch (p.status) {
    OpenStatus.open => '$where 지금 영업 중인 가장 가까운 곳은 $name이에요. $info',
    OpenStatus.closingSoon => '$where 지금 갈 수 있는 가장 가까운 곳은 $name이에요. 곧 마감하니 서두르세요. $info',
    OpenStatus.closed => '지금은 모두 영업이 끝났어요. $where 가장 가까운 곳은 $name이에요. $info',
    OpenStatus.unknown => '$where 가장 가까운 곳은 $name이에요. 영업 중인지는 확인이 필요해요. $info',
  };
}

/// 보유 기구 종류 이름 (GearCategory 순서)
List<String> gearCategoryLabels(List<GearModel> gear) => [
      for (final c in GearCategory.values)
        if (gear.any((g) => g.category == c)) c.label,
    ];
