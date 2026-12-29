import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../data/reminders.dart';
import '../../data/watch.dart';
import '../../services/health_data.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 스마트워치 연동 — Health Connect (F-HOME-19) ================= */
class WatchSection extends StatefulWidget {
  const WatchSection({super.key});
  @override
  State<WatchSection> createState() => _WatchSectionState();
}

class _WatchSectionState extends State<WatchSection> {
  HealthState? state; // null = 확인 중
  WatchToday? today;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final s = await healthSource.state();
    if (!mounted) return;
    setState(() => state = s);
    if (s == HealthState.available && _s.healthLinked) await _sync(quiet: true);
  }

  Future<void> _sync({bool quiet = false}) async {
    setState(() => busy = true);
    try {
      final t = await healthSource.read(_s.now());
      if (!mounted) return;
      setState(() => today = t);
      if (!quiet) _s.toast('워치 기록을 불러왔어요');
    } catch (_) {
      if (!quiet) _s.toast('워치 기록을 불러오지 못했어요');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _connect() async {
    setState(() => busy = true);
    bool ok;
    try {
      ok = await healthSource.connect();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      _s.toast('허용된 항목이 없어요. Health Connect에서 짐파인드 권한을 켜 주세요');
      return;
    }
    _s.setHealthLinked(true);
    await _sync();
  }

  void _unlink() {
    _s.setHealthLinked(false);
    setState(() => today = null);
    _s.toast('연결을 해제했어요 · 권한은 Health Connect 앱에서 지울 수 있어요');
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ProgHead('⌚ 스마트워치 연동', 'Wearables', '워치가 Health Connect에 저장한 걸음·심박·운동 기록을 읽어 와요. 읽기만 하고 서버로 보내지 않아요.'),
        Box(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), child: _body()),
      ]);

  Widget _note(String t) => Text(t, style: F.inter(size: 10.5, color: C.textDim, h: 1.6));

  Widget _body() {
    switch (state) {
      case null:
        return _note('Health Connect를 확인하고 있어요…');
      case HealthState.unsupported:
        return _note('이 기기에서는 워치 연동을 쓸 수 없어요. Android 9 이상 휴대폰 앱에서 Health Connect로 연결돼요.');
      case HealthState.needsInstall:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _note('워치 기록을 읽으려면 Google의 Health Connect 앱이 필요해요 (Android 14부터는 기본 탑재).'),
          const SizedBox(height: 10),
          LineButton('Health Connect 설치하기', expand: true, onTap: () async {
            await healthSource.install();
            if (mounted) await _check();
          }),
        ]);
      case HealthState.available:
        if (!_s.healthLinked) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _note('갤럭시워치는 삼성 헬스 → 설정 → Health Connect에서 동기화를 켜면 여기로 들어와요. 걸음 수·심박·활동 칼로리·운동 기록만 읽어요.'),
            const SizedBox(height: 12),
            GoldButton(busy ? '연결 중…' : 'Health Connect 연결', upper: false, onTap: busy ? null : _connect),
          ]);
        }
        return _linked();
    }
  }

  Widget _linked() {
    final t = today, now = _s.now();
    Widget vital(String l, String v, String u, {String? sub, bool hr = false}) => Box(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: F.inter(size: 9, color: C.textDim)),
            const SizedBox(height: 5),
            Text.rich(TextSpan(children: [
              TextSpan(text: v, style: F.serif(size: 22, w: FontWeight.w600, color: hr && v != '—' ? C.cHigh : C.ivory)),
              if (v != '—') TextSpan(text: u, style: F.inter(size: 9, color: C.textFaint)),
            ])),
            if (sub != null) Text(sub, style: F.inter(size: 8.5, color: C.textFaint)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('● Health Connect 연결됨', style: F.inter(size: 9.5, color: C.cLow))),
        TapArea(
          label: '워치 기록 새로고침',
          minSize: 36,
          alignment: Alignment.centerRight,
          onTap: busy ? null : _sync,
          child: Text(busy ? '불러오는 중…' : '${t == null ? '' : '${timeLabel(t.syncedAt.hour, t.syncedAt.minute)} · '}새로고침 ↻', style: F.inter(size: 9.5, color: C.textFaint)),
        ),
      ]),
      const SizedBox(height: 10),
      FlexGrid(columns: 2, ratio: 2.3, hSpacing: 9, vSpacing: 9, children: [
        vital('👟 오늘 걸음 수', t?.steps == null ? '—' : comma(t!.steps!), ''),
        vital('❤️ 최근 심박', t?.heartRate == null ? '—' : '${t!.heartRate}', ' bpm', hr: true, sub: t?.heartAt == null ? null : agoLabel(t!.heartAt!, now)),
        vital('🔥 활동 칼로리', t?.activeKcal == null ? '—' : comma(t!.activeKcal!), ' kcal'),
        vital('⏱️ 오늘 워치 운동', t == null ? '—' : '${t.exerciseMinutes(now)}', ' 분'),
      ]),
      if (t != null && t.empty) ...[
        const SizedBox(height: 10),
        _note('Health Connect에 오늘 기록이 없어요. 삼성 헬스 → 설정 → Health Connect에서 동기화를 켰는지, 짐파인드에 읽기 권한을 줬는지 확인해 주세요.'),
      ],
      if (t != null && t.workouts.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text('최근 7일 워치 운동', style: F.inter(size: 10, color: C.textDim)),
        for (final w in t.workouts.take(3))
          Divided(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(child: Text(workoutName(w.type), style: F.inter(size: 11.5))),
              Text('${w.start.month}/${w.start.day} ${timeLabel(w.start.hour, w.start.minute)} · ${w.minutes}분', style: F.inter(size: 10, color: C.textFaint)),
            ]),
          ),
      ],
      const SizedBox(height: 6),
      TapArea(
        label: '워치 연결 해제',
        minSize: 36,
        alignment: Alignment.centerLeft,
        onTap: _unlink,
        child: Text('연결 해제', style: F.inter(size: 10, color: C.textFaint)),
      ),
    ]);
  }
}
