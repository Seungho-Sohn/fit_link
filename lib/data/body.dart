// 인바디 직접 입력 (F-INB-1) — 결과지나 체중계 숫자를 회원이 적는다. 기기 연동은 없다.
import 'workout.dart';

/// 하루의 체성분 기록. 체중은 꼭, 골격근량·체지방률은 적었을 때만.
class BodyRecord {
  final double weight; // kg
  final double? muscle; // 골격근량 kg
  final double? fatPct; // 체지방률 %
  const BodyRecord(this.weight, {this.muscle, this.fatPct});

  static const minWeight = 20.0, maxWeight = 300.0;
  static const minMuscle = 5.0, maxMuscle = 100.0;
  static const minFat = 2.0, maxFat = 70.0;

  /// 체지방량 kg (체지방률을 적었을 때만)
  double? get fatMass => fatPct == null ? null : weight * fatPct! / 100;

  /// 기초대사량 추정 (Katch-McArdle: 370 + 21.6 × 제지방량) — 체지방률이 있어야 계산
  int? get bmr => fatMass == null ? null : (370 + 21.6 * (weight - fatMass!)).round();

  Map<String, Object?> toJson() => {'w': weight, if (muscle != null) 'm': muscle, if (fatPct != null) 'f': fatPct};

  /// 저장본에서 읽는다. 범위를 벗어나면 null.
  static BodyRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final w = j['w'], m = j['m'], f = j['f'];
    if (w is! num || (m != null && m is! num) || (f != null && f is! num)) return null;
    final r = BodyRecord(w.toDouble(), muscle: (m as num?)?.toDouble(), fatPct: (f as num?)?.toDouble());
    return bodyError(r) == null ? r : null;
  }
}

/// 날짜(dayKey) → 기록
typedef BodyLog = Map<String, BodyRecord>;

/// 값이 맞지 않으면 안내 문구
String? bodyError(BodyRecord r) {
  bool out(double? v, double lo, double hi) => v != null && (v.isNaN || v < lo || v > hi);
  if (out(r.weight, BodyRecord.minWeight, BodyRecord.maxWeight)) return '체중은 ${BodyRecord.minWeight.toInt()}~${BodyRecord.maxWeight.toInt()}kg 사이로 적어 주세요';
  if (out(r.muscle, BodyRecord.minMuscle, BodyRecord.maxMuscle)) return '골격근량은 ${BodyRecord.minMuscle.toInt()}~${BodyRecord.maxMuscle.toInt()}kg 사이로 적어 주세요';
  if (r.muscle != null && r.muscle! >= r.weight) return '골격근량은 체중보다 작아야 해요';
  if (out(r.fatPct, BodyRecord.minFat, BodyRecord.maxFat)) return '체지방률은 ${BodyRecord.minFat.toInt()}~${BodyRecord.maxFat.toInt()}% 사이로 적어 주세요';
  return null;
}

/// 입력칸의 글자로 기록을 만든다. 체중이 비었거나 숫자가 아니면 안내 문구를 돌려준다.
({BodyRecord? record, String? error}) parseBody(String weight, String muscle, String fat) {
  double? num(String s) => s.trim().isEmpty ? null : double.tryParse(s.trim().replaceAll(',', '.'));
  final w = num(weight), m = num(muscle), f = num(fat);
  if (w == null) return (record: null, error: '체중을 숫자로 적어 주세요');
  if ((muscle.trim().isNotEmpty && m == null) || (fat.trim().isNotEmpty && f == null)) return (record: null, error: '숫자만 적어 주세요');
  final r = BodyRecord(_round1(w), muscle: m == null ? null : _round1(m), fatPct: f == null ? null : _round1(f));
  final e = bodyError(r);
  return e == null ? (record: r, error: null) : (record: null, error: e);
}

double _round1(double v) => (v * 10).round() / 10;

/// 날짜 순(오래된 것부터)
List<MapEntry<String, BodyRecord>> bodyHistory(BodyLog log) => log.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

/// 두 기록 사이의 변화. 둘 중 하나라도 값이 없으면 null.
double? bodyChange(double? from, double? to) => from == null || to == null ? null : _round1(to - from);

/// "▲ 1.8" / "▼ 4.2" / "변화 없음"
String changeLabel(double d, {String unit = ''}) => d == 0 ? '변화 없음' : '${d > 0 ? '▲' : '▼'} ${kgLabel(d.abs())}$unit';

/// "2026-12-03" → "12월 3일"
String dayLabel(String day) {
  final d = DateTime.parse(day);
  return '${d.month}월 ${d.day}일';
}

/// AI 코치 "단백질 얼마나 먹어?"의 {단백질} — 체중을 적었으면 그 기준으로
const proteinSlot = '{단백질}';
String proteinAdvice(BodyRecord? latest) {
  if (latest == null) return '근성장엔 체중 1kg당 하루 1.6~2.0g을 권장해요. 인바디 리포트에 체중을 적으면 내 체중으로 계산해 드려요.';
  final w = latest.weight;
  return '체중 ${kgLabel(w)}kg 기준 근성장엔 하루 약 ${(w * 1.6).round()}~${(w * 2.0).round()}g(1.6~2.0g/kg)을 권장해요.';
}

/// 인바디 화면 "이 결과로 AI 코치 상담받기" 답 — 첫 기록과 최근 기록을 비교하는 규칙 (AI 아님)
String bodyAdvice(BodyLog log) {
  final h = bodyHistory(log);
  if (h.isEmpty) return '아직 인바디 기록이 없어요. 인바디 리포트에서 체중·골격근량·체지방률을 적어 주시면 변화를 보고 조언해 드릴게요.';
  final first = h.first, last = h.last;
  final r = last.value;
  final parts = <String>['${dayLabel(last.key)} 기록: 체중 ${kgLabel(r.weight)}kg'];
  if (r.muscle != null) parts.add('골격근 ${kgLabel(r.muscle!)}kg');
  if (r.fatPct != null) parts.add('체지방률 ${kgLabel(r.fatPct!)}%');
  final now = '${parts.join(' · ')}이에요.';
  if (h.length == 1) return '$now 기록이 하나라 변화는 아직 볼 수 없어요. 2~4주 뒤 같은 조건(아침 공복 등)으로 다시 재서 적어 주세요.';
  final dw = bodyChange(first.value.weight, r.weight)!;
  final dm = bodyChange(first.value.muscle, r.muscle), df = bodyChange(first.value.fatPct, r.fatPct);
  final since = '${dayLabel(first.key)}부터 체중 ${changeLabel(dw, unit: 'kg')}'
      '${dm == null ? '' : ', 골격근 ${changeLabel(dm, unit: 'kg')}'}'
      '${df == null ? '' : ', 체지방률 ${changeLabel(df, unit: '%p')}'}.';
  final String tip;
  if (dm != null && df != null && dm > 0 && df < 0) {
    tip = '근육은 늘고 체지방은 줄었어요 — 지금 루틴과 식단을 유지하세요 💪';
  } else if (dm != null && dm < 0) {
    tip = '골격근이 줄었어요. 주당 근력 세트를 늘리고 단백질을 체중 1kg당 1.6g 이상 챙겨 주세요.';
  } else if (df != null && df > 0) {
    tip = '체지방률이 올랐어요. 유산소를 주 2~3회 더하고 저녁 탄수화물을 조금 줄여 보세요.';
  } else {
    tip = '큰 변화는 없어요. 같은 조건으로 2~4주마다 재면 흐름이 더 잘 보여요.';
  }
  return '$now $since $tip';
}
