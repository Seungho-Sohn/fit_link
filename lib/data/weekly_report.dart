// AI 코치 "주간 리포트" (F-COACH-3) — 이번 주(월요일 ~ 오늘) 운동 기록으로 계산한다. 규칙 문장이며 AI가 아니다.
import 'routine.dart';
import 'workout.dart';
import 'workout_stats.dart';

/// 온보딩 빈도(0: 주 1–2회, 1: 주 3–4회, 2: 주 5회 이상)로 정한 주간 목표 운동 일수
int weeklyTargetDays(int? freq) => switch (freq ?? defaultFreq) { 0 => 2, 2 => 5, _ => 3 };

typedef WeeklyReport = ({
  DateTime monday,
  DateTime today,
  int days, // 운동한 날 (완료 세트가 있는 날)
  int target,
  int sets,
  double volume, // kg (맨몸·유산소 제외)
  double? change, // 지난주 같은 요일까지 대비 % (지난주 기록이 없으면 null)
  List<String> prs, // 이번 주에 기록을 넘긴 종목 이름 (처음 한 종목은 제외)
  ({int minutes, double km}) cardio,
  Map<String, int> parts, // 이번 주 부위별 완료 세트
});

WeeklyReport weeklyReport(WorkoutLog log, DateTime now, {required int target}) {
  final monday = weekStart(now);
  final today = DateTime(now.year, now.month, now.day);
  final totals = weekTotals(log, monday, days: now.weekday);
  final from = dayKey(monday), until = dayKey(today);
  final prs = <String>[];
  for (final e in log.entries) {
    if (!isLogExercise(e.key) || isCardio(e.key)) continue;
    final ex = logExerciseById(e.key);
    double? before, week;
    for (final d in e.value.entries) {
      if (d.key.compareTo(until) > 0) continue;
      for (final s in d.value) {
        if (!s.done) continue;
        final v = ex.bodyweight ? s.reps.toDouble() : s.kg;
        if (d.key.compareTo(from) < 0) {
          if (before == null || v > before) before = v;
        } else if (week == null || v > week) {
          week = v;
        }
      }
    }
    if (before != null && week != null && week > before) prs.add(ex.name);
  }
  prs.sort();
  return (
    monday: monday,
    today: today,
    days: totals.where((d) => d.sets > 0).length,
    target: target,
    sets: totals.fold(0, (n, d) => n + d.sets),
    volume: totals.fold(0.0, (v, d) => v + d.volume),
    change: volumeChange(log, now),
    prs: prs,
    cardio: cardioTotals(log, monday, days: now.weekday),
    parts: partSets(log, now, days: now.weekday),
  );
}

/// 리포트 아래 설명 문장 (규칙). [bodyweight]면 부족한 부위에 맨몸 운동을 권한다.
String weeklyReportText(WeeklyReport r, {required bool bodyweight}) {
  if (r.days == 0) return '이번 주는 아직 운동 기록이 없어요. 오늘 홈의 맞춤 루틴으로 시작해 보세요. 세트를 기록하면 이 리포트가 채워져요.';
  final out = <String>[];
  final left = r.target - r.days;
  final daysLeft = 7 - r.today.weekday;
  out.add(left <= 0
      ? '이번 주 ${r.days}일 운동해서 목표(주 ${r.target}회)를 채웠어요.'
      : '이번 주 ${r.days}일 운동했어요. 목표(주 ${r.target}회)까지 $left일 남았어요${daysLeft == 0 ? '.' : ' — 이번 주는 $daysLeft일 더 있어요.'}');
  if (r.change case final c?) {
    final p = c.abs().round();
    out.add(p == 0 ? '총 볼륨은 지난주 같은 요일까지와 비슷해요.' : '총 볼륨은 지난주 같은 요일까지보다 $p% ${c > 0 ? '늘었어요' : '줄었어요'}.');
  }
  if (r.prs.isNotEmpty) out.add('${r.prs.take(2).join('·')}${r.prs.length > 2 ? ' 등 ${r.prs.length}종목' : ''}에서 지난 기록을 넘겼어요.');
  if (r.cardio.minutes > 0) out.add('유산소는 ${cardioTotalLabel(r.cardio)} 했어요.');
  final weak = weakestPart(r.parts);
  if (weak != null && r.sets > 0) {
    out.add('이번 주 $weak 부위가 ${r.parts[weak]}세트로 가장 적어요. 다음 운동에 ${movesFor(weak, bodyweight: bodyweight).join('·')}을(를) 넣어 보세요.');
  } else if (weak == null) {
    out.add('모든 부위를 권장량(주 $weeklySetTarget세트)만큼 채웠어요.');
  }
  return out.join(' ');
}
