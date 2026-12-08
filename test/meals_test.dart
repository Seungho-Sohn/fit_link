// 식단 기록 (F-CAL-3) · 오늘 목표 카드 (F-HOME-2)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/body.dart';
import 'package:fit_link/data/meals.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/screens/calorie_screen.dart';
import 'package:fit_link/screens/home_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var clock = DateTime(2026, 12, 8, 12, 30);

  group('입력 확인 · 합계', () {
    test('칼로리는 꼭, 탄단지는 선택 — 숫자·범위를 확인한다', () {
      expect(parseMeal('meal-1', '점심', '', '300').error, '음식 이름을 적어 주세요');
      expect(parseMeal('meal-1', '점심', '김밥', '').error, '칼로리를 숫자로 적어 주세요');
      expect(parseMeal('meal-1', '점심', '김밥', '9000').error, contains('0~5000'));
      expect(parseMeal('meal-1', '점심', '김밥', '420', protein: 'abc').error, contains('숫자만'));
      expect(parseMeal('meal-1', '점심', '김밥', '420', fat: '600').error, contains('0~500g'));
      expect(parseMeal('meal-1', '야식', '김밥', '420').error, '끼니를 골라 주세요');
      final m = parseMeal('meal-1', '점심', ' 김밥 1줄 ', '419.6', protein: '12,25', carb: '68').meal!;
      expect((m.name, m.kcal, m.protein, m.carb, m.fat), ('김밥 1줄', 420, 12.3, 68.0, null));
    });

    test('하루 합계는 적은 영양소만 더한다', () {
      final t = mealTotals([
        const Meal('meal-1', '아침', '달걀', 75, protein: 6, fat: 5),
        const Meal('meal-2', '점심', '김밥', 420, protein: 12, carb: 68, fat: 11),
        const Meal('meal-3', '간식', '아메리카노', 10),
      ]);
      expect((t.kcal, t.protein, t.carb, t.fat), (505, 18.0, 68.0, 16.0));
    });

    test('저장본 읽기: 형식·범위가 틀리면 버린다', () {
      const m = Meal('meal-5', '저녁', '연어', 200, protein: 22, fat: 12);
      expect(Meal.fromJson(m.toJson())!.toJson(), m.toJson());
      for (final bad in [
        {'id': 'x', 's': '저녁', 'n': '연어', 'k': 200},
        {'id': 'meal-1', 's': '저녁', 'n': '연어', 'k': '200'},
        {'id': 'meal-1', 's': '저녁', 'n': '연어', 'k': -5},
        {'id': 'meal-1', 's': '저녁', 'n': '연어', 'k': 200, 'p': 'a'},
        'oops',
      ]) {
        expect(Meal.fromJson(bad), isNull, reason: '$bad');
      }
    });

    test('자주 먹는 음식은 모두 입력 규칙을 통과한다', () {
      for (final f in foodPresets) {
        final m = Meal('meal-1', '점심', f.name, f.kcal, protein: f.protein, carb: f.carb, fat: f.fat);
        expect(mealError(m), isNull, reason: f.name);
        // 탄단지로 계산한 칼로리와 크게 다르지 않다 (대략값 확인)
        final calc = f.protein * 4 + f.carb * 4 + f.fat * 9;
        expect((calc - f.kcal).abs(), lessThan(f.kcal * .25 + 20), reason: f.name);
      }
    });
  });

  group('하루 목표', () {
    test('체성분 기록이 없으면 기본값 + 목표별 조정', () {
      final g = nutritionGoal(goal: goalNames[0]);
      expect((g.kcal, g.source), (2300, GoalSource.basic));
      expect(nutritionGoal(goal: goalNames[1]).kcal, 1600);
      expect(nutritionGoal(goal: goalNames[2]).kcal, 2000);
      expect(g.protein * 4 + g.carb * 4 + g.fat * 9, closeTo(g.kcal, 10));
    });

    test('체중만 있으면 체중 × 32, 체지방률까지 있으면 기초대사량 × 1.5', () {
      final w = nutritionGoal(goal: goalNames[2], latest: const BodyRecord(70));
      expect((w.kcal, w.protein, w.source), (2250, 112, GoalSource.weight));
      final b = nutritionGoal(goal: goalNames[0], latest: const BodyRecord(70, fatPct: 15));
      // 제지방 59.5kg → 370 + 21.6 × 59.5 = 1655 → × 1.5 = 2483 + 300 = 2783 → 50 단위 2800
      expect((b.kcal, b.protein, b.source), (2800, 140, GoalSource.bodyFat));
    });

    test('직접 정한 칼로리가 있으면 그 값을 쓴다', () {
      final g = nutritionGoal(goal: goalNames[1], latest: const BodyRecord(60), customKcal: 1800);
      expect((g.kcal, g.source), (1800, GoalSource.custom));
    });

    test('안내 문구 (규칙)', () {
      final g = nutritionGoal(goal: goalNames[2]);
      expect(mealTip(mealTotals(const []), g), contains('아직 오늘 기록이 없어요'));
      expect(mealTip(mealTotals(const [Meal('meal-1', '점심', '짜장면', 2500)]), g), contains('500kcal 더'));
      expect(mealTip(mealTotals(const [Meal('meal-1', '점심', '밥', 500, protein: 5)]), g), contains('단백질을'));
    });
  });

  group('AppState', () {
    AppState fresh([StateStore? store]) {
      final s = AppState.fresh()..now = (() => clock);
      if (store != null) s.attachStore(store);
      return s;
    }

    setUp(() => clock = DateTime(2026, 12, 8, 12, 30));

    test('오늘 기록 추가·고치기·지우기, 날짜가 바뀌면 새로', () {
      final s = fresh();
      final id = s.newMealId();
      expect(s.saveMeal('2026-12-08', Meal(id, '점심', '김밥', 420, protein: 12)), isTrue);
      expect(s.saveMeal('2026-12-08', Meal(s.newMealId(), '간식', '바나나', 90)), isTrue);
      expect(s.mealTotalsToday.kcal, 510);
      expect(s.saveMeal('2026-12-08', Meal(id, '점심', '김밥 2줄', 840)), isTrue); // 같은 id는 고치기
      expect((s.mealsToday.length, s.mealTotalsToday.kcal), (2, 930));
      s.removeMeal('2026-12-08', id);
      expect(s.mealTotalsToday.kcal, 90);
      expect(s.saveMeal('2026-12-09', Meal(s.newMealId(), '점심', '미래', 100)), isFalse); // 미래 날짜는 거절
      clock = DateTime(2026, 12, 9, 8);
      expect(s.mealsToday, isEmpty);
    });

    test('목표 칼로리: 범위 밖은 거절, null이면 추정값으로', () {
      final s = fresh();
      expect(s.setKcalGoal(500), isFalse);
      expect(s.setKcalGoal(1900), isTrue);
      expect((s.nutrition.kcal, s.nutrition.source), (1900, GoalSource.custom));
      s.setKcalGoal(null);
      expect(s.nutrition.source, GoalSource.basic);
      s.saveBody('2026-12-08', const BodyRecord(80));
      expect(s.nutrition.source, GoalSource.weight);
    });

    test('저장·복원되고, 백업에도 들어간다', () {
      final store = MemoryStore();
      final a = fresh(store);
      a.saveMeal('2026-12-08', Meal(a.newMealId(), '아침', '오트밀', 150, carb: 27));
      a.setKcalGoal(2100);
      final b = fresh(MemoryStore(store.data));
      expect(b.toJson(), a.toJson());
      expect((b.mealsToday.single.name, b.kcalGoal), ('오트밀', 2100));
      final backup = a.readBackup(jsonEncode(a.backupJson()));
      expect(backup.summary, contains('식단 기록 1일'));
    });

    test('예전 저장본(식단 없음)과 깨진 식단 항목도 읽는다', () {
      final base = fresh().toJson()
        ..remove('meals')
        ..remove('kcalGoal');
      final old = fresh(MemoryStore(jsonEncode(base)));
      expect(old.mealLog, isEmpty);
      expect(old.kcalGoal, isNull);

      final broken = Map<String, Object?>.of(base)
        ..['meals'] = {
          '2026-12-08': [
            {'id': 'meal-1', 's': '점심', 'n': '김밥', 'k': 420},
            {'id': 'meal-1', 's': '점심', 'n': '중복', 'k': 1},
            {'id': 'bad', 's': '점심', 'n': '김밥', 'k': 420},
          ],
          'not-a-day': [
            {'id': 'meal-2', 's': '점심', 'n': '김밥', 'k': 420},
          ],
          '2026-12-07': 'oops',
        }
        ..['kcalGoal'] = 99999;
      final s = fresh(MemoryStore(jsonEncode(broken)));
      expect(s.mealLog.keys, ['2026-12-08']);
      expect(s.mealsToday.single.name, '김밥');
      expect(s.kcalGoal, isNull);
    });
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      clock = DateTime(2026, 12, 8, 12, 30);
      s.now = () => clock;
      s.mealLog.clear();
      s.bodyLog.clear();
      s.kcalGoal = null;
      s.goal = goalNames[2];
    });
    tearDown(() => s.now = DateTime.now);

    Future<void> open(WidgetTester t, Widget body) async {
      t.view.physicalSize = const Size(430 * 3, 2400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: Scaffold(body: body)));
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('자주 먹는 음식을 골라 기록하면 오늘의 식단과 홈 목표 카드에 반영된다', (t) async {
      await open(t, const CalorieScreen());
      expect(find.textContaining('아직 기록이 없어요'), findsOneWidget);
      expect(find.text('2,000'), findsNothing);

      await t.tap(find.text('＋ 식사 기록하기'));
      await t.pumpAndSettle();
      expect(find.text('점심'), findsWidgets); // 12시 30분 → 점심이 골라져 있음
      await t.tap(find.text('김밥 1줄'));
      await t.pump();
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();

      expect(s.mealsToday.single.name, '김밥 1줄');
      expect(find.text('420'), findsWidgets);
      expect(find.text('목표까지 1,580kcal'), findsOneWidget);

      await open(t, HomeScreen(locate: () async => (pos: gangnamStation, real: false)));
      expect(find.text('오늘 목표까지 1,580kcal'), findsOneWidget);
      expect(find.text('단백질 12g 섭취 · 목표의 12%'), findsOneWidget);
    });

    testWidgets('기록을 눌러 고치고 지울 수 있다 · 칼로리가 비면 저장하지 않는다', (t) async {
      s.saveMeal('2026-12-08', Meal(s.newMealId(), '저녁', '연어', 200, protein: 22));
      await open(t, const CalorieScreen());
      await t.tap(find.bySemanticsLabel(RegExp('저녁 연어 200킬로칼로리')));
      await t.pumpAndSettle();
      await t.enterText(find.bySemanticsLabel('칼로리').last, '');
      await t.tap(find.text('저장'));
      await t.pump();
      expect(find.text('칼로리를 숫자로 적어 주세요'), findsOneWidget);
      await t.tap(find.text('이 기록 지우기'));
      await t.pumpAndSettle();
      expect(s.mealsToday, isEmpty);
    });

    testWidgets('기록이 없으면 홈 카드가 기록을 권한다', (t) async {
      await open(t, HomeScreen(locate: () async => (pos: gangnamStation, real: false)));
      expect(find.text('오늘 먹은 음식을 기록해 보세요'), findsOneWidget);
      expect(find.text('하루 2,000kcal · 단백질 100g 목표'), findsOneWidget);
    });
  });
}
