// 운동 기록 · 물 섭취가 화면을 다시 열어도 남는지 확인한다 (F-HOME-12.4, F-CAL-3.1).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/calorie_screen.dart';
import 'package:fit_link/screens/home/sections.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  final s = AppState.I;
  var clock = DateTime(2026, 11, 30, 10);

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    clock = DateTime(2026, 11, 30, 10);
    s.now = () => clock;
    s.workoutLog.clear();
    s.waterLog.clear();
    s.logExercise = defaultLogExercise;
    s.goal = goalNames[0];
    s.freq = null;
    s.interest = null;
  });
  tearDown(() => s.now = DateTime.now);

  /// 화면을 닫았다가 새로 여는 것과 같다
  Future<void> open(WidgetTester t, Widget body) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: Scaffold(body: body)));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> openLog(WidgetTester t) => open(t, const SingleChildScrollView(child: WorkoutLogSection()));

  testWidgets('체크한 세트와 고친 무게가 다시 열어도 남는다', (t) async {
    await openLog(t);
    expect(find.text('첫 기록'), findsOneWidget);
    expect(find.text('✓'), findsOneWidget); // 표 머리글뿐 — 하지 않은 세트를 완료로 보이지 않는다
    expect(s.workoutLog, isEmpty); // 보기만 해서는 저장하지 않는다

    await t.enterText(find.byType(TextField).at(0), '62.5');
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.textContaining('신기록'), findsNothing); // 첫 기록은 비교 대상이 없다
    await t.tap(find.text('+ 세트 추가'));
    await t.pump();

    await openLog(t);
    expect(find.text('62.5'), findsOneWidget);
    expect(find.text('✓'), findsNWidgets(2));
    expect(find.byType(TextField), findsNWidgets(10)); // (목표 4세트 + 추가 1세트) × (무게, 횟수)
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('다음 날: 지난 기록이 이전 값이 되고, 넘기면 신기록', (t) async {
    s.saveSets('lat-pulldown', '2026-11-30', const [SetLog(60, 12, done: true), SetLog(62.5, 10, done: true)]);
    clock = DateTime(2026, 12, 1, 9);
    await openLog(t);
    expect(find.text('이전 최고 62.5kg'), findsOneWidget);
    expect(find.text('62.5kg × 10'), findsOneWidget);
    expect(find.text('✓'), findsOneWidget);

    await t.tap(find.text('○').last); // 62.5kg 그대로 → 신기록 아님
    await t.pump();
    expect(find.text('PR 갱신'), findsNothing);
    await t.enterText(find.byType(TextField).at(0), '65');
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.text('PR 갱신'), findsOneWidget);

    await openLog(t);
    expect(find.text('PR 갱신'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('무게를 지우면 완료가 풀리고, 빈 칸으로는 체크할 수 없다', (t) async {
    await openLog(t);
    await t.enterText(find.byType(TextField).at(0), '40');
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.text('✓'), findsNWidgets(2));
    await t.enterText(find.byType(TextField).at(0), '');
    await t.pump();
    expect(find.text('✓'), findsOneWidget);
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.text('✓'), findsOneWidget);
    expect(find.text('무게와 횟수를 숫자로 입력해 주세요'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('종목을 바꾸면 종목마다 따로 저장되고, 마지막 종목으로 다시 열린다', (t) async {
    await openLog(t);
    expect(find.text('랫풀다운 · 등'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), '50');
    await t.tap(find.text('○').first);
    await t.pump();

    await t.ensureVisible(find.text('＋ 다른 종목'));
    await t.tap(find.text('＋ 다른 종목'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('레그 프레스'));
    await t.tap(find.text('레그 프레스'));
    await t.pumpAndSettle();
    expect(find.text('레그 프레스 · 하체'), findsOneWidget);
    expect(find.text('첫 기록'), findsOneWidget);
    expect(find.text('50'), findsNothing); // 랫풀다운 무게가 섞이지 않는다
    expect(find.textContaining('휴식'), findsWidgets); // 종목을 바꿔도 휴식 타이머는 이어진다
    await t.enterText(find.byType(TextField).at(0), '100');
    await t.tap(find.text('○').first);
    await t.pump();

    await openLog(t);
    expect(find.text('레그 프레스 · 하체'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('랫풀다운 · 1세트'), findsOneWidget); // 오늘 기록한 종목은 바로 고를 수 있다
    await t.ensureVisible(find.text('랫풀다운 · 1세트'));
    await t.tap(find.text('랫풀다운 · 1세트'));
    await t.pump();
    expect(find.text('50'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('맨몸 운동은 횟수만 기록하고 횟수로 신기록을 판단한다', (t) async {
    s.saveSets('push-up', '2026-11-29', const [SetLog(0, 12, done: true)]);
    s.logExercise = 'push-up';
    await openLog(t);
    expect(find.text('KG'), findsNothing);
    expect(find.text('이전 최고 12회'), findsOneWidget);
    expect(find.text('12회'), findsOneWidget); // 이전 칸
    await t.enterText(find.byType(TextField).first, '');
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.text('횟수를 숫자로 입력해 주세요'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '15');
    await t.tap(find.text('○').first);
    await t.pump();
    expect(find.text('PR 갱신'), findsOneWidget);
    expect(s.setsOn('push-up', '2026-11-30')!.single.done, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('글자 150%에서도 넘치지 않고, 누르는 곳에 이름이 있다', (t) async {
    final handle = t.ensureSemantics();
    t.view.physicalSize = const Size(390 * 3, 1200 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    for (final id in ['side-raise', 'plank-shoulder-tap']) {
      s.logExercise = id;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
        home: const Scaffold(body: SingleChildScrollView(child: WorkoutLogSection())),
      ));
      await t.pump();
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await t.ensureVisible(find.text('＋ 다른 종목'));
      await t.tap(find.text('＋ 다른 종목'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('닫기'));
      await t.pumpAndSettle();
    }
    handle.dispose();
  });

  testWidgets('물 컵 수가 다시 열어도 남고, 다음 날은 0컵부터', (t) async {
    t.view.physicalSize = const Size(430 * 3, 1600 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    Future<void> openToday() async {
      await open(t, const CalorieScreen());
      for (final b in ['사진으로 계산하기', '칼로리 결과 보기', '오늘 식단에 기록']) {
        await t.tap(find.text(b));
        await t.pump();
        await t.pump(const Duration(seconds: 4));
      }
    }

    await openToday();
    expect(find.text('💧'), findsNothing);
    await t.tap(find.bySemanticsLabel('물 3컵째'));
    await t.pump();
    expect(find.text('💧'), findsNWidgets(3));
    await openToday();
    expect(find.text('💧'), findsNWidgets(3));
    await t.tap(find.bySemanticsLabel('물 3컵째')); // 같은 컵을 다시 누르면 한 컵 줄어든다
    await t.pump();
    expect(find.text('💧'), findsNWidgets(2));

    clock = DateTime(2026, 12, 1, 8);
    await openToday();
    expect(find.text('💧'), findsNothing);
  });
}
