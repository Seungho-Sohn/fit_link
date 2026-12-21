import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../data/pt.dart';
import '../../services/pt_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= PT 트레이너 + 예약 요청 (N7-3, D-036) ================= */
// 승인된 헬스장 운영자가 올린 트레이너 → 희망 시간 1~3개 + 전화번호로 요청 → 헬스장이 수락(시간 확정)·거절(사유). 결제는 현장.
// 서버 연결 전(웹 데모·테스트)은 예시 트레이너만 보이고 요청을 보내지 않는다.

String ptGymName(String gymId) => _s.gymById(gymId)?.name ?? gymId;

/// 예시 트레이너 (서버 연결 전)
List<PtTrainer> get demoTrainers => [
      for (final (i, t) in trainers.indexed)
        PtTrainer(id: 'demo-$i', gymId: gyms.where((g) => g.name == t.gym).firstOrNull?.id ?? t.gym, name: t.nm, specialties: t.spec, price: t.price),
    ];

class TrainerSection extends StatelessWidget {
  const TrainerSection({super.key});

  /// 내 헬스장(체인 패스)에 있는 트레이너 먼저
  List<PtTrainer> _list() {
    if (!_s.pt.ready) return demoTrainers;
    final mine = {for (final g in _s.gymsForMe) g.id};
    return [..._s.ptTrainers.where((t) => mine.contains(t.gymId)), ..._s.ptTrainers.where((t) => !mine.contains(t.gymId))];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final server = _s.pt.ready;
    if (server && !_s.ptLoaded && !_s.ptLoading && _s.ptError == null) WidgetsBinding.instance.addPostFrameCallback((_) => _s.loadPt());
    final list = _list();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ProgHead('🎯 PT 트레이너', 'Personal Trainer',
          server ? '제휴 헬스장 트레이너에게 희망 시간을 골라 PT를 요청하세요. 헬스장이 확인하고 시간을 확정해 드려요. 결제는 헬스장에서 해요.' : '예시 트레이너예요. 앱에서 로그인하면 제휴 헬스장 트레이너에게 PT를 요청할 수 있어요.'),
      if (_s.ptRequests.isNotEmpty) ...[const MyPtCard(), const SizedBox(height: 12)],
      if (server && !_s.ptLoaded)
        _s.ptError == null
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Center(child: Text('트레이너를 불러오는 중…', style: F.inter(size: 12, color: C.textDim))))
            : Box(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Expanded(child: Text(_s.ptError!, style: F.inter(size: 11, color: C.textDim, h: 1.4))),
                  LineButton('다시 시도', size: 10, padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), onTap: _s.loadPt),
                ]),
              )
      else if (list.isEmpty)
        const HintCard('아직 트레이너를 올린 제휴 헬스장이 없어요.', '헬스장 운영자라면 마이 → 헬스장 운영자 전용관 → PT 예약 관리에서 트레이너를 올릴 수 있어요.', top: 0)
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in list) _card(context, t, demo: !server),
          ]),
        ),
    ]);
  }

  Widget _card(BuildContext context, PtTrainer t, {required bool demo}) => Box(
        width: 210,
        margin: const EdgeInsets.only(right: 11),
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(t.name.characters.first, size: 46, border: C.goldDim, serif: true),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t.name} 트레이너', style: F.kr(size: 13)),
                const SizedBox(height: 3),
                Text(ptGymName(t.gymId), style: F.inter(size: 9.5, color: C.goldBright)),
              ]),
            ),
          ]),
          const SizedBox(height: 11),
          if (t.specialties.isNotEmpty) Wrap(spacing: 5, runSpacing: 5, children: [for (final sp in t.specialties) Tag(sp, color: C.textDim, size: 8.5)]),
          if (t.intro.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(t.intro, maxLines: 2, overflow: TextOverflow.ellipsis, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300, h: 1.4)),
          ],
          const SizedBox(height: 10),
          Text(ptPrice(t.price), style: t.price == null ? F.inter(size: 11, color: C.textDim) : F.gnum(size: 15)),
          const SizedBox(height: 13),
          LineButton('PT 요청하기', expand: true, size: 10.5, padding: const EdgeInsets.all(9), onTap: () => openPtRequest(context, t, demo: demo)),
        ]),
      );
}

/// 홈: 내 예약 요청 요약 (가장 최근 진행 중인 요청)
class MyPtCard extends StatelessWidget {
  const MyPtCard({super.key});

  @override
  Widget build(BuildContext context) {
    final open = _s.ptRequests.where((r) => r.status.open).toList();
    final top = open.firstOrNull ?? _s.ptRequests.first;
    final text = switch (top.status) {
      PtStatus.accepted => '${top.trainerName} 트레이너 · ${ptWhen(top.confirmedAt ?? top.slots.first)} 확정',
      PtStatus.pending => '${top.trainerName} 트레이너 · 헬스장 확인 중',
      _ => '${top.trainerName} 트레이너 · ${top.status.label}',
    };
    return Box(
      onTap: () => openMyPtRequests(context),
      border: C.goldDim,
      gradient: softGold(.10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        const Icon(Icons.event_available_outlined, size: 20, color: C.goldBright),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('내 예약 요청 ${open.length}건 진행 중', style: F.inter(size: 11.5, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(text, style: F.inter(size: 10, color: C.textDim, h: 1.4)),
          ]),
        ),
        Text('보기 ›', style: F.inter(size: 9.5, color: C.goldBright)),
      ]),
    );
  }
}

TextStyle get _body => F.inter(size: 11, color: C.textDim, h: 1.5);

Future<void> _askLogin(BuildContext context) => showGoldSheet(
      context,
      title: '회원만 요청할 수 있어요',
      body: (ctx, setS) => Text('PT 예약 요청은 카카오로 로그인한 회원만 보낼 수 있어요. 헬스장이 수락하거나 거절하면 "내 예약 요청"에서 확인할 수 있어요.', style: _body),
      foot: (ctx, setS) => GoldButton(_s.kakao.available ? '카카오로 로그인' : '확인', upper: false, onTap: () async {
        Navigator.pop(ctx);
        if (_s.kakao.available) {
          await _s.loginKakao();
        } else {
          _s.toast('카카오 로그인은 앱(안드로이드)에서 할 수 있어요');
        }
      }),
    );

/// PT 요청 시트 — 희망 시간 1~3개 · 목표 · 전화번호 · 메모
Future<void> openPtRequest(BuildContext context, PtTrainer t, {bool demo = false}) async {
  if (!demo && !_s.member) return _askLogin(context);
  final now = _s.now();
  final days = ptDays(now);
  var day = 0;
  final picked = <DateTime>[];
  String? goal;
  var showErrors = false, sending = false;
  final phone = TextEditingController(), note = TextEditingController();

  Widget label(String text, {bool req = false}) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: text, style: F.inter(size: 10.5, color: C.textDim, ls: .02)),
          if (req) TextSpan(text: ' *', style: F.inter(size: 10.5, color: C.cHigh)),
        ])),
      );
  Widget err(String? text) => text == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text(text, style: F.inter(size: 10, color: C.cHigh)));
  InputDecoration deco(String hint, {bool bad = false}) => InputDecoration(
        hintText: hint,
        hintStyle: F.inter(size: 12.5, color: C.textFaint),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: bad ? C.cHigh : C.hairlineSoft)),
        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
      );

  await showGoldSheet(
    context,
    title: '${t.name} 트레이너 PT 요청',
    disposables: [phone, note],
    body: (ctx, setS) {
      final phoneBad = showErrors && ptPhone(phone.text) == null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${ptGymName(t.gymId)} · ${ptPrice(t.price)}${t.specialties.isEmpty ? '' : ' · ${t.specialties.join(', ')}'}', style: F.inter(size: 11, color: C.goldBright, h: 1.4)),
        if (t.intro.isNotEmpty) ...[const SizedBox(height: 6), Text(t.intro, style: _body)],
        label('희망 시간 (최대 $ptMaxSlots개)', req: true),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, d) in days.indexed)
              TapArea(
                onTap: () => setS(() => day = i),
                label: '${d.month}월 ${d.day}일 ${ptDayLabel(d, now)}',
                selected: i == day,
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(border: Border.all(color: i == day ? C.gold : C.hairlineSoft), gradient: i == day ? softGold(.14) : null),
                  child: Column(children: [
                    Text(ptDayLabel(d, now), style: F.inter(size: 9, color: i == day ? C.goldBright : C.textDim)),
                    const SizedBox(height: 3),
                    Text('${d.day}', style: F.serif(size: 14, w: FontWeight.w600)),
                  ]),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        FlexGrid(
          columns: 4, ratio: 2.4, hSpacing: 7, vSpacing: 7,
          children: [
            for (final h in ptHours)
              Builder(builder: (_) {
                final at = DateTime(days[day].year, days[day].month, days[day].day, h);
                final past = !at.isAfter(now);
                final on = picked.contains(at);
                return TapArea(
                  onTap: past
                      ? null
                      : () => setS(() {
                            if (on) {
                              picked.remove(at);
                            } else if (picked.length >= ptMaxSlots) {
                              _s.toast('희망 시간은 $ptMaxSlots개까지 고를 수 있어요');
                            } else {
                              picked
                                ..add(at)
                                ..sort();
                            }
                          }),
                  label: '$h시${past ? ' (지난 시간)' : ''}',
                  selected: on,
                  minSize: 24,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border.all(color: on ? C.gold : C.hairlineSoft), gradient: on ? softGold(.14) : null),
                    child: Text('${h.toString().padLeft(2, '0')}:00',
                        style: F.inter(size: 11, color: past ? C.textFaint : (on ? C.ivory : C.textDim)).copyWith(decoration: past ? TextDecoration.lineThrough : null)),
                  ),
                );
              }),
          ],
        ),
        if (picked.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in picked)
              TapArea(
                onTap: () => setS(() => picked.remove(p)),
                label: '${ptWhen(p)} 빼기',
                minSize: 32,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(border: Border.all(color: C.gold), borderRadius: BorderRadius.circular(20)),
                  child: Text('${ptWhen(p)}  ✕', style: F.inter(size: 10.5, color: C.goldBright)),
                ),
              ),
          ]),
        ],
        err(showErrors && picked.isEmpty ? '희망 시간을 1개 이상 골라 주세요' : null),
        label('목표 (선택)'),
        Wrap(runSpacing: 8, children: [
          for (final g in ptGoals) SelChip(g, on: goal == g, onTap: () => setS(() => goal = goal == g ? null : g)),
        ]),
        label('연락받을 전화번호', req: true),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          onChanged: showErrors ? (_) => setS(() {}) : null,
          style: F.inter(size: 12.5),
          decoration: deco('010-1234-5678', bad: phoneBad),
        ),
        err(phoneBad ? '전화번호를 확인해 주세요' : null),
        label('메모 (선택)'),
        TextField(controller: note, maxLines: 2, maxLength: 300, style: F.inter(size: 12.5), decoration: deco('운동 경력, 아픈 곳, 연락 가능한 시간 등')),
        Text('전화번호와 메모는 이 헬스장 운영자에게만 보이고, 예약 확인 연락에만 써요. PT 비용은 헬스장에서 직접 결제해요.', style: F.inter(size: 9.5, color: C.textFaint, h: 1.45)),
      ]);
    },
    foot: (ctx, setS) => GoldButton(
      sending ? '보내는 중…' : (picked.isEmpty ? 'PT 요청 보내기' : '희망 시간 ${picked.length}개로 PT 요청 보내기'),
      upper: false,
      onTap: sending
          ? null
          : () async {
              setS(() => showErrors = true);
              final digits = ptPhone(phone.text);
              if (picked.isEmpty || digits == null) return;
              if (demo) {
                Navigator.pop(ctx);
                _s.toast('예시 트레이너라 요청은 보내지 않았어요 · 앱에서 로그인하면 실제 헬스장에 요청돼요');
                return;
              }
              setS(() => sending = true);
              final error = await _s.requestPt(t, slots: [...picked], phone: digits, goal: goal ?? '', note: note.text.trim());
              if (!ctx.mounted) return;
              if (error == null) {
                Navigator.pop(ctx);
              } else {
                setS(() => sending = false);
                _s.toast(error);
              }
            },
    ),
  );
}

/// 내 예약 요청 (홈 카드 · 마이)
Future<void> openMyPtRequests(BuildContext context) {
  if (_s.pt.ready && _s.member) _s.loadPt();
  return showGoldSheet(
    context,
    title: '내 PT 예약 요청',
    body: (ctx, setS) => ListenableBuilder(
      listenable: _s,
      builder: (ctx, _) {
        final list = _s.ptRequests;
        if (list.isEmpty) {
          return Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text('아직 보낸 요청이 없어요. 홈의 PT 트레이너에서 요청할 수 있어요.', style: _body));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final r in list)
            Box(
              margin: const EdgeInsets.only(bottom: 9),
              border: r.status == PtStatus.accepted ? C.gold : (r.status == PtStatus.pending ? C.goldDim : C.hairlineSoft),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${r.trainerName} 트레이너 · ${ptGymName(r.gymId)}', style: F.inter(size: 12, w: FontWeight.w500))),
                  Text(r.status.label, style: F.inter(size: 10.5, color: switch (r.status) { PtStatus.accepted => C.goldBright, PtStatus.rejected => C.cHigh, PtStatus.pending => C.ivory, _ => C.textFaint })),
                ]),
                const SizedBox(height: 5),
                Text(
                  switch (r.status) {
                    PtStatus.accepted => '확정 시간: ${ptWhen(r.confirmedAt ?? r.slots.first)}\n헬스장에서 남겨 주신 번호로 연락드릴 수 있어요. 결제는 헬스장에서 해요.',
                    PtStatus.rejected => '사유: ${r.reason ?? '-'}',
                    _ => '희망 시간: ${r.slots.map(ptWhen).join(' · ')}',
                  },
                  style: _body,
                ),
                if (r.status.open)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TapArea(
                      onTap: () => _s.cancelPt(r),
                      label: '${r.trainerName} 트레이너 요청 취소',
                      minSize: 36,
                      alignment: Alignment.centerRight,
                      child: Text('요청 취소', style: F.inter(size: 11, color: C.textDim)),
                    ),
                  ),
              ]),
            ),
        ]);
      },
    ),
  );
}
