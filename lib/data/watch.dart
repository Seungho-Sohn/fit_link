// 워치 연동 (F-HOME-19) — Health Connect에서 읽은 오늘 기록. 저장하지 않고 화면에만 보여 준다.

/// Health Connect를 이 기기에서 쓸 수 있는지
enum HealthState {
  /// 웹·iOS·Android 8 이하·업무 프로필 등 — 연동 화면을 숨긴다
  unsupported,

  /// Android 9~13: Play 스토어에서 Health Connect 앱 설치·업데이트 필요
  needsInstall,
  available,
}

class WatchWorkout {
  final String type; // HealthWorkoutActivityType 이름 (예: RUNNING)
  final DateTime start;
  final int minutes;
  const WatchWorkout(this.type, this.start, this.minutes);
}

/// 오늘(0시~지금) 기록. 권한이 없거나 기록이 없는 항목은 null.
class WatchToday {
  final int? steps;
  final int? heartRate; // 가장 최근 심박 bpm
  final DateTime? heartAt;
  final int? activeKcal;
  final List<WatchWorkout> workouts; // 최근 7일, 최근 것부터
  final DateTime syncedAt;
  const WatchToday({this.steps, this.heartRate, this.heartAt, this.activeKcal, this.workouts = const [], required this.syncedAt});

  /// 오늘 운동 시간(분) — 워치 운동 기록의 합
  int exerciseMinutes(DateTime now) => [
        for (final w in workouts)
          if (w.start.year == now.year && w.start.month == now.month && w.start.day == now.day) w.minutes,
      ].fold(0, (a, b) => a + b);

  bool get empty => steps == null && heartRate == null && activeKcal == null && workouts.isEmpty;
}

const _workoutNames = {
  'RUNNING': '달리기',
  'RUNNING_TREADMILL': '러닝머신',
  'WALKING': '걷기',
  'HIKING': '등산',
  'BIKING': '자전거',
  'BIKING_STATIONARY': '실내 사이클',
  'SWIMMING': '수영',
  'SWIMMING_POOL': '수영',
  'SWIMMING_OPEN_WATER': '수영',
  'STRENGTH_TRAINING': '근력 운동',
  'WEIGHTLIFTING': '웨이트',
  'TRADITIONAL_STRENGTH_TRAINING': '근력 운동',
  'FUNCTIONAL_STRENGTH_TRAINING': '근력 운동',
  'HIGH_INTENSITY_INTERVAL_TRAINING': '인터벌',
  'ELLIPTICAL': '일립티컬',
  'ROWING': '로잉',
  'ROWING_MACHINE': '로잉머신',
  'STAIR_CLIMBING': '계단',
  'STAIR_CLIMBING_MACHINE': '천국의 계단',
  'YOGA': '요가',
  'PILATES': '필라테스',
};

/// 워치 운동 이름 (모르는 종류는 "운동")
String workoutName(String type) => _workoutNames[type] ?? '운동';
