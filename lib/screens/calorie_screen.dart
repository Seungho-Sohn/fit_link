import 'package:flutter/material.dart';
import '../data/meals.dart';
import '../data/mock_data.dart' show comma;
import '../data/workout.dart' show dayKey;
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CalorieScreen extends StatefulWidget {
  const CalorieScreen({super.key});
  @override
  State<CalorieScreen> createState() => _CalorieScreenState();
}

class _CalorieScreenState extends State<CalorieScreen> {
  // 4 = 오늘의 식단(실제 기록). 1~3은 사진 인식 데모 (F-CAL-2, 기록에 더하지 않음)
  int step = 4;
  int get water => s.waterToday;
  AppState get s => AppState.I;

  void go(int n) => setState(() => step = n);

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(key: ValueKey(step), child: _screen());
  }

  Widget _screen() {
    switch (step) {
      case 2:
        return ScreenFrame(
          header: const StepTitle(eyebrow: '02 · Recognition · 03 · Nutrition', title: '음식을 분석하고 있어요', desc: '음식별 영역을 나눠 종류와 1인분 대비 양을 추정합니다.'),
          footer: [GoldButton('칼로리 결과 보기', onTap: () => go(3))],
          children: const [
            Viewfinder(child: SizedBox(width: 150, height: 150, child: CustomPaint(painter: _PlatePainter()))),
            AnalyzeLog(['이미지 전처리', '음식 영역 분할', '음식 종류 분류', '영양성분 · 칼로리 추정']),
          ],
        );
      case 3:
        return _result();
      case 4:
        return _today();
      default:
        return ScreenFrame(
          header: StepTitle(eyebrow: '← 오늘의 식단', onBack: () => go(4), title: '음식 사진을 올려주세요', desc: '사진 인식은 베타예요. 결과는 기록에 더해지지 않아요.'),
          footer: [GoldButton('사진으로 계산하기 (베타)', upper: false, onTap: () => go(2))],
          children: [
            DropZone('사진 찍기 · 앨범에서 선택', sub: '음식 사진으로 칼로리를 계산해요', onTap: () => go(2)),
            const SizedBox(height: 16),
            const HintCard('Tip', '밥·반찬이 한 프레임에 들어오면 각 음식을 따로 인식해 합산 칼로리를 계산합니다.'),
          ],
        );
    }
  }

  Widget _macro(String name, String g, double v, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Column(children: [
          Row(children: [
            Container(width: 7, height: 7, color: c),
            const SizedBox(width: 6),
            Expanded(child: Text(name, style: F.inter(size: 11))),
            Text(g, style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300)),
          ]),
          const SizedBox(height: 6),
          Bar(v, color: c, track: C.goldA(.1)),
        ]),
      );

  Widget _food(String em, String n, String m, String kcal) => Divided(
        top: true,
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 2),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.goldA(.55))),
            child: const Icon(Icons.restaurant, size: 20, color: C.goldBright),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n, style: F.inter(size: 13, w: FontWeight.w500)),
              const SizedBox(height: 3),
              Text(m, style: F.inter(size: 10.5, color: C.textDim, w: FontWeight.w300)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(kcal, style: F.gnum(size: 16)),
            Text('kcal', style: F.inter(size: 9, color: C.textFaint)),
          ]),
        ]),
      );

  Widget _result() => ScreenFrame(
        header: const StepTitle(eyebrow: '03 · Result', title: '총 칼로리를 계산했어요', desc: '인식된 음식 4가지의 영양성분을 합산했습니다.'),
        footer: [GoldButton('오늘의 식단 보기', upper: false, onTap: () => go(4)), GoldButton('다시 촬영하기', ghost: true, margin: const EdgeInsets.only(top: 10), onTap: () => go(1))],
        children: [
          Box(
            border: C.hairline,
            padding: const EdgeInsets.all(22),
            child: Row(children: [
              Ring(
                size: 92,
                stroke: 3,
                segments: const [MapEntry(.68, C.gold)],
                track: C.goldA(.14),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('642', style: F.serif(size: 26, w: FontWeight.w600, color: C.goldBright, h: 1)),
                  const SizedBox(height: 3),
                  Text('KCAL', style: F.inter(size: 8.5, color: C.textFaint, ls: .14)),
                ]),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('한식 · 한 상 차림 · 신뢰도 93%', style: F.inter(size: 9.5, color: C.gold, ls: .12, w: FontWeight.w500)),
                  const SizedBox(height: 5),
                  Text('제육덮밥 한 상', style: F.serif(size: 20)),
                  const SizedBox(height: 4),
                  Text('Spicy Pork Rice Set', style: F.inter(size: 11, color: C.textFaint).copyWith(fontStyle: FontStyle.italic)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          _macro('탄수화물', '78g · 49%', .49, C.carb),
          _macro('단백질', '34g · 21%', .21, C.protein),
          _macro('지방', '21g · 30%', .30, C.fat),
          const SectHead('인식된 음식', more: '수정', top: 20),
          _food('🍚', '흰쌀밥', '1공기 · 210g', '310'),
          _food('🥩', '제육볶음', '1인분 · 150g', '245'),
          _food('🥬', '상추·쌈채소', '1접시 · 60g', '15'),
          Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.hairlineSoft))), child: _food('🍲', '된장국', '1그릇 · 200g', '72')),
          const HintCard('데모 결과예요.', '사진 인식은 준비 중이라 이 결과는 기록에 더하지 않아요. 오늘의 식단에서 "＋ 식사 기록하기"로 직접 적어 주세요.', top: 16),
        ],
      );

  Widget _today() => ListenableBuilder(listenable: s, builder: (context, _) => _todayBody(context));

  Widget _todayBody(BuildContext context) {
    final meals = s.mealsToday;
    final t = mealTotals(meals);
    final g = s.nutrition;
    final sc = MediaQuery.textScalerOf(context);
    final left = g.kcal - t.kcal;
    final ratio = g.kcal == 0 ? 0.0 : t.kcal / g.kcal;

    TextStyle pre(double size, {FontWeight w = FontWeight.w400, Color color = C.ivory, double? h}) =>
        TextStyle(fontFamily: 'Pretendard', fontSize: size, fontWeight: w, color: color, height: h);
    // 영양소 한 줄: 색 점 + 이름 / 둥근 막대 / 섭취 / 목표
    Widget mt(String l, double v, double goal, Color c, {bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: Color(0xFF2A2519)))),
          child: Row(children: [
            SizedBox(
              width: sc.scale(80), // 큰 글자 설정에서도 이름이 넘치지 않게
              child: Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c)),
                const SizedBox(width: 7),
                Flexible(child: Text(l, style: pre(14, w: FontWeight.w600))),
              ]),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  height: 8,
                  color: const Color(0xFF2A2519),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: goal <= 0 ? 0 : (v / goal).clamp(0.0, 1.0), child: Container(color: c)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: sc.scale(84),
              child: Text.rich(TextSpan(children: [TextSpan(text: gramLabel(v), style: pre(13, w: FontWeight.w700)), TextSpan(text: ' / ${goal.round()}g', style: pre(13, w: FontWeight.w500, color: C.textDim))]),
                  textAlign: TextAlign.right),
            ),
          ]),
        );
    Widget log(Meal m) => TapArea(
          label: '${m.slot} ${m.name} ${m.kcal}킬로칼로리, 고치기',
          onTap: () => editMeal(context, meal: m),
          child: Divided(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
            child: Row(children: [
              SizedBox(width: 40, child: Text(m.slot, style: pre(12, w: FontWeight.w600, color: C.gold))),
              const SizedBox(width: 8),
              const Icon(Icons.restaurant, size: 18, color: C.goldDim),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name, style: pre(14, w: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (m.carb != null) '탄 ${gramLabel(m.carb!)}g',
                      if (m.protein != null) '단 ${gramLabel(m.protein!)}g',
                      if (m.fat != null) '지 ${gramLabel(m.fat!)}g',
                    ].join(' · ').ifEmpty('영양소 미입력'),
                    style: pre(11.5, color: C.textFaint),
                  ),
                ]),
              ),
              Text(comma(m.kcal), style: pre(14, w: FontWeight.w700, color: C.goldBright)),
            ]),
          ),
        );

    Widget card({required Widget child, EdgeInsets padding = const EdgeInsets.all(18), double top = 0}) => Container(
          margin: EdgeInsets.only(top: top),
          padding: padding,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF3A3222)), color: const Color(0xFF17150F)),
          child: child,
        );
    Widget sec(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(top: 26, bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Text(t, style: pre(16, w: FontWeight.w700))), ?trailing]),
        );

    // 2026-12-11 리디자인: 링 카드 + 영양 목표 막대(중복 칸 없앰) + 끼니별 빠른 기록 + 물 + 안내 + 식사 기록
    return ScreenFrame(
      header: const StepTitle(eyebrow: 'Today', title: '오늘의 식단', desc: '먹은 음식을 적으면 목표 칼로리와 비교해 보여드려요.'),
      footer: [
        GoldButton('＋ 식사 기록하기', upper: false, onTap: () => editMeal(context)),
        GoldButton('사진으로 칼로리 계산 (베타)', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => go(1)),
      ],
      children: [
        card(
          top: 4,
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Semantics(
              label: '오늘 ${t.kcal}킬로칼로리, 목표 ${g.kcal}킬로칼로리',
              excludeSemantics: true,
              child: Ring(
                size: 128,
                stroke: 10,
                segments: [if (ratio > 0) MapEntry(ratio.clamp(0.0, 1.0), ratio > 1 ? C.cHigh : C.gold)],
                track: const Color(0xFF2A2519),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // 숫자는 Pretendard 굵게 — 세리프 0이 영어 o처럼 보이던 문제
                  Text(comma(t.kcal), style: pre(34, w: FontWeight.w800, color: C.goldBright, h: 1)),
                  const SizedBox(height: 6),
                  Text('/ ${comma(g.kcal)} kcal', style: pre(12, w: FontWeight.w500, color: C.textDim)),
                ]),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('오늘 섭취', style: pre(16, w: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(meals.isEmpty ? '아직 기록이 없어요.\n첫 끼를 기록해 보세요.' : '${meals.length}끼 기록 · 단백질 ${gramLabel(t.protein)}g', style: pre(13, color: C.textDim, h: 1.5)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: C.goldDim)),
                  child: Text(left >= 0 ? '목표까지 ${comma(left)}kcal' : '목표보다 ${comma(-left)}kcal 많아요', maxLines: 1, style: pre(13, w: FontWeight.w600, color: left >= 0 ? C.goldBright : C.cHigh)),
                ),
              ]),
            ),
          ]),
        ),
        sec(
          '영양 목표',
          trailing: TapArea(
            label: '하루 목표 바꾸기',
            minSize: 36,
            alignment: Alignment.centerRight,
            onTap: () => editKcalGoal(context),
            child: Text('목표 바꾸기 ›', style: pre(13, w: FontWeight.w500, color: C.goldBright)),
          ),
        ),
        card(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(children: [
            mt('단백질', t.protein, g.protein.toDouble(), C.protein, first: true),
            mt('탄수화물', t.carb, g.carb.toDouble(), C.carb),
            mt('지방', t.fat, g.fat.toDouble(), C.fat),
          ]),
        ),
        Padding(padding: const EdgeInsets.only(top: 10), child: Text('하루 ${comma(g.kcal)}kcal · ${g.source.label}', style: pre(12, color: const Color(0xFF8A7F66)))),
        sec('끼니별 기록'),
        // 끼니를 골라 바로 기록 (누른 끼니가 미리 골라진 채로 열림)
        for (final row in [['아침', '점심'], ['저녁', '간식']])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              for (final slot in row) ...[
                if (slot != row.first) const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '$slot 기록하기',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => editMeal(context, initialSlot: slot),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF4A3F27))),
                        child: Row(children: [
                          Expanded(child: Text(slot, style: pre(14, w: FontWeight.w600))),
                          Text(
                            meals.where((m) => m.slot == slot).isEmpty ? '' : '${comma(meals.where((m) => m.slot == slot).fold<int>(0, (a, m) => a + m.kcal))}kcal  ',
                            style: pre(12, color: C.goldBright),
                          ),
                          const Icon(Icons.add, size: 22, color: C.gold),
                        ]),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        card(
          top: 6,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(children: [
            Row(children: [
              const Icon(Icons.water_drop_outlined, size: 18, color: Color(0xFF8FB4D6)),
              const SizedBox(width: 6),
              Expanded(child: Text('수분 섭취', style: pre(14, w: FontWeight.w600))),
              Text.rich(TextSpan(children: [
                TextSpan(text: '$water', style: pre(15, w: FontWeight.w800, color: C.goldBright)),
                TextSpan(text: ' / 8컵 · ${(water * .25).toStringAsFixed(2)}L', style: pre(13, color: C.textDim)),
              ])),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              for (int i = 0; i < 8; i++)
                Expanded(
                  child: TapArea(
                    onTap: () => s.setWater(water == i + 1 ? i : i + 1),
                    label: '물 ${i + 1}컵째',
                    selected: i < water,
                    minSize: 0,
                    child: Container(
                      height: 32,
                      margin: EdgeInsets.only(right: i < 7 ? 6 : 0),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: i < water ? const Color(0x8078AAD2) : const Color(0xFF3A3222)),
                        gradient: i < water ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x385A96C8), Color(0x0F5A96C8)]) : null,
                      ),
                      child: i < water ? const Icon(Icons.water_drop, size: 15, color: Color(0xFF8FB4D6)) : null,
                    ),
                  ),
                ),
            ]),
          ]),
        ),
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: C.goldDim), gradient: softGold(.10)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.lightbulb_outline, size: 20, color: C.goldBright)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('오늘 식단 안내', style: pre(14, w: FontWeight.w700, color: C.goldBright)),
                const SizedBox(height: 6),
                Text(mealTip(t, g), style: pre(13, color: const Color(0xFFBDB094), h: 1.55)),
              ]),
            ),
          ]),
        ),
        sec('식사 기록'),
        if (meals.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('위 끼니를 누르거나 아래 "＋ 식사 기록하기"로 먹은 음식을 적어 주세요.', style: pre(13, color: C.textFaint, h: 1.5)),
          )
        else
          for (final slot in mealSlots)
            for (final m in meals)
              if (m.slot == slot) log(m),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

AppState get _s => AppState.I;

/// 지금 시각에 맞는 끼니
String defaultMealSlot(DateTime t) => t.hour < 10
    ? '아침'
    : t.hour < 15
        ? '점심'
        : t.hour < 17
            ? '간식'
            : t.hour < 21
                ? '저녁'
                : '간식';

/// 식사 기록·고치기 시트. [meal]이 있으면 그 기록을 고친다 (오늘 기록만).
void editMeal(BuildContext context, {Meal? meal, String? initialSlot}) {
  final day = dayKey(_s.now());
  String t(double? v) => v == null ? '' : gramLabel(v);
  var slot = meal?.slot ?? initialSlot ?? defaultMealSlot(_s.now());
  final name = TextEditingController(text: meal?.name ?? ''),
      kcal = TextEditingController(text: meal == null ? '' : '${meal.kcal}'),
      p = TextEditingController(text: t(meal?.protein)),
      c = TextEditingController(text: t(meal?.carb)),
      f = TextEditingController(text: t(meal?.fat));
  String? error;

  InputDecoration deco({String? hint, String? unit}) => InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: F.inter(size: 11, color: C.textFaint),
        suffixText: unit,
        suffixStyle: F.inter(size: 10, color: C.textFaint),
        enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
      );
  Widget field(String label, TextEditingController ctl, StateSetter setS, {String? hint, String? unit, bool number = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 78, child: Text(label, style: F.inter(size: 12, color: C.textDim))),
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: ctl,
                keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                onChanged: (_) => setS(() => error = null),
                style: number ? F.serif(size: 15, w: FontWeight.w600) : F.inter(size: 13),
                decoration: deco(hint: hint, unit: unit),
              ),
            ),
          ),
        ]),
      );

  showGoldSheet<void>(
    context,
    title: meal == null ? '식사 기록하기' : '식사 기록 고치기',
    disposables: [name, kcal, p, c, f],
    body: (ctx, setS) => SizedBox(
      width: double.infinity,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 0, runSpacing: 8, children: [
          for (final x in mealSlots) SelChip(x, on: slot == x, onTap: () => setS(() => slot = x)),
        ]),
        const SizedBox(height: 14),
        field('음식', name, setS, hint: '예: 닭가슴살 샐러드', number: false),
        field('칼로리', kcal, setS, hint: '꼭 적어 주세요', unit: 'kcal'),
        field('탄수화물', c, setS, hint: '모르면 비워 두세요', unit: 'g'),
        field('단백질', p, setS, hint: '모르면 비워 두세요', unit: 'g'),
        field('지방', f, setS, hint: '모르면 비워 두세요', unit: 'g'),
        if (error != null) Text(error!, style: F.inter(size: 11, color: C.cHigh)),
        if (meal != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LineButton('이 기록 지우기', size: 10.5, onTap: () {
              _s.removeMeal(day, meal.id);
              Navigator.pop(ctx);
              _s.toast('${meal.name} 기록을 지웠어요');
            }),
          ),
        if (meal == null) ...[
          const SizedBox(height: 12),
          Text('자주 먹는 음식 — 누르면 칸이 채워져요 (1회 분량 대략값, 양에 맞게 고쳐 쓰세요)', style: F.inter(size: 10, color: C.textFaint, h: 1.5)),
          const SizedBox(height: 8),
          Wrap(runSpacing: 8, children: [
            for (final x in foodPresets)
              SelChip(x.name, on: name.text == x.name, onTap: () {
                name.text = x.name;
                kcal.text = '${x.kcal}';
                c.text = gramLabel(x.carb);
                p.text = gramLabel(x.protein);
                f.text = gramLabel(x.fat);
                setS(() => error = null);
              }),
          ]),
        ],
      ]),
    ),
    foot: (ctx, setS) => GoldButton('저장', onTap: () {
      final r = parseMeal(meal?.id ?? _s.newMealId(), slot, name.text, kcal.text, protein: p.text, carb: c.text, fat: f.text);
      if (r.meal == null) {
        setS(() => error = r.error);
        return;
      }
      if (!_s.saveMeal(day, r.meal!)) {
        setS(() => error = '오늘은 더 기록할 수 없어요 (하루 30개까지)');
        return;
      }
      Navigator.pop(ctx);
      _s.toast(meal == null ? '${r.meal!.slot}에 ${r.meal!.name}을(를) 기록했어요' : '기록을 고쳤어요');
    }),
  );
}

/// 하루 목표 칼로리 직접 정하기
void editKcalGoal(BuildContext context) {
  final estimate = nutritionGoal(goal: _s.goal, latest: _s.latestBody);
  final ctl = TextEditingController(text: _s.kcalGoal == null ? '' : '${_s.kcalGoal}');
  String? error;
  showGoldSheet<void>(
    context,
    title: '하루 목표 칼로리',
    disposables: [ctl],
    body: (ctx, setS) => SizedBox(
      width: double.infinity,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('추정값: 하루 ${comma(estimate.kcal)}kcal (${estimate.source.label}) · 목표 "${_s.goal}" 반영',
            style: F.inter(size: 11, color: C.textDim, h: 1.5)),
        const SizedBox(height: 4),
        Text('규칙으로 낸 대략값이에요. 질환이 있거나 식단 관리를 받고 있다면 전문가가 정한 값을 적어 주세요.', style: F.inter(size: 10, color: C.textFaint, h: 1.5)),
        const SizedBox(height: 14),
        Semantics(
          label: '하루 목표 칼로리',
          child: TextField(
            controller: ctl,
            keyboardType: TextInputType.number,
            onChanged: (_) => setS(() => error = null),
            style: F.serif(size: 15, w: FontWeight.w600),
            decoration: InputDecoration(
              isDense: true,
              hintText: '비워 두면 추정값 사용',
              hintStyle: F.inter(size: 11, color: C.textFaint),
              suffixText: 'kcal',
              suffixStyle: F.inter(size: 10, color: C.textFaint),
              enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
              focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
            ),
          ),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: F.inter(size: 11, color: C.cHigh))),
      ]),
    ),
    foot: (ctx, setS) => GoldButton('저장', onTap: () {
      final text = ctl.text.trim();
      final v = text.isEmpty ? null : int.tryParse(text.replaceAll(',', ''));
      if (text.isNotEmpty && (v == null || !_s.setKcalGoal(v))) {
        setS(() => error = '$minGoalKcal~$maxGoalKcal kcal 사이의 숫자로 적어 주세요');
        return;
      }
      if (v == null) _s.setKcalGoal(null);
      Navigator.pop(ctx);
      _s.toast(v == null ? '추정값(${comma(estimate.kcal)}kcal)을 목표로 써요' : '하루 목표를 ${comma(v)}kcal로 정했어요');
    }),
  );
}

/// 분석 화면의 접시 라인 일러스트 (원본 viewBox 120x120)
class _PlatePainter extends CustomPainter {
  const _PlatePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xD9C9BFA0);
    canvas.drawCircle(const Offset(60, 60), 40, p);
    canvas.drawCircle(const Offset(60, 60), 27, p);
    final arc = Path()
      ..moveTo(44, 52)
      ..quadraticBezierTo(52, 43, 60, 52);
    canvas.drawPath(arc, p);
    canvas.drawCircle(const Offset(50, 66), 3, p);
    canvas.drawCircle(const Offset(68, 64), 4, p);
    canvas.drawCircle(const Offset(60, 72), 2.5, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
