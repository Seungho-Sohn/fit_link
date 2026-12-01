// 온보딩 답 → 맞춤 루틴 (F-HOME-11, F-APP-1.2/1.3)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/equipment.dart';
import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/screens/home/sections.dart';
import 'package:fit_link/screens/onboarding.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  group('규칙', () {
    test('목표 이름이 온보딩 보기와 같다', () {
      expect(goalNames, [for (final o in obSteps[0].opts) o.title]);
    });

    test('빈도에 따라 분할이 달라진다 (온보딩 미리보기의 약속)', () {
      String split(int f, [int g = 0]) => buildRoutine(goal: goalNames[g], freq: f, interest: 0).split;
      expect(split(0), '전신(무분할)');
      expect(split(1), '밀기·당기기·하체 3분할');
      expect(split(1, 2), '상·하체 2분할'); // 체형 유지
      expect(split(2), '5분할');
      expect(buildRoutine(goal: goalNames[0], freq: 2, interest: 0).days.length, 5);
    });

    test('목표에 따라 세트·횟수와 유산소가 달라진다', () {
      List<RoutineMove> moves(int g) => buildRoutine(goal: goalNames[g], freq: 1, interest: 0).days.first.moves;
      expect(moves(0).first.detail, '4세트 × 10회');
      expect(moves(1).first.detail, '3세트 × 15회');
      expect(moves(2).first.detail, '3세트 × 12회');
      expect(moves(1).last.part, BodyPart.cardio);
      expect(moves(0).any((m) => m.part == BodyPart.cardio), isFalse);
    });

    test('관심 운동: 맨몸·유산소에는 헬스장 기구가 없다', () {
      for (final g in goalNames) {
        for (int f = 0; f < 3; f++) {
          for (int i = 0; i < 3; i++) {
            final plan = buildRoutine(goal: g, freq: f, interest: i);
            for (final d in plan.days) {
              expect(d.moves, isNotEmpty);
              expect(d.minutes, inInclusiveRange(20, 60), reason: '$g $f $i ${d.title}');
              expect({for (final m in d.moves) m.name}.length, d.moves.length, reason: '같은 운동 중복');
              if (i != 0) expect(d.machines, isEmpty);
              for (final m in d.machines) {
                expect(exercises, contains(m));
              }
            }
          }
        }
      }
    });

    test('운동 기록 종목: id가 겹치지 않고, 루틴의 근력 운동과 기구 데이터의 운동을 모두 담는다', () {
      final ids = [for (final e in logExercises) e.id];
      expect(ids.toSet().length, ids.length);
      expect({for (final e in logExercises) e.name}.length, ids.length);
      for (final g in goalNames) {
        for (int f = 0; f < 3; f++) {
          for (int i = 0; i < 3; i++) {
            for (final d in buildRoutine(goal: g, freq: f, interest: i).days) {
              for (final m in d.moves.where((m) => m.part != BodyPart.cardio)) {
                expect(isLogExercise(m.id), isTrue, reason: m.name);
                expect(logExerciseById(m.id!).name, m.name);
              }
            }
          }
        }
      }
      for (final e in exercises.where((e) => e.needs.length == 1)) {
        expect(logExerciseById(e.id).name, e.name);
      }
      expect(isLogExercise('back-pull'), isFalse); // 묶음 운동은 종목이 아니다
    });

    test('주 1–2회는 40분 안팎 (압축 프로그램)', () {
      expect(buildRoutine(goal: goalNames[0], freq: 0, interest: 0).days.single.minutes, inInclusiveRange(30, 45));
    });

    test('답하지 않으면 기본값, 날마다 순서대로 돈다', () {
      final p = buildRoutine(goal: goalNames[0]);
      expect(p.split, buildRoutine(goal: goalNames[0], freq: defaultFreq, interest: defaultInterest).split);
      final i = p.dayIndex(DateTime(2026, 11, 30, 23, 59));
      expect(p.dayIndex(DateTime(2026, 11, 30)), i);
      expect(p.dayIndex(DateTime(2026, 12, 1)), (i + 1) % 3);
      expect(p.dayIndex(DateTime(2025, 12, 31)), inInclusiveRange(0, 2));
    });
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => DateTime(2026, 11, 30, 12);
      s.goal = goalNames[0];
      s.freq = null;
      s.interest = null;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.goal = goalNames[0];
      s.freq = null;
      s.interest = null;
      s.clearChains();
    });

    Future<void> open(WidgetTester t, {double scale = 1}) async {
      t.view.physicalSize = const Size(390 * 3, 1600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const Scaffold(body: SingleChildScrollView(child: RoutineCard(loc: (pos: gangnamStation, real: false)))),
      ));
      await t.pump();
    }

    testWidgets('답이 없으면 기본값 안내, 설정을 바꾸면 루틴이 바뀌고 저장된다', (t) async {
      await open(t);
      expect(find.textContaining('아직 고르지 않은 답은 기본값'), findsOneWidget);
      expect(find.textContaining('3분할'), findsOneWidget);

      await t.tap(find.text('설정 바꾸기'));
      await t.pumpAndSettle();
      await t.tap(find.text('주 5회 이상'));
      await t.pump();
      await t.tap(find.text('홈트·맨몸'));
      await t.pump();
      await t.tap(find.text('완료'));
      await t.pumpAndSettle();
      expect((s.freq, s.interest), (2, 1));
      expect(find.text('맞춤 루틴 · 5분할'), findsOneWidget);
      expect(find.textContaining('기본값'), findsNothing);
      expect(find.text('헬스장 찾기 ›'), findsNothing); // 맨몸이면 헬스장이 필요 없다
    });

    testWidgets('다른 날을 고를 수 있고, 기구 운동이 되는 헬스장을 알려 준다', (t) async {
      s.freq = 1;
      s.interest = 0;
      await open(t);
      await t.tap(find.text('하체'));
      await t.pump();
      expect(find.text('레그 프레스'), findsOneWidget);
      expect(find.textContaining('기구 운동 1개가 모두 되는 곳: 스틸핏 강남점'), findsOneWidget);
    });

    testWidgets('글자 150%에서 넘치지 않고, 누르는 곳에 이름이 있다', (t) async {
      final handle = t.ensureSemantics();
      s.freq = 2;
      await open(t, scale: 1.5);
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await t.tap(find.text('설정 바꾸기'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('온보딩에서 고른 빈도·관심이 저장된다', (t) async {
      t.view.physicalSize = const Size(430 * 3, 1000 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: OnboardingOverlay())));
      await t.pump();
      for (final (pick, button) in [(null, '시작하기'), ('체지방 감량', '다음'), ('주 1–2회', '다음'), ('유산소·러닝', '짐비아 시작하기')]) {
        if (pick != null) await t.tap(find.text(pick));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text(button));
        await t.pump(const Duration(milliseconds: 300));
      }
      expect((s.goal, s.freq, s.interest), ('체지방 감량', 0, 2));
    });
  });
}
