// 유산소 기록 — 시간(분) · 거리(km) (F-HOME-12.4)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/badges.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/data/workout_stats.dart';
import 'package:fit_link/screens/home/workout_log_section.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SetLog ok(double kg, int reps) => SetLog(kg, reps, done: true);
  final now = DateTime(2026, 12, 3, 10); // 목요일

  tearDown(customLogExercises.clear);

  test('유산소 종목 7개, 루틴의 걷기·달리기와 이어짐', () {
    final cardio = [for (final e in logExercises) if (e.cardio) e.id];
    expect(cardio, ['running', 'walking', 'treadmill', 'indoor-bike', 'elliptical', 'rowing-machine', 'stair-climber']);
    expect(logExerciseById('treadmill').part, '유산소');
    final plan = buildRoutine(goal: '체지방 감량', freq: 1, interest: 2);
    for (final d in plan.days) {
      for (final m in d.moves.where((m) => m.part == BodyPart.cardio)) {
        expect(isCardio(m.id!), isTrue, reason: m.name);
      }
    }
  });

  test('통계: 유산소는 볼륨·최고 기록에서 빠지고 주간 합계로', () {
    final log = {
      'treadmill': {'2026-12-01': [ok(5, 30), const SetLog(3, 20)], '2026-11-24': [ok(4, 25)]},
      'walking': {'2026-12-02': [ok(0, 40)]},
      'lat-pulldown': {'2026-12-01': [ok(50, 10)]},
    };
    expect(dayTotal(log, DateTime(2026, 12, 1)), (sets: 2, volume: 500.0)); // 유산소 1회 = 1세트, 볼륨 0
    expect(cardioWeek(log, now), (minutes: 70, km: 5.0));
    expect(cardioTotalLabel(cardioWeek(log, now)), '70분 · 5km');
    expect(cardioTotalLabel((minutes: 40, km: 0)), '40분');
    expect(bestRecords(log, now).map((b) => b.exercise.id), ['lat-pulldown']);
    expect(streakWeeks({'walking': log['walking']!}, now), 1);
    expect(cardioLabel(ok(5.5, 30)), '30분 · 5.5km');
    expect(cardioLabel(ok(0, 30)), '30분');
    expect(badges(log, now, programDone: false).firstWhere((b) => b.name == '첫 운동').earned, isTrue);
  });

  test('직접 만든 유산소 종목: 부위는 유산소, 저장·복원', () {
    final s = AppState.fresh()..now = (() => now);
    final store = MemoryStore();
    s.attachStore(store);
    final e = s.addCustomExercise('수영', '가슴', bodyweight: true, cardio: true)!;
    expect((e.part, e.bodyweight, e.cardio), ('유산소', false, true));
    s.saveSets(e.id, '2026-12-03', [ok(1.2, 45)]);
    expect(isCardio(e.id), isTrue);

    final again = AppState.fresh();
    again.attachStore(MemoryStore(store.data));
    final r = logExerciseById(e.id);
    expect((r.name, r.part, r.cardio), ('수영', '유산소', true));
    expect(cardioWeek(again.workoutLog, now), (minutes: 45, km: 1.2));
  });

  test('복원: 2.7.0 저장본(cardio 없음)은 그대로, 깨진 유산소 항목은 버림', () {
    final j = AppState.fresh().toJson();
    j['customExercises'] = [
      {'id': 'custom-1', 'name': '케이블 크런치', 'part': '복근', 'bodyweight': true}, // 예전 형식
      {'id': 'custom-2', 'name': '수영', 'part': '유산소', 'bodyweight': false, 'cardio': true},
      {'id': 'custom-3', 'name': '등산', 'part': '하체', 'bodyweight': false, 'cardio': true}, // 부위가 맞지 않음
      {'id': 'custom-4', 'name': '복싱', 'part': '유산소', 'bodyweight': false}, // 유산소 표시 없이 유산소 부위
      {'id': 'custom-5', 'name': '줄넘기', 'part': '유산소', 'bodyweight': false, 'cardio': 'yes'},
    ];
    AppState.fresh().attachStore(MemoryStore(jsonEncode(j)));
    expect([for (final e in customLogExercises) (e.name, e.cardio)], [('케이블 크런치', false), ('수영', true)]);
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => now;
      s.workoutLog.clear();
      s.logExercise = 'treadmill';
    });
    tearDown(() {
      s.now = DateTime.now;
      s.workoutLog.clear();
      s.logExercise = defaultLogExercise;
    });

    testWidgets('러닝머신: 시간 없이 체크하면 안내, 시간·거리 넣고 체크하면 합계·휴식 타이머 없음', (t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: const Scaffold(body: SingleChildScrollView(child: WorkoutLogSection())),
      ));
      await t.pump();
      expect(find.text('러닝머신 · 유산소'), findsOneWidget);
      expect(find.text('KM'), findsOneWidget);
      expect(find.text('분'), findsOneWidget);
      expect(find.text('이번 주 유산소 0분'), findsOneWidget);

      await t.tap(find.text('○'));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('운동한 시간(분)을 숫자로 입력해 주세요'), findsOneWidget);

      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), '5.2');
      await t.enterText(fields.at(1), '32');
      await t.tap(find.text('○'));
      await t.pump();
      expect(s.workoutLog['treadmill']!['2026-12-03']!.single.done, isTrue);
      expect(find.text('이번 주 유산소 32분 · 5.2km'), findsOneWidget);
      expect(find.text('건너뛰기'), findsNothing); // 휴식 타이머가 뜨지 않음
      expect(find.text('+ 한 번 더 기록'), findsOneWidget);
      await t.pump(const Duration(seconds: 5)); // 알림이 사라질 때까지
    });
  });
}
