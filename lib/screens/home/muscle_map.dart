import 'package:flutter/material.dart';
import '../../data/workout_stats.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

const _lowFill = Color(0xFF4A443A);

Color _barColor(Balance b) => switch (b) { Balance.enough => C.goldBright, Balance.normal => C.goldDim, Balance.low => C.cHigh };
Color _textColor(Balance b) => switch (b) { Balance.enough => C.goldBright, Balance.normal => C.textDim, Balance.low => C.cHigh };
Color _fill(Balance b) => switch (b) { Balance.enough => C.goldBright, Balance.normal => C.goldDim, Balance.low => _lowFill };

/* ================= 근육 밸런스 (최근 7일 부위별 완료 세트) ================= */
class MuscleMap extends StatelessWidget {
  const MuscleMap({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build());

  Widget _build() {
    final sets = partSets(_s.workoutLog, _s.now());
    final top = sets.values.fold(weeklySetTarget, (m, n) => n > m ? n : m);
    final empty = sets.values.every((n) => n == 0);
    final weak = weakestPart(sets);
    final level = {for (final p in balanceParts) p: balanceOf(sets[p]!)};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ProgHead('🗺️ 근육 밸런스', 'Muscle Map', '최근 7일 부위별 완료 세트예요. 덜 한 부위를 채워 균형 있게 키워요.'),
      Box(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(children: [
          ExcludeSemantics(child: SizedBox(width: 104, height: 196, child: CustomPaint(painter: _MusclePainter(level)))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(children: [
              for (final p in balanceParts)
                Semantics(
                  label: '$p ${sets[p]}세트, ${level[p]!.label}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 30, child: Text(p, style: F.inter(size: 11))),
                      const SizedBox(width: 8),
                      Expanded(child: Bar(sets[p]! / top, height: 6, color: _barColor(level[p]!))),
                      const SizedBox(width: 8),
                      SizedBox(width: 38, child: Text('${sets[p]}세트', textAlign: TextAlign.right, style: F.inter(size: 9.5, color: C.textDim))),
                      SizedBox(width: 30, child: Text(level[p]!.label, textAlign: TextAlign.right, style: F.inter(size: 8.5, color: _textColor(level[p]!)))),
                    ]),
                  ),
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text('기준: 부위별 주 $weeklySetTarget세트', style: F.inter(size: 8.5, color: C.textFaint)),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 11),
      ExcludeSemantics(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final b in Balance.values) ...[
            Container(width: 8, height: 8, color: _fill(b)),
            const SizedBox(width: 4),
            Text(b == Balance.enough ? '충분 ($weeklySetTarget+)' : (b == Balance.normal ? '보통 (${weeklySetTarget ~/ 2}+)' : '부족'), style: F.inter(size: 8.5, color: C.textFaint)),
            const SizedBox(width: 12),
          ],
        ]),
      ),
      Box(
        margin: const EdgeInsets.only(top: 11),
        border: C.goldDim,
        gradient: softGold(.08),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Text.rich(TextSpan(style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300, h: 1.5), children: [
          if (empty)
            const TextSpan(text: '운동 기록에서 세트를 체크하면 부위별 균형을 보여 드려요.')
          else if (weak == null)
            TextSpan(text: '✅ 모든 부위를 권장량만큼 채웠어요.', style: F.inter(size: 10.5, color: C.goldBright, w: FontWeight.w500))
          else ...[
            const TextSpan(text: '⚠️ '),
            TextSpan(text: '$weak 볼륨이 가장 적어요.', style: F.inter(size: 10.5, color: C.goldBright, w: FontWeight.w500)),
            TextSpan(text: ' 최근 7일 ${sets[weak]}세트예요. 다음 운동에 ${movesFor(weak, bodyweight: _s.interest == 1).join('·')}을(를) 넣어 균형을 맞춰보세요.'),
          ],
        ])),
      ),
    ]);
  }
}

/// 앞모습 근육 그림 — 원본 viewBox 0 0 120 200. 부위별 색은 [level] (등은 앞모습에 없어 목록에만).
class _MusclePainter extends CustomPainter {
  final Map<String, Balance> level;
  _MusclePainter(this.level);

  @override
  void paint(Canvas canvas, Size size) {
    // 원본 viewBox 0 0 120 200 → 높이 196 기준으로 축소, 가로 중앙 정렬
    final sc = size.height / 200;
    canvas.translate((size.width - 120 * sc) / 2, 0);
    canvas.scale(sc);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.onyx
      ..strokeWidth = 1;
    Paint fill(Color c) => Paint()..color = c;
    Color of(String part) => _fill(level[part] ?? Balance.low);
    const none = Color(0xFF3A352D); // 기록하지 않는 부위(머리·복근)
    void ell(double cx, double cy, double rx, double ry, Color c) {
      final r = Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2);
      canvas.drawOval(r, fill(c));
      canvas.drawOval(r, stroke);
    }

    canvas.drawCircle(const Offset(60, 16), 10, fill(none));
    canvas.drawCircle(const Offset(60, 16), 10, stroke);
    ell(38, 40, 12, 8, of('어깨'));
    ell(82, 40, 12, 8, of('어깨'));
    ell(50, 52, 9, 8, of('가슴'));
    ell(70, 52, 9, 8, of('가슴'));
    ell(28, 64, 6.5, 14, of('팔'));
    ell(92, 64, 6.5, 14, of('팔'));
    ell(25, 90, 5.5, 12, of('팔'));
    ell(95, 90, 5.5, 12, of('팔'));
    final core = RRect.fromRectAndRadius(const Rect.fromLTWH(51, 62, 18, 34), const Radius.circular(4));
    canvas.drawRRect(core, fill(none));
    canvas.drawRRect(core, stroke);
    ell(50, 126, 9, 24, of('하체'));
    ell(70, 126, 9, 24, of('하체'));
    ell(50, 170, 6.5, 18, of('하체'));
    ell(70, 170, 6.5, 18, of('하체'));
  }

  @override
  bool shouldRepaint(covariant _MusclePainter old) => old.level.toString() != level.toString();
}
