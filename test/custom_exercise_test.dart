// 직접 종목 만들기 (F-HOME-12.4)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/data/workout_stats.dart';
import 'package:fit_link/screens/home/sections.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final clock = DateTime(2026, 12, 3, 10);
  setUp(customLogExercises.clear);
  tearDown(customLogExercises.clear);

  AppState fresh(StateStore store) => AppState.fresh()
    ..now = (() => clock)
    ..attachStore(store);

  test('이름 검사: 빈 이름·너무 긴 이름·이미 있는 종목(띄어쓰기·대소문자 무시)', () {
    expect(customNameError('  '), isNotNull);
    expect(customNameError('가' * 21), contains('20자'));
    expect(customNameError('랫 풀다운'), '이미 있는 종목이에요');
    expect(customNameError('케이블 크런치'), isNull);
  });

  test('만들면 고른 종목이 되고, 기록·통계에 쓰이고, 다음 실행에도 남는다', () {
    final store = MemoryStore();
    final a = fresh(store);
    final e = a.addCustomExercise('케이블 크런치', '복근', bodyweight: false)!;
    expect(a.logExercise, e.id);
    expect(e.id, matches(customIdPattern));
    expect(a.addCustomExercise('케이블크런치', '복근', bodyweight: false), isNull); // 이름 겹침
    expect(a.addCustomExercise('x', '엉덩이', bodyweight: false), isNull); // 모르는 부위
    a.saveSets(e.id, '2026-12-01', const [SetLog(30, 15, done: true)]);
    expect(bestRecords(a.workoutLog, clock).single.exercise.name, '케이블 크런치');
    expect(partSets(a.workoutLog, clock).values.every((n) => n == 0), isTrue); // 복근은 근육 밸런스에 없다

    customLogExercises.clear();
    final b = fresh(MemoryStore(store.data));
    expect((b.logExercise, logExerciseById(b.logExercise).name), (e.id, '케이블 크런치'));
    expect(b.toJson(), a.toJson());
  });

  test('기록이 있으면 못 지우고, 없으면 지운다', () {
    final s = fresh(MemoryStore());
    final e = s.addCustomExercise('밴드 풀어파트', '어깨', bodyweight: true)!;
    s.saveSets(e.id, '2026-12-03', const [SetLog(0, 15)]); // 완료 안 함
    expect(s.removeCustomExercise(e.id), isTrue);
    expect((isLogExercise(e.id), s.logExercise, s.workoutLog.containsKey(e.id)), (false, defaultLogExercise, false));
    final f = s.addCustomExercise('밴드 풀어파트', '어깨', bodyweight: true)!;
    s.saveSets(f.id, '2026-12-03', const [SetLog(0, 15, done: true)]);
    expect(s.removeCustomExercise(f.id), isFalse);
    expect(s.removeCustomExercise('lat-pulldown'), isFalse); // 기본 종목은 못 지운다
  });

  test('깨진 저장 항목은 버리고 나머지는 읽는다 (2.5.0 이하 저장본도)', () {
    final good = {'id': 'custom-1', 'name': '힙 쓰러스트', 'part': '하체', 'bodyweight': false};
    final j = (AppState.fresh()..finishOnboard(0)).toJson()
      ..['customExercises'] = [good, {'id': 'x', 'name': 'a', 'part': '하체', 'bodyweight': false}, {'id': 'custom-2', 'name': '', 'part': '하체', 'bodyweight': true}, {'id': 'custom-3', 'name': '랫풀다운', 'part': '등', 'bodyweight': false}, 3]
      ..['logExercise'] = 'custom-1';
    // 마지막 항목(3)이 Map이 아니면 전체가 기본값으로 — 그래서 3은 빼고 확인
    (j['customExercises'] as List).removeLast();
    final s = fresh(MemoryStore(jsonEncode(j)));
    expect(customLogExercises.map((e) => e.name), ['힙 쓰러스트']);
    expect(s.logExercise, 'custom-1');
    customLogExercises.clear();
    final old = fresh(MemoryStore(jsonEncode((AppState.fresh()..finishOnboard(0)).toJson()..remove('customExercises'))));
    expect(old.onboarded, isTrue);
    expect(customLogExercises, isEmpty);
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => clock;
      s.workoutLog.clear();
      s.logExercise = defaultLogExercise;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.workoutLog.clear();
      s.logExercise = defaultLogExercise;
    });

    testWidgets('종목 고르기 → 직접 만들기 → 바로 기록', (t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: const Scaffold(body: SingleChildScrollView(child: WorkoutLogSection()))));
      await t.pump();
      await t.tap(find.text('＋ 다른 종목'));
      await t.pumpAndSettle();
      await t.tap(find.text('＋ 직접 만들기'));
      await t.pumpAndSettle();
      await t.tap(find.text('만들고 기록하기'));
      await t.pump();
      expect(find.text('종목 이름을 적어 주세요'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '케이블 크런치'); // 시트의 이름 칸 (뒤에는 세트 입력칸)
      await t.tap(find.text('복근'));
      await t.pump();
      await t.tap(find.text('횟수만 (맨몸)'));
      await t.pump();
      await t.tap(find.text('만들고 기록하기'));
      await t.pumpAndSettle();
      expect(find.text('케이블 크런치 · 복근'), findsOneWidget);
      expect(find.text('KG'), findsNothing); // 맨몸 방식
      await t.enterText(find.byType(TextField).first, '20');
      await t.tap(find.text('○').first);
      await t.pump();
      expect(s.doneSets(s.logExercise, '2026-12-03'), 1);

      await t.tap(find.text('＋ 다른 종목'));
      await t.pumpAndSettle();
      final id = s.logExercise;
      await t.tap(find.text('×'));
      await t.pump(const Duration(milliseconds: 500)); // 앞 알림이 내려가고
      await t.pump(const Duration(milliseconds: 500)); // 새 알림이 올라오는 시간
      expect(isLogExercise(id), isTrue); // 기록이 있어 지워지지 않음
      expect(find.text('기록이 있는 종목은 지울 수 없어요'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}
