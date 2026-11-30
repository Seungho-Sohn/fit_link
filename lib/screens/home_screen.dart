import 'package:flutter/material.dart';
import '../data/gym_pick.dart';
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

  AppState get s => AppState.I;

  @override
  void initState() {
    super.initState();
    widget.locate().then((l) {
      if (mounted) setState(() => loc = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // 인사 + 연속 기록 배지
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('좋은 아침이에요 ☀️', style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300)),
              const SizedBox(height: 3),
              Text('회원님', style: F.serif(size: 23)),
            ]),
          ),
          Box(
            border: C.goldDim,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(children: [
              const Text('🔥', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Column(children: [
                Text('12', style: F.gnum(size: 15)),
                Text('일 연속', style: F.inter(size: 8, color: C.textFaint)),
              ]),
            ]),
          ),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 20), children: [
          _goalCard(),
          _heroScan(),
          _coachLaunch(),
          _quickRow(),
          ..._gymPicks(),
          ..._mates(),
          ..._rewardChallenge(),
          _nudge(),
          const NewsSection(),
          _routineCard(),
          const WorkoutLogSection(),
          const WeekBars(),
          const ProgressSection(),
          const BodySection(),
          const StrengthTools(),
          const TrainerSection(),
          const MuscleMap(),
          const ProgramsSection(),
          const WatchSection(),
        ]),
      ),
    ]);
  }

  Widget _goalCard() => Box(
        border: C.hairline,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Ring(
            size: 66,
            stroke: 3,
            segments: const [MapEntry(.62, C.goldBright)],
            track: C.goldA(.12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('1,642', style: F.serif(size: 17, color: C.goldBright)),
              Text('/2,200', style: F.inter(size: 7.5, color: C.textFaint, ls: .1)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('목표 · ${s.goal}'.toUpperCase(), style: F.inter(size: 9.5, color: C.gold, ls: .16)),
              const SizedBox(height: 5),
              Text('오늘 목표까지 558kcal', style: F.inter(size: 14, w: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('단백질 104g 섭취 · 목표의 74%', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
            ]),
          ),
        ]),
      );

  Widget _heroScan() {
    Widget step(String ic, String l, {bool match = false}) => Expanded(
          child: Column(children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: C.panel,
                gradient: match ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.goldA(.18), C.panel]) : null,
                border: Border.all(color: match ? C.goldDim : C.hairlineSoft),
              ),
              child: Text(ic, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 8),
            Text(l, textAlign: TextAlign.center, style: F.inter(size: 9, color: C.textDim, h: 1.3)),
          ]),
        );
    Widget arr() => Padding(padding: const EdgeInsets.only(top: 14), child: Text('→', style: F.inter(size: 13, color: C.goldDim)));

    return Box(
      onTap: () => s.go(AppPage.gear),
      margin: const EdgeInsets.only(top: 16),
      border: C.gold,
      gradient: softGold(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 17),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const LiveDot(),
          const SizedBox(width: 6),
          Expanded(child: Text('GYMVIA SIGNATURE · 특허 기술', style: F.inter(size: 9, color: C.gold, ls: .1))),
          Text('📍 강남구 · 내 주변', style: F.inter(size: 9.5, color: C.textDim)),
        ]),
        const SizedBox(height: 11),
        Text.rich(
          TextSpan(style: F.kr(size: 17, h: 1.45), children: const [
            TextSpan(text: '기구 사진 '),
            TextSpan(text: '한 장', style: TextStyle(color: C.goldBright)),
            TextSpan(text: '으로\n내 위치에서 '),
            TextSpan(text: '같은 기구', style: TextStyle(color: C.goldBright)),
            TextSpan(text: ' 있는 헬스장 찾기'),
          ]),
        ),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          step('📷', '기구 촬영'),
          arr(),
          step('🧠', 'AI 브랜드·\n모델 매칭', match: true),
          arr(),
          step('📍', '가장 가까운\n헬스장'),
        ]),
        const SizedBox(height: 16),
        GoldButton('＋ 기구 촬영하고 찾기', upper: false, onTap: () => s.go(AppPage.gear)),
      ]),
    );
  }

  Widget _coachLaunch() => Box(
        onTap: () => s.go(AppPage.coach),
        margin: const EdgeInsets.only(top: 12),
        border: C.goldDim,
        gradient: softGold(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.gold), gradient: RadialGradient(center: const Alignment(-.4, -.5), colors: [C.goldA(.28), C.panel])),
            child: const Text('✨', style: TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('AI COACH', style: F.inter(size: 9, color: C.gold, ls: .14)),
              const SizedBox(height: 5),
              Text('AI 코치에게 물어보기', style: F.inter(size: 14.5, w: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('내 기록·눈바디·근육 밸런스를 아는 코치가 답해줘요', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
            ]),
          ),
          Text('›', style: F.inter(size: 18, color: C.goldBright)),
        ]),
      );

  Widget _quickRow() {
    Widget q(String ic, String l, AppPage tab) => Expanded(
          child: Box(
            onTap: () => s.go(tab),
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(children: [
              Text(ic, style: const TextStyle(fontSize: 19)),
              const SizedBox(height: 7),
              Text(l, style: F.inter(size: 9.5, color: C.textDim)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(children: [q('🍚', '음식 기록', AppPage.cal), q('🏆', '챌린지', AppPage.comm)]),
    );
  }

  /* ----- 오늘 가볼만한 헬스장 (영업 시간 · 거리 · 보유 기구) ----- */
  List<Widget> _gymPicks() {
    final list = pickGyms(sort, here: loc.pos, at: s.now(), from: s.gymsForMe, gear: s.gymGearNow);

    Widget sortBtn(GymSort key, String e, String l, String d) {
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
              decoration: BoxDecoration(border: Border.all(color: on ? C.gold : C.hairlineSoft), gradient: on ? softGold(.14) : null),
              child: Column(children: [
                Text(e, style: const TextStyle(fontSize: 16)),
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
        padding: const EdgeInsets.only(top: 24, bottom: 6),
        child: Row(children: [
          Expanded(child: Text('오늘 가볼만한 헬스장', style: F.inter(size: 12, w: FontWeight.w500))),
          Text(loc.real ? '내 위치 기준' : '강남역 기준', style: F.inter(size: 9.5, color: C.textFaint)),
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
        sortBtn(GymSort.near, '📍', '가까운 곳', '거리순'),
        sortBtn(GymSort.gear, '🏋️', '기구가 많은 곳', '등록된 기구순'),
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
                  Container(color: C.gold, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: Text('PICK', style: F.inter(size: 8, w: FontWeight.w700, color: C.ink, ls: .1))),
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
              Text('MATCH', style: F.inter(size: 7, color: C.textFaint, ls: .1)),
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
  List<Widget> _rewardChallenge() => [
        const ProgHead('🏆 리워드 챌린지', 'Reward Challenge', '참가는 무료! 목표를 완주하면 완주 배지를, 1등에겐 명예의 전당 배지를 드려요.'),
        Box(
          border: C.goldDim,
          gradient: softGold(.12),
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('2주 · 주 4회 헬스 인증 챌린지', style: F.inter(size: 14.5, w: FontWeight.w500))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: C.live.op(.1), border: Border.all(color: C.live.op(.4))),
                child: Text('D-6', style: F.inter(size: 9.5, w: FontWeight.w600, color: C.live)),
              ),
            ]),
            const SizedBox(height: 13),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('완주 시  ', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
              Text('🏅 완주 배지', style: F.serif(size: 20, w: FontWeight.w600, color: C.goldBright)),
              Text('  참가비 0원', style: F.inter(size: 9.5, color: C.textFaint)),
            ]),
            const SizedBox(height: 9),
            Wrap(spacing: 18, children: [
              _stat('참가 ', '1,284명'),
              _stat('완주율 ', '71%'),
            ]),
            const SizedBox(height: 15),
            const Bar(.75, height: 7),
            const SizedBox(height: 7),
            Row(children: [
              Expanded(child: Text('인증 6 / 8회 · 현재 12위', style: F.inter(size: 9.5, color: C.textFaint))),
              Text('75% 달성 · 성공 페이스', style: F.inter(size: 9.5, color: C.textFaint)),
            ]),
            Box(
              margin: const EdgeInsets.only(top: 13),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Text.rich(TextSpan(style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300), children: [
                const TextSpan(text: '🎁 이대로 완주하면 '),
                TextSpan(text: '완주 배지', style: F.inter(size: 11, w: FontWeight.w600, color: C.cLow)),
                const TextSpan(text: '를 받아요 · 마이 > 내 배지에 표시'),
              ])),
            ),
            GoldButton('오늘 운동 인증하기', upper: false, margin: const EdgeInsets.only(top: 12), onTap: () => s.toast('오늘 운동을 인증했어요 · 앞으로 2회!')),
          ]),
        ),
      ];

  Widget _stat(String k, String v) => Text.rich(TextSpan(children: [
        TextSpan(text: k, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
        TextSpan(text: v, style: F.inter(size: 10, w: FontWeight.w500)),
      ]));

  Widget _nudge() => Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(color: C.live.op(.06), border: const Border(left: BorderSide(color: C.gold, width: 2))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('⏰', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('SMART REMINDER', style: F.inter(size: 9, color: C.live, ls: .12, w: FontWeight.w500)),
              const SizedBox(height: 5),
              Text('저녁 7시, 평소 운동하시던 시간이에요. 오늘의 광배 루틴 어떠세요?', style: F.inter(size: 11.5, w: FontWeight.w300, h: 1.5)),
            ]),
          ),
        ]),
      );

  Widget _routineCard() {
    const ex = [
      (no: '1', name: '랫풀다운', detail: 'Hammer Strength · 4세트 × 12', intensity: '중강도'),
      (no: '2', name: '시티드 로우', detail: 'Plate-Loaded · 4세트 × 10', intensity: '고강도'),
      (no: '3', name: '풀오버', detail: '덤벨 · 3세트 × 15', intensity: '저강도'),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 20),
      decoration: BoxDecoration(border: Border.all(color: C.hairlineSoft)),
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 13),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('AI 적응형 루틴 · 스틸핏 강남', style: F.inter(size: 9, color: C.gold, ls: .14)),
            const SizedBox(height: 6),
            Text('오늘의 광배 집중 루틴', style: F.inter(size: 15, w: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('인식하신 Hammer Strength 기구로 구성했어요 · 약 45분', style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
          ]),
        ),
        for (final e in ex)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(border: e == ex.last ? null : const Border(bottom: BorderSide(color: C.hairlineSoft))),
            child: Row(children: [
              SizedBox(width: 20, child: Text(e.no, style: F.serif(size: 14, color: C.gold))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.name, style: F.inter(size: 12.5)),
                  const SizedBox(height: 2),
                  Text(e.detail, style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
                ]),
              ),
              Tag(e.intensity, color: C.goldBright, size: 9),
            ]),
          ),
      ]),
    );
  }
}
