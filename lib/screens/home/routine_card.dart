import 'package:flutter/material.dart';
import '../../data/equipment.dart';
import '../../data/gym_pick.dart';
import '../../data/mock_data.dart';
import '../../data/routine.dart';
import '../../services/location.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 맞춤 루틴 (온보딩 답 → 규칙) ================= */
class RoutineCard extends StatefulWidget {
  final MyLocation loc;
  const RoutineCard({super.key, required this.loc});
  @override
  State<RoutineCard> createState() => _RoutineCardState();
}

class _RoutineCardState extends State<RoutineCard> {
  int? picked; // 직접 고른 날 (null이면 오늘 차례)

  void _edit() => showGoldSheet<void>(
        context,
        title: '맞춤 루틴 설정',
        body: (ctx, setS) {
          Widget group(String title, List<String> names, int? on, ValueChanged<int> pick) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: F.inter(size: 11, color: C.textDim)),
                const SizedBox(height: 8),
                Wrap(runSpacing: 8, children: [
                  for (final (i, n) in names.indexed)
                    TapArea(
                      label: n,
                      selected: i == on,
                      minSize: 36,
                      onTap: () {
                        pick(i);
                        setS(() {});
                        if (mounted) setState(() => picked = null);
                      },
                      child: IgnorePointer(child: SelChip(n, on: i == on, onTap: () {})),
                    ),
                ]),
                const SizedBox(height: 18),
              ]);
          final p = programById(_s.program);
          return SizedBox(
            width: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p != null) ...[
                Text('지금은 "${p.name}" 프로그램을 따라요. 빈도·관심 운동은 프로그램을 해제하면 반영돼요.', style: F.inter(size: 10.5, color: C.goldBright, h: 1.5)),
                const SizedBox(height: 8),
                LineButton('프로그램 해제', size: 10.5, onTap: () {
                  _s.clearProgram();
                  setS(() {});
                  if (mounted) setState(() => picked = null);
                  _s.toast('프로그램을 해제했어요 · 온보딩 답으로 루틴을 만들어요');
                }),
                const SizedBox(height: 18),
              ],
              group('목표', goalNames, goalNames.indexOf(_s.goal), (i) => _s.setProfile(goalIdx: i)),
              group('운동 빈도', [for (final o in obSteps[1].opts) o.title], _s.freq, (i) => _s.setProfile(freq: i)),
              group('관심 운동', [for (final o in obSteps[2].opts) o.title], _s.interest, (i) => _s.setProfile(interest: i)),
            ]),
          );
        },
        foot: (ctx, _) => GoldButton('완료', onTap: () => Navigator.pop(ctx)),
      );

  /// '주 3회 · 2주차 / 8주' — 기간을 넘기면 완료 안내
  String _programLine(Program p) {
    final w = programWeek(DateTime.parse(_s.programStart!), _s.now());
    final when = p.weeks == null ? '$w주차' : (w > p.weeks! ? '${p.weeks}주 완료 — 다른 프로그램을 골라 보세요' : '$w주차 / ${p.weeks}주');
    return '${p.schedule.split(' · ').first} · $when';
  }

  /// 오늘 기구 운동이 모두 되는, 갈 수 있는 가장 가까운 헬스장
  String? _gymLine(RoutineDay day) {
    final plan = day.machines;
    if (plan.isEmpty) return null;
    final ok = {
      for (final m in routineGyms(plan, from: _s.gymsForMe, gear: _s.gymGearNow))
        if (m.missing.isEmpty) m.gym.name,
    };
    final near = pickGyms(GymSort.near, here: widget.loc.pos, at: _s.now(), from: _s.gymsForMe, gear: _s.gymGearNow).where((p) => ok.contains(p.gym.name)).firstOrNull;
    if (near == null) return '기구 운동이 모두 되는 헬스장을 찾지 못했어요';
    final status = near.status == OpenStatus.open ? '' : ' · ${near.status.label}';
    return '기구 운동 ${plan.length}개가 모두 되는 곳: ${near.gym.name}(${distanceLabel(widget.loc.pos, near.gym.pos)})$status';
  }

  // 프로그램 적용·해제는 다른 섹션에서 일어나므로 AppState를 직접 듣는다
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build());

  Widget _build() {
    final plan = _s.routine;
    final program = programById(_s.program);
    final today = plan.dayIndex(_s.now());
    final i = (picked ?? today).clamp(0, plan.days.length - 1);
    final day = plan.days[i];
    final answered = _s.freq != null && _s.interest != null;
    final gymLine = _gymLine(day);

    return Container(
      margin: const EdgeInsets.only(top: 20),
      decoration: BoxDecoration(border: Border.all(color: C.hairlineSoft)),
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 13),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(program == null ? '맞춤 루틴 · ${plan.split}' : '프로그램 · ${plan.split}', style: F.inter(size: 9, color: C.gold, ls: .14))),
              TapArea(onTap: _edit, label: '루틴 설정 바꾸기', minSize: 36, alignment: Alignment.centerRight, child: Text('설정 바꾸기', style: F.inter(size: 10, color: C.goldBright))),
            ]),
            Text('${i == today ? '오늘의 ' : ''}${day.title} 루틴', style: F.inter(size: 15, w: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('${program == null ? routineBasis(goal: _s.goal, freq: _s.freq, interest: _s.interest) : _programLine(program)} · 약 ${day.minutes}분', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300, h: 1.5)),
            if (!answered && program == null)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text('아직 고르지 않은 답은 기본값이에요. "설정 바꾸기"에서 고르면 바로 바뀌어요.', style: F.inter(size: 9.5, color: C.goldBright, h: 1.5)),
              ),
            if (plan.days.length > 1) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final (n, d) in plan.days.indexed)
                    TapArea(
                      label: '${n + 1}일차 ${d.title}${n == today ? ', 오늘' : ''}',
                      selected: n == i,
                      minSize: 36,
                      onTap: () => setState(() => picked = n),
                      child: IgnorePointer(child: SelChip(d.title, on: n == i, onTap: () {})),
                    ),
                ]),
              ),
            ],
          ]),
        ),
        for (final (n, m) in day.moves.indexed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(border: n == day.moves.length - 1 ? null : const Border(bottom: BorderSide(color: C.hairlineSoft))),
            child: Row(children: [
              SizedBox(width: 20, child: Text('${n + 1}', style: F.serif(size: 14, color: C.gold))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name, style: F.inter(size: 12.5)),
                  const SizedBox(height: 2),
                  Text(m.detail, style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
                ]),
              ),
              Tag(m.part.label, color: C.goldBright, size: 9),
            ]),
          ),
        if (gymLine != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.hairlineSoft))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gymLine, style: F.inter(size: 10, color: C.textDim, h: 1.5)),
              TapArea(onTap: () => _s.go(AppPage.gear), label: '헬스장 찾기', minSize: 36, alignment: Alignment.centerLeft, child: Text('헬스장 찾기 ›', style: F.inter(size: 10.5, color: C.goldBright))),
            ]),
          ),
      ]),
    );
  }
}
