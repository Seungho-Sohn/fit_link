import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/workout.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 운동 기록 · 자동 휴식 타이머 ================= */
class _SetRow {
  final TextEditingController kg, reps;
  bool done;
  _SetRow(SetLog s)
      : kg = TextEditingController(text: s.kgText),
        reps = TextEditingController(text: s.repsText),
        done = s.done;

  SetLog get log => SetLog.parse(kg.text, reps.text, done: done);
}

class WorkoutLogSection extends StatefulWidget {
  const WorkoutLogSection({super.key});
  @override
  State<WorkoutLogSection> createState() => _WorkoutLogSectionState();
}

class _WorkoutLogSectionState extends State<WorkoutLogSection> {
  static const exercise = 'lat-pulldown'; // data/exercises.csv 의 id
  static const firstPlan = [SetLog(60, 12), SetLog(60, 12), SetLog(60, 10)]; // 기록이 없을 때 처음 보여 줄 세트

  // 화면을 연 날의 기록에 저장한다 (자정을 넘겨도 같은 운동으로 이어짐)
  late final String day = dayKey(_s.now());
  late final List<SetLog> prev = _s.previousSets(exercise, day);
  late final double? best = _s.bestBefore(exercise, day);
  late final List<_SetRow> rows = [
    for (final s in _s.setsOn(exercise, day) ?? [for (final p in prev.isEmpty ? firstPlan : prev) SetLog(p.kg, p.reps)]) _SetRow(s),
  ];
  Timer? timer;
  int restLeft = 0, restTotal = 90;
  bool restOn = false;

  @override
  void dispose() {
    timer?.cancel();
    for (final r in rows) {
      r.kg.dispose();
      r.reps.dispose();
    }
    super.dispose();
  }

  void toggle(int i) {
    final r = rows[i];
    if (!r.done && !r.log.valid) {
      _s.toast('무게와 횟수를 숫자로 입력해 주세요');
      return;
    }
    setState(() => r.done = !r.done);
    _save();
    if (r.done) {
      if (_isPr(r)) _s.toast('🎉 랫풀다운 신기록! ${r.log.kgText}kg');
      startRest(90);
    } else {
      skipRest();
    }
  }

  /// 지난 기록의 최고 무게를 넘겼는지 — 지난 기록이 없으면 비교할 수 없으므로 신기록이 아니다
  bool _isPr(_SetRow r) => r.done && best != null && r.log.kg > best!;

  void _edited(_SetRow r) {
    setState(() => r.done = r.log.done); // 값을 지우면 완료도 풀린다
    _save();
  }

  void _save() => _s.saveSets(exercise, day, [for (final r in rows) r.log]);

  void startRest(int sec) {
    timer?.cancel();
    setState(() {
      restTotal = sec;
      restLeft = sec;
      restOn = true;
    });
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => restLeft--);
      if (restLeft <= 0) {
        t.cancel();
        _s.toast('휴식 끝! 다음 세트 시작하세요 💪');
        Future.delayed(const Duration(milliseconds: 900), () {
          if (mounted) setState(() => restOn = false);
        });
      }
    });
  }

  void skipRest() {
    timer?.cancel();
    setState(() => restOn = false);
  }

  void addSet() {
    final last = rows.isNotEmpty ? rows.last.log.kg : 60.0;
    setState(() => rows.add(_SetRow(SetLog(last, 10))));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final mm = restLeft ~/ 60, ss = (restLeft % 60).toString().padLeft(2, '0');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('📋 운동 기록 · 자동 휴식 타이머', 'Workout Log', '세트를 체크하면 휴식 타이머가 자동으로 시작돼요. 이전 기록·PR도 함께 봐요.'),
      Box(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('랫풀다운 · Hammer Strength', style: F.inter(size: 14, w: FontWeight.w500))),
            Text(best == null ? '첫 기록' : '이전 최고 ${kgLabel(best!)}kg', style: F.inter(size: 9.5, color: C.goldBright)),
          ]),
          if (restOn)
            Box(
              margin: const EdgeInsets.only(top: 13),
              border: C.goldDim,
              gradient: softGold(.12),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Column(children: [
                Row(children: [
                  Text('휴식  ', style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
                  Expanded(child: Text('$mm:$ss', style: F.serif(size: 19, w: FontWeight.w600, color: C.goldBright, ls: .04))),
                  LineButton('건너뛰기', done: true, size: 9.5, onTap: skipRest),
                ]),
                const SizedBox(height: 10),
                Bar(restTotal == 0 ? 0.0 : restLeft / restTotal, height: 4),
              ]),
            ),
          const SizedBox(height: 15),
          _gridRow(
            [
              Text('SET', textAlign: TextAlign.center, style: F.inter(size: 8.5, color: C.textFaint, ls: .05)),
              Text('이전', style: F.inter(size: 8.5, color: C.textFaint, ls: .05)),
              Text('KG', textAlign: TextAlign.center, style: F.inter(size: 8.5, color: C.textFaint, ls: .05)),
              Text('회', textAlign: TextAlign.center, style: F.inter(size: 8.5, color: C.textFaint, ls: .05)),
              Text('✓', textAlign: TextAlign.center, style: F.inter(size: 8.5, color: C.textFaint)),
            ],
            pad: const EdgeInsets.only(bottom: 9),
          ),
          for (int i = 0; i < rows.length; i++)
            _gridRow([
              Text('${i + 1}', textAlign: TextAlign.center, style: F.serif(size: 14, w: FontWeight.w600, color: rows[i].done ? C.goldBright : C.textDim)),
              _isPr(rows[i]) ? Text('PR 갱신', style: F.inter(size: 10, color: C.goldBright)) : Text(i < prev.length ? prev[i].label : '–', style: F.inter(size: 10, color: C.textFaint)),
              _numField(rows[i], rows[i].kg),
              _numField(rows[i], rows[i].reps),
              Center(
                child: GestureDetector(
                  onTap: () => toggle(i),
                  child: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: rows[i].done ? C.gold : null, border: Border.all(color: rows[i].done ? C.gold : C.hairlineSoft)),
                    child: Text(rows[i].done ? '✓' : '○', style: F.inter(size: 13, color: rows[i].done ? C.ink : C.textFaint)),
                  ),
                ),
              ),
            ], pad: const EdgeInsets.symmetric(vertical: 9)),
          GestureDetector(
            onTap: addSet,
            child: Container(
              margin: const EdgeInsets.only(top: 13),
              padding: const EdgeInsets.all(11),
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: C.hairline)),
              child: Text('+ 세트 추가', style: F.inter(size: 11, color: C.goldBright)),
            ),
          ),
        ]),
      ),
    ]);
  }

  // grid-template-columns: 30px 1fr 58px 46px 34px
  Widget _gridRow(List<Widget> c, {required EdgeInsets pad}) => Container(
        padding: pad,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
        child: Row(children: [
          SizedBox(width: 30, child: c[0]),
          const SizedBox(width: 8),
          Expanded(child: c[1]),
          const SizedBox(width: 8),
          SizedBox(width: 58, child: c[2]),
          const SizedBox(width: 8),
          SizedBox(width: 46, child: c[3]),
          const SizedBox(width: 8),
          SizedBox(width: 34, child: c[4]),
        ]),
      );

  Widget _numField(_SetRow r, TextEditingController c) => TextField(
        controller: c,
        onChanged: (_) => _edited(r),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        style: F.serif(size: 14, w: FontWeight.w600, color: r.done ? C.textDim : C.ivory),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: r.done ? Colors.transparent : C.hairlineSoft)),
          focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
        ),
      );
}
