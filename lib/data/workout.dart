/// 운동 기록 한 세트. [kg]·[reps]가 0이면 아직 입력하지 않은 값.
class SetLog {
  final double kg;
  final int reps;
  final bool done;
  const SetLog(this.kg, this.reps, {this.done = false});

  /// 입력칸의 글자에서 만든다. 숫자가 아니거나 범위를 벗어나면 0(미입력)으로 둔다.
  /// [needKg]가 false면(맨몸 운동) 무게 없이도 완료할 수 있다.
  factory SetLog.parse(String kg, String reps, {bool done = false, bool needKg = true}) {
    final k = double.tryParse(kg.trim()) ?? 0;
    final r = int.tryParse(reps.trim()) ?? 0;
    final log = SetLog(k > 0 && k <= maxKg ? k : 0, r > 0 && r <= maxReps ? r : 0);
    return SetLog(log.kg, log.reps, done: done && log.filled(needKg: needKg));
  }

  factory SetLog.fromJson(Map<String, dynamic> j) =>
      SetLog.parse('${j['kg'] as num}', '${j['reps'] as int}', done: j['done'] as bool, needKg: false);

  static const maxKg = 999.0, maxReps = 999;

  bool filled({bool needKg = true}) => reps > 0 && (kg > 0 || !needKg);
  String get kgText => kg == 0 ? '' : kgLabel(kg);
  String get repsText => reps == 0 ? '' : '$reps';
  String get label => kg == 0 ? '$reps회' : '${kgLabel(kg)}kg × $reps';

  Map<String, Object?> toJson() => {'kg': kg, 'reps': reps, 'done': done};
}

/// 유산소 한 번: "30분 · 5km" (거리를 안 적었으면 "30분")
String cardioLabel(SetLog s) => s.kg == 0 ? '${s.reps}분' : '${s.reps}분 · ${kgLabel(s.kg)}km';

/// 60.0 → "60", 62.5 → "62.5"
String kgLabel(double kg) => kg % 1 == 0 ? '${kg.toInt()}' : '$kg';

/// 날짜별 기록의 키 (기기 시간 기준, 예: 2026-11-30)
String dayKey(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

final _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
bool isDayKey(Object? k) => k is String && _dayPattern.hasMatch(k);
