import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/body.dart';
import '../data/coach_context.dart';
import '../data/coach_match.dart';
import '../data/gym_pick.dart';
import '../data/mock_data.dart';
import '../data/weekly_report.dart';
import '../data/workout_stats.dart';
import '../services/ai_service.dart';
import '../services/location.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

AppState get _s => AppState.I;

/// 대화 내역은 화면을 나갔다 와도 유지 (HTML도 DOM에 남아 있음)
/// 첫 인사는 코치 화면을 처음 열 때 운동 기록으로 만든다
final List<_Msg> _coachLog = [_Msg('bot', _greeting())];

String _greeting() {
  final n = streakWeeks(_s.workoutLog, _s.now());
  final hello = n == 0 ? '안녕하세요 회원님 👋' : '안녕하세요 회원님 👋 $n주 연속 운동 중이에요!';
  return '$hello 운동 기록·근육 밸런스를 보고 있으니, 오늘 뭘 하면 좋을지 편하게 물어보세요.';
}

class _Msg {
  final String who; // bot | me | report
  final String text;
  _Msg(this.who, this.text);
}

/// 인바디 화면 등 외부에서 코치에게 질문을 넣을 때 사용
void coachAsk(String q, String a) {
  _coachLog.add(_Msg('me', q));
  _s.go(AppPage.coach);
  Future.delayed(const Duration(milliseconds: 450), () {
    _coachLog.add(_Msg('bot', a));
    if (_s.page == AppPage.coach) _s.go(AppPage.coach); // 다른 화면으로 이동했다면 강제로 끌고 오지 않음
  });
}

class CoachScreen extends StatefulWidget {
  /// 헬스장 거리 기준 위치 (테스트에서 바꿔 끼움). 권한을 새로 묻지 않는다.
  final Future<MyLocation> Function() locate;
  const CoachScreen({super.key, this.locate = locationIfAllowed});
  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  MyLocation loc = (pos: gangnamStation, real: false);
  bool thinking = false; // AI 답을 기다리는 중

  @override
  void initState() {
    super.initState();
    widget.locate().then((l) => loc = l); // 다음 답변부터 쓰므로 다시 그릴 필요 없음
    _toBottom();
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  void add(String who, String text) {
    if (!mounted) return;
    setState(() => _coachLog.add(_Msg(who, text)));
    _toBottom();
  }

  void ask(String k) {
    add('me', k == coachReportKey ? '주간 리포트 보여줘' : coachQ.firstWhere((x) => x.key == k).question);
    _reply(k);
  }

  void _reply(String k) {
    if (k == coachReportKey) {
      Future.delayed(const Duration(milliseconds: 400), () => add('report', ''));
      return;
    }
    final it = coachQ.firstWhere((x) => x.key == k);
    Future.delayed(const Duration(milliseconds: 350), () => add('bot', _fill(it.answer)));
  }

  String _fill(String answer) {
    final home = _s.interest == 1, log = _s.workoutLog, now = _s.now();
    return answer
        .replaceAll(visitAdviceSlot, _visitAdvice())
        .replaceAll('{밸런스}', balanceAdvice(log, now, bodyweight: home))
        .replaceAll('{하체}', legsAdvice(log, now, bodyweight: home))
        .replaceAll(proteinSlot, proteinAdvice(_s.latestBody));
  }

  String _visitAdvice() => visitAdvice(
        pickGyms(GymSort.near, here: loc.pos, at: _s.now(), from: _s.gymsForMe, gear: _s.gymGearNow),
        here: loc.pos,
        real: loc.real,
      );

  bool get _aiOn => _s.ai.ready && _s.serverConfig.aiOn('coach');

  Future<void> send() async {
    final v = input.text.trim();
    if (v.isEmpty || thinking) return;
    if (v.length > 500) return _s.toast('질문은 500자까지 쓸 수 있어요');
    input.clear();
    add('me', v);
    if (_aiOn) {
      setState(() => thinking = true);
      _toBottom();
      try {
        final ctx = _s.aiRecords
            ? coachContext(log: _s.workoutLog, now: _s.now(), goal: _s.goal, freq: _s.freq, interest: _s.interest, body: _s.latestBody)
            : const <String, Object>{};
        final r = await _s.ai.coach(v, ctx);
        if (!mounted) return;
        setState(() => thinking = false);
        add('bot', r.answer);
        if (r.remaining <= 2) _s.toast(r.remaining == 0 ? '오늘 AI 질문을 모두 썼어요 · 내일 다시 쓸 수 있어요' : '오늘 AI 질문이 ${r.remaining}번 남았어요');
        return;
      } on AiException catch (e) {
        if (!mounted) return;
        setState(() => thinking = false);
        if (e.limitReached || e.code == 'ai-busy') _s.toast(e.message);
        debugPrint('AI 코치 답을 받지 못해 기본 답으로: ${e.code}');
      }
    }
    _ruleReply(v);
  }

  /// AI를 쓸 수 없을 때 — 핵심 단어 규칙 답 (data/coach_match.dart)
  void _ruleReply(String v) {
    if (coachMatch(v) case final k?) {
      _reply(k);
      return;
    }
    Future.delayed(const Duration(milliseconds: 400),
        () => add('bot', '지금은 AI 답변을 받을 수 없어서 정해진 답만 드릴 수 있어요. 아래 추천 질문을 눌러 보세요 👇'));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
        child: Row(children: [
          TapArea(onTap: () => _s.go(AppPage.home), label: '뒤로 가기, 홈', minSize: 36, alignment: Alignment.centerLeft, child: Text('← 홈', style: F.inter(size: 13, color: C.gold))),
          const SizedBox(width: 13),
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.gold), gradient: RadialGradient(center: const Alignment(-.4, -.5), colors: [C.goldA(.28), C.panel])),
            child: const Icon(Icons.auto_awesome_outlined, size: 18, color: C.goldBright),
          ),
          const SizedBox(width: 11),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('AI 코치', style: F.inter(size: 13.5, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Row(children: [
              Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.cLow)),
              const SizedBox(width: 4),
              Text('내 데이터 분석 중', style: F.inter(size: 9.5, color: C.cLow)),
            ]),
          ]),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          controller: scroll,
          padding: const EdgeInsets.all(18),
          itemCount: _coachLog.length + (thinking ? 1 : 0),
          itemBuilder: (_, i) => i < _coachLog.length ? _bubble(_coachLog[i]) : _thinkingRow(),
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.hairlineSoft))),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            _chip('실시간 코칭', () => _s.go(AppPage.live), solid: true),
            _chip('주간 리포트', () => ask(coachReportKey)),
            for (final q in coachQ) _chip(q.question, () => ask(q.key)),
          ]),
        ),
      ),
      if (_aiOn)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Row(children: [
            Expanded(child: Text('AI 답변은 일반 정보예요 · 몸 상태는 전문가와 상의하세요', style: F.inter(size: 9.5, color: C.textFaint))),
            TapArea(
              label: '내 기록 요약 함께 보내기',
              selected: _s.aiRecords,
              minSize: 36,
              alignment: Alignment.centerRight,
              onTap: () => setState(() => _s.setAiRecords(!_s.aiRecords)),
              child: Text(_s.aiRecords ? '내 기록 참고 ✓' : '내 기록 참고 안 함', style: F.inter(size: 10, color: _s.aiRecords ? C.goldBright : C.textDim)),
            ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: input,
              onSubmitted: (_) => send(),
              style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.ivory),
              decoration: InputDecoration(
                hintText: '코치에게 무엇이든 물어보세요',
                hintStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textFaint),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF17150F),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: Color(0xFF3A3222))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: C.gold)),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Semantics(
            button: true,
            label: '질문 보내기',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: send,
              child: Container(width: 46, height: 46, alignment: Alignment.center, decoration: const BoxDecoration(gradient: goldGradient, shape: BoxShape.circle), child: const Icon(Icons.send_rounded, size: 20, color: C.ink)),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _chip(String t, VoidCallback f, {bool solid = false}) => GestureDetector(
        onTap: f,
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(gradient: solid ? goldGradient : null, border: Border.all(color: solid ? C.gold : C.goldDim), borderRadius: BorderRadius.circular(20)),
          child: Text(t, style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: solid ? C.ink : C.goldBright, fontWeight: solid ? FontWeight.w700 : FontWeight.w500)),
        ),
      );

  Widget _bubble(_Msg m) {
    if (m.who == 'report') return _report();
    final me = m.who == 'me';
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: math.min(MediaQuery.of(context).size.width, 430.0) * .72),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          gradient: me ? goldGradient : null,
          color: me ? null : const Color(0xFF17150F),
          border: me ? null : Border.all(color: const Color(0xFF3A3222)),
          // 2.18.0 시안 A: 말풍선 — 보낸 쪽 모서리만 덜 둥글게
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(me ? 16 : 4),
            bottomRight: Radius.circular(me ? 4 : 16),
          ),
        ),
        child: Text(m.text, style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, height: 1.55, fontWeight: me ? FontWeight.w600 : FontWeight.w400, color: me ? C.ink : const Color(0xFFECE4D3))),
      ),
    );
  }

  Widget _thinkingRow() => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(color: const Color(0xFF17150F), border: Border.all(color: const Color(0xFF3A3222)), borderRadius: BorderRadius.circular(16)),
          child: Text('AI 코치가 답을 쓰고 있어요…', style: F.inter(size: 11.5, color: C.textDim)),
        ),
      );

  Widget _report() {
    final r = weeklyReport(_s.workoutLog, _s.now(), target: _s.weeklyTarget);
    Widget rg(String l, String v, String u) => Box(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: F.inter(size: 9, color: C.textDim)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(TextSpan(children: [TextSpan(text: v, style: F.gnum(size: 20)), TextSpan(text: u, style: F.inter(size: 9, color: C.cLow, w: FontWeight.w500))])),
            ),
          ]),
        );
    String md(DateTime d) => '${d.month}월 ${d.day}일';
    final change = switch (r.change) { final c? when c.round() != 0 => ' ${c > 0 ? '+' : '−'}${c.abs().round()}%', _ => ' kg' };
    return Box(
      margin: const EdgeInsets.only(bottom: 12),
      border: C.goldDim,
      gradient: softGold(.10),
      padding: const EdgeInsets.all(15),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('📊 이번 주 리포트', style: F.kr(size: 14)),
        const SizedBox(height: 3),
        Text('${md(r.monday)} – ${md(r.today)}${r.today.weekday == 7 ? '' : ' (오늘까지)'} · 목표: ${_s.goal}', style: F.inter(size: 9.5, color: C.textFaint)),
        const SizedBox(height: 12),
        FlexGrid(
          columns: 2, ratio: 2.4, hSpacing: 9, vSpacing: 9,
          children: [
            rg('운동 일수', '${r.days} / ${r.target}', ' 일'),
            rg('총 볼륨', comma(r.volume.round()), change),
            rg('신기록', '${r.prs.length}', ' 종목'),
            rg('유산소', '${r.cardio.minutes}', ' 분'),
          ],
        ),
        const SizedBox(height: 12),
        Text(weeklyReportText(r, bodyweight: _s.interest == 1), style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300, h: 1.6)),
        const SizedBox(height: 8),
        Text('내 운동 기록으로 계산한 리포트예요 · 신기록은 지난주까지의 최고 기록과 비교', style: F.inter(size: 9, color: C.textFaint)),
      ]),
    );
  }
}

/* ================= 실시간 코칭 (세트 → 90초 휴식 → 다음 세트) ================= */
/// 실시간 코칭 완료 요약의 운동 시간 ("12분 5초", 1분이 안 되면 "40초")
String liveDuration(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return m == 0 ? '$s초' : (s == 0 ? '$m분' : '$m분 $s초');
}

class LiveCoachScreen extends StatefulWidget {
  const LiveCoachScreen({super.key});
  @override
  State<LiveCoachScreen> createState() => _LiveCoachScreenState();
}

class _LiveCoachScreenState extends State<LiveCoachScreen> with SingleTickerProviderStateMixin {
  int set = 1;
  bool resting = false, done = false;
  int restT = 90;
  Timer? timer;
  String? cueOverride;
  final watch = Stopwatch()..start(); // 실제 운동 시간 — 완료 요약에 쓴다
  late final AnimationController pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    timer?.cancel();
    pulse.dispose();
    super.dispose();
  }

  void action() {
    if (done) {
      _s.go(AppPage.coach);
      return;
    }
    if (resting) {
      endRest();
      return;
    }
    if (set >= liveSteps.length) {
      watch.stop();
      setState(() {
        done = true;
        cueOverride = '🎉 운동 완료! 바벨 스쿼트 ${liveSteps.length}세트를 ${liveDuration(watch.elapsed)} 동안 끝냈어요. 오늘도 훌륭했어요!';
      });
      return;
    }
    setState(() {
      resting = true;
      restT = 90;
      cueOverride = '잘했어요! 90초 휴식하며 심박을 낮춰주세요. 물 한 모금 추천해요 💧';
    });
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => restT--);
      if (restT <= 0) endRest();
    });
  }

  void endRest() {
    timer?.cancel();
    setState(() {
      resting = false;
      cueOverride = null;
      set++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = liveSteps[set - 1];
    final mm = (restT ~/ 60).toString().padLeft(2, '0'), ss = (restT % 60).toString().padLeft(2, '0');
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
        child: Row(children: [
          TapArea(onTap: () => _s.go(AppPage.coach), label: '뒤로 가기, AI 코치', minSize: 36, alignment: Alignment.centerLeft, child: Text('← 코치', style: F.inter(size: 13, color: C.gold))),
          const Spacer(),
          const LiveDot(size: 6),
          const SizedBox(width: 6),
          Text('운동 중 · 실시간 코칭', style: F.inter(size: 10, color: C.live, ls: .1)),
          const Spacer(),
          TapArea(onTap: () => _s.go(AppPage.coach), label: '실시간 코칭 종료', minSize: 36, child: Text('종료', style: F.inter(size: 11, color: C.textDim))),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24), children: [
          Column(children: [
            Text('현재 운동', style: F.inter(size: 9.5, color: C.gold, ls: .14)),
            const SizedBox(height: 9),
            Text('바벨 스쿼트', style: F.kr(size: 25)),
            const SizedBox(height: 9),
            Text.rich(TextSpan(style: F.inter(size: 12, color: C.textDim), children: [
              const TextSpan(text: '세트 '),
              TextSpan(text: '$set', style: F.gnum(size: 17)),
              const TextSpan(text: ' / 5 · 8회 × 80kg'),
            ])),
          ]),
          const SizedBox(height: 20),
          Center(
            child: AnimatedBuilder(
              animation: pulse,
              builder: (_, child) {
                final t = (pulse.value / .7).clamp(0.0, 1.0).toDouble();
                return Container(
                  width: 154,
                  height: 154,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: C.cHigh, width: 2),
                    gradient: RadialGradient(colors: [C.cHigh.op(.13), Colors.transparent]),
                    boxShadow: [BoxShadow(color: C.goldA(.45 * (1 - t)), spreadRadius: 7 * t)],
                  ),
                  child: child,
                );
              },
              // 고정 크기 원: 큰 글자 설정에서는 원 안에 맞춰 줄임
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('❤️', style: TextStyle(fontSize: 18)),
                  Text('${st.bpm}', style: F.serif(size: 44, w: FontWeight.w600, color: C.cHigh, h: 1)),
                  Text('BPM', style: F.serif(size: 11.5, w: FontWeight.w600, color: C.textFaint, ls: .1)),
                  const SizedBox(height: 5),
                  Text(st.zone, style: F.inter(size: 9.5, color: C.cHigh)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Box(
            border: C.goldDim,
            gradient: softGold(.12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('🎯', style: TextStyle(fontSize: 19)),
              const SizedBox(width: 12),
              Expanded(child: Text(cueOverride ?? st.cue, style: F.inter(size: 12, w: FontWeight.w300, h: 1.55))),
            ]),
          ),
          if (resting) ...[
            const SizedBox(height: 20),
            Center(child: Text('휴식 $mm:$ss', style: F.serif(size: 34, color: C.goldBright))),
          ],
        ]),
      ),
      GoldButton(done ? '코치로 돌아가기' : (resting ? '휴식 건너뛰기 →' : '세트 완료 ✓'), upper: false, margin: const EdgeInsets.fromLTRB(22, 0, 22, 18), onTap: action),
    ]);
  }
}
