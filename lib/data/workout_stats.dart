// 저장된 운동 기록(AppState.workoutLog)으로 계산하는 홈 통계 (F-HOME-13). 완료한 세트만 센다.
import 'routine.dart';
import 'workout.dart';

typedef WorkoutLog = Map<String, Map<String, List<SetLog>>>; // 종목 id → 날짜 → 세트

/// 하루의 합계. [volume]은 무게 × 횟수의 합(kg) — 맨몸 세트는 0
typedef DayTotal = ({int sets, double volume});

/// [t]가 속한 주의 월요일 (자정)
DateTime weekStart(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - 1));

DayTotal dayTotal(WorkoutLog log, DateTime date) {
  final key = dayKey(date);
  var sets = 0;
  var volume = 0.0;
  for (final days in log.values) {
    for (final s in days[key] ?? const <SetLog>[]) {
      if (!s.done) continue;
      sets++;
      volume += s.kg * s.reps;
    }
  }
  return (sets: sets, volume: volume);
}

/// [monday]부터 [days]일 동안의 하루 합계
List<DayTotal> weekTotals(WorkoutLog log, DateTime monday, {int days = 7}) => [
      for (int i = 0; i < days; i++) dayTotal(log, DateTime(monday.year, monday.month, monday.day + i)),
    ];

double _volume(List<DayTotal> l) => l.fold(0, (sum, d) => sum + d.volume);

/// 최근 [weeks]주의 총 볼륨, 오래된 주부터 (마지막이 이번 주)
List<double> weeklyVolumes(WorkoutLog log, DateTime now, {int weeks = 8}) {
  final m = weekStart(now);
  return [for (int w = weeks - 1; w >= 0; w--) _volume(weekTotals(log, DateTime(m.year, m.month, m.day - 7 * w)))];
}

/// 이번 주 볼륨이 지난주 같은 요일까지보다 몇 % 늘었는지. 지난주 같은 기간에 기록이 없으면 null.
double? volumeChange(WorkoutLog log, DateTime now) {
  final m = weekStart(now);
  final before = _volume(weekTotals(log, DateTime(m.year, m.month, m.day - 7), days: now.weekday));
  if (before == 0) return null;
  return (_volume(weekTotals(log, m, days: now.weekday)) / before - 1) * 100;
}

/// 종목 하나의 최고 기록. 맨몸이면 [value]는 횟수, 아니면 무게(kg).
/// [gain]은 그 전 최고보다 늘어난 값 (그 전 기록이 없으면 null), [fresh]는 최근 7일 안에 세운 신기록인지.
typedef Best = ({LogExercise exercise, double value, double? gain, bool fresh, String lastDay});

/// 종목별 최고 기록, 최근에 운동한 종목부터
List<Best> bestRecords(WorkoutLog log, DateTime now) {
  final since = dayKey(DateTime(now.year, now.month, now.day - 6));
  final result = <Best>[];
  for (final e in log.entries) {
    if (!isLogExercise(e.key)) continue;
    final ex = logExerciseById(e.key);
    double? best, before;
    String? bestDay, lastDay;
    for (final day in e.value.keys.toList()..sort()) {
      double? top;
      for (final s in e.value[day]!) {
        if (!s.done) continue;
        final v = ex.bodyweight ? s.reps.toDouble() : s.kg;
        if (top == null || v > top) top = v;
      }
      if (top == null) continue;
      lastDay = day;
      if (best == null || top > best) {
        before = best;
        best = top;
        bestDay = day;
      }
    }
    if (best == null) continue;
    result.add((
      exercise: ex,
      value: best,
      gain: before == null ? null : best - before,
      fresh: before != null && bestDay!.compareTo(since) >= 0,
      lastDay: lastDay!,
    ));
  }
  result.sort((a, b) {
    final c = b.lastDay.compareTo(a.lastDay);
    return c != 0 ? c : a.exercise.name.compareTo(b.exercise.name);
  });
  return result;
}

/// 지금까지 기록한 날 수와 완료한 세트 수
({int days, int sets}) totalRecords(WorkoutLog log) {
  final days = <String>{};
  var sets = 0;
  for (final e in log.values) {
    for (final d in e.entries) {
      final n = d.value.where((s) => s.done).length;
      if (n == 0) continue;
      days.add(d.key);
      sets += n;
    }
  }
  return (days: days.length, sets: sets);
}
