import 'package:flutter/material.dart';
import '../data/body.dart';
import '../data/workout.dart';
import '../services/ai_service.dart';
import '../services/photo_picker.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'coach_screen.dart';

AppState get _s => AppState.I;

/* ================= 인바디 리포트 — 직접 입력한 체성분과 변화 (F-INB-1) ================= */
class InbodyScreen extends StatelessWidget {
  const InbodyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final h = bodyHistory(_s.bodyLog);
    final last = h.isEmpty ? null : h.last;
    final prev = h.length < 2 ? null : h[h.length - 2].value;
    final first = h.isEmpty ? null : h.first;
    return ScreenFrame(
      header: StepTitle(
        eyebrow: '← 홈',
        onBack: () => _s.go(AppPage.home),
        title: '인바디 리포트',
        titleSize: 24,
        desc: last == null ? '인바디 결과지나 체중계 숫자를 직접 적어 변화를 봐요' : '${dayLabel(last.key)} 측정 · 기록 ${h.length}회',
      ),
      footer: [
        GoldButton('이 결과로 AI 코치 상담받기', upper: false, onTap: () => coachAsk('인바디 결과 상담해줘', bodyAdvice(_s.bodyLog))),
      ],
      children: [
        LineButton('＋ 측정값 입력', expand: true, onTap: () => editBody(context)),
        if (last == null)
          const HintCard('아직 기록이 없어요.', '체중은 꼭, 골격근량·체지방률은 아는 것만 적어도 돼요. 같은 조건(아침 공복 등)으로 재면 변화가 정확해요.', top: 14)
        else ...[
          const SizedBox(height: 14),
          Box(
            border: C.goldDim,
            gradient: softGold(.12),
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
            child: Row(children: [
              _big('체중', last.value.weight, 'kg', bodyChange(prev?.weight, last.value.weight), 'kg'),
              _big('골격근량', last.value.muscle, 'kg', bodyChange(prev?.muscle, last.value.muscle), 'kg'),
              _big('체지방률', last.value.fatPct, '%', bodyChange(prev?.fatPct, last.value.fatPct), '%p'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(prev == null ? '첫 기록이에요 — 다음 기록부터 변화가 보여요' : '아래 작은 글씨는 지난 기록 대비', style: F.inter(size: 9.5, color: C.textFaint)),
          ),
          SectHead('처음 기록 대비', more: dayLabel(first!.key), top: 20),
          _row('체중', last.value.weight, 'kg', bodyChange(first.value.weight, last.value.weight)),
          _row('골격근량', last.value.muscle, 'kg', bodyChange(first.value.muscle, last.value.muscle)),
          _row('체지방량', last.value.fatMass, 'kg', bodyChange(first.value.fatMass, last.value.fatMass)),
          _row('체지방률', last.value.fatPct, '%', bodyChange(first.value.fatPct, last.value.fatPct), unit2: '%p'),
          if (last.value.bmr != null) ...[
            const SectHead('기초대사량 (추정)', top: 20),
            Box(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [TextSpan(text: '${last.value.bmr}', style: F.gnum(size: 21)), TextSpan(text: ' kcal', style: F.inter(size: 9, color: C.textFaint))])),
                const SizedBox(height: 4),
                Text('체중과 체지방률로 계산한 값이라 인바디 기기 값과 다를 수 있어요', style: F.inter(size: 9.5, color: C.textFaint, h: 1.4)),
              ]),
            ),
          ],
          const SectHead('기록', more: '눌러서 고치기', top: 20),
          for (final e in h.reversed.take(12))
            TapArea(
              label: '${dayLabel(e.key)} 기록 고치기',
              onTap: () => editBody(context, day: e.key),
              child: Divided(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(children: [
                  SizedBox(width: 64, child: Text(dayLabel(e.key), style: F.inter(size: 11, color: C.textDim))),
                  Expanded(child: Text(_summary(e.value), style: F.inter(size: 11.5))),
                  Text('›', style: F.inter(size: 12, color: C.textFaint)),
                ]),
              ),
            ),
        ],
      ],
    );
  }

  static String _summary(BodyRecord r) => [
        '${kgLabel(r.weight)}kg',
        if (r.muscle != null) '근 ${kgLabel(r.muscle!)}',
        if (r.fatPct != null) '체지방 ${kgLabel(r.fatPct!)}%',
      ].join(' · ');

  Widget _big(String k, double? v, String u, double? d, String du) => Expanded(
        child: Semantics(
          label: '$k ${v == null ? '기록 없음' : '${kgLabel(v)}$u'}${d == null ? '' : ', 지난 기록 대비 ${changeLabel(d, unit: du)}'}',
          excludeSemantics: true,
          child: Column(children: [
            Text(k, style: F.inter(size: 10, color: C.textDim)),
            const SizedBox(height: 5),
            Text.rich(TextSpan(children: [
              TextSpan(text: v == null ? '—' : kgLabel(v), style: F.gnum(size: 22)),
              if (v != null) TextSpan(text: ' $u', style: F.inter(size: 9, color: C.textFaint)),
            ])),
            const SizedBox(height: 4),
            Text(d == null ? ' ' : changeLabel(d, unit: du), style: F.inter(size: 9.5, color: C.goldBright)),
          ]),
        ),
      );

  Widget _row(String k, double? v, String u, double? d, {String? unit2}) => Divided(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          Expanded(child: Text(k, style: F.inter(size: 11, color: C.textDim))),
          Text.rich(TextSpan(children: [
            TextSpan(text: v == null ? '—' : kgLabel((v * 10).round() / 10), style: F.serif(size: 14, w: FontWeight.w600)),
            if (v != null) TextSpan(text: u, style: F.inter(size: 8.5, color: C.textFaint)),
          ])),
          SizedBox(
            width: 84,
            child: Text(d == null ? '' : changeLabel(d, unit: unit2 ?? u), textAlign: TextAlign.right, style: F.inter(size: 10, color: C.goldBright)),
          ),
        ]),
      );
}

/// 결과지 사진 — 글자가 읽히는 크기면 충분 (서버 한도 약 730KB 안으로)
Future<PickedPhoto?> _pickSheet(BuildContext context) => pickPhoto(context, maxEdge: 1280);

/// 측정값 입력·고치기 시트. [day]가 있으면 그 날 기록을 고친다.
/// AI가 켜져 있으면 '결과지 사진으로 채우기' — 읽은 숫자를 칸에 넣기만 하고, 저장은 회원이 확인한 뒤에 (N6, F-INB-1).
void editBody(BuildContext context, {String? day, PhotoPick pick = _pickSheet}) {
  final today = dayKey(_s.now());
  var on = day ?? today;
  final old = _s.bodyLog[on];
  String t(double? v) => v == null ? '' : kgLabel(v);
  final w = TextEditingController(text: t(old?.weight)), m = TextEditingController(text: t(old?.muscle)), f = TextEditingController(text: t(old?.fatPct));
  String? error, note;
  var reading = false;

  Future<void> readSheet(BuildContext ctx, StateSetter setS) async {
    final p = await pick(ctx);
    if (p == null) return;
    setS(() {
      reading = true;
      error = note = null;
    });
    try {
      final r = await _s.ai.inbody(p.bytes, p.mediaType);
      final found = [r.weight, r.muscle, r.fatPct].where((v) => v != null).length;
      if (r.weight != null) w.text = t(r.weight);
      if (r.muscle != null) m.text = t(r.muscle);
      if (r.fatPct != null) f.text = t(r.fatPct);
      note = found == 0 ? '숫자를 찾지 못했어요. 결과지 윗부분이 잘 보이게 다시 찍거나 직접 적어 주세요' : '결과지에서 $found개를 읽었어요. 맞는지 확인하고 저장해 주세요';
    } on AiException catch (e) {
      note = e.message;
    }
    if (ctx.mounted) setS(() => reading = false);
  }

  Widget field(String label, String unit, TextEditingController c, StateSetter setS, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 92, child: Text(label, style: F.inter(size: 12, color: C.textDim))),
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setS(() => error = null),
                style: F.serif(size: 15, w: FontWeight.w600),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: hint,
                  hintStyle: F.inter(size: 11, color: C.textFaint),
                  suffixText: unit,
                  suffixStyle: F.inter(size: 10, color: C.textFaint),
                  enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
                  focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
                ),
              ),
            ),
          ),
        ]),
      );

  showGoldSheet<void>(
    context,
    title: day == null ? '측정값 입력' : '${dayLabel(day)} 기록',
    disposables: [w, m, f],
    body: (ctx, setS) => SizedBox(
      width: double.infinity,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (day == null) ...[
          Row(children: [
            Expanded(child: Text('측정한 날: ${on == today ? '오늘' : dayLabel(on)}', style: F.inter(size: 12))),
            TapArea(
              label: '측정한 날 바꾸기',
              minSize: 36,
              alignment: Alignment.centerRight,
              onTap: () async {
                final n = _s.now();
                final picked = await showDatePicker(
                  context: ctx,
                  initialDate: DateTime.parse(on),
                  firstDate: DateTime(n.year - 3, n.month, n.day),
                  lastDate: DateTime(n.year, n.month, n.day),
                  helpText: '측정한 날',
                );
                if (picked == null) return;
                on = dayKey(picked);
                final r = _s.bodyLog[on];
                if (r != null) {
                  w.text = t(r.weight);
                  m.text = t(r.muscle);
                  f.text = t(r.fatPct);
                }
                setS(() => error = null);
              },
              child: Text('날짜 바꾸기', style: F.inter(size: 11, color: C.goldBright)),
            ),
          ]),
          const SizedBox(height: 12),
        ],
        if (_s.ai.ready && _s.serverConfig.aiOn('inbody')) ...[
          LineButton(reading ? '결과지를 읽고 있어요…' : '📷 결과지 사진으로 채우기', expand: true, onTap: reading ? null : () => readSheet(ctx, setS)),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note!, style: F.inter(size: 10.5, color: C.textDim, h: 1.5))),
          const SizedBox(height: 12),
        ],
        field('체중', 'kg', w, setS, hint: '꼭 적어 주세요'),
        field('골격근량', 'kg', m, setS, hint: '모르면 비워 두세요'),
        field('체지방률', '%', f, setS, hint: '모르면 비워 두세요'),
        if (error != null) Text(error!, style: F.inter(size: 11, color: C.cHigh)),
        if (day != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: LineButton('이 날 기록 지우기', size: 10.5, onTap: () {
              _s.removeBody(day);
              Navigator.pop(ctx);
              _s.toast('${dayLabel(day)} 기록을 지웠어요');
            }),
          ),
      ]),
    ),
    foot: (ctx, setS) => GoldButton('저장', onTap: () {
      final p = parseBody(w.text, m.text, f.text);
      if (p.record == null) {
        setS(() => error = p.error);
        return;
      }
      _s.saveBody(on, p.record!);
      Navigator.pop(ctx);
      _s.toast('${on == today ? '오늘' : dayLabel(on)} 기록을 저장했어요');
    }),
  );
}
