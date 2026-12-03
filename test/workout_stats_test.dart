// 홈 "이번 주 운동 · 내 운동 기록" 계산과 화면 (F-HOME-13)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/data/workout_stats.dart';
import 'package:fit_link/screens/home/sections.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  SetLog ok(double kg, int reps) => SetLog(kg, reps, done: true);

  // 2026-12-01은 화요일, 그 주 월요일은 11-30
  final now = DateTime(2026, 12, 1, 10);
  final log = <String, Map<String, List<SetLog>>>{
    'lat-pulldown': {
      '2026-11-23': [ok(50, 10)], // 지난주 월 500
      '2026-11-27': [ok(60, 10)], // 지난주 금 600 — 같은 요일(화)까지 비교에는 빠짐
      '2026-11-30': [ok(60, 10), const SetLog(80, 10)], // 이번 주 월 600 (80kg는 완료 안 함)
      '2026-12-01': [ok(65, 10)], // 이번 주 화 650
    },
    'push-up': {
      '2026-12-01': [ok(0, 15)],
    },
  };

  group('계산', () {
    test('주의 시작은 월요일 (일요일 밤·월요일 자정·해를 넘는 주)', () {
      expect(weekStart(DateTime(2026, 12, 6, 23, 59)), DateTime(2026, 11, 30));
      expect(weekStart(DateTime(2026, 11, 30)), DateTime(2026, 11, 30));
      expect(weekStart(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
    });

    test('완료한 세트만, 맨몸 세트는 볼륨 0', () {
      final week = weekTotals(log, weekStart(now));
      expect(week.map((d) => d.sets), [1, 2, 0, 0, 0, 0, 0]);
      expect(week.map((d) => d.volume), [600, 650, 0, 0, 0, 0, 0]);
    });

    test('8주 볼륨과 지난주 같은 요일까지의 비교', () {
      expect(weeklyVolumes(log, now), [0, 0, 0, 0, 0, 0, 1100, 1250]);
      expect(volumeChange(log, now), closeTo(150, .001)); // (600+650) / 500
      expect(volumeChange(const {}, now), isNull);
      expect(volumeChange({'lat-pulldown': {'2026-11-27': [ok(60, 10)]}}, now), isNull); // 지난주 화요일까지는 기록 없음
    });

    test('최고 기록: 늘어난 값, 최근 신기록, 맨몸은 횟수, 첫 기록은 신기록 아님', () {
      final b = {for (final r in bestRecords(log, now)) r.exercise.id: r};
      expect((b['lat-pulldown']!.value, b['lat-pulldown']!.gain, b['lat-pulldown']!.fresh), (65, 5, true));
      expect((b['push-up']!.value, b['push-up']!.gain, b['push-up']!.fresh), (15, null, false));
      expect(bestRecords(log, DateTime(2026, 12, 7)).firstWhere((r) => r.exercise.id == 'lat-pulldown').fresh, isTrue);
      expect(bestRecords(log, DateTime(2026, 12, 8)).firstWhere((r) => r.exercise.id == 'lat-pulldown').fresh, isFalse);
    });

    test('완료가 없거나 사라진 종목은 최고 기록에서 빠진다', () {
      expect(bestRecords({'gone': {'2026-12-01': [ok(50, 5)]}, 'leg-press': {'2026-12-01': [const SetLog(50, 5)]}}, now), isEmpty);
      expect(totalRecords(log), (days: 4, sets: 5));
      expect(totalRecords(const {}), (days: 0, sets: 0));
    });
  });

  group('연속 기록 · 근육 밸런스', () {
    test('연속 주: 한 주에 하루라도 하면 이어지고, 이번 주는 끝날 때까지 안 끊긴다', () {
      // 11-23 주(월), 11-30 주(월·화)
      expect(streakWeeks(log, now), 2);
      expect(streakWeeks(log, DateTime(2026, 12, 6, 23)), 2); // 이번 주 일요일까지
      expect(streakWeeks(log, DateTime(2026, 12, 13, 9)), 2); // 다음 주에 아직 안 함 → 지난주까지로 셈
      expect(streakWeeks(log, DateTime(2026, 12, 14, 9)), 0); // 한 주를 통째로 쉼
      expect(streakWeeks({'leg-press': {'2026-12-01': [const SetLog(100, 5)]}}, now), 0); // 완료 안 함
      expect(streakWeeks({
        'leg-press': {'2026-11-16': [ok(100, 5)], '2026-11-29': [ok(100, 5)]}, // 11-29는 일요일 → 11-23 주
        'push-up': {'2026-12-03': [ok(0, 10)]},
      }, now), 3); // 종목이 달라도 운동한 주면 이어진다
      expect(streakWeeks({'leg-press': {'2026-12-28': [ok(100, 5)], '2027-01-04': [ok(100, 5)]}}, DateTime(2027, 1, 5)), 2); // 해를 넘김
    });

    test('부위별 세트: 최근 7일, 이두·삼두는 팔, 완료만', () {
      final sets = partSets({
        'lat-pulldown': {'2026-11-25': [ok(50, 10)], '2026-11-24': [ok(50, 10)]}, // 11-24는 7일 밖
        'db-curl': {'2026-12-01': [ok(10, 10), ok(10, 10)]},
        'db-kickback': {'2026-12-01': [ok(8, 12), const SetLog(8, 12)]},
        'push-up': {'2026-11-30': List.filled(12, ok(0, 10))},
        'gone': {'2026-12-01': [ok(10, 10)]},
      }, now);
      expect(sets, {'가슴': 12, '등': 1, '팔': 3, '어깨': 0, '하체': 0});
      expect([for (final p in balanceParts) balanceOf(sets[p]!)], [Balance.enough, Balance.low, Balance.low, Balance.low, Balance.low]);
      expect(weakestPart(sets), '어깨'); // 0세트 중 먼저 나오는 부위
      expect(weakestPart({for (final p in balanceParts) p: 10}), isNull);
    });

    test('코치 안내 문장은 기록으로 만든다', () {
      expect(balanceAdvice(const {}, now, bodyweight: false), contains('기록이 없어요'));
      expect(balanceAdvice(log, now, bodyweight: false), contains('팔 부위가 0세트로 가장 적어요'));
      expect(balanceAdvice(log, now, bodyweight: false), contains('덤벨 컬·해머 컬'));
      expect(balanceAdvice(log, now, bodyweight: true), contains('타월 컬·도어 프레임 로우'));
      expect(legsAdvice(log, now, bodyweight: false), startsWith('최근 7일 하체 0세트예요'));
      expect(legsAdvice({'leg-press': {'2026-12-01': List.filled(10, ok(100, 10))}}, now, bodyweight: false), contains('채웠어요'));
    });
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => now;
      s.workoutLog.clear();
      s.logExercise = defaultLogExercise;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.workoutLog.clear();
      s.logExercise = defaultLogExercise;
    });

    Future<void> open(WidgetTester t, {double scale = 1}) async {
      t.view.physicalSize = const Size(390 * 3, 1800 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const Scaffold(body: SingleChildScrollView(child: Column(children: [WorkoutLogSection(), WeekBars(), ProgressSection(), MuscleMap()]))),
      ));
      await t.pump();
    }

    testWidgets('기록이 없으면 안내를 보여 주고 고정 숫자는 없다', (t) async {
      await open(t);
      expect(find.text('0 / 7일'), findsOneWidget);
      expect(find.textContaining('이번 주 기록이 아직 없어요'), findsOneWidget);
      expect(find.textContaining('최고 기록이 여기에 보여요'), findsOneWidget);
      expect(find.textContaining('부위별 균형을 보여 드려요', findRichText: true), findsOneWidget);
      expect(find.text('0세트'), findsNWidgets(5));
      for (final fake in ['12,450', '데드리프트', '상위 12%', '3대 합계', '16세트', '복근']) {
        expect(find.textContaining(fake, findRichText: true), findsNothing, reason: fake);
      }
    });

    testWidgets('세트를 체크하면 바로 반영된다', (t) async {
      await open(t);
      await t.enterText(find.byType(TextField).at(0), '50');
      await t.tap(find.text('○').first);
      await t.pump();
      expect(find.text('1 / 7일'), findsOneWidget);
      expect(find.textContaining('500 kg', findRichText: true), findsOneWidget); // 50kg × 10회
      expect(find.textContaining('1 일 · 1 세트', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel('화요일 1세트'), findsOneWidget);
      expect(find.bySemanticsLabel('등 1세트, 부족'), findsOneWidget); // 랫풀다운 → 등
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('볼륨·지난주 비교·신기록을 보여 준다', (t) async {
      s.workoutLog.addAll(log);
      await open(t);
      expect(find.text('2 / 7일'), findsOneWidget);
      expect(find.textContaining('1,250 kg', findRichText: true), findsOneWidget);
      expect(find.textContaining('▲ 150.0%', findRichText: true), findsOneWidget);
      expect(find.text('▲ 5kg'), findsOneWidget);
      expect(find.text('PR'), findsOneWidget);
    });

    testWidgets('글자 150%에서도 넘치지 않는다', (t) async {
      s.workoutLog.addAll({
        for (final id in ['incline-push-up', 'side-raise', 'db-incline-press'])
          id: {'2026-11-24': [ok(100, 10)], '2026-12-01': [ok(112.5, 12)]},
      });
      await open(t, scale: 1.5);
      expect(t.takeException(), isNull);
    });
  });
}
