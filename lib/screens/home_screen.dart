import 'package:flutter/material.dart';
import '../data/challenge.dart';
import '../data/gym_pick.dart';
import '../data/meals.dart';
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
          _streakBadge(),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 20), children: [
          const NoticeCard(),
          _goalCard(),
          _heroScan(),
          _coachLaunch(),
          _quickRow(),
          ..._gymPicks(),
          ..._mates(),
          ..._rewardChallenge(),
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
        ]),
      ),
    ]);
  }

  /// 운동한 주가 몇 주 이어졌는지 (저장된 운동 기록으로 계산)
  Widget _streakBadge() {
    final n = streakWeeks(s.workoutLog, s.now());
    return Semantics(
      label: n == 0 ? '연속 운동 기록 없음' : '$n주 연속 운동',
      excludeSemantics: true,
      child: Box(
        border: C.goldDim,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        child: Row(children: [
          Text(n == 0 ? '🌱' : '🔥', style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Column(children: [
            Text('$n', style: F.gnum(size: 15)),
            Text('주 연속', style: F.inter(size: 8, color: C.textFaint)),
          ]),
        ]),
      ),
    );
  }

  /// 오늘 목표 카드 (F-HOME-2) — 칼로리 탭에 적은 오늘 식단과 하루 목표로 계산. 누르면 오늘의 식단으로
  Widget _goalCard() {
    final t = s.mealTotalsToday;
    final g = s.nutrition;
    final left = g.kcal - t.kcal;
    final ratio = g.kcal == 0 ? 0.0 : t.kcal / g.kcal;
    final pct = g.protein == 0 ? 0 : (t.protein / g.protein * 100).round();
    return Box(
      onTap: () => s.go(AppPage.cal),
      border: C.hairline,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(children: [
        Ring(
          size: 66,
          stroke: 3,
          segments: [MapEntry(ratio.clamp(0.0, 1.0), ratio > 1 ? C.cHigh : C.goldBright)],
          track: C.goldA(.12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(comma(t.kcal), style: F.serif(size: 17, color: C.goldBright)),
            Text('/${comma(g.kcal)}', style: F.inter(size: 7.5, color: C.textFaint, ls: .1)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('목표 · ${s.goal}'.toUpperCase(), style: F.inter(size: 9.5, color: C.gold, ls: .16)),
            const SizedBox(height: 5),
            Text(
              t.kcal == 0
                  ? '오늘 먹은 음식을 기록해 보세요'
                  : left >= 0
                      ? '오늘 목표까지 ${comma(left)}kcal'
                      : '목표보다 ${comma(-left)}kcal 많아요',
              style: F.inter(size: 14, w: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              t.kcal == 0 ? '하루 ${comma(g.kcal)}kcal · 단백질 ${g.protein}g 목표' : '단백질 ${gramLabel(t.protein)}g 섭취 · 목표의 $pct%',
              style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300),
            ),
          ]),
        ),
      ]),
    );
  }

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
