// 운동 프로그램 진행률 (F-HOME-18) — 프로그램을 시작한 날부터 7일씩을 한 주로 보고,
// 주마다 운동한 날(완료 세트가 있는 날)을 프로그램의 주당 횟수까지만 센다.
import 'challenge.dart' show workoutDays;
import 'routine.dart';
import 'workout.dart';
import 'workout_stats.dart';

typedef ProgramProgress = ({
  int week, // 지금 몇 주차 (1부터, 기간을 넘으면 weeks + 1 이상)
  int weekDays, // 이번 프로그램 주에 운동한 날
  int perWeek,
  int doneDays, // 지금까지 센 운동 날 (주마다 perWeek까지)
  int? targetDays, // 기간이 있는 프로그램의 전체 목표 (weeks × perWeek), 상시는 null
});

ProgramProgress programProgress(Program p, String start, WorkoutLog log, DateTime now) {
  final s = DateTime.parse(start);
  final week = programWeek(s, now);
  final days = workoutDays(log);
  final today = dayKey(now);
  int count(int w) {
    var n = 0;
    for (var i = 0; i < 7; i++) {
      final d = dayKey(DateTime(s.year, s.month, s.day + 7 * (w - 1) + i));
      if (d.compareTo(today) > 0) break;
      if (days.contains(d)) n++;
    }
    return n;
  }

  final last = p.weeks == null ? week : (week < p.weeks! ? week : p.weeks!);
  var done = 0;
  for (var w = 1; w <= last; w++) {
    final n = count(w);
    done += n < p.perWeek ? n : p.perWeek;
  }
  return (week: week, weekDays: count(week), perWeek: p.perWeek, doneDays: done, targetDays: p.weeks == null ? null : p.weeks! * p.perWeek);
}

/// 진행률 0~1 (상시 프로그램은 null)
double? programRatio(ProgramProgress r) => r.targetDays == null ? null : (r.doneDays / r.targetDays!).clamp(0.0, 1.0);
