import 'package:flutter/material.dart';
import '../../data/body.dart';
import '../../data/workout.dart';
import '../../services/body_photos.dart';
import '../../services/photo_picker.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/// 눈바디 사진은 비교용이라 크게 둘 필요가 없다 (저장 용량)
Future<PickedPhoto?> _pickBodyPhoto(BuildContext context) => pickPhoto(context, maxEdge: 1080);

/* ================= 눈바디 · 바디 변화 (F-HOME-14) ================= */
class BodySection extends StatelessWidget {
  /// 사진 고르기 (테스트에서 바꿔 끼움)
  final PhotoPick pick;
  const BodySection({super.key, this.pick = _pickBodyPhoto});

  // 홈은 const로 만들어지므로 사진·기록이 바뀌면 직접 다시 그린다
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build(context));

  Future<void> _addPhoto(BuildContext context) async {
    final p = await pick(context);
    if (p == null) return;
    final day = dayKey(_s.now());
    final id = 'photo-${DateTime.now().microsecondsSinceEpoch}';
    try {
      await saveBodyPhoto(id, p.bytes);
    } catch (_) {
      _s.toast('사진을 저장하지 못했어요. 저장 공간을 확인해 주세요');
      return;
    }
    final old = _s.setBodyPhoto(day, id);
    if (old != null) await deleteBodyPhoto(old);
    _s.toast(old == null ? '오늘 눈바디를 저장했어요' : '오늘 눈바디를 새 사진으로 바꿨어요');
  }

  void _openPhoto(BuildContext context, String day) {
    final id = _s.bodyPhotos[day];
    if (id == null) return;
    final w = _s.bodyLog[day]?.weight;
    showGoldSheet<void>(
      context,
      title: '${dayLabel(day)} 눈바디${w == null ? '' : ' · ${kgLabel(w)}kg'}',
      body: (ctx, _) => Column(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .55),
          child: _Photo(id, fit: BoxFit.contain, label: '${dayLabel(day)} 눈바디 사진'),
        ),
        const SizedBox(height: 12),
        LineButton('이 사진 지우기', size: 10.5, onTap: () async {
          final removed = _s.removeBodyPhoto(day);
          Navigator.pop(ctx);
          if (removed != null) await deleteBodyPhoto(removed);
          _s.toast('${dayLabel(day)} 사진을 지웠어요');
        }),
      ]),
    );
  }

  Widget _build(BuildContext context) {
    final h = bodyHistory(_s.bodyLog);
    final photos = _s.bodyPhotos.keys.toList()..sort();
    // 사진이 있으면 처음 사진 · 최근 사진, 없으면 처음 · 최근 인바디 기록의 날짜
    final String? beforeDay, afterDay;
    if (photos.isNotEmpty) {
      beforeDay = photos.first;
      afterDay = photos.length < 2 ? null : photos.last;
    } else {
      beforeDay = h.isEmpty ? null : h.first.key;
      afterDay = h.length < 2 ? null : h.last.key;
    }
    final first = h.isEmpty ? null : h.first, last = h.length < 2 ? null : h.last;

    Widget shot(bool after) {
      final day = after ? afterDay : beforeDay;
      final id = day == null ? null : _s.bodyPhotos[day];
      final w = day == null ? null : _s.bodyLog[day]?.weight;
      final k = after ? '최근' : '시작';
      return Expanded(
        child: Container(
          margin: EdgeInsets.only(right: after ? 0 : 10),
          decoration: BoxDecoration(border: Border.all(color: C.hairlineSoft)),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
              child: Row(children: [
                Expanded(child: Text(day == null ? '$k · 기록 없음' : '$k · ${dayLabel(day)}', style: F.inter(size: 9.5, color: C.textDim))),
                Text.rich(TextSpan(children: [
                  TextSpan(text: w == null ? '—' : kgLabel(w), style: F.serif(size: 13, w: FontWeight.w600, color: after ? C.goldBright : C.ivory)),
                  TextSpan(text: ' kg', style: F.inter(size: 9, color: C.textFaint)),
                ])),
              ]),
            ),
            Container(
              height: 158,
              decoration: BoxDecoration(color: after ? null : C.panel, gradient: after ? softGold(.13) : null),
              child: Stack(children: [
                if (id != null)
                  Positioned.fill(
                    child: TapArea(
                      label: '${dayLabel(day!)} 눈바디 사진 크게 보기',
                      onTap: () => _openPhoto(context, day),
                      child: _Photo(id, fit: BoxFit.cover),
                    ),
                  )
                else
                  Center(child: BodySilhouette(after: after)),
                Positioned(
                  top: 9,
                  left: 9,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: after ? C.gold : C.charcoal, border: Border.all(color: after ? C.gold : C.hairlineSoft)),
                      child: Text(after ? 'AFTER' : 'BEFORE', style: F.inter(size: 8, w: FontWeight.w700, ls: .1, color: after ? C.ink : C.textDim)),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
    }

    final now = (last ?? first)?.value;
    String v(double? x) => x == null ? '—' : kgLabel(x);
    String d(double? x, String u) => last == null ? (first == null ? '기록 없음' : '첫 기록') : x == null ? '—' : changeLabel(x, unit: u);
    Widget bm(String k, String v, String u, String d) => Expanded(
          child: Box(
            margin: const EdgeInsets.symmetric(horizontal: 4.5),
            padding: const EdgeInsets.fromLTRB(6, 11, 6, 10),
            child: Column(children: [
              Text(k, style: F.inter(size: 9.5, color: C.textDim)),
              const SizedBox(height: 4),
              Text.rich(TextSpan(children: [TextSpan(text: v, style: F.serif(size: 18, w: FontWeight.w600)), TextSpan(text: u, style: F.inter(size: 8.5, color: C.textDim))])),
              const SizedBox(height: 5),
              Text(d, style: F.inter(size: 9, color: C.cLow, w: FontWeight.w500)),
            ]),
          ),
        );
    final today = _s.bodyPhotos.containsKey(dayKey(_s.now()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('🪞 눈바디 · 바디 변화', 'Body Progress', '같은 각도로 찍은 사진과 체성분으로 몸의 변화를 눈으로 확인해요.'),
      Row(children: [shot(false), shot(true)]),
      const SizedBox(height: 10),
      LineButton(today ? '📷 오늘 사진 다시 찍기' : '📷 오늘 눈바디 찍기', expand: true, onTap: () => _addPhoto(context)),
      const SizedBox(height: 10),
      Row(children: [
        bm('체중', v(now?.weight), 'kg', d(bodyChange(first?.value.weight, last?.value.weight), '')),
        bm('체지방률', v(now?.fatPct), '%', d(bodyChange(first?.value.fatPct, last?.value.fatPct), '%p')),
        bm('골격근량', v(now?.muscle), 'kg', d(bodyChange(first?.value.muscle, last?.value.muscle), '')),
      ]),
      const SizedBox(height: 11),
      Text(
        bodyPhotosPersist
            ? '🔒 사진은 이 휴대폰에만 저장되고 서버로 보내지 않아요. 같은 장소·조명·자세로 찍으면 비교가 쉬워요.'
            : '🔒 웹 데모에서는 사진을 저장하지 않아요 — 앱을 닫으면 사라져요.',
        style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300, h: 1.5),
      ),
      GestureDetector(
        onTap: () => _s.go(AppPage.inbody),
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(border: Border.all(color: C.hairline)),
          child: Row(children: [
            Expanded(child: Text(h.isEmpty ? '📋 인바디 리포트 · 체중·골격근량·체지방률 입력하기' : '📋 인바디 리포트 보기 · 변화·기록·기초대사량', style: F.inter(size: 10.5, color: C.goldBright))),
            Text('›', style: F.inter(size: 12, color: C.goldBright)),
          ]),
        ),
      ),
    ]);
  }
}

/// 기기에 저장된 사진 한 장 (읽는 중·없으면 빈 칸)
class _Photo extends StatelessWidget {
  final String id;
  final BoxFit fit;
  final String? label;
  const _Photo(this.id, {required this.fit, this.label});

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: loadBodyPhoto(id),
        builder: (context, snap) {
          final bytes = snap.data;
          if (bytes == null) {
            return Center(child: Text(snap.connectionState == ConnectionState.done ? '사진을 찾지 못했어요' : '', style: F.inter(size: 10, color: C.textFaint)));
          }
          return Image.memory(bytes, fit: fit, width: double.infinity, semanticLabel: label, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox());
        },
      );
}
