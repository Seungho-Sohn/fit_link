// 마이 "내 배지" (F-MY-1) — 저장된 운동 기록으로 계산. 한 번 얻은 배지는 기록이 남아 있는 한 사라지지 않는다.
import 'routine.dart';
import 'workout_stats.dart';

/// [value]가 [goal] 이상이면 획득. 진행률 표시에 쓴다.
typedef MyBadge = ({String icon, String name, String rule, int value, int goal});

extension MyBadgeX on MyBadge {
  bool get earned => value >= goal;
}

/// 가장 길게 이어진 운동 주 수 (월~일에 세트를 하나라도 완료한 주)
int longestStreakWeeks(WorkoutLog log) {
  final weeks = <DateTime>{
    for (final e in log.values)
      for (final d in e.entries)
        if (d.value.any((s) => s.done)) weekStart(DateTime.parse(d.key)),
  }.toList()
    ..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final w in weeks) {
    run = prev != null && DateTime(prev.year, prev.month, prev.day + 7) == w ? run + 1 : 1;
    if (run > best) best = run;
    prev = w;
  }
  return best;
}

/// 완료 세트가 하나라도 있는 종목 수
int exercisesDone(WorkoutLog log) => log.values.where((days) => days.values.any((sets) => sets.any((s) => s.done))).length;

/// 근육 밸런스 다섯 부위 중 한 번이라도 완료한 부위 수
int partsDone(WorkoutLog log) => {
      for (final e in log.entries)
        if (isLogExercise(e.key) && e.value.values.any((sets) => sets.any((s) => s.done))) balancePart(logExerciseById(e.key).part),
    }.where(balanceParts.contains).length;

/// 9개 배지. [programDone]은 기간이 있는 프로그램을 끝까지 적용했는지, [challenges]는 완주한 홈 챌린지 수.
List<MyBadge> badges(WorkoutLog log, DateTime now, {required bool programDone, int challenges = 0}) {
  final total = totalRecords(log);
  final longest = longestStreakWeeks(log);
  final prs = bestRecords(log, now).where((b) => b.gain != null).length;
  return [
    (icon: '🥇', name: '첫 운동', rule: '세트 1개 완료', value: total.sets, goal: 1),
    (icon: '📅', name: '3주 연속', rule: '3주 이어서 운동', value: longest, goal: 3),
    (icon: '🔥', name: '8주 연속', rule: '8주 이어서 운동', value: longest, goal: 8),
    (icon: '💪', name: '첫 신기록', rule: '지난 최고 기록 넘기기', value: prs, goal: 1),
    (icon: '🏋️', name: '100세트', rule: '세트 100개 완료', value: total.sets, goal: 100),
    (icon: '🧭', name: '10종목', rule: '서로 다른 종목 10개', value: exercisesDone(log), goal: 10),
    (icon: '🗺️', name: '전신 운동', rule: '가슴·등·팔·어깨·하체 모두', value: partsDone(log), goal: balanceParts.length),
    (icon: '🎓', name: '프로그램 완주', rule: '기간이 있는 프로그램을 끝까지', value: programDone ? 1 : 0, goal: 1),
    (icon: '🏅', name: '챌린지 완주', rule: '홈 리워드 챌린지 완주', value: challenges, goal: 1),
  ];
}
