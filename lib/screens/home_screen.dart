import 'package:flutter/material.dart';
import '../data/challenge.dart';
import '../data/gym_pick.dart';
import '../data/mock_data.dart' show comma;
import '../data/workout_stats.dart';
import '../services/location.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home/sections.dart';

class HomeScreen extends StatefulWidget {
  /// 거리 기준 위치 (테스트에서 바꿔 끼움). 권한을 새로 묻지 않는다.
  final Future<MyLocation> Function() locate;
  const HomeScreen({super.key, this.locate = locationIfAllowed});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  GymSort sort = GymSort.near;
  MyLocation loc = (pos: gangnamStation, real: false);
  final Set<int> mateSent = {};
  final _scroll = ScrollController();
  final _challengeKey = GlobalKey();

  AppState get s => AppState.I;

  @override
  void initState() {
    super.initState();
    widget.locate().then((l) {
      if (mounted) setState(() => loc = l);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 바로가기 "챌린지" — 아래쪽 리워드 챌린지 카드까지 내려간다 (2.20.1).
  /// 목록은 보이는 부분만 만들어지므로, 카드가 만들어질 때까지 한 화면씩 내린 뒤 맞춘다.
  Future<void> _showChallenge() async {
    for (var i = 0; i < 30 && _challengeKey.currentContext == null && _scroll.hasClients; i++) {
      final p = _scroll.position;
      if (p.pixels >= p.maxScrollExtent) break;
      _scroll.jumpTo((p.pixels + p.viewportDimension * .8).clamp(0.0, p.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final c = _challengeKey.currentContext;
    if (c != null && c.mounted) await Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    // 2026-12-11 홈 리디자인 확정안: 인사 → 기구 찾기 메인 카드 → 바로가기 2×2 → 오늘 기록 3칸 → 헬스장 → (기존 섹션들)
    return ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      _greeting(),
      const NoticeCard(),
      _heroScan(),
      _secHead('바로가기'),
      _shortcuts(),
      _secHead('오늘 기록'),
      _todayStats(),
      ..._gymPicks(),
      ..._mates(),
      KeyedSubtree(key: _challengeKey, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _rewardChallenge())),
      const ReminderCard(),
      const NewsSection(),
      RoutineCard(loc: loc),
      WorkoutLogSection(), // const가 아니어야 루틴 설정을 바꿀 때 종목 목록도 다시 그린다
      const WeekBars(),
      const ProgressSection(),
      const BodySection(),
      const StrengthTools(),
      const TrainerSection(),
      const MuscleMap(),
      const ProgramsSection(),
      const WatchSection(),
    ]);
  }

  static TextStyle _pre(double size, {FontWeight w = FontWeight.w400, Color color = C.ivory, double? h}) =>
      TextStyle(fontFamily: 'Pretendard', fontSize: size, fontWeight: w, color: color, height: h);

  /// 섹션 제목 (Pretendard 16 굵게) + 오른쪽 금색 링크
  Widget _secHead(String t, {String? more, VoidCallback? onMore}) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(t, style: _pre(16, w: FontWeight.w700))),
          if (more != null)
            TapArea(onTap: onMore, label: more, minSize: 36, alignment: Alignment.centerRight, child: Text(more, style: _pre(13, w: FontWeight.w500, color: C.goldBright))),
        ]),
      );

  /// 인사 + 연속 기록 칩
  Widget _greeting() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('좋은 아침이에요', style: _pre(14, color: const Color(0xFFBDB094))),
              const SizedBox(height: 4),
              Text('회원님', style: F.kr(size: 26, h: 1.2)),
            ]),
          ),
          _streakBadge(),
        ]),
      );

  /// 운동한 주가 몇 주 이어졌는지 (저장된 운동 기록으로 계산)
  Widget _streakBadge() {
    final n = streakWeeks(s.workoutLog, s.now());
    return Semantics(
      container: true,
      label: n == 0 ? '연속 운동 기록 없음' : '$n주 연속 운동',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(border: Border.all(color: C.goldDim), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.local_fire_department_outlined, size: 16, color: C.goldBright),
          const SizedBox(width: 6),
          Text('$n주 연속', style: _pre(13, w: FontWeight.w600, color: C.goldBright)),
        ]),
      ),
    );
  }

  /// 시그니처 — 기구 사진으로 헬스장 찾기 (메인 카드)
  Widget _heroScan() {
    Widget arr() => const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('→', style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: C.goldDim)));
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.gold),
        gradient: const RadialGradient(center: Alignment(.7, -1), radius: 1.2, colors: [Color(0xFF483D21), Color(0xFF17150F)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('GYMFIND SIGNATURE', maxLines: 1, style: F.serif(size: 13, w: FontWeight.w600, color: C.goldBright, ls: .2)),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(style: F.kr(size: 21, h: 1.4), children: const [
            TextSpan(text: '기구 사진 '),
            TextSpan(text: '한 장', style: TextStyle(color: C.goldBright)),
            TextSpan(text: '으로\n'),
            TextSpan(text: '같은 기구', style: TextStyle(color: C.goldBright)),
            TextSpan(text: ' 있는 헬스장 찾기'),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Text('촬영', style: _pre(13, w: FontWeight.w500, color: const Color(0xFFBDB094))),
          arr(),
          Text('AI 매칭', style: _pre(13, w: FontWeight.w500, color: const Color(0xFFBDB094))),
          arr(),
          Flexible(child: Text('가까운 헬스장', maxLines: 1, overflow: TextOverflow.ellipsis, style: _pre(13, w: FontWeight.w500, color: const Color(0xFFBDB094)))),
        ]),
        const SizedBox(height: 18),
        Semantics(
          button: true,
          label: '기구 촬영하고 찾기',
          child: GestureDetector(
            onTap: () => s.go(AppPage.gear),
            child: Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: goldGradient),
              child: ExcludeSemantics(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.photo_camera_outlined, size: 22, color: Color(0xFF121110)),
                  const SizedBox(width: 8),
                  Text('기구 촬영하고 찾기', style: _pre(16, w: FontWeight.w700, color: const Color(0xFF121110))),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// 바로가기 2×2 — 오늘 할 운동으로 / AI 코치 / 식단 기록 / 챌린지
  Widget _shortcuts() {
    final t = s.mealTotalsToday;
    final g = s.nutrition;
    Widget tile(IconData ic, String title, String sub, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            label: '$title, $sub',
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 104),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF3A3222)), color: const Color(0xFF17150F)),
                child: ExcludeSemantics(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: C.goldA(.12)),
                      child: Icon(ic, size: 22, color: C.goldBright),
                    ),
                    const SizedBox(height: 12),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _pre(15, w: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _pre(12, color: C.textDim)),
                  ]),
                ),
              ),
            ),
          ),
        );
    return Column(children: [
      Row(children: [
        tile(Icons.fitness_center, '오늘 할 운동으로', '운동 고르면 헬스장 추천', s.goGearRoutine),
        const SizedBox(width: 10),
        tile(Icons.auto_awesome_outlined, 'AI 코치', '내 기록 보고 답해줘요', () => s.go(AppPage.coach)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        tile(Icons.restaurant, '식단 기록', '오늘 ${comma(t.kcal)} / ${comma(g.kcal)}kcal', () => s.go(AppPage.cal)),
        const SizedBox(width: 10),
        tile(Icons.emoji_events_outlined, '챌린지', s.challengeActive ? '참여 중 · 운동 기록으로 인증' : '$challengeDays일 챌린지 참가', _showChallenge),
      ]),
    ]);
  }

  /// 오늘 기록 3칸 — 완료한 운동 세트 / 섭취 kcal / 물(잔)
  Widget _todayStats() {
    final sets = dayTotal(s.workoutLog, s.now()).sets;
    final kcal = s.mealTotalsToday.kcal;
    Widget cell(String v, String l) => Expanded(
          child: Semantics(
            label: '$l $v',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
              child: Column(children: [
                Text(v, style: F.serif(size: 28, w: FontWeight.w600, color: C.goldBright, h: 1)),
                const SizedBox(height: 6),
                Text(l, style: _pre(12, w: FontWeight.w500, color: C.textDim)),
              ]),
            ),
          ),
        );
    const line = VerticalDivider(width: 1, thickness: 1, color: Color(0xFF2A2519));
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF3A3222)), color: const Color(0xFF17150F)),
      child: IntrinsicHeight(
        child: Row(children: [cell('$sets', '운동 세트'), line, cell(comma(kcal), '섭취 kcal'), line, cell('${s.waterToday}', '물 (잔)')]),
      ),
    );
  }

  /* ----- 오늘 가볼만한 헬스장 (영업 시간 · 거리 · 보유 기구) ----- */
  List<Widget> _gymPicks() {
    final list = pickGyms(sort, here: loc.pos, at: s.now(), from: s.gymsForMe, gear: s.gymGearNow);

    Widget sortBtn(GymSort key, IconData e, String l, String d) {
      final on = sort == key;
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: key == GymSort.near ? 8 : 0),
          child: TapArea(
            onTap: () => setState(() => sort = key),
            label: '$l, $d',
            selected: on,
            minSize: 0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
              decoration: BoxDecoration(border: Border.all(color: on ? C.gold : C.hairlineSoft), borderRadius: BorderRadius.circular(12), gradient: on ? softGold(.14) : null),
              child: Column(children: [
                Icon(e, size: 18, color: on ? C.goldBright : C.gold),
                const SizedBox(height: 4),
                Text(l, textAlign: TextAlign.center, style: F.inter(size: 11, w: FontWeight.w500, color: on ? C.ivory : C.textDim)),
                const SizedBox(height: 2),
                Text(d, textAlign: TextAlign.center, style: F.inter(size: 8.5, color: on ? C.goldBright : C.textFaint)),
              ]),
            ),
          ),
        ),
      );
    }

    return [
      Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text('오늘 가볼 만한 헬스장', style: _pre(16, w: FontWeight.w700))),
          Text(loc.real ? '내 위치 기준' : '강남역 기준', style: _pre(12, color: C.textDim)),
        ]),
      ),
      Text.rich(TextSpan(style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300), children: const [
        TextSpan(text: '지금 '),
        TextSpan(text: '영업 중인 곳', style: TextStyle(color: C.goldBright, fontWeight: FontWeight.w500)),
        TextSpan(text: '부터 거리와 보유 기구로 골랐어요.'),
      ])),
      if (s.myChains.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('내 이용권 · ${s.myChains.join(' · ')} 지점만', style: F.inter(size: 10.5, color: C.goldBright)),
        ),
      const SizedBox(height: 11),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        sortBtn(GymSort.near, Icons.location_on_outlined, '가까운 곳', '거리순'),
        sortBtn(GymSort.gear, Icons.fitness_center, '기구가 많은 곳', '등록된 기구순'),
      ]),
      const SizedBox(height: 14),
      for (int i = 0; i < list.length; i++) _gymCard(list[i], i == 0),
    ];
  }

  String _pickReason(GymPick p) {
    final what = sort == GymSort.near ? '가장 가까워요' : '등록된 기구가 ${p.gear.length}종으로 많아요';
    return switch (p.status) {
      OpenStatus.open => '지금 영업 중 · $what',
      OpenStatus.closingSoon => '곧 마감 · $what',
      OpenStatus.closed => '지금은 모두 영업 종료 · $what',
      OpenStatus.unknown => what,
    };
  }

  Widget _gymCard(GymPick p, bool pick) {
    final g = p.gym;
    final col = switch (p.status) {
      OpenStatus.open => C.cLow,
      OpenStatus.closingSoon => C.cMid,
      OpenStatus.closed => C.cHigh,
      OpenStatus.unknown => C.textDim,
    };
    return Box(
      onTap: () => s.go(AppPage.gear),
      margin: const EdgeInsets.only(bottom: 10),
      border: pick ? C.gold : C.hairlineSoft,
      gradient: pick ? softGold(.10) : null,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(g.name, style: F.inter(size: 14, w: FontWeight.w500))),
                if (pick) ...[
                  const SizedBox(width: 7),
                  Container(decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(4)), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: Text('PICK', style: F.serif(size: 10.5, w: FontWeight.w700, color: C.ink, ls: .1))),
                ],
              ]),
              const SizedBox(height: 4),
              Text('${distanceLabel(loc.pos, g.pos)} · ${g.area}평', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
              if (pick) Padding(padding: const EdgeInsets.only(top: 7), child: Text(_pickReason(p), style: F.inter(size: 10, color: C.goldBright))),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Tag(p.status.label, color: col, border: col.op(.45), size: 9),
            const SizedBox(height: 6),
            Text(g.hours, style: F.inter(size: 9.5, color: C.textDim)),
          ]),
        ]),
        const SizedBox(height: 11),
        Text(
          p.gear.isEmpty ? '등록된 기구 정보가 없어요' : '기구 ${p.gear.length}종 · ${gearCategoryLabels(p.gear).join(' · ')}',
          style: F.inter(size: 9.5, color: C.textFaint),
        ),
      ]),
    );
  }

  /* ----- 운동 메이트 ----- */
  List<Widget> _mates() {
    const mates = [
      (av: 'J', name: '지훈', info: '28 · 남', gym: '스틸핏 강남 · 주로 저녁 7시', goal: '근육량 증가', style: '3대 400+', freq: '주 5회', match: '94%', online: true),
      (av: 'S', name: '서연', info: '26 · 여', gym: '스틸핏 강남 · 주로 오전 10시', goal: '체지방 감량', style: '유산소', freq: '주 4회', match: '88%', online: true),
      (av: 'M', name: '민재', info: '31 · 남', gym: '코어짐24 역삼 · 주로 저녁 8시', goal: '체형 유지', style: '파워리프팅', freq: '주 3회', match: '82%', online: false),
    ];
    return [
      const ProgHead('🤝 운동 메이트', 'Workout Mate', '같은 헬스장 · 비슷한 목표 · 운동 시간이 맞는 메이트를 찾았어요.'),
      for (int i = 0; i < mates.length; i++)
        Box(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Stack(children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.goldDim), gradient: RadialGradient(center: const Alignment(-.4, -.5), colors: [C.goldA(.18), C.panel])),
                child: Text(mates[i].av, style: F.gnum(size: 19, color: mates[i].online ? C.goldBright : C.textDim)),
              ),
              if (mates[i].online)
                Positioned(
                  right: 1,
                  bottom: 1,
                  child: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: C.cLow, border: Border.all(color: C.onyx, width: 2))),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: mates[i].name, style: F.inter(size: 13, w: FontWeight.w500)),
                  TextSpan(text: '  ${mates[i].info}', style: F.inter(size: 10, color: C.textFaint, w: FontWeight.w300)),
                ])),
                const SizedBox(height: 3),
                Text(mates[i].gym, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
                const SizedBox(height: 8),
                Wrap(spacing: 5, children: [
                  Tag(mates[i].goal, color: C.goldBright, border: C.goldDim, size: 8.5),
                  Tag(mates[i].style, size: 8.5),
                  Tag(mates[i].freq, size: 8.5),
                ]),
              ]),
            ),
            Column(children: [
              Text(mates[i].match, style: F.gnum(size: 18)),
              Text('MATCH', style: F.serif(size: 9.5, w: FontWeight.w600, color: C.textFaint, ls: .1)),
              const SizedBox(height: 9),
              LineButton(mateSent.contains(i) ? '신청됨 ✓' : '메이트 신청', size: 9.5, done: mateSent.contains(i), onTap: () {
                if (mateSent.contains(i)) return;
                setState(() => mateSent.add(i));
                s.toast('운동 메이트 신청을 보냈어요');
              }),
            ]),
          ]),
        ),
    ];
  }

  /* ----- 리워드 챌린지 ----- */
  /// 리워드 챌린지 (F-HOME-8) — 혼자 하는 챌린지, 인증은 운동 기록으로 자동. 순위·참가자 수는 서버가 생긴 뒤에
  List<Widget> _rewardChallenge() {
    final c = s.challenge;
    final active = s.challengeActive;
    final shown = c != null && (active || (c.finished && !c.over)) ? c : null; // 완주한 챌린지는 기간 끝까지 축하 표시
    final ratio = shown == null ? 0.0 : (shown.done / challengeGoal).clamp(0.0, 1.0);
    final Widget tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: C.live.op(.1), border: Border.all(color: C.live.op(.4))),
      child: Text(shown == null ? '참가 전' : (shown.finished ? '완주' : ddayLabel(shown.daysLeft)), style: F.inter(size: 9.5, w: FontWeight.w600, color: C.live)),
    );
    final String status;
    if (shown == null) {
      status = c != null && c.over && !c.finished ? '지난 챌린지: 운동 ${c.done} / $challengeGoal회 — 다시 도전해 보세요' : '참가하면 오늘부터 $challengeDays일 동안 운동한 날을 세요';
    } else if (shown.finished) {
      status = '🎉 완주했어요! 마이 > 내 배지에 완주 배지가 생겼어요';
    } else {
      status = '${challengeGoal - shown.done}회 남음 · ${shown.onPace ? '성공 페이스' : '조금 더 힘내요'}';
    }
    return [
      const ProgHead('🏆 리워드 챌린지', 'Reward Challenge', '참가는 무료! 목표를 완주하면 완주 배지를 드려요. 운동 기록에 세트를 완료한 날이 자동으로 인증돼요.'),
      Box(
        border: C.goldDim,
        gradient: softGold(.12),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(challengeName, style: F.inter(size: 14.5, w: FontWeight.w500))),
            tag,
          ]),
          const SizedBox(height: 13),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('완주 시  ', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
            Text('🏅 완주 배지', style: F.serif(size: 20, w: FontWeight.w600, color: C.goldBright)),
            Text('  참가비 0원', style: F.inter(size: 9.5, color: C.textFaint)),
          ]),
          const SizedBox(height: 9),
          Wrap(spacing: 18, children: [
            _stat('기간 ', '$challengeDays일'),
            _stat('목표 ', '운동한 날 $challengeGoal일'),
            if (s.challengesDone > 0) _stat('완주 ', '${s.challengesDone}회'),
          ]),
          const SizedBox(height: 15),
          Bar(ratio, height: 7),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(child: Text(shown == null ? '인증 0 / $challengeGoal회' : '인증 ${shown.done} / $challengeGoal회 · ${(ratio * 100).round()}% 달성', style: F.inter(size: 9.5, color: C.textFaint))),
          ]),
          Box(
            margin: const EdgeInsets.only(top: 13),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Text(status, style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300, h: 1.45)),
          ),
          if (shown == null || shown.finished)
            GoldButton(shown == null ? '챌린지 참가하기 (무료)' : '새 챌린지 참가하기', upper: false, margin: const EdgeInsets.only(top: 12), onTap: _joinChallenge)
          else ...[
            GoldButton(shown.todayDone ? '✓ 오늘 운동 인증 완료' : '오늘 운동 인증하기', upper: false, margin: const EdgeInsets.only(top: 12), onTap: () {
              s.toast(shown.todayDone ? '오늘 운동은 이미 인증됐어요 · 운동 기록 기준' : '아래 "📋 운동 기록"에서 세트를 완료(○ 체크)하면 자동으로 인증돼요');
            }),
            Align(
              alignment: Alignment.centerRight,
              child: TapArea(
                label: '챌린지 그만두기',
                minSize: 36,
                alignment: Alignment.centerRight,
                onTap: () {
                  s.quitChallenge();
                  s.toast('챌린지를 그만뒀어요 · 언제든 다시 참가할 수 있어요');
                },
                child: Text('그만두기', style: F.inter(size: 10, color: C.textFaint)),
              ),
            ),
          ],
        ]),
      ),
    ];
  }

  void _joinChallenge() {
    if (s.joinChallenge()) s.toast('챌린지에 참가했어요 · 오늘부터 $challengeDays일, 운동한 날 $challengeGoal일이 목표예요');
  }

  Widget _stat(String k, String v) => Text.rich(TextSpan(children: [
        TextSpan(text: k, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
        TextSpan(text: v, style: F.inter(size: 10, w: FontWeight.w500)),
      ]));

}
