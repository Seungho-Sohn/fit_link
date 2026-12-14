// AI 코치에게 질문과 함께 보내는 '내 기록' 요약 (N6) — 숫자와 짧은 글만, 이름·사진·날짜별 기록은 보내지 않는다.
// 서버 규칙 (server/src/ai.ts contextIn): 20개 이하, 키 30자 · 글 60자 이하.
import 'body.dart';
import 'routine.dart';
import 'workout_stats.dart';

Map<String, Object> coachContext({
  required WorkoutLog log,
  required DateTime now,
  required String goal,
  int? freq,
  int? interest,
  BodyRecord? body,
}) {
  final week = weekTotals(log, weekStart(now));
  final parts = partSets(log, now);
  final weak = weakestPart(parts);
  return {
    '목표·계획': routineBasis(goal: goal, freq: freq, interest: interest),
    '이번 주 운동한 날': week.where((d) => d.sets > 0).length,
    '이번 주 세트': week.fold<int>(0, (s, d) => s + d.sets),
    '연속 운동 주': streakWeeks(log, now),
    for (final e in parts.entries) '최근 7일 ${e.key} 세트': e.value,
    '가장 부족한 부위': ?weak,
    if (body != null) '최근 체중(kg)': body.weight,
    if (body?.muscle != null) '골격근량(kg)': body!.muscle!,
    if (body?.fatPct != null) '체지방률(%)': body!.fatPct!,
  };
}
