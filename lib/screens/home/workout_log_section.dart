import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/routine.dart';
import '../../data/workout.dart';
import '../../data/workout_stats.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 운동 기록 · 자동 휴식 타이머 ================= */
class WorkoutLogSection extends StatefulWidget {
  const WorkoutLogSection({super.key});
  @override
  State<WorkoutLogSection> createState() => _WorkoutLogSectionState();
}

class _WorkoutLogSectionState extends State<WorkoutLogSection> {
  // 화면을 연 날의 기록에 저장한다 (자정을 넘겨도 같은 운동으로 이어짐)
  late final String day = dayKey(_s.now());
  // 종목을 바꿔도 휴식 시간은 이어진다
  Timer? timer;
  int restLeft = 0, restTotal = 90;
  bool restOn = false;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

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

  void _select(String id) {
    _s.selectLogExercise(id);
    setState(() {});
  }

  /// 바로 고르는 종목: 지금 종목 · 오늘 루틴 · 오늘 이미 기록한 종목
  List<LogExercise> get _quick {
    final plan = _s.routine;
    final ids = <String>{
      _s.logExercise,
      for (final m in plan.days[plan.dayIndex(_s.now())].moves) ?m.id,
      for (final e in allLogExercises)
        if (_s.doneSets(e.id, day) > 0) e.id,
    };
    return [for (final id in ids) if (isLogExercise(id)) logExerciseById(id)];
  }

  String _label(LogExercise e) {
    final n = _s.doneSets(e.id, day);
    return n == 0 ? e.name : '${e.name} · $n세트';
  }

  Widget _chip(LogExercise e, VoidCallback onTap) {
    final n = _s.doneSets(e.id, day);
    return TapArea(
      label: n == 0 ? e.name : '${e.name}, 오늘 $n세트 완료',
      selected: e.id == _s.logExercise,
      minSize: 36,
      onTap: onTap,
      child: IgnorePointer(child: SelChip(_label(e), on: e.id == _s.logExercise, onTap: () {})),
    );
  }

  void _pickExercise() => showGoldSheet<void>(
        context,
        title: '종목 고르기',
        body: (ctx, setS) {
          Widget group(String title, List<LogExercise> list) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: F.inter(size: 11, color: C.textDim)),
                const SizedBox(height: 6),
                Wrap(runSpacing: 4, children: [
                  for (final e in list)
                    _chip(e, () {
                      _select(e.id);
                      Navigator.pop(ctx);
                    }),
                ]),
                const SizedBox(height: 14),
              ]);
          List<Widget> groups(String kind, bool bodyweight) {
            final list = logExercises.where((e) => e.bodyweight == bodyweight && !e.cardio).toList();
            return [
              for (final part in {for (final e in list) e.part}) group('$kind · $part', [for (final e in list) if (e.part == part) e]),
            ];
          }

          return SizedBox(
            width: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('내가 만든 종목', style: F.inter(size: 11, color: C.textDim)),
              const SizedBox(height: 6),
              Wrap(runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final e in customLogExercises) ...[
                  _chip(e, () {
                    _select(e.id);
                    Navigator.pop(ctx);
                  }),
                  TapArea(
                    label: '${e.name} 지우기',
                    minSize: 32,
                    onTap: () {
                      if (_s.removeCustomExercise(e.id)) {
                        _s.toast('"${e.name}"을(를) 지웠어요');
                        setS(() {});
                        setState(() {});
                      } else {
                        _s.toast('기록이 있는 종목은 지울 수 없어요');
                      }
                    },
                    child: Text('×', style: F.inter(size: 14, color: C.textFaint)),
                  ),
                  const SizedBox(width: 6),
                ],
                TapArea(
                  label: '종목 직접 만들기',
                  minSize: 36,
                  onTap: () {
                    Navigator.pop(ctx);
                    _createExercise();
                  },
                  child: IgnorePointer(child: SelChip('＋ 직접 만들기', on: false, onTap: () {})),
                ),
              ]),
              const SizedBox(height: 14),
              ...groups('웨이트', false),
              ...groups('맨몸', true),
              group(cardioPart, [for (final e in logExercises) if (e.cardio) e]),
            ]),
          );
        },
      );

  /// 목록에 없는 운동을 직접 만든다 (이름 · 부위 · 맨몸 여부)
  void _createExercise() {
    final name = TextEditingController();
    var part = customParts.first;
    var mode = 0; // 0 무게 × 횟수 · 1 횟수만 · 2 시간·거리(유산소)
    String? error;
    showGoldSheet<void>(
      context,
      title: '종목 직접 만들기',
      disposables: [name],
      body: (ctx, setS) => SizedBox(
        width: double.infinity,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('이름', style: F.inter(size: 11, color: C.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: name,
            maxLength: customNameMax,
            style: F.inter(size: 13),
            onChanged: (_) => setS(() => error = null),
            decoration: InputDecoration(
              hintText: '예: 케이블 크런치',
              hintStyle: F.inter(size: 12, color: C.textFaint),
              errorText: error,
              isDense: true,
              enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
              focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
            ),
          ),
          const SizedBox(height: 10),
          Text('기록 방식', style: F.inter(size: 11, color: C.textDim)),
          const SizedBox(height: 6),
          Wrap(runSpacing: 4, children: [
            for (final (m, label) in [(0, '무게 × 횟수'), (1, '횟수만 (맨몸)'), (2, '시간 · 거리 (유산소)')])
              TapArea(
                label: label,
                selected: mode == m,
                minSize: 36,
                onTap: () => setS(() => mode = m),
                child: IgnorePointer(child: SelChip(label, on: mode == m, onTap: () {})),
              ),
          ]),
          const SizedBox(height: 14),
          Text('부위', style: F.inter(size: 11, color: C.textDim)),
          const SizedBox(height: 6),
          if (mode == 2)
            Text('유산소 — 근육 밸런스에는 세지 않아요', style: F.inter(size: 10.5, color: C.textFaint))
          else
            Wrap(runSpacing: 4, children: [
              for (final p in customParts)
                TapArea(
                  label: '부위 $p',
                  selected: p == part,
                  minSize: 36,
                  onTap: () => setS(() => part = p),
                  child: IgnorePointer(child: SelChip(p, on: p == part, onTap: () {})),
                ),
            ]),
        ]),
      ),
      foot: (ctx, setS) => GoldButton('만들고 기록하기', onTap: () {
        final err = customNameError(name.text);
        if (err != null) {
          setS(() => error = err);
          return;
        }
        final e = _s.addCustomExercise(name.text, part, bodyweight: mode == 1, cardio: mode == 2);
        Navigator.pop(ctx);
        if (e != null) {
          setState(() {});
          _s.toast('"${e.name}"을(를) 만들었어요');
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mm = restLeft ~/ 60, ss = (restLeft % 60).toString().padLeft(2, '0');
    final exercise = logExerciseById(_s.logExercise);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('📋 운동 기록 · 자동 휴식 타이머', 'Workout Log', '세트를 체크하면 휴식 타이머가 자동으로 시작돼요. 이전 기록·PR도 함께 봐요.'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          TapArea(
            label: '다른 종목 고르기',
            minSize: 36,
            onTap: _pickExercise,
            child: IgnorePointer(child: SelChip('＋ 다른 종목', on: false, onTap: () {})),
          ),
          for (final e in _quick) _chip(e, () => _select(e.id)),
        ]),
      ),
      const SizedBox(height: 8),
      Box(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (restOn)
            Box(
              margin: const EdgeInsets.only(bottom: 13),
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
          _SetTable(
            key: ValueKey(exercise.id),
            exercise: exercise,
            day: day,
            onDone: () {
              if (!exercise.cardio) startRest(90); // 유산소는 휴식 타이머 없이
            },
            onUndone: skipRest,
            onChanged: () => setState(() {}), // 위쪽 칩의 완료 세트 수
          ),
        ]),
      ),
    ]);
  }
}

class _SetRow {
  final TextEditingController kg, reps;
  bool done;
  _SetRow(SetLog s)
      : kg = TextEditingController(text: s.kgText),
        reps = TextEditingController(text: s.repsText),
        done = s.done;
}

/// 종목 하나의 오늘 세트 표
class _SetTable extends StatefulWidget {
  final LogExercise exercise;
  final String day;
  final VoidCallback onDone, onUndone, onChanged;
  const _SetTable({super.key, required this.exercise, required this.day, required this.onDone, required this.onUndone, required this.onChanged});
  @override
  State<_SetTable> createState() => _SetTableState();
}

class _SetTableState extends State<_SetTable> {
  LogExercise get ex => widget.exercise;
  late final List<SetLog> prev = _s.previousSets(ex.id, widget.day);
  late final double? bestKg = ex.bodyweight || ex.cardio ? null : _s.bestBefore(ex.id, widget.day);
  late final int? bestReps = ex.bodyweight ? _s.bestRepsBefore(ex.id, widget.day) : null;
  bool get _cardio => ex.cardio;
  bool get _needKg => !ex.bodyweight && !ex.cardio; // 유산소 거리는 적지 않아도 된다
  late final List<_SetRow> rows = [for (final s in _s.setsOn(ex.id, widget.day) ?? _start()) _SetRow(s)];

  /// 오늘 기록이 없을 때 처음 보여 줄 세트: 지난 기록, 없으면 목표에 맞는 세트·횟수 (무게는 비워 둔다)
  List<SetLog> _start() {
    if (prev.isNotEmpty) return [for (final p in prev) SetLog(p.kg, p.reps)];
    if (_cardio) return const [SetLog(0, 0)];
    final (sets, reps) = setsAndReps(_s.goal, _s.freq);
    return List.filled(sets, SetLog(0, reps));
  }

  SetLog _log(_SetRow r) => SetLog.parse(ex.bodyweight ? '' : r.kg.text, r.reps.text, done: r.done, needKg: _needKg);

  @override
  void dispose() {
    for (final r in rows) {
      r.kg.dispose();
      r.reps.dispose();
    }
    super.dispose();
  }

  void toggle(_SetRow r) {
    if (!r.done && !_log(r).filled(needKg: _needKg)) {
      _s.toast(_cardio ? '운동한 시간(분)을 숫자로 입력해 주세요' : ex.bodyweight ? '횟수를 숫자로 입력해 주세요' : '무게와 횟수를 숫자로 입력해 주세요');
      return;
    }
    setState(() => r.done = !r.done);
    _save();
    if (r.done) {
      final log = _log(r);
      if (_isPr(r)) _s.toast('🎉 ${ex.name} 신기록! ${ex.bodyweight ? '${log.reps}회' : '${log.kgText}kg'}');
      widget.onDone();
    } else {
      widget.onUndone();
    }
  }

  /// 지난 기록의 최고 무게(맨몸은 횟수)를 넘겼는지 — 지난 기록이 없으면 비교할 수 없으므로 신기록이 아니다
  bool _isPr(_SetRow r) {
    if (!r.done) return false;
    final log = _log(r);
    return ex.bodyweight ? bestReps != null && log.reps > bestReps! : bestKg != null && log.kg > bestKg!;
  }

  void _edited(_SetRow r) {
    setState(() => r.done = _log(r).done); // 값을 지우면 완료도 풀린다
    _save();
  }

  void _save() {
    _s.saveSets(ex.id, widget.day, [for (final r in rows) _log(r)]);
    widget.onChanged();
  }

  void addSet() {
    final last = rows.isEmpty ? SetLog(0, _cardio ? 0 : setsAndReps(_s.goal, _s.freq).$2) : _log(rows.last);
    setState(() => rows.add(_SetRow(SetLog(last.kg, last.reps))));
    _save();
  }

  String get _best {
    if (_cardio) return '이번 주 유산소 ${cardioTotalLabel(cardioWeek(_s.workoutLog, _s.now()))}';
    if (ex.bodyweight) return bestReps == null ? '첫 기록' : '이전 최고 $bestReps회';
    return bestKg == null ? '첫 기록' : '이전 최고 ${kgLabel(bestKg!)}kg';
  }

  @override
  Widget build(BuildContext context) {
    Text head(String t, {TextAlign align = TextAlign.center}) => Text(t, textAlign: align, style: F.inter(size: 8.5, color: C.textFaint, ls: .05));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${ex.name} · ${ex.part}', style: F.inter(size: 14, w: FontWeight.w500))),
        const SizedBox(width: 8),
        Text(_best, style: F.inter(size: 9.5, color: C.goldBright)),
      ]),
      const SizedBox(height: 15),
      _gridRow([head(_cardio ? '회차' : 'SET'), head('이전', align: TextAlign.left), if (!ex.bodyweight) head(_cardio ? 'KM' : 'KG'), head(_cardio ? '분' : '회'), head('✓')], pad: const EdgeInsets.only(bottom: 9)),
      for (final (i, r) in rows.indexed)
        _gridRow([
          Text('${i + 1}', textAlign: TextAlign.center, style: F.serif(size: 14, w: FontWeight.w600, color: r.done ? C.goldBright : C.textDim)),
          _isPr(r) ? Text('PR 갱신', style: F.inter(size: 10, color: C.goldBright)) : Text(i < prev.length ? (_cardio ? cardioLabel(prev[i]) : prev[i].label) : '–', style: F.inter(size: 10, color: C.textFaint)),
          if (!ex.bodyweight) _numField(r, r.kg, _cardio ? '${i + 1}회차 거리(km)' : '${i + 1}세트 무게'),
          _numField(r, r.reps, _cardio ? '${i + 1}회차 시간(분)' : '${i + 1}세트 횟수'),
          TapArea(
            label: _cardio ? '${i + 1}회차 완료' : '${i + 1}세트 완료',
            selected: r.done,
            minSize: 34,
            onTap: () => toggle(r),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: r.done ? C.gold : null, border: Border.all(color: r.done ? C.gold : C.hairlineSoft)),
              child: Text(r.done ? '✓' : '○', style: F.inter(size: 13, color: r.done ? C.ink : C.textFaint)),
            ),
          ),
        ], pad: const EdgeInsets.symmetric(vertical: 7)),
      GestureDetector(
        onTap: addSet,
        child: Container(
          margin: const EdgeInsets.only(top: 13),
          padding: const EdgeInsets.all(11),
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: C.hairline)),
          child: Text(_cardio ? '+ 한 번 더 기록' : '+ 세트 추가', style: F.inter(size: 11, color: C.goldBright)),
        ),
      ),
    ]);
  }

  // grid-template-columns: 30px 1fr (58px) 46px 34px — 맨몸 운동은 KG 칸이 없다
  Widget _gridRow(List<Widget> c, {required EdgeInsets pad}) {
    final widths = ex.bodyweight ? const [30.0, null, 58.0, 34.0] : const [30.0, null, 58.0, 46.0, 34.0];
    return Container(
      padding: pad,
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
      child: Row(children: [
        for (final (i, w) in widths.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          w == null ? Expanded(child: c[i]) : SizedBox(width: w, child: c[i]),
        ],
      ]),
    );
  }

  Widget _numField(_SetRow r, TextEditingController c, String label) => Semantics(
        label: label,
        child: TextField(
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
        ),
      );
}
