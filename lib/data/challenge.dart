// 홈 리워드 챌린지 (F-HOME-8 · 8.1) — 혼자 하는 챌린지. 인증 = 운동 기록에 세트를 완료한 날 (자동).
// 다른 회원과의 순위·참가자 수는 서버가 생긴 뒤(N7)에 — 지금은 보여 주지 않는다.
import 'workout.dart';
import 'workout_stats.dart';

const challengeName = '2주 · 주 4회 헬스 인증 챌린지';
const challengeDays = 14, challengeGoal = 8;

/// 세트를 하나라도 완료한 날
Set<String> workoutDays(WorkoutLog log) => {
      for (final e in log.values)
        for (final d in e.entries)
          if (d.value.any((s) => s.done)) d.key,
    };

typedef ChallengeProgress = ({
  String start,
  String end,
  int done, // 기간 안에 운동한 날
  int daysLeft, // 오늘 포함 남은 날 (끝났으면 0)
  bool finished, // 목표 달성
  bool over, // 기간이 지남
  bool todayDone,
  bool onPace, // 지난 날 수 대비 목표 속도 이상
});

String _addDays(String day, int n) {
  final d = DateTime.parse(day);
  return dayKey(DateTime(d.year, d.month, d.day + n));
}

ChallengeProgress challengeProgress(String start, WorkoutLog log, DateTime now) {
  final end = _addDays(start, challengeDays - 1);
  final today = dayKey(now);
  final days = workoutDays(log);
  final last = today.compareTo(end) < 0 ? today : end;
  final done = days.where((d) => d.compareTo(start) >= 0 && d.compareTo(last) <= 0).length;
  final over = today.compareTo(end) > 0;
  final elapsed = over ? challengeDays : DateTime.parse(today).difference(DateTime.parse(start)).inDays + 1;
  final left = over ? 0 : challengeDays - elapsed + 1;
  return (
    start: start,
    end: end,
    done: done,
    daysLeft: left,
    finished: done >= challengeGoal,
    over: over,
    todayDone: days.contains(today),
    onPace: done * challengeDays >= challengeGoal * (days.contains(today) || over ? elapsed : elapsed - 1), // 오늘 아직 안 했으면 어제까지로
  );
}

/// "D-6" · 마지막 날은 "D-DAY"
String ddayLabel(int daysLeft) => daysLeft <= 1 ? 'D-DAY' : 'D-${daysLeft - 1}';

/// 완주한 챌린지 수 (배지용)
int challengesWon(Iterable<String> starts, WorkoutLog log, DateTime now) => starts.where((s) => challengeProgress(s, log, now).finished).length;
