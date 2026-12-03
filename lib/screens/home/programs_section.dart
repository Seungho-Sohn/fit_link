import 'package:flutter/material.dart';
import '../../data/routine.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 운동 프로그램 (적용하면 홈 맞춤 루틴이 따라감, F-HOME-18) ================= */
class ProgramsSection extends StatelessWidget {
  const ProgramsSection({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build());

  Widget _build() {
    Color lc(String level) => switch (level) { '중급' => C.cMid, '중상급' => C.cHigh, _ => C.cLow };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('🗂️ 운동 프로그램', 'Programs', '적용하면 위의 맞춤 루틴이 그 프로그램을 따라요. 시작한 날이 1일차예요.'),
      SizedBox(
        height: 200,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: programs.length,
          itemBuilder: (_, i) {
            final p = programs[i];
            final on = _s.program == p.id;
            final week = on ? programWeek(DateTime.parse(_s.programStart!), _s.now()) : 0;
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
                Expanded(child: Text(p.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300, h: 1.5))),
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
