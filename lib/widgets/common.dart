import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// 테두리 박스 (HTML의 border:1px solid var(--hairline-soft) 패턴)
class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color border;
  final Gradient? gradient;
  final Color? color;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  final double? width, height;
  final double radius; // 2026-12-11: 카드 모서리를 둥글게(14) — 앱 전체 통일
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.border = C.hairlineSoft, this.gradient, this.color, this.margin = EdgeInsets.zero, this.onTap, this.width, this.height, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final w = Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      clipBehavior: radius > 0 ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(border: Border.all(color: border), gradient: gradient, color: color, borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
    return onTap == null ? w : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: w);
  }
}

/// 금색 그라데이션 기본 버튼 / 고스트 버튼
class GoldButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool ghost;
  final bool upper;
  final EdgeInsets margin;
  const GoldButton(this.text, {super.key, this.onTap, this.ghost = false, this.upper = true, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1, // onTap이 없으면 비활성으로 표시
          child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          alignment: Alignment.center,
          // 2026-12-11: 둥근 모서리 + Pretendard 굵게. 예전 자간(ls .14) 때문에 한글이 '사 진 으 로'처럼 벌어져 보였음
          decoration: BoxDecoration(
            gradient: ghost ? null : goldGradient,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ghost ? C.goldDim : Colors.transparent),
          ),
          child: Text(upper ? text.toUpperCase() : text,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Pretendard', fontSize: ghost ? 15 : 16, fontWeight: ghost ? FontWeight.w600 : FontWeight.w700, color: ghost ? C.goldBright : C.ink)),
          ),
        ),
      ),
    );
  }
}

/// 작은 외곽선 버튼 (메이트 신청, 적용하기, 견적담기 등)
class LineButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool done;
  final double size;
  final EdgeInsets padding;
  final bool expand;
  const LineButton(this.text, {super.key, this.onTap, this.done = false, this.size = 10, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7), this.expand = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: expand ? double.infinity : null,
        alignment: expand ? Alignment.center : null,
        padding: padding,
        decoration: BoxDecoration(border: Border.all(color: done ? C.hairlineSoft : C.gold), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: F.inter(size: size, color: done ? C.textFaint : C.goldBright)),
      ),
    );
  }
}

/// 선택형 칩 (필터·정렬·카테고리)
class SelChip extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  final bool solid; // true: 금색 채움(마켓 카테고리), false: 금색 테두리+그라데이션
  const SelChip(this.text, {super.key, required this.on, required this.onTap, this.solid = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 7),
        padding: EdgeInsets.symmetric(horizontal: solid ? 14 : 13, vertical: solid ? 8 : 7),
        decoration: BoxDecoration(
          color: on && solid ? C.gold : null,
          gradient: on && !solid ? softGold(.13) : null,
          border: Border.all(color: on ? C.gold : (solid ? C.hairline : C.hairlineSoft)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: F.inter(size: 10.5, w: on && solid ? FontWeight.w600 : FontWeight.w400, color: on ? (solid ? C.ink : C.ivory) : C.textDim)),
      ),
    );
  }
}

class ChipRow extends StatelessWidget {
  final List<String> items;
  final String selected;
  final ValueChanged<String> onSelect;
  final bool solid;
  const ChipRow({super.key, required this.items, required this.selected, required this.onSelect, this.solid = false});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [for (final c in items) SelChip(c, on: c == selected, solid: solid, onTap: () => onSelect(c))]),
    );
  }
}

/// 섹션 헤더: 왼쪽 제목, 오른쪽 '더보기'
class SectHead extends StatelessWidget {
  final String title;
  final String? more;
  final double top;
  final VoidCallback? onMore;
  const SectHead(this.title, {super.key, this.more, this.top = 6, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(title, style: F.inter(size: 12.5, w: FontWeight.w500, ls: .04))),
        if (more != null)
          onMore == null
              ? Text(more!, style: F.inter(size: 10, color: C.gold, ls: .06))
              : TapArea(onTap: onMore, label: more, minSize: 36, alignment: Alignment.centerRight, child: Text(more!, style: F.inter(size: 10, color: C.gold, ls: .06))),
      ]),
    );
  }
}

/// 홈 화면의 '📈 내 운동 기록  MY PROGRESS' 형식 헤더 + 부제
class ProgHead extends StatelessWidget {
  final String title, eyebrow, sub;
  const ProgHead(this.title, this.eyebrow, this.sub, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: F.inter(size: 12, w: FontWeight.w500))),
          Text(eyebrow.toUpperCase(), style: isLatinOnly(eyebrow) ? F.serif(size: 11, w: FontWeight.w600, color: C.gold, ls: .3) : F.inter(size: 8.5, color: C.gold, ls: .34)),
        ]),
        const SizedBox(height: 5),
        Text(sub, style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
        const SizedBox(height: 13),
      ]),
    );
  }
}

/// 화면 상단 제목 영역 (eyebrow · h1 · p). eyebrow를 누르면 뒤로가기.
class StepTitle extends StatelessWidget {
  final String eyebrow;
  final String? title, desc;
  final VoidCallback? onBack;
  final double titleSize;
  const StepTitle({super.key, required this.eyebrow, this.title, this.desc, this.onBack, this.titleSize = 27});

  @override
  Widget build(BuildContext context) {
    // 화면 폭을 다 써야 왼쪽 정렬이 유지된다 (뒤로 가기 링크가 없으면 글자 폭으로 줄어 가운데로 밀림)
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (onBack != null)
          // 뒤로 가기 링크: 터치 영역 32px — 글자(14px) 위아래 9px 여백이 원래 제목 간격(9px)과 같아 배치가 거의 그대로다
          TapArea(
            onTap: onBack,
            minSize: 32,
            label: '뒤로 가기, ${eyebrow.replaceFirst('←', '').trim()}',
            alignment: Alignment.centerLeft,
            child: eyebrowText(eyebrow),
          )
        else
          eyebrowText(eyebrow),
        if (title != null) ...[
          SizedBox(height: onBack != null ? 0 : 9),
          // 2026-12-11: 한글 제목은 Pretendard 굵게(가독성), 영어만 있는 제목은 세리프 유지
          Text(title!, style: isLatinOnly(title!) ? F.serif(size: titleSize, h: 1.2) : TextStyle(fontFamily: 'Pretendard', fontSize: titleSize > 26 ? 26 : titleSize, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: -.4, color: const Color(0xFFF2EDE4))),
        ],
        if (desc != null) ...[
          const SizedBox(height: 7),
          Text(desc!, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim, height: 1.5)),
        ],
      ]),
    );
  }
}

/// 상단 Title + 스크롤 콘텐츠 + 하단 Footer 로 구성되는 공통 화면 틀
class ScreenFrame extends StatelessWidget {
  final Widget? header;
  final List<Widget> children;
  final List<Widget>? footer;
  final EdgeInsets padding;
  const ScreenFrame({super.key, this.header, required this.children, this.footer, this.padding = const EdgeInsets.fromLTRB(22, 0, 22, 20)});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      if (header != null) header!,
      Expanded(
        child: ListView(padding: padding, children: children),
      ),
      if (footer != null && footer!.isNotEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.hairlineSoft))),
          child: Column(mainAxisSize: MainAxisSize.min, children: footer!),
        ),
    ]);
  }
}

/// 굵은 금색 강조 + 일반 문장 형태의 안내 카드
class HintCard extends StatelessWidget {
  final String bold, rest;
  final double top;
  const HintCard(this.bold, this.rest, {super.key, this.top = 18});

  @override
  Widget build(BuildContext context) {
    // 2026-12-11: 둥근 카드 + 전구 아이콘
    return Container(
      margin: EdgeInsets.only(top: top),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF3A3222)), color: const Color(0xFF17150F)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.lightbulb_outline, size: 20, color: C.goldBright)),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: bold, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 13, fontWeight: FontWeight.w700, color: C.goldBright, height: 1.55)),
            TextSpan(text: ' $rest', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: Color(0xFFBDB094), height: 1.55)),
          ])),
        ),
      ]),
    );
  }
}

/// 진행 막대
class Bar extends StatelessWidget {
  final double value; // 0~1
  final double height;
  final Color? color;
  final Gradient? gradient;
  final Color track;
  const Bar(this.value, {super.key, this.height = 5, this.color, this.gradient, this.track = const Color(0x0FFFFFFF)});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      color: track,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0).toDouble(),
        child: Container(decoration: BoxDecoration(color: color, gradient: gradient ?? (color == null ? const LinearGradient(colors: [C.goldDim, C.goldBright]) : null))),
      ),
    );
  }
}

/// 원형 진행 링 (CSS conic-gradient + mask 대체)
class Ring extends StatelessWidget {
  final double size, stroke;
  final List<MapEntry<double, Color>> segments; // (비율, 색)
  final Color track;
  final Widget child;
  final bool border;
  const Ring({super.key, required this.size, required this.segments, required this.child, this.stroke = 2, this.track = Colors.transparent, this.border = true});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(segments, stroke, track, border),
        // 링 크기는 고정이라, 글자를 크게 설정하면 안의 숫자만 링에 맞춰 줄인다
        child: Padding(
          padding: EdgeInsets.all(stroke + 4),
          child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final List<MapEntry<double, Color>> segs;
  final double stroke;
  final Color track;
  final bool border;
  _RingPainter(this.segs, this.stroke, this.track, this.border);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    if (border) {
      canvas.drawCircle(size.center(Offset.zero), size.width / 2 - .5, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = C.hairline);
    }
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double start = -math.pi / 2;
    double used = 0;
    for (final s in segs) {
      p.color = s.value;
      canvas.drawArc(rect, start, s.key * 2 * math.pi, false, p);
      start += s.key * 2 * math.pi;
      used += s.key;
    }
    if (used < 1 && track != Colors.transparent) {
      p.color = track;
      canvas.drawArc(rect, start, (1 - used) * 2 * math.pi, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => true;
}

/// 맥박처럼 깜빡이는 점 (CSS @keyframes pulse)
class LiveDot extends StatefulWidget {
  final Color color;
  final double size;
  const LiveDot({super.key, this.color = C.live, this.size = 5});
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = (_c.value / .7).clamp(0.0, 1.0).toDouble();
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color, boxShadow: [
            BoxShadow(color: widget.color.op(.45 * (1 - t)), spreadRadius: 7 * t),
          ]),
        );
      },
    );
  }
}

/// 홀로그램 금색 글자 로고 (GYMFIND): 글자 위로 흐르는 금색 그라데이션
class HoloWordmark extends StatefulWidget {
  final String text;
  final double size;
  const HoloWordmark(this.text, {super.key, this.size = 30});
  @override
  State<HoloWordmark> createState() => _HoloWordmarkState();
}

class _HoloWordmarkState extends State<HoloWordmark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();

  static const _colors = [Color(0xFF8B5A2B), Color(0xFFC99A46), Color(0xFFE6C46E), Color(0xFFF5E3A8), Color(0xFFFFF6D8), Color(0xFFF5E3A8), Color(0xFFE6C46E), Color(0xFFC99A46), Color(0xFF8B5A2B)];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) {
          final shift = _c.value * 2.8 * r.width;
          return LinearGradient(colors: _colors, tileMode: TileMode.repeated, transform: const GradientRotation(.35))
              .createShader(Rect.fromLTWH(-shift, 0, r.width * 2.8, r.height));
        },
        child: child,
      ),
      child: Text(widget.text, style: F.serif(size: widget.size, w: FontWeight.w600, color: Colors.white, ls: .3)),
    );
  }
}

/// 간단한 SVG path("M x y L x y … Z") 를 그리는 페인터 (실루엣 등)
Path parseSimplePath(String d, double sx, double sy) {
  final path = Path();
  final tokens = RegExp(r'[MLZ]|-?\d+(\.\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  String cmd = 'M';
  int i = 0;
  while (i < tokens.length) {
    final t = tokens[i];
    if (t == 'M' || t == 'L' || t == 'Z') {
      cmd = t;
      i++;
      if (t == 'Z') path.close();
      continue;
    }
    final x = double.parse(tokens[i]) * sx;
    final y = double.parse(tokens[i + 1]) * sy;
    if (cmd == 'M') {
      path.moveTo(x, y);
      cmd = 'L';
    } else {
      path.lineTo(x, y);
    }
    i += 2;
  }
  return path;
}

/// 눈바디 실루엣 (원본 viewBox 0 0 64 150)
class BodySilhouette extends StatelessWidget {
  final bool after;
  final double height;
  const BodySilhouette({super.key, required this.after, this.height = 132});

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: height * 64 / 150, height: height, child: CustomPaint(painter: _BodyPainter(after)));
  }
}

class _BodyPainter extends CustomPainter {
  final bool after;
  _BodyPainter(this.after);
  static const before =
      'M24 22 L18 27 L15 52 L14 74 L19 74 L22 42 L24 60 L23 82 L21 146 L28 146 L31 94 L33 94 L36 146 L43 146 L41 82 L40 60 L42 42 L45 52 L50 74 L49 52 L46 27 L40 22 Z';
  static const aft =
      'M24 22 L16 27 L13 52 L12 74 L18 74 L21 43 L27 60 L26 82 L21 146 L28 146 L31 94 L33 94 L36 146 L43 146 L38 82 L37 60 L43 43 L46 52 L52 74 L51 52 L48 27 L40 22 Z';

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64, sy = size.height / 150;
    final fill = Paint()..color = after ? const Color(0xFFCBA24E) : const Color(0xFF6B6457);
    canvas.drawCircle(Offset(32 * sx, 12 * sy), 8 * sx, fill);
    canvas.drawPath(parseSimplePath(after ? aft : before, sx, sy), fill);
    if (after) {
      final line = Paint()
        ..color = C.goldDim
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke;
      for (final l in const [
        (x1: 28.0, y: 40.0, x2: 36.0),
        (x1: 27.0, y: 50.0, x2: 37.0),
        (x1: 29.0, y: 60.0, x2: 35.0),
      ]) {
        canvas.drawLine(Offset(l.x1 * sx, l.y * sy), Offset(l.x2 * sx, l.y * sy), line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 사각 이모지 썸네일
class EmojiTile extends StatelessWidget {
  final String emoji;
  final double size, font;
  final String? badge;
  final Color badgeColor;
  final String? image;
  const EmojiTile(this.emoji, {super.key, this.size = 52, this.font = 22, this.badge, this.badgeColor = C.gold, this.image});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: C.panel,
        border: Border.all(color: C.hairlineSoft),
        image: image != null ? DecorationImage(image: AssetImage(image!), fit: BoxFit.cover) : null,
      ),
      child: Stack(children: [
        if (image == null) Center(child: Text(emoji, style: TextStyle(fontSize: font))),
        if (badge != null)
          Positioned(
            top: 0,
            left: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              color: badgeColor,
              child: Text(badge!, style: F.inter(size: 7.5, w: FontWeight.w700, color: const Color(0xFF1A1207))),
            ),
          ),
      ]),
    );
  }
}

/// 원형 아바타
class Avatar extends StatelessWidget {
  final String text;
  final double size;
  final Color border;
  final bool serif;
  const Avatar(this.text, {super.key, this.size = 36, this.border = C.hairline, this.serif = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: C.panel, border: Border.all(color: border)),
      child: Text(text, style: serif ? F.gnum(size: size * .4) : TextStyle(fontSize: size * .42)),
    );
  }
}

/// 금색 원형 체크 (완료 화면)
class ConfirmHero extends StatelessWidget {
  final String title, desc;
  const ConfirmHero(this.title, this.desc, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 28, 10, 8),
      child: Column(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.gold)),
          child: const Icon(Icons.check, color: C.goldBright, size: 22),
        ),
        const SizedBox(height: 16),
        Text(title, style: F.serif(size: 22)),
        const SizedBox(height: 8),
        Text(desc, textAlign: TextAlign.center, style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300, h: 1.7)),
      ]),
    );
  }
}

/// 키-값 상세 행 목록
class DetailList extends StatelessWidget {
  final List<(String, String)> rows;
  const DetailList(this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(children: [
        for (final (k, v) in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
            child: Row(children: [
              Expanded(child: Text(k, style: F.inter(size: 12.5, color: C.textDim, w: FontWeight.w300))),
              Text(v, style: F.inter(size: 12.5, color: C.goldBright, w: FontWeight.w500)),
            ]),
          ),
      ]),
    );
  }
}

/// 업로드 박스 (사진 선택 또는 촬영)
class DropZone extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  final String? sub;
  const DropZone(this.title, {super.key, required this.onTap, this.sub});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      // 2026-12-11: 둥근 칸 + 가운데 큰 금색 카메라 버튼 (누를 곳이 한눈에 보이게)
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: C.goldDim, width: 1.5),
          gradient: const RadialGradient(center: Alignment(0, -1), radius: 1, colors: [Color(0xFF302A18), Color(0xFF15130E)]),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: goldGradient,
              boxShadow: [BoxShadow(color: Color(0x40F5CD62), blurRadius: 24, offset: Offset(0, 8))],
            ),
            child: const Icon(Icons.photo_camera_outlined, size: 34, color: Color(0xFF121110)),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 17, fontWeight: FontWeight.w700, color: C.ivory)),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub!, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: C.textDim)),
          ],
          const SizedBox(height: 10),
          const Text('JPG · PNG · HEIC', style: TextStyle(fontFamily: 'Pretendard', fontSize: 11.5, fontWeight: FontWeight.w500, color: Color(0xFF6F6650), letterSpacing: .5)),
        ]),
      ),
    );
  }

}

/// 스캔 뷰파인더 (코너 + 위아래로 움직이는 스캔라인)
class Viewfinder extends StatefulWidget {
  final Widget child;
  const Viewfinder({super.key, required this.child});
  @override
  State<Viewfinder> createState() => _ViewfinderState();
}

class _ViewfinderState extends State<Viewfinder> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 360,
      decoration: BoxDecoration(
        border: Border.all(color: C.hairlineSoft),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C1810), Color(0xFF100E0A)]),
      ),
      child: LayoutBuilder(builder: (_, cons) {
        return Stack(children: [
          Center(child: widget.child),
          for (final a in const [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
            Align(alignment: a, child: Padding(padding: const EdgeInsets.all(16), child: _Corner(a))),
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final v = _c.value < .5 ? _c.value * 2 : (1 - _c.value) * 2;
              return Positioned(
                left: 16,
                right: 16,
                top: 16 + v * (cons.maxHeight - 34),
                child: Container(
                  height: 1,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Colors.transparent, C.goldBright, Colors.transparent]),
                    boxShadow: [BoxShadow(color: Color(0x80F0DA92), blurRadius: 10, spreadRadius: 1)],
                  ),
                ),
              );
            },
          ),
        ]);
      }),
    );
  }
}

class _Corner extends StatelessWidget {
  final Alignment a;
  const _Corner(this.a);
  @override
  Widget build(BuildContext context) {
    const s = BorderSide(color: C.gold);
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
          border: Border(
        top: a.y < 0 ? s : BorderSide.none,
        bottom: a.y > 0 ? s : BorderSide.none,
        left: a.x < 0 ? s : BorderSide.none,
        right: a.x > 0 ? s : BorderSide.none,
      )),
    );
  }
}

/// 순차적으로 떠오르는 분석 로그 (CSS animation-delay 대체)
class AnalyzeLog extends StatefulWidget {
  final List<String> rows;
  const AnalyzeLog(this.rows, {super.key});
  @override
  State<AnalyzeLog> createState() => _AnalyzeLogState();
}

class _AnalyzeLogState extends State<AnalyzeLog> {
  int shown = 0;

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < widget.rows.length; i++) {
      Future.delayed(Duration(milliseconds: 200 + i * 800), () {
        if (mounted) setState(() => shown = i + 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(children: [
        for (int i = 0; i < widget.rows.length; i++)
          AnimatedOpacity(
            opacity: i < shown ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: Container(
              margin: const EdgeInsets.only(bottom: 11),
              padding: const EdgeInsets.only(bottom: 9),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
              child: Row(children: [
                Expanded(child: Text(widget.rows[i], style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300))),
                Text('완료', style: F.inter(size: 11.5, color: C.goldBright, ls: .05)),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// 하단 시트 공통 틀.
/// [disposables]: 시트 안에서 쓰는 컨트롤러 등. 시트가 완전히 닫혀 위젯이 사라질 때 dispose된다
/// (닫힘 애니메이션 도중에는 아직 쓰이므로 pop 직후에 dispose하면 안 됨).
Future<T?> showGoldSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext, StateSetter) body,
  Widget Function(BuildContext, StateSetter)? foot,
  List<ChangeNotifier> disposables = const [],
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.charcoal,
    barrierColor: const Color(0x9E000000),
    shape: const RoundedRectangleBorder(side: BorderSide(color: C.goldDim)),
    builder: (ctx) => _DisposeWith(disposables, child: StatefulBuilder(builder: (ctx, setS) {
      // 아래쪽: 키보드(viewInsets) + 안드로이드 버튼 줄(padding) — 버튼 줄에 마지막 버튼이 가려지던 문제 (2.24.0)
      // (키보드가 올라오면 padding.bottom은 0이 되므로 둘을 더해도 겹치지 않는다)
      final mq = MediaQuery.of(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom + mq.padding.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: (mq.size.height - mq.padding.vertical) * .86),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 14),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))),
              child: Row(children: [
                Expanded(child: Text(title, style: F.kr(size: 15))),
                IconButton(onPressed: () => Navigator.pop(ctx), tooltip: '닫기', icon: const Icon(Icons.close, color: C.textDim, size: 18)),
              ]),
            ),
            Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 16), child: body(ctx, setS))),
            if (foot != null)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.hairlineSoft))),
                child: foot(ctx, setS),
              ),
          ]),
        ),
      );
    })),
  );
}

/// 자식이 트리에서 제거될 때 [items]를 dispose
class _DisposeWith extends StatefulWidget {
  final List<ChangeNotifier> items;
  final Widget child;
  const _DisposeWith(this.items, {required this.child});
  @override
  State<_DisposeWith> createState() => _DisposeWithState();
}

class _DisposeWithState extends State<_DisposeWith> {
  @override
  void dispose() {
    for (final c in widget.items) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 작은 테두리 태그
class Tag extends StatelessWidget {
  final String text;
  final Color color;
  final Color border;
  final double size;
  const Tag(this.text, {super.key, this.color = C.textFaint, this.border = C.hairlineSoft, this.size = 9.5});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(border: Border.all(color: border)),
      child: Text(text, style: F.inter(size: size, color: color)),
    );
  }
}

/// 수평 구분선 리스트 행
class Divided extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool top;
  const Divided({super.key, required this.child, this.padding = const EdgeInsets.symmetric(vertical: 12), this.top = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(border: Border(top: top ? const BorderSide(color: C.hairlineSoft) : BorderSide.none, bottom: top ? BorderSide.none : const BorderSide(color: C.hairlineSoft))),
      child: child,
    );
  }
}

/* ===== 검색창 / 수량 조절 (마켓·배달 공용) ===== */
Widget searchBar(TextEditingController c, String hint, VoidCallback onChanged) => Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(color: C.panel, border: Border.all(color: C.hairline)),
      child: Row(children: [
        const Icon(Icons.search, size: 15, color: C.goldDim),
        const SizedBox(width: 9),
        Expanded(
          child: TextField(
            controller: c,
            onChanged: (_) => onChanged(),
            style: F.inter(size: 12, w: FontWeight.w300),
            decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: F.inter(size: 12, color: C.textFaint, w: FontWeight.w300), isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 12)),
          ),
        ),
      ]),
    );


Widget qtyCtrl(int q, VoidCallback minus, VoidCallback plus, {bool big = false}) => Container(
      decoration: BoxDecoration(border: Border.all(color: big ? C.hairline : C.hairlineSoft)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(onTap: minus, child: SizedBox(width: big ? 34 : 28, height: big ? 34 : 30, child: Center(child: Text('−', style: F.inter(size: big ? 16 : 15, color: C.goldBright))))),
        SizedBox(width: big ? 38 : 22, child: Text('$q', textAlign: TextAlign.center, style: big ? F.inter(size: 13) : F.serif(size: 12, w: FontWeight.w600))),
        GestureDetector(onTap: plus, child: SizedBox(width: big ? 34 : 28, height: big ? 34 : 30, child: Center(child: Text('+', style: F.inter(size: big ? 16 : 15, color: C.goldBright))))),
      ]),
    );

/// 열 수가 고정된 격자. 기본 글자 크기에서는 [ratio](칸 가로/세로) 높이를 그대로 쓰고,
/// 글자를 크게 설정해 내용이 길어지면 그 줄의 칸들이 함께 늘어난다.
/// (GridView의 childAspectRatio는 높이가 고정이라 큰 글자에서 넘친다)
class FlexGrid extends StatelessWidget {
  final int columns;
  final double ratio, hSpacing, vSpacing;
  final List<Widget> children;
  const FlexGrid({super.key, required this.columns, required this.ratio, this.hSpacing = 0, this.vSpacing = 0, required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cellW = (c.maxWidth - hSpacing * (columns - 1)) / columns;
      final minH = cellW / ratio;
      return Column(children: [
        for (int r = 0; r * columns < children.length; r++) ...[
          if (r > 0) SizedBox(height: vSpacing),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (int k = 0; k < columns; k++) ...[
                if (k > 0) SizedBox(width: hSpacing),
                Expanded(
                  child: r * columns + k < children.length
                      ? ConstrainedBox(constraints: BoxConstraints(minHeight: minH), child: children[r * columns + k])
                      : const SizedBox(),
                ),
              ],
            ]),
          ),
        ],
      ]);
    });
  }
}

/// 누를 수 있는 작은 요소의 터치 영역을 [minSize] 이상으로 넓히고(보이는 모양은 그대로),
/// 스크린리더에는 [label] 버튼으로 읽히게 한다. [selected]는 찜·좋아요 같은 켜짐 상태.
class TapArea extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool? selected;
  final double minSize;
  final AlignmentGeometry alignment;
  const TapArea({super.key, required this.child, this.onTap, this.label, this.selected, this.minSize = 44, this.alignment = Alignment.center});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      excludeSemantics: label != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minSize, minHeight: minSize),
          child: Align(alignment: alignment, widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    );
  }
}



/// 특허 등록 기술 배지 (2026-12-11, 변리사 확인 완료) — 번호 없이 짧게, 얇은 금테 안에
class PatentBadge extends StatelessWidget {
  const PatentBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(border: Border.all(color: C.goldDim), borderRadius: BorderRadius.circular(20), color: C.goldA(.06)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.verified_outlined, size: 14, color: C.gold),
          SizedBox(width: 6),
          Text('특허 등록 기술', style: TextStyle(fontFamily: 'Pretendard', fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: .4, color: C.goldBright)),
        ]),
      );
}


/// 배지 이모티콘 → 금색 선 아이콘 (2026-12-11: 이모티콘은 유치해 보여서 앱 전체를 금색 선 아이콘으로)
const _badgeIcons = <String, IconData>{
  '🥇': Icons.military_tech_outlined,
  '📅': Icons.event_available_outlined,
  '🔥': Icons.local_fire_department_outlined,
  '💪': Icons.trending_up,
  '🏋️': Icons.fitness_center_outlined,
  '🧭': Icons.explore_outlined,
  '🗺️': Icons.accessibility_new_outlined,
  '🎓': Icons.school_outlined,
  '🏅': Icons.emoji_events_outlined,
};

/// 배지 아이콘 — 정의된 이모티콘은 선 아이콘으로, 나머지는 그대로
class BadgeGlyph extends StatelessWidget {
  final String emoji;
  final double size;
  final Color color;
  const BadgeGlyph(this.emoji, {super.key, this.size = 22, this.color = C.gold});
  @override
  Widget build(BuildContext context) {
    final ic = _badgeIcons[emoji];
    return ic == null ? Text(emoji, style: TextStyle(fontSize: size)) : Icon(ic, size: size, color: color);
  }
}

/// 영어(라틴)로만 된 글자인지 — 영어 라벨은 세리프체, 한글이 섞이면 글씨체가 섞여 보여서 고딕 유지
bool isLatinOnly(String t) => t.isNotEmpty && t.runes.every((r) => r < 0x2E80);

/// 화면 머리글(eyebrow): ' · '로 나눠 영어 부분은 세리프 대문자, 한글 부분은 Pretendard — 한 줄에 글씨체가 뒤섞여 보이지 않게
Widget eyebrowText(String e, {double size = 13, Color color = C.gold}) {
  final parts = e.split(' · ');
  final spans = <InlineSpan>[];
  for (var i = 0; i < parts.length; i++) {
    final p = parts[i];
    if (i > 0) spans.add(TextSpan(text: '  ·  ', style: TextStyle(fontFamily: 'Pretendard', fontSize: size - 3, color: C.goldDim)));
    spans.add(isLatinOnly(p)
        ? TextSpan(text: p.toUpperCase(), style: F.serif(size: size, w: FontWeight.w600, color: color, ls: .26).copyWith(fontFeatures: const [FontFeature.liningFigures()]))
        : TextSpan(text: p, style: TextStyle(fontFamily: 'Pretendard', fontSize: size - 1.5, fontWeight: FontWeight.w600, letterSpacing: .5, color: color)));
  }
  return Text.rich(TextSpan(children: spans));
}
