// 커뮤니티 탭 챌린지 (F-COMM-2) — 혼자 하는 챌린지. 참여·인증은 이 기기에 저장되고,
// 인증은 내 기록(운동·식단·물)으로 자동으로 하거나(아침 운동만) 직접 누른다.
// 다른 회원과의 참가자 수·순위·보상은 커뮤니티 서버(N7)가 생긴 뒤에 — 지금은 보여 주지 않는다.
import 'meals.dart';
import 'workout.dart';
import 'workout_stats.dart';

enum CommCheck { squat, morning, protein, water }

class CommChallenge {
  final String id, emoji, title, desc;
  final int days; // 기간이자 목표 인증 일수 (매일)
  final CommCheck check;
  const CommChallenge(this.id, this.emoji, this.title, this.desc, this.days, this.check);
  bool get manual => check == CommCheck.morning;
}

const commChallenges = [
  CommChallenge('squat-30', '🦵', '30일 스쿼트 챌린지', '스쿼트 종목 세트를 완료한 날 자동 인증', 30, CommCheck.squat),
  CommChallenge('morning-7', '🌅', '7일 아침 운동 인증', '오전 9시 전에 운동하고 직접 인증해요', 7, CommCheck.morning),
  CommChallenge('protein-14', '🥩', '단백질 목표 14일', '식단 기록의 단백질이 하루 목표 이상인 날 자동 인증', 14, CommCheck.protein),
  CommChallenge('water-14', '💧', '물 8잔 14일', '물 8잔을 채운 날 자동 인증', 14, CommCheck.water),
];

CommChallenge? commChallengeById(String id) => commChallenges.where((c) => c.id == id).firstOrNull;

/// 스쿼트로 치는 운동 기록 종목
const squatIds = {'barbell-squat', 'goblet-squat', 'bw-squat'};

/// 아침 인증을 누를 수 있는 시각 (이 시 전)
const morningBefore = 9;

/// 인증할 때 보는 내 기록
typedef CommRecords = ({
  WorkoutLog workouts,
  Map<String, List<Meal>> meals,
  Map<String, int> water,
  Set<String> morning, // 아침 인증을 누른 날
  int proteinGoal, // g
  int waterGoal, // 잔
});

bool commDayDone(CommChallenge c, String day, CommRecords r) => switch (c.check) {
      CommCheck.squat => squatIds.any((id) => r.workouts[id]?[day]?.any((s) => s.done) ?? false),
      CommCheck.morning => r.morning.contains(day),
      CommCheck.protein => r.proteinGoal > 0 && mealTotals(r.meals[day] ?? const []).protein >= r.proteinGoal,
      CommCheck.water => (r.water[day] ?? 0) >= r.waterGoal,
    };

typedef CommProgress = ({
  int done, // 기간 안에 인증한 날
  int daysLeft, // 오늘 포함 남은 날 (끝났으면 0)
  bool todayDone,
  bool finished, // 모든 날 인증
  bool over, // 기간이 지남
});

CommProgress commProgress(CommChallenge c, String start, CommRecords r, DateTime now) {
  final s = DateTime.parse(start);
  final today = dayKey(now);
  var done = 0, left = 0;
  for (var i = 0; i < c.days; i++) {
    final d = dayKey(DateTime(s.year, s.month, s.day + i));
    if (d.compareTo(today) > 0) {
      left++;
      continue;
    }
    if (d == today) left++;
    if (commDayDone(c, d, r)) done++;
  }
  return (done: done, daysLeft: left, todayDone: commDayDone(c, today, r), finished: done >= c.days, over: left == 0);
}
