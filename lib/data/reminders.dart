// 운동·물 알림 설정 (F-HOME-9 스마트 리마인더) — 기기 안에서 예약하는 알림. 서버를 거치지 않는다.

/// 요일: 1=월 … 7=일 (DateTime.weekday와 같다)
const weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

/// 물 알림 시각 (매일)
const waterHours = [10, 13, 16, 19];

class ReminderSettings {
  final bool workout;
  final Set<int> days;
  final int hour, minute;
  final bool water;
  const ReminderSettings({this.workout = false, this.days = const {1, 3, 5}, this.hour = 19, this.minute = 0, this.water = false});

  bool get any => workout || water;

  ReminderSettings copyWith({bool? workout, Set<int>? days, int? hour, int? minute, bool? water}) => ReminderSettings(
        workout: workout ?? this.workout,
        days: days ?? this.days,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        water: water ?? this.water,
      );

  Map<String, Object?> toJson() => {'workout': workout, 'days': (days.toList()..sort()), 'hour': hour, 'minute': minute, 'water': water};

  /// 저장본에서 읽는다. 형식이 틀리면 null (기본값을 쓴다).
  static ReminderSettings? fromJson(Object? j) {
    if (j is! Map) return null;
    final w = j['workout'], d = j['days'], h = j['hour'], m = j['minute'], water = j['water'];
    if (w is! bool || d is! List || h is! int || m is! int || water is! bool) return null;
    if (h < 0 || h > 23 || m < 0 || m > 59 || d.any((x) => x is! int || x < 1 || x > 7)) return null;
    return ReminderSettings(workout: w, days: {for (final x in d) x as int}, hour: h, minute: m, water: water);
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings && other.workout == workout && other.water == water && other.hour == hour && other.minute == minute && other.days.length == days.length && other.days.containsAll(days);

  @override
  int get hashCode => Object.hash(workout, water, hour, minute, Object.hashAllUnordered(days));
}

/// 온보딩 운동 빈도로 정하는 기본 요일: 주 1–2회 화·금, 주 3–4회 월·수·금, 주 5회+ 월~금
Set<int> defaultReminderDays(int? freq) => switch (freq) { 0 => {2, 5}, 2 => {1, 2, 3, 4, 5}, _ => {1, 3, 5} };

/// "19:00"
String timeLabel(int hour, int minute) => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// "월·수·금" (매일이면 "매일", 평일이면 "평일")
String daysLabel(Set<int> days) {
  final d = days.toList()..sort();
  if (d.length == 7) return '매일';
  if (d.length == 5 && d.last == 5 && d.first == 1) return '평일';
  return d.map((x) => weekdayNames[x - 1]).join('·');
}

/// 예약할 알림 한 건. [weekday]가 null이면 매일.
typedef ReminderSlot = ({int id, int? weekday, int hour, int minute, String title, String body});

const workoutTitle = '오늘 운동할 시간이에요 💪';
const workoutBody = '짐파인드에서 오늘의 맞춤 루틴을 확인해 보세요';
const waterTitle = '물 한 잔 마실 시간이에요 💧';
const waterBody = '하루 8잔 목표 — 마시고 짐파인드에 기록해요';

/// 설정 → 예약할 알림 목록. 운동은 요일마다 100+요일, 물은 200+순서.
List<ReminderSlot> reminderSlots(ReminderSettings s) => [
      if (s.workout)
        for (final d in (s.days.toList()..sort())) (id: 100 + d, weekday: d, hour: s.hour, minute: s.minute, title: workoutTitle, body: workoutBody),
      if (s.water)
        for (final (i, h) in waterHours.indexed) (id: 200 + i, weekday: null, hour: h, minute: 0, title: waterTitle, body: waterBody),
    ];

/// [slot]이 [now] 뒤에 처음 울리는 (기기 시간 기준) 시각
DateTime nextTime(ReminderSlot slot, DateTime now) {
  var t = DateTime(now.year, now.month, now.day, slot.hour, slot.minute);
  bool ok(DateTime x) => x.isAfter(now) && (slot.weekday == null || x.weekday == slot.weekday);
  for (var i = 0; i < 8 && !ok(t); i++) {
    t = DateTime(t.year, t.month, t.day + 1, slot.hour, slot.minute);
  }
  return t;
}

/// 가장 가까운 다음 알림 (없으면 null)
({DateTime at, ReminderSlot slot})? nextReminder(ReminderSettings s, DateTime now) {
  ({DateTime at, ReminderSlot slot})? best;
  for (final slot in reminderSlots(s)) {
    final t = nextTime(slot, now);
    if (best == null || t.isBefore(best.at)) best = (at: t, slot: slot);
  }
  return best;
}

/// "오늘 19:00" · "내일 10:00" · "금 19:00"
String whenLabel(DateTime t, DateTime now) {
  final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  final day = switch (days) { 0 => '오늘', 1 => '내일', _ => weekdayNames[t.weekday - 1] };
  return '$day ${timeLabel(t.hour, t.minute)}';
}
