import 'package:flutter/material.dart';
import '../../data/program_progress.dart';
import '../../data/routine.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/// 적용 중인 프로그램 카드의 진행 문구 — 운동 기록으로 계산 (F-HOME-18)
String _progressText(ProgramProgress st) {
  final total = switch (st.targetDays) {
    final t? => st.doneDays >= t ? '완주! $t일 모두 채웠어요' : '진행률 ${(st.doneDays * 100 / t).floor()}% · ${st.doneDays}/$t일',
    null => '지금까지 ${st.doneDays}일 운동',
  };
  final over = st.targetDays != null && st.week > st.targetDays! ~/ st.perWeek;
  return over ? '$total\n기간이 끝났어요' : '이번 주 ${st.weekDays}/${st.perWeek}회\n$total';
}

/* ================= 운동 프로그램 (적용하면 홈 맞춤 루틴이 따라감, F-HOME-18) ================= */
class ProgramsSection extends StatelessWidget {
  const ProgramsSection({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    Color lc(String level) => switch (level) { '중급' => C.cMid, '중상급' => C.cHigh, _ => C.cLow };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('🗂️ 운동 프로그램', 'Programs', '적용하면 위의 맞춤 루틴이 그 프로그램을 따라요. 시작한 날이 1일차예요.'),
      SizedBox(
        height: MediaQuery.textScalerOf(context).scale(200), // 글자를 키우면 카드도 같이 (진행률 줄이 들어가도 넘치지 않게)
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: programs.length,
          itemBuilder: (_, i) {
            final p = programs[i];
            final on = _s.program == p.id;
            final st = on ? _s.programStatus : null;
            final week = st?.week ?? 0;
            return Box(
              width: 176,
              margin: const EdgeInsets.only(right: 11),
              border: on ? C.goldDim : C.hairlineSoft,
              gradient: on ? softGold(.08) : null,
              padding: const EdgeInsets.fromLTRB(15, 15, 15, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Tag(p.level, color: lc(p.level), border: lc(p.level).op(.4), size: 8.5),
                  const Spacer(),
                  if (on) Text('적용 중 · $week주차', style: F.inter(size: 9, color: C.goldBright)),
                ]),
                const SizedBox(height: 11),
                Text(p.name, style: F.inter(size: 14, w: FontWeight.w500)),
                const SizedBox(height: 5),
                Text(p.schedule, style: F.inter(size: 10, color: C.goldBright)),
                const SizedBox(height: 8),
                Expanded(
                  child: st == null
                      ? Text(p.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300, h: 1.5))
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (programRatio(st) case final r?) ...[Bar(r), const SizedBox(height: 7)],
                          Expanded(child: Text(_progressText(st), style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300, h: 1.5))),
                        ]),
                ),
                LineButton(on ? '적용 해제' : '적용하기', expand: true, done: on, size: 10.5, padding: const EdgeInsets.all(9), onTap: () {
                  if (on) {
                    _s.clearProgram();
                    _s.toast('프로그램을 해제했어요 · 온보딩 답으로 루틴을 만들어요');
                  } else {
                    _s.applyProgram(p.id);
                    _s.toast('"${p.name}"을(를) 적용했어요 · 오늘이 1일차예요');
                  }
                }),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}
