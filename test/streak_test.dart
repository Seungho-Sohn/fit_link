// 홈 · 마이 · AI 코치의 "N주 연속"이 저장된 운동 기록으로 계산되는지 (F-HOME-1)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/coach_screen.dart';
import 'package:fit_link/screens/home_screen.dart';
import 'package:fit_link/screens/my_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  final s = AppState.I;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    s.now = () => DateTime(2026, 12, 3, 10);
    s.workoutLog.clear();
  });
  tearDown(() {
    s.now = DateTime.now;
    s.workoutLog.clear();
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(430 * 3, 1200 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    await t.pump();
  }

  testWidgets('기록이 없으면 0주, 고정값 12일은 없다', (t) async {
    await open(t, HomeScreen(locate: () async => (pos: gangnamStation, real: false)));
    expect(find.bySemanticsLabel('연속 운동 기록 없음'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    await open(t, const MyScreen());
    expect(find.text('짐비아 회원'), findsOneWidget);
  });

  testWidgets('3주 이어서 운동하면 홈·마이·코치 모두 3주', (t) async {
    const done = [SetLog(50, 10, done: true)];
    // 12-03(목) 주 · 11-23 주(11-25) · 11-16 주(11-20), 11-09 주는 쉼
    s.workoutLog['lat-pulldown'] = {'2026-12-01': done, '2026-11-25': done, '2026-11-20': done, '2026-11-05': done};
    await open(t, HomeScreen(locate: () async => (pos: gangnamStation, real: false)));
    expect(find.bySemanticsLabel('3주 연속 운동'), findsOneWidget);
    await open(t, const MyScreen());
    expect(find.text('짐비아 회원 · 🔥 3주 연속'), findsOneWidget);
    await open(t, CoachScreen(locate: () async => (pos: gangnamStation, real: false)));
    expect(find.textContaining('3주 연속 운동 중이에요'), findsOneWidget);
    expect(find.textContaining('12일 연속'), findsNothing);
  });
}
