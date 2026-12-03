// 저장된 운동 기록(AppState.workoutLog)으로 계산하는 홈 통계 (F-HOME-13). 완료한 세트만 센다.
import 'routine.dart';
import 'workout.dart';

typedef WorkoutLog = Map<String, Map<String, List<SetLog>>>; // 종목 id → 날짜 → 세트

/// 하루의 합계. [volume]은 무게 × 횟수의 합(kg) — 맨몸 세트와 유산소는 0, 유산소 한 번은 1세트로 센다
typedef DayTotal = ({int sets, double volume});

/// [t]가 속한 주의 월요일 (자정)
DateTime weekStart(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - 1));

DayTotal dayTotal(WorkoutLog log, DateTime date) {
  final key = dayKey(date);
  var sets = 0;
  var volume = 0.0;
  for (final e in log.entries) {
    final cardio = isCardio(e.key);
    for (final s in e.value[key] ?? const <SetLog>[]) {
      if (!s.done) continue;
      sets++;
      if (!cardio) volume += s.kg * s.reps;
    }
  }
  return (sets: sets, volume: volume);
}

bool isCardio(String id) => isLogExercise(id) && logExerciseById(id).cardio;

/// [from]부터 [days]일 동안 완료한 유산소의 시간(분)과 거리(km)
({int minutes, double km}) cardioTotals(WorkoutLog log, DateTime from, {int days = 7}) {
  final keys = {for (int i = 0; i < days; i++) dayKey(DateTime(from.year, from.month, from.day + i))};
  var minutes = 0;
  var km = 0.0;
  for (final e in log.entries) {
    if (!isCardio(e.key)) continue;
    for (final d in e.value.entries) {
      if (!keys.contains(d.key)) continue;
      for (final s in d.value) {
        if (!s.done) continue;
        minutes += s.reps;
        km += s.kg;
      }
    }
  }
  return (minutes: minutes, km: km);
}

/// 이번 주(월요일부터) 유산소 합계
({int minutes, double km}) cardioWeek(WorkoutLog log, DateTime now) => cardioTotals(log, weekStart(now));

/// "120분 · 15.5km" (거리가 없으면 "120분")
String cardioTotalLabel(({int minutes, double km}) t) {
  final km = (t.km * 10).round() / 10;
  return km == 0 ? '${t.minutes}분' : '${t.minutes}분 · ${kgLabel(km)}km';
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
    if (ex.cardio) continue; // 유산소는 최고 기록 대신 이번 주 합계로 본다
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

/// 운동한 주(월~일에 세트를 하나라도 완료)가 몇 주 이어졌는지.
/// 이번 주에 아직 안 했으면 지난주까지로 센다 — 주가 끝나기 전에는 끊기지 않는다.
int streakWeeks(WorkoutLog log, DateTime now) {
  final weeks = <String>{
    for (final e in log.values)
      for (final d in e.entries)
        if (d.value.any((s) => s.done)) dayKey(weekStart(DateTime.parse(d.key))),
  };
  var week = weekStart(now);
  if (!weeks.contains(dayKey(week))) week = DateTime(week.year, week.month, week.day - 7);
  var n = 0;
  while (weeks.contains(dayKey(week))) {
    n++;
    week = DateTime(week.year, week.month, week.day - 7);
  }
  return n;
}

/// 근육 밸런스에 보여 주는 부위 (이두·삼두는 "팔"로 묶는다)
const balanceParts = ['가슴', '등', '팔', '어깨', '하체'];

/// 부위별 권장 세트 (최근 7일) — 일반적인 근비대 권장량(주 10세트 안팎)
const weeklySetTarget = 10;

String balancePart(String part) => part == '이두' || part == '삼두' ? '팔' : part;

/// 최근 [days]일(오늘 포함) 동안 부위별 완료 세트 수. 기록에 없는 부위도 0으로 들어간다.
Map<String, int> partSets(WorkoutLog log, DateTime now, {int days = 7}) {
  final since = dayKey(DateTime(now.year, now.month, now.day - (days - 1)));
  final until = dayKey(now);
  final result = {for (final p in balanceParts) p: 0};
  for (final e in log.entries) {
    if (!isLogExercise(e.key)) continue;
    final part = balancePart(logExerciseById(e.key).part);
    if (!result.containsKey(part)) continue;
    for (final d in e.value.entries) {
      if (d.key.compareTo(since) < 0 || d.key.compareTo(until) > 0) continue;
      result[part] = result[part]! + d.value.where((s) => s.done).length;
    }
  }
  return result;
}

enum Balance {
  enough('충분'),
  normal('보통'),
  low('부족');

  const Balance(this.label);
  final String label;
}

Balance balanceOf(int sets) => sets >= weeklySetTarget ? Balance.enough : (sets >= weeklySetTarget ~/ 2 ? Balance.normal : Balance.low);

/// 가장 덜 한 부위 (같으면 [balanceParts] 순서). 모든 부위가 충분하면 null.
String? weakestPart(Map<String, int> sets) {
  String? weak;
  for (final p in balanceParts) {
    if (balanceOf(sets[p] ?? 0) == Balance.enough) continue;
    if (weak == null || (sets[p] ?? 0) < (sets[weak] ?? 0)) weak = p;
  }
  return weak;
}

/// [part]를 채울 운동 이름 2개 (관심 운동이 홈트면 맨몸 운동)
List<String> movesFor(String part, {required bool bodyweight}) => [
      for (final e in logExercises)
        if (balancePart(e.part) == part && e.bodyweight == bodyweight) e.name,
    ].take(2).toList();

/// AI 코치 답변에 넣는 근육 밸런스 안내
String balanceAdvice(WorkoutLog log, DateTime now, {required bool bodyweight}) {
  final sets = partSets(log, now);
  if (sets.values.every((n) => n == 0)) return '최근 7일 운동 기록이 없어요. 오늘은 맞춤 루틴부터 시작해 보세요.';
  final weak = weakestPart(sets);
  if (weak == null) return '최근 7일 모든 부위를 권장량(주 $weeklySetTarget세트)만큼 채웠어요. 오늘은 맞춤 루틴대로 하거나 쉬어도 좋아요.';
  return '최근 7일 기록을 보니 $weak 부위가 ${sets[weak]}세트로 가장 적어요(권장 주 $weeklySetTarget세트). 오늘은 ${movesFor(weak, bodyweight: bodyweight).join('·')} 위주로 해 보세요.';
}

/// AI 코치 "하체 어떻게 채워?"에 넣는 하체 안내
String legsAdvice(WorkoutLog log, DateTime now, {required bool bodyweight}) {
  final n = partSets(log, now)['하체']!;
  final moves = movesFor('하체', bodyweight: bodyweight).join('·');
  if (n >= weeklySetTarget) return '최근 7일 하체 $n세트로 권장량(주 $weeklySetTarget세트)을 채웠어요. 지금처럼 $moves 위주로 유지하세요.';
  return '최근 7일 하체 $n세트예요(권장 주 $weeklySetTarget세트). 하체 세션을 한 번 더 넣어 ${weeklySetTarget - n}세트를 채워 보세요. $moves 위주면 충분해요.';
}

