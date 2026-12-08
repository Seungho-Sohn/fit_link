// 마이 "내 배지" (F-MY-1)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/badges.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/my_screen.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  SetLog ok(double kg, int reps) => SetLog(kg, reps, done: true);
  final now = DateTime(2026, 12, 3, 10);

  test('기록이 없으면 배지 0개, 고정 배지(7일 연속·랭킹)는 없다', () {
    final all = badges(const {}, now, programDone: false);
    expect(all.length, 9);
    expect(all.where((b) => b.earned), isEmpty);
    expect(all.map((b) => b.name), isNot(anyElement(isIn(['7일 연속', '랭킹 TOP3']))));
    expect(badges(const {}, now, programDone: false, challenges: 1).firstWhere((b) => b.name == '챌린지 완주').earned, isTrue);
  });

  test('가장 긴 연속 주는 끊겨도 남는다', () {
    final log = {
      'lat-pulldown': {
        '2026-10-05': [ok(50, 10)], // 9-28 주
        '2026-10-06': [ok(50, 10)], // 같은 주
        '2026-10-12': [ok(50, 10)], // 10-12 주 (월)
        '2026-10-25': [ok(50, 10)], // 10-19 주 (일요일)
        '2026-11-16': [ok(50, 10)], // 3주 쉬고
        '2026-11-20': [const SetLog(80, 10)], // 완료 안 함
      },
    };
    expect(longestStreakWeeks(log), 3);
    expect(longestStreakWeeks(const {}), 0);
  });

  test('배지 조건: 첫 운동·신기록·100세트·10종목·전신·프로그램 완주', () {
    final ids = ['lat-pulldown', 'chest-press', 'leg-press', 'db-shoulder-press', 'db-curl', 'seated-row', 'db-fly', 'goblet-squat', 'side-raise', 'push-up'];
    final log = {
      for (final (i, id) in ids.indexed) id: {'2026-12-0${1 + i % 3}': List.filled(10, ok(20.0 + i, 10))},
    };
    log['lat-pulldown']!['2026-11-24'] = [ok(10, 10)]; // 이후 21kg → 신기록
    final b = {for (final x in badges(log, now, programDone: true)) x.name: x};
    expect(b['첫 운동']!.earned, isTrue);
    expect(b['첫 신기록']!.earned, isTrue);
    expect(b['100세트']!.value, 101);
    expect(b['100세트']!.earned, isTrue);
    expect(b['10종목']!.earned, isTrue);
    expect(b['전신 운동']!.earned, isTrue); // 가슴·등·팔(덤벨 컬)·어깨·하체
    expect(b['프로그램 완주']!.earned, isTrue);
    expect(b['3주 연속']!.earned, isFalse); // 11-23 주 · 11-30 주 = 2주
  });

  test('프로그램 완주: 기간이 있는 프로그램을 기간만큼 지나야', () {
    final s = AppState.fresh()..now = (() => DateTime(2026, 12, 3));
    s.applyProgram('beginner-3'); // 8주
    expect(s.programFinished, isFalse);
    s.now = () => DateTime(2027, 1, 28); // 9주차
    expect(s.programFinished, isTrue);
    s.applyProgram('ppl'); // 상시
    s.now = () => DateTime(2028, 1, 1);
    expect(s.programFinished, isFalse);
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => now;
      s.workoutLog.clear();
    });
    tearDown(() {
      s.now = DateTime.now;
      s.workoutLog.clear();
    });

    Future<void> open(WidgetTester t, {double scale = 1}) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const Scaffold(body: MyScreen()),
      ));
      await t.pump();
    }

    testWidgets('얻은 배지 수와 전체 보기', (t) async {
      s.workoutLog['lat-pulldown'] = {'2026-12-01': [ok(50, 10)]};
      await open(t);
      expect(find.text('내 배지 · 1 / 9'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '첫 운동 배지, 획득'), findsOneWidget);
      expect(find.text('7일 연속'), findsNothing);
      await t.tap(find.text('전체 보기 ›'));
      await t.pumpAndSettle();
      expect(find.text('1 / 100'), findsOneWidget);
      expect(find.text('세트 1개 완료'), findsOneWidget);
    });

    testWidgets('글자 150%에서도 넘치지 않는다', (t) async {
      await open(t, scale: 1.5);
      expect(t.takeException(), isNull);
      await t.tap(find.text('전체 보기 ›'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });
}
