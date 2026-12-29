import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../data/mock_data.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 소개 화면 엠블럼 — 앱 아이콘과 같은 금박 위치 핀(덤벨) (tool/brand/app_icon_svg.py 의 mark 에서 생성)
const heroImage = 'assets/brand/gymvia_emblem.png';

/// 첫 실행 온보딩 (소개 화면 → 목표 · 빈도 · 관심 3단계)
class OnboardingOverlay extends StatefulWidget {
  const OnboardingOverlay({super.key});
  @override
  State<OnboardingOverlay> createState() => _OnboardingOverlayState();
}

class _OnboardingOverlayState extends State<OnboardingOverlay> {
  bool intro = true; // 맨 처음: 짐파인드 대표이미지 소개 화면
  int idx = 0;
  final List<int?> sel = [null, null, null];

  void _finish() => AppState.I.finishOnboard(sel[0], freq: sel[1], interest: sel[2]);

  void next() {
    if (sel[idx] == null) {
      AppState.I.toast('하나를 선택해 주세요');
      return;
    }
    if (idx < obSteps.length - 1) {
      setState(() => idx++);
    } else {
      _finish();
    }
  }

  /// 소개 화면 (2026-12-11 확정): 금박 핀 + GYMFIND(Cinzel 금박) + 짐파인드(Pretendard 금색) + 특허 배지
  /// + 굵은 한 줄 소개 + 2×2 기능 칸(기구 찾기·운동 기록·식단 기록·AI 코치) + 큰 시작하기 버튼(스크롤 없이 보임)
  /// 세리프는 GYMFIND에만, 나머지 한글은 모두 Pretendard(가독성). 화면이 작으면(LayoutBuilder) 조금씩 줄여 버튼이 잘리지 않게.
  Widget _intro() {
    const foil = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFBEBB8), C.goldBright, Color(0xFFA9823A), Color(0xFFE6C77F)],
      stops: [0, .35, .7, 1],
    );
    TextStyle pre(double size, FontWeight w, Color c, {double ls = 0, double h = 1.3}) =>
        TextStyle(fontFamily: 'Pretendard', fontSize: size, fontWeight: w, color: c, letterSpacing: ls, height: h);
    Widget rule() => Container(width: 48, height: 1, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, C.gold])));
    const feats = [
      (Icons.photo_camera_outlined, '기구로 헬스장 찾기', '사진 한 장이면 끝'),
      (Icons.fitness_center, '운동 기록', '세트 · 무게 · 루틴'),
      (Icons.restaurant, '식단 기록', '칼로리 · 물 섭취'),
      (Icons.auto_awesome_outlined, 'AI 코치', '내 기록 맞춤 답변'),
    ];
    const line = Color(0x29F5CD62);
    return Container(
      decoration: const BoxDecoration(
        // color와 gradient를 함께 주면 color가 무시되어 뒤 화면이 비친다 → 끝 색을 불투명 바탕색으로
        gradient: RadialGradient(center: Alignment(0, -.4), radius: .9, colors: [Color(0xFF41371D), Color(0xFF0E0D09)]),
      ),
      padding: const EdgeInsets.fromLTRB(20, 44, 20, 22),
      child: LayoutBuilder(builder: (context, box) {
        final small = box.maxHeight < 640; // 작은 폰: 엠블럼·글자·칸을 조금 줄임
        Widget tile(int i) {
          final f = feats[i];
          return Container(
            padding: EdgeInsets.fromLTRB(6, small ? 10 : 14, 6, small ? 9 : 13),
            decoration: BoxDecoration(
              border: Border(
                left: i.isOdd ? const BorderSide(color: line) : BorderSide.none,
                top: i >= 2 ? const BorderSide(color: line) : BorderSide.none,
              ),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: small ? 34 : 42,
                height: small ? 34 : 42,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.goldA(.55))),
                child: Icon(f.$1, size: small ? 18 : 22, color: C.goldBright),
              ),
              SizedBox(height: small ? 6 : 9),
              Text(f.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: pre(14.5, FontWeight.w700, C.ivory)),
              const SizedBox(height: 3),
              Text(f.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: pre(12, FontWeight.w400, C.textDim)),
            ]),
          );
        }

        return Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TapArea(onTap: _finish, label: '온보딩 건너뛰기', minSize: 36, child: Text('건너뛰기', style: pre(14, FontWeight.w500, C.textDim))),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset(heroImage, width: small ? 60 : 72, semanticLabel: '짐파인드 GYMFIND — 기구 사진 한 장으로 내게 맞는 헬스장을 찾아요'),
                  SizedBox(height: small ? 10 : 16),
                  ExcludeSemantics(
                    child: ShaderMask(
                      shaderCallback: (r) => foil.createShader(r),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('GYMFIND', style: GoogleFonts.cinzel(fontSize: small ? 38 : 44, fontWeight: FontWeight.w900, letterSpacing: 4, height: 1.1, color: Colors.white)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ExcludeSemantics(
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      rule(),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(left: 8), // 마지막 글자 뒤 자간만큼 왼쪽도 띄워 정가운데
                        child: Text('짐파인드', style: pre(15, FontWeight.w700, const Color(0xFFE6C77F), ls: 8)),
                      ),
                      Transform.flip(flipX: true, child: rule()),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  const PatentBadge(),
                  SizedBox(height: small ? 22 : 30),
                  Text.rich(
                    TextSpan(style: pre(small ? 22 : 25, FontWeight.w800, const Color(0xFFF2EDE4), ls: -.3), children: const [
                      TextSpan(text: '기구 사진 '),
                      TextSpan(text: '한 장', style: TextStyle(color: C.goldBright)),
                      TextSpan(text: '으로'),
                    ]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text('내게 맞는 헬스장을 찾아요', textAlign: TextAlign.center, style: pre(small ? 15 : 16, FontWeight.w500, const Color(0xFFB9AE95), ls: -.1)),
                ]),
              ),
            ),
          ),
          SizedBox(height: small ? 14 : 18),
          // 기능 2×2 칸
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: C.goldA(.38)),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x12F5CD62), Color(0xE617150F)]),
            ),
            child: Column(children: [
              IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: tile(0)), Expanded(child: tile(1))])),
              IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: tile(2)), Expanded(child: tile(3))])),
            ]),
          ),
          SizedBox(height: small ? 14 : 18),
          // 시작하기 — 크고 눈에 띄게(66px, 금 그라데이션, 그림자)
          Semantics(
            button: true,
            label: '시작하기',
            child: GestureDetector(
              onTap: () => setState(() => intro = false),
              child: Container(
                height: 66,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: goldGradient,
                  boxShadow: const [BoxShadow(color: Color(0x47F5CD62), blurRadius: 28, offset: Offset(0, 10))],
                ),
                child: ExcludeSemantics(child: Text('시작하기', style: pre(19, FontWeight.w800, const Color(0xFF121110), ls: 1))),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (intro) return _intro();
    final s = obSteps[idx];
    final pick = sel[idx];
    return Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0E0D0A), C.charcoal])),
      padding: const EdgeInsets.fromLTRB(26, 44, 26, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(s.eye.toUpperCase(), style: F.serif(size: 13, color: C.gold, ls: .24, w: FontWeight.w600))),
          TapArea(onTap: _finish, label: '온보딩 건너뛰기', minSize: 36, child: Text('건너뛰기', style: F.inter(size: 11, color: C.textFaint))),
        ]),
        const SizedBox(height: 12),
        Text(s.h, style: F.kr(size: 27, h: 1.3)),
        const SizedBox(height: 9),
        Text(s.p, style: F.kr(size: 12.5, w: FontWeight.w400, color: C.textDim, h: 1.65)),
        const SizedBox(height: 18),
        Expanded(
          child: ListView(padding: EdgeInsets.zero, children: [
            for (int i = 0; i < s.opts.length; i++)
              GestureDetector(
                onTap: () => setState(() => sel[idx] = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  margin: const EdgeInsets.only(bottom: 9),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(border: Border.all(color: pick == i ? C.gold : C.hairline), color: pick == i ? C.goldA(.07) : null),
                  child: Row(children: [
                    Text(s.opts[i].icon, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 13),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.opts[i].title, style: F.kr(size: 14, color: pick == i ? C.goldBright : C.ivory)),
                      const SizedBox(height: 2),
                      Text(s.opts[i].sub, style: F.inter(size: 10.5, color: C.textFaint, w: FontWeight.w300)),
                    ]),
                  ]),
                ),
              ),
            // 선택 결과 미리보기
            Box(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: pick == null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text('위에서 하나를 선택하면\n짐파인드가 맞춰줄 설정을 미리 보여드려요',
                          textAlign: TextAlign.center, style: F.inter(size: 11, color: C.textFaint, w: FontWeight.w300, h: 1.6)),
                    )
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('✦  ${s.preview[pick].title}'.toUpperCase(), style: F.inter(size: 9, color: C.gold, ls: .16)),
                      const SizedBox(height: 8),
                      for (final it in s.preview[pick].items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            SizedBox(width: 20, child: Text(it.icon, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15))),
                            const SizedBox(width: 11),
                            Text(it.text, style: F.inter(size: 12)),
                          ]),
                        ),
                    ]),
            ),
            if (s.social != null && pick != null)
              Padding(
                padding: const EdgeInsets.only(top: 11),
                child: Text(s.social![pick], textAlign: TextAlign.center, style: F.inter(size: 10, color: C.goldBright)),
              ),
          ]),
        ),
        // 1단계에서만 GYMFIND 브랜드 표시
        if (idx == 0)
          Center(
            child: Column(children: [
              Container(width: 44, height: 1, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, C.goldDim, Colors.transparent]))),
              const SizedBox(height: 7),
              const HoloWordmark('GYMFIND', size: 30),
            ]),
          ),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (int i = 0; i < obSteps.length; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == idx ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(color: i == idx ? C.gold : C.hairline, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
        const SizedBox(height: 16),
        GoldButton(idx < obSteps.length - 1 ? '다음' : '짐파인드 시작하기', onTap: next),
      ]),
    );
  }
}
