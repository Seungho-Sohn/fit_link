import 'package:flutter/material.dart';
import '../data/pt.dart';
import '../services/pt_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'b2b_screen.dart' show B2BFilters;

AppState get _s => AppState.I;

/* ================= 운영자 전용관 → PT 예약 관리 (N7-3, D-036) ================= */
// 승인된 운영자가 우리 헬스장 트레이너를 올리고, 회원 요청을 수락(희망 시간 중 하나)·거절(사유)한다.
// 회원 전화번호는 이 화면에서만 보인다. 알림이 아직 없어서 들어올 때마다 새로 받는다.
class OperatorPtView extends StatefulWidget {
  final B2BFilters filters;
  const OperatorPtView(this.filters, {super.key});
  @override
  State<OperatorPtView> createState() => _OperatorPtViewState();
}

class _OperatorPtViewState extends State<OperatorPtView> {
  B2BFilters get _f => widget.filters;
  bool _asked = false; // 이 화면에 들어올 때 한 번 새로 받기

  StepTitle get _header => StepTitle(eyebrow: '← 전용관', onBack: () => _s.goB2B(B2BPage.home), title: 'PT 예약 관리', titleSize: 22, desc: '우리 헬스장 트레이너를 올리고, 회원의 PT 요청을 수락하거나 거절해요. 결제는 헬스장에서 직접 받아요.');

  Widget _frame(List<Widget> children, {List<Widget> footer = const []}) => ScreenFrame(header: _header, footer: footer, children: children);

  Widget _loading(String text) => Padding(padding: const EdgeInsets.only(top: 30), child: Center(child: Text(text, style: F.inter(size: 12, color: C.textDim))));

  Widget _retry(String error, VoidCallback onTap) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HintCard('불러오지 못했어요.', error, top: 0),
        const SizedBox(height: 14),
        LineButton('다시 시도', onTap: onTap),
      ]);

  @override
  Widget build(BuildContext context) {
    if (!_s.pt.ready) {
      return _frame(const [
        HintCard('서버에 연결된 앱에서 쓸 수 있어요.', '승인된 헬스장 운영자가 트레이너를 올리면 회원이 희망 시간을 골라 PT를 요청해요. 운영자는 여기서 요청을 확인하고 시간 하나로 수락하거나 사유를 적어 거절해요.', top: 0),
      ]);
    }
    if (!_s.member) {
      return _frame(
        const [HintCard('카카오 회원 + 승인된 운영자만 쓸 수 있어요.', '로그인한 뒤 보유 기구 등록 화면에서 운영자 신청을 보내 주세요. 짐파인드 운영팀이 확인하면 이 화면을 쓸 수 있어요.', top: 0)],
        footer: [GoldButton(_s.kakao.available ? '카카오로 로그인' : '카카오 로그인 준비 중', upper: false, onTap: _s.kakao.available ? _s.loginKakao : null)],
      );
    }
    if (!_s.operatorLoaded) {
      if (!_s.operatorLoading && _s.operatorError == null) WidgetsBinding.instance.addPostFrameCallback((_) => _s.loadOperator());
      return _frame([_s.operatorError == null ? _loading('운영자 정보를 불러오는 중…') : _retry(_s.operatorError!, _s.loadOperator)]);
    }
    final operated = _s.operatedGyms;
    if (operated.isEmpty) {
      return _frame(
        const [HintCard('승인된 운영자만 쓸 수 있어요.', '보유 기구 등록 화면에서 운영자 신청을 보내 주세요. 짐파인드 운영팀이 사업자등록증·전화로 확인한 뒤 승인해 드려요.', top: 0)],
        footer: [GoldButton('운영자 신청하러 가기', upper: false, onTap: () => _s.goB2B(B2BPage.gear))],
      );
    }
    final gym = operated.contains(_f.opGym) ? _f.opGym! : operated.first;
    final data = _s.gymPt[gym];
    if (!_asked || data == null) {
      if (!_s.gymPtLoading && (_s.gymPtError == null || !_asked)) {
        _asked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _s.loadGymPt(gym));
      }
    }
    final chips = operated.length > 1
        ? [
            Wrap(runSpacing: 8, children: [
              for (final g in operated)
                SelChip(g, on: g == gym, onTap: () => setState(() {
                      _f.opGym = g;
                      if (_s.gymPt[g] == null) _s.loadGymPt(g);
                    })),
            ]),
            const SizedBox(height: 12),
          ]
        : const <Widget>[];
    if (data == null) {
      return _frame([...chips, _s.gymPtError == null ? _loading('PT 정보를 불러오는 중…') : _retry(_s.gymPtError!, () => _s.loadGymPt(gym))]);
    }
    final pending = data.requests.where((r) => r.status == PtStatus.pending).toList();
    final done = data.requests.where((r) => r.status != PtStatus.pending).toList();
    return _frame(
      [
        ...chips,
        HintCard('$gym · 답 기다리는 요청 ${pending.length}건.', '회원 전화번호는 예약 확인 연락에만 써 주세요. 알림은 아직 없어서 이 화면에서 확인해요.', top: 0),
        Align(
          alignment: Alignment.centerRight,
          child: TapArea(
            onTap: () => _s.loadGymPt(gym),
            label: '요청 새로 받기',
            minSize: 36,
            alignment: Alignment.centerRight,
            child: Text(_s.gymPtLoading ? '받는 중…' : '새로 받기 ↻', style: F.inter(size: 11, color: C.gold)),
          ),
        ),
        SectHead('답 기다리는 요청', more: '${pending.length}건', top: 6),
        if (pending.isEmpty) Text('지금 답할 요청이 없어요.', style: F.inter(size: 11, color: C.textFaint)),
        for (final r in pending) _request(gym, r),
        SectHead('트레이너', more: '${data.trainers.length}명', top: 22),
        if (data.trainers.isEmpty) Text('아직 올린 트레이너가 없어요. 아래 버튼으로 올리면 회원 앱 홈에 바로 보여요.', style: F.inter(size: 11, color: C.textFaint, h: 1.5)),
        for (final t in data.trainers) _trainer(gym, t),
        if (done.isNotEmpty) ...[
          SectHead('지난 요청', more: '최근 60일 ${done.length}건', top: 22),
          for (final r in done) _request(gym, r),
        ],
      ],
      footer: [GoldButton('트레이너 올리기', upper: false, onTap: () => _editTrainer(gym))],
    );
  }

  Widget _request(String gym, PtRequest r) {
    final open = r.status == PtStatus.pending;
    return Box(
      margin: const EdgeInsets.only(bottom: 9),
      border: open ? C.goldDim : C.hairlineSoft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${r.trainerName} 트레이너${r.goal.isEmpty ? '' : ' · ${r.goal}'}', style: F.inter(size: 12, w: FontWeight.w500))),
          Text(open ? '요청 ${ptWhen(r.createdAt).split(' ').first}' : r.status.label, style: F.inter(size: 10, color: open ? C.goldBright : C.textFaint)),
        ]),
        const SizedBox(height: 5),
        Text(
          switch (r.status) {
            PtStatus.accepted => '확정: ${ptWhen(r.confirmedAt ?? r.slots.first)}',
            PtStatus.rejected => '거절 사유: ${r.reason ?? '-'}',
            PtStatus.canceled => '회원이 취소했어요 · 희망 시간 ${r.slots.map(ptWhen).join(' · ')}',
            PtStatus.pending => '희망 시간\n${r.slots.map((s) => '· ${ptWhen(s)}').join('\n')}',
          },
          style: F.inter(size: 11, color: C.textDim, h: 1.5),
        ),
        if (r.phone != null && r.status != PtStatus.canceled) ...[
          const SizedBox(height: 5),
          SelectableText('연락처 ${ptPhoneLabel(r.phone!)}', style: F.inter(size: 11.5, color: C.ivory)),
        ],
        if (r.note.isNotEmpty) ...[const SizedBox(height: 4), Text('메모: ${r.note}', style: F.inter(size: 10.5, color: C.textDim, h: 1.45))],
        if (open) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: LineButton('수락 (시간 고르기)', size: 10.5, padding: const EdgeInsets.all(9), onTap: () => _accept(gym, r))),
            const SizedBox(width: 8),
            Expanded(child: LineButton('거절', size: 10.5, padding: const EdgeInsets.all(9), onTap: () => _reject(gym, r))),
          ]),
        ],
      ]),
    );
  }

  Widget _trainer(String gym, PtTrainer t) => Box(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${t.name} 트레이너', style: F.inter(size: 12.5, w: FontWeight.w500))),
            if (t.hidden) Text('운영팀이 숨김', style: F.inter(size: 10, color: C.cHigh)),
          ]),
          const SizedBox(height: 4),
          Text([...t.specialties, ptPrice(t.price)].join(' · '), style: F.inter(size: 10.5, color: C.goldBright)),
          if (t.intro.isNotEmpty) ...[const SizedBox(height: 4), Text(t.intro, style: F.inter(size: 10.5, color: C.textDim, h: 1.45))],
          if (t.hidden) ...[const SizedBox(height: 4), Text('회원 앱에 보이지 않아요. 문의: gymvia.cs@gmail.com', style: F.inter(size: 10, color: C.textFaint))],
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TapArea(onTap: () => _editTrainer(gym, t), label: '${t.name} 트레이너 고치기', minSize: 36, child: Text('고치기', style: F.inter(size: 11, color: C.gold))),
            const SizedBox(width: 14),
            TapArea(onTap: () => _removeTrainer(gym, t), label: '${t.name} 트레이너 내리기', minSize: 36, child: Text('내리기', style: F.inter(size: 11, color: C.textDim))),
          ]),
        ]),
      );

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: F.inter(size: 12.5, color: C.textFaint),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
      );

  Widget _label(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 7), child: Text(t, style: F.inter(size: 10.5, color: C.textDim, ls: .02)));

  Future<void> _editTrainer(String gym, [PtTrainer? t]) async {
    final name = TextEditingController(text: t?.name ?? ''), price = TextEditingController(text: t?.price?.toString() ?? ''), intro = TextEditingController(text: t?.intro ?? '');
    final spec = <String>[...?t?.specialties];
    var error = '', saving = false;
    await showGoldSheet(
      context,
      title: t == null ? '트레이너 올리기' : '${t.name} 트레이너 고치기',
      disposables: [name, price, intro],
      body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('이름 *'),
        TextField(controller: name, maxLength: 20, style: F.inter(size: 12.5), decoration: _deco('예: 박강현')),
        _label('전문 분야 (3개까지)'),
        Wrap(runSpacing: 8, children: [
          for (final s in {...ptSpecialties, ...spec})
            SelChip(s, on: spec.contains(s), onTap: () => setS(() {
                  if (spec.contains(s)) {
                    spec.remove(s);
                  } else if (spec.length < 3) {
                    spec.add(s);
                  }
                })),
        ]),
        _label('회당 가격 (원, 비우면 "가격 상담")'),
        TextField(controller: price, keyboardType: TextInputType.number, style: F.inter(size: 12.5), decoration: _deco('예: 55000')),
        _label('소개'),
        TextField(controller: intro, maxLines: 3, maxLength: 300, style: F.inter(size: 12.5), decoration: _deco('경력, 자격, 수업 방식 등')),
        if (error.isNotEmpty) Text(error, style: F.inter(size: 10.5, color: C.cHigh)),
      ]),
      foot: (ctx, setS) => GoldButton(saving ? '저장하는 중…' : '저장하고 회원 앱에 보이기', upper: false, onTap: saving
          ? null
          : () async {
              final n = name.text.trim();
              final p = price.text.replaceAll(RegExp(r'[\s,원]'), '');
              final won = p.isEmpty ? null : int.tryParse(p);
              if (n.isEmpty) return setS(() => error = '이름을 적어 주세요');
              if (p.isNotEmpty && (won == null || won < 0 || won > 1000000)) return setS(() => error = '회당 가격은 0 ~ 1,000,000원 숫자로 적어 주세요');
              setS(() => saving = true);
              final ok = await _s.saveTrainer(gym, (name: n, specialties: spec, price: won, intro: intro.text.trim()), id: t?.id);
              if (!ctx.mounted) return;
              ok ? Navigator.pop(ctx) : setS(() => saving = false);
            }),
    );
  }

  Future<void> _removeTrainer(String gym, PtTrainer t) => showGoldSheet(
        context,
        title: '${t.name} 트레이너 내리기',
        body: (ctx, setS) => Text('회원 앱에서 바로 빠져요. 답을 기다리던 요청은 "트레이너 정보가 내려갔어요"라는 사유로 거절돼요. 지난 요청 기록은 남아요.', style: F.inter(size: 12, color: C.textDim, h: 1.55)),
        foot: (ctx, setS) => GoldButton('내리기', upper: false, onTap: () async {
          Navigator.pop(ctx);
          await _s.removeTrainer(gym, t);
        }),
      );

  Future<void> _accept(String gym, PtRequest r) => showGoldSheet(
        context,
        title: '확정할 시간 고르기',
        body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('회원이 고른 희망 시간 중 하나로 확정해요. 회원 앱에 확정 시간이 보여요.', style: F.inter(size: 11.5, color: C.textDim, h: 1.5)),
          const SizedBox(height: 8),
          for (final s in r.slots)
            TapArea(
              onTap: () async {
                Navigator.pop(ctx);
                await _s.decidePt(gym, r, slot: s);
              },
              label: '${ptWhen(s)}로 수락',
              minSize: 48,
              alignment: Alignment.centerLeft,
              child: Row(children: [const Icon(Icons.event_available_outlined, size: 20, color: C.goldBright), const SizedBox(width: 12), Text(ptWhen(s), style: F.inter(size: 14))]),
            ),
        ]),
      );

  Future<void> _reject(String gym, PtRequest r) async {
    final reason = TextEditingController();
    var error = false;
    await showGoldSheet(
      context,
      title: '거절 사유',
      disposables: [reason],
      body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('회원 앱에 그대로 보여요. 정중하게 적어 주세요.', style: F.inter(size: 11.5, color: C.textDim, h: 1.5)),
        const SizedBox(height: 10),
        Wrap(runSpacing: 8, children: [
          for (final q in const ['희망 시간이 모두 마감됐어요', '트레이너 일정이 맞지 않아요', '전화로 다른 시간을 안내해 드릴게요'])
            SelChip(q, on: reason.text == q, onTap: () => setS(() => reason.text = q)),
        ]),
        const SizedBox(height: 10),
        TextField(controller: reason, maxLength: 200, maxLines: 2, onChanged: (_) => setS(() {}), style: F.inter(size: 12.5), decoration: _deco('직접 적기')),
        if (error) Text('사유를 적어 주세요', style: F.inter(size: 10.5, color: C.cHigh)),
      ]),
      foot: (ctx, setS) => GoldButton('거절하기', upper: false, onTap: () async {
        final why = reason.text.trim();
        if (why.isEmpty) return setS(() => error = true);
        Navigator.pop(ctx);
        await _s.decidePt(gym, r, reason: why);
      }),
    );
  }
}
