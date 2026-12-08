// 식단 기록 (F-CAL-3) · 오늘 목표 카드 (F-HOME-2) — 회원이 먹은 음식을 직접 적는다. 기기에만 저장한다.
// 사진으로 음식을 알아보는 기능(F-CAL-2)은 아직 데모이며, 기록에 섞지 않는다.
import 'body.dart';

/// 끼니
const mealSlots = ['아침', '점심', '저녁', '간식'];
const mealSlotIcons = {'아침': '🥣', '점심': '🍚', '저녁': '🍲', '간식': '🍎'};

/// 식사 한 줄. 칼로리는 꼭, 탄단지(g)는 적었을 때만.
class Meal {
  final String id; // 'meal-<µs>'
  final String slot; // [mealSlots] 중 하나
  final String name;
  final int kcal;
  final double? protein, carb, fat;
  const Meal(this.id, this.slot, this.name, this.kcal, {this.protein, this.carb, this.fat});

  static const maxName = 30, maxKcal = 5000, maxGram = 500.0;
  static final idPattern = RegExp(r'^meal-\d+$');

  Meal copyWith({String? id, String? slot}) => Meal(id ?? this.id, slot ?? this.slot, name, kcal, protein: protein, carb: carb, fat: fat);

  Map<String, Object?> toJson() => {
        'id': id,
        's': slot,
        'n': name,
        'k': kcal,
        if (protein != null) 'p': protein,
        if (carb != null) 'c': carb,
        if (fat != null) 'f': fat,
      };

  /// 저장본에서 읽는다. 형식·범위가 틀리면 null.
  static Meal? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], s = j['s'], n = j['n'], k = j['k'], p = j['p'], c = j['c'], f = j['f'];
    if (id is! String || !idPattern.hasMatch(id) || s is! String || n is! String || k is! int) return null;
    if ([p, c, f].any((v) => v != null && v is! num)) return null;
    final m = Meal(id, s, n, k, protein: (p as num?)?.toDouble(), carb: (c as num?)?.toDouble(), fat: (f as num?)?.toDouble());
    return mealError(m) == null ? m : null;
  }
}

/// 날짜(dayKey) → 그날 먹은 것 (적은 순서)
typedef MealLog = Map<String, List<Meal>>;

/// 값이 맞지 않으면 안내 문구
String? mealError(Meal m) {
  if (!mealSlots.contains(m.slot)) return '끼니를 골라 주세요';
  if (m.name.trim().isEmpty) return '음식 이름을 적어 주세요';
  if (m.name.trim().length > Meal.maxName) return '음식 이름은 ${Meal.maxName}자까지 적을 수 있어요';
  if (m.kcal < 0 || m.kcal > Meal.maxKcal) return '칼로리는 0~${Meal.maxKcal}kcal 사이로 적어 주세요';
  for (final g in [m.protein, m.carb, m.fat]) {
    if (g != null && (g.isNaN || g < 0 || g > Meal.maxGram)) return '탄수화물·단백질·지방은 0~${Meal.maxGram.toInt()}g 사이로 적어 주세요';
  }
  return null;
}

/// 입력칸의 글자로 식사를 만든다. 틀리면 안내 문구.
({Meal? meal, String? error}) parseMeal(String id, String slot, String name, String kcal, {String protein = '', String carb = '', String fat = ''}) {
  double? num(String s) => s.trim().isEmpty ? null : double.tryParse(s.trim().replaceAll(',', '.'));
  final k = num(kcal);
  if (name.trim().isEmpty) return (meal: null, error: '음식 이름을 적어 주세요');
  if (k == null) return (meal: null, error: '칼로리를 숫자로 적어 주세요');
  final p = num(protein), c = num(carb), f = num(fat);
  if ((protein.trim().isNotEmpty && p == null) || (carb.trim().isNotEmpty && c == null) || (fat.trim().isNotEmpty && f == null)) {
    return (meal: null, error: '탄수화물·단백질·지방은 숫자만 적어 주세요');
  }
  double? r1(double? v) => v == null ? null : (v * 10).round() / 10;
  final m = Meal(id, slot, name.trim(), k.round(), protein: r1(p), carb: r1(c), fat: r1(f));
  final e = mealError(m);
  return e == null ? (meal: m, error: null) : (meal: null, error: e);
}

/// 하루 합계
typedef MealTotals = ({int kcal, double protein, double carb, double fat});

MealTotals mealTotals(Iterable<Meal> meals) {
  var k = 0;
  var p = 0.0, c = 0.0, f = 0.0;
  for (final m in meals) {
    k += m.kcal;
    p += m.protein ?? 0;
    c += m.carb ?? 0;
    f += m.fat ?? 0;
  }
  return (kcal: k, protein: p, carb: c, fat: f);
}

/// "104" / "12.5"
String gramLabel(double g) => g == g.roundToDouble() ? '${g.round()}' : g.toStringAsFixed(1);

/* ---------- 하루 목표 (규칙 추정 — 의학적 처방 아님) ---------- */

/// 목표 칼로리를 어떻게 정했는지
enum GoalSource {
  custom('직접 정한 목표'),
  bodyFat('체중·체지방률로 추정'),
  weight('체중으로 추정'),
  basic('기본값 — 인바디에 체중을 적으면 맞춰 계산');

  final String label;
  const GoalSource(this.label);
}

typedef NutritionGoal = ({int kcal, int protein, int carb, int fat, GoalSource source});

/// 목표별 칼로리 조정 · 단백질(체중 1kg당 g) — 온보딩 미리보기(근육량 증가 +300kcal·1kg당 2g, 감량 −400kcal)와 같다
const _goalAdjust = {'근육량 증가': 300, '체지방 감량': -400, '체형 유지': 0};
const _proteinPerKg = {'근육량 증가': 2.0, '체지방 감량': 2.0, '체형 유지': 1.6};
const basicKcal = 2000, minGoalKcal = 1000, maxGoalKcal = 5000;

/// 하루 목표: 직접 정한 칼로리 → 체성분 기록으로 추정 → 기본값 순.
/// 유지 칼로리 = 기초대사량(Katch-McArdle) × 1.5, 체지방률이 없으면 체중 × 32kcal. 지방은 칼로리의 25%, 나머지는 탄수화물.
NutritionGoal nutritionGoal({required String goal, BodyRecord? latest, int? customKcal}) {
  final adjust = _goalAdjust[goal] ?? 0;
  final GoalSource source;
  final int base;
  if (latest?.bmr case final bmr?) {
    (base, source) = ((bmr * 1.5).round() + adjust, GoalSource.bodyFat);
  } else if (latest != null) {
    (base, source) = ((latest.weight * 32).round() + adjust, GoalSource.weight);
  } else {
    (base, source) = (basicKcal + adjust, GoalSource.basic);
  }
  final kcal = customKcal ?? _round50(base.clamp(minGoalKcal, maxGoalKcal));
  final protein = latest == null ? (kcal * .2 / 4).round() : (latest.weight * (_proteinPerKg[goal] ?? 1.6)).round();
  final fat = (kcal * .25 / 9).round();
  final carb = ((kcal - protein * 4 - fat * 9) / 4).round().clamp(0, 2000);
  return (kcal: kcal, protein: protein, carb: carb, fat: fat, source: customKcal == null ? source : GoalSource.custom);
}

int _round50(int v) => (v / 50).round() * 50;

/// 남은 칼로리 안내 (규칙, AI 아님)
String mealTip(MealTotals t, NutritionGoal g) {
  if (t.kcal == 0) return '아직 오늘 기록이 없어요. 먹은 음식을 적으면 목표 대비 남은 칼로리와 영양소를 계산해 드려요.';
  final left = g.kcal - t.kcal;
  final needP = g.protein - t.protein;
  if (left < 0) return '목표보다 ${-left}kcal 더 드셨어요. 내일은 간식·음료를 조금 줄이거나, 걷기·유산소로 활동량을 늘려 보세요.';
  if (needP > 20) return '남은 ${left}kcal 중 단백질을 ${needP.round()}g 더 채우면 좋아요 — 닭가슴살·달걀·두부·그릭요거트처럼 단백질이 많은 음식을 골라 보세요.';
  if (left > 300) return '남은 ${left}kcal — 단백질은 거의 채웠어요. 밥·고구마 같은 탄수화물과 채소로 균형 있게 채워 보세요.';
  return '목표에 거의 다 왔어요 (남은 ${left}kcal). 지금처럼 유지하세요 👍';
}

/* ---------- 자주 먹는 음식 (1회 분량 대략값 — 실제 양에 맞게 고쳐 쓴다) ---------- */
typedef FoodPreset = ({String name, int kcal, double protein, double carb, double fat});

const foodPresets = <FoodPreset>[
  (name: '흰쌀밥 1공기(210g)', kcal: 310, protein: 6, carb: 68, fat: 1),
  (name: '현미밥 1공기(210g)', kcal: 300, protein: 6, carb: 63, fat: 2),
  (name: '닭가슴살 100g', kcal: 165, protein: 31, carb: 0, fat: 4),
  (name: '삶은 달걀 1개', kcal: 75, protein: 6, carb: 0.5, fat: 5),
  (name: '고구마 1개(150g)', kcal: 195, protein: 2, carb: 46, fat: 0.3),
  (name: '바나나 1개', kcal: 90, protein: 1, carb: 23, fat: 0.3),
  (name: '사과 1개', kcal: 105, protein: 0.5, carb: 28, fat: 0.3),
  (name: '오트밀 40g', kcal: 150, protein: 5, carb: 27, fat: 3),
  (name: '우유 1컵(200ml)', kcal: 130, protein: 6, carb: 10, fat: 7),
  (name: '그릭요거트 100g(무가당)', kcal: 100, protein: 9, carb: 4, fat: 5),
  (name: '단백질 쉐이크 1스쿱', kcal: 120, protein: 24, carb: 3, fat: 1.5),
  (name: '프로틴바 1개', kcal: 200, protein: 20, carb: 20, fat: 7),
  (name: '두부 반 모(150g)', kcal: 130, protein: 14, carb: 3, fat: 7),
  (name: '연어 100g', kcal: 200, protein: 22, carb: 0, fat: 12),
  (name: '참치캔 1캔(기름 뺀 것)', kcal: 120, protein: 26, carb: 0, fat: 1),
  (name: '닭가슴살 샐러드 1접시', kcal: 250, protein: 28, carb: 12, fat: 10),
  (name: '아몬드 한 줌(25g)', kcal: 145, protein: 5, carb: 5, fat: 12.5),
  (name: '김밥 1줄', kcal: 420, protein: 12, carb: 68, fat: 11),
  (name: '비빔밥 1그릇', kcal: 550, protein: 18, carb: 85, fat: 15),
  (name: '제육볶음 1인분', kcal: 360, protein: 25, carb: 15, fat: 22),
  (name: '김치찌개 1인분', kcal: 230, protein: 15, carb: 10, fat: 14),
  (name: '된장찌개 1인분', kcal: 150, protein: 10, carb: 12, fat: 6),
  (name: '라면 1봉지', kcal: 500, protein: 10, carb: 79, fat: 16),
  (name: '짜장면 1그릇', kcal: 750, protein: 20, carb: 120, fat: 20),
  (name: '삼겹살 1인분(150g)', kcal: 500, protein: 25, carb: 0, fat: 43),
  (name: '후라이드 치킨 2조각', kcal: 420, protein: 30, carb: 14, fat: 27),
  (name: '카페라테 1잔', kcal: 180, protein: 10, carb: 15, fat: 8),
  (name: '아메리카노 1잔', kcal: 10, protein: 0.5, carb: 1.5, fat: 0),
];
