import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../data/workout.dart';
import '../../data/workout_stats.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

const _barGradient = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.goldBright, C.goldDim]);

/* ================= 이번 주 운동 막대 (완료한 세트 수) ================= */
class WeekBars extends StatelessWidget {
  const WeekBars({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build());

  Widget _build() {
    const names = ['월', '화', '수', '목', '금', '토', '일'];
    final now = _s.now();
    final week = weekTotals(_s.workoutLog, weekStart(now));
    final top = week.fold(0, (m, d) => d.sets > m ? d.sets : m);
    final active = week.where((d) => d.sets > 0).length;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('이번 주 운동', style: F.inter(size: 12, w: FontWeight.w500))),
          Text('$active / 7일', style: F.inter(size: 10, color: C.textFaint)),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 78,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, d) in week.indexed)
              Expanded(
                child: Semantics(
                  label: '${names[i]}요일 ${d.sets}세트',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: d.sets == 0 ? .06 : (.15 + .85 * d.sets / top),
                            child: Container(decoration: BoxDecoration(color: d.sets == 0 ? C.goldA(.15) : null, gradient: d.sets == 0 ? null : _barGradient)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(names[i], style: F.inter(size: 8.5, color: i == now.weekday - 1 ? C.goldBright : C.textFaint)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        if (active == 0)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Text('이번 주 기록이 아직 없어요. 위에서 세트를 체크하면 여기에 쌓여요.', style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
          ),
      ]),
    );
  }
}

/* ================= 내 운동 기록 (볼륨 · 최고 기록) ================= */
class ProgressSection extends StatelessWidget {
  const ProgressSection({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build());

  Widget _best(Best b) {
    final unit = b.exercise.bodyweight ? '회' : 'kg';
    final note = b.gain == null ? '첫 기록' : '▲ ${kgLabel(b.gain!)}$unit';
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4.5),
        padding: const EdgeInsets.fromLTRB(8, 13, 8, 12),
        decoration: BoxDecoration(border: Border.all(color: b.fresh ? C.goldDim : C.hairlineSoft), gradient: b.fresh ? softGold(.10) : null),
        child: Stack(clipBehavior: Clip.none, children: [
          Center(
            child: Column(children: [
              Text(b.exercise.name, textAlign: TextAlign.center, style: F.inter(size: 10, color: C.textDim, h: 1.3)),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: kgLabel(b.value), style: F.serif(size: 21, w: FontWeight.w600)),
                  TextSpan(text: unit, style: F.inter(size: 9.5, color: C.textDim)),
                ])),
              ),
              const SizedBox(height: 5),
              Text(note, style: F.inter(size: 9, color: b.gain == null ? C.textFaint : C.cLow, w: FontWeight.w500)),
            ]),
          ),
          if (b.fresh)
            Positioned(top: -13, right: -8, child: Container(color: C.gold, padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), child: Text('PR', style: F.inter(size: 7, w: FontWeight.w700, color: C.ink)))),
        ]),
      ),
    );
  }

  Widget _build() {
    final now = _s.now(), log = _s.workoutLog;
    final vols = weeklyVolumes(log, now);
    final top = vols.fold(0.0, (m, v) => v > m ? v : m);
    final change = volumeChange(log, now);
    final bests = bestRecords(log, now).take(3).toList();
    final total = totalRecords(log);
    final up = change != null && change >= 0;
    final cardio = cardioWeek(log, now);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('📈 내 운동 기록', 'My Progress', '내가 체크한 세트로 계산한 볼륨과 최고 기록이에요.'),
      Box(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('이번 주 총 볼륨 (무게 × 횟수)', style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: comma(vols.last.round()), style: F.gnum(size: 27)),
                  TextSpan(text: ' kg', style: F.inter(size: 11, color: C.textDim)),
                ])),
              ]),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  if (change != null)
                    TextSpan(text: '${up ? '▲' : '▼'} ${change.abs().toStringAsFixed(1)}% ', style: F.inter(size: 10.5, color: up ? C.cLow : C.cHigh, w: FontWeight.w500)),
                  TextSpan(text: change == null ? '지난주 같은 기간 기록 없음' : '지난주 같은 요일까지 대비', style: F.inter(size: 10.5, color: C.textFaint, w: FontWeight.w300)),
                ]),
                textAlign: TextAlign.right,
              ),
            ),
          ]),
          const SizedBox(height: 15),
          Semantics(
            label: '최근 8주 볼륨: ${vols.map((v) => '${comma(v.round())}kg').join(', ')}',
            excludeSemantics: true,
            child: SizedBox(
              height: 50,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final (i, v) in vols.indexed)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      height: v == 0 ? 2 : 4 + 46 * v / top,
                      decoration: BoxDecoration(color: i == vols.length - 1 && v > 0 ? null : C.goldA(.16), gradient: i == vols.length - 1 && v > 0 ? _barGradient : null),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Text('7주전', style: F.inter(size: 8, color: C.textFaint)),
            const Spacer(),
            Text('이번주', style: F.inter(size: 8, color: C.textFaint)),
          ]),
          if (cardio.minutes > 0) ...[
            const SizedBox(height: 12),
            Row(children: [
              Text('🏃 이번 주 유산소', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
              const Spacer(),
              Text(cardioTotalLabel(cardio), style: F.inter(size: 11.5, color: C.goldBright, w: FontWeight.w500)),
            ]),
          ],
        ]),
      ),
      if (bests.isEmpty)
        Box(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Text('운동 기록에서 세트를 체크하면 종목별 최고 기록이 여기에 보여요.', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300, h: 1.5)),
        )
      else ...[
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final b in bests) _best(b)])),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 4.5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: const BoxDecoration(border: Border(left: BorderSide(color: C.hairlineSoft), right: BorderSide(color: C.hairlineSoft), bottom: BorderSide(color: C.hairlineSoft))),
          child: Row(children: [
            Expanded(child: Text('지금까지 기록', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300))),
            Text.rich(TextSpan(children: [
              TextSpan(text: '${total.days}', style: F.gnum(size: 15)),
              TextSpan(text: ' 일 · ', style: F.inter(size: 11)),
              TextSpan(text: comma(total.sets), style: F.gnum(size: 15)),
              TextSpan(text: ' 세트', style: F.inter(size: 11)),
            ])),
          ]),
        ),
      ],
    ]);
  }
}
