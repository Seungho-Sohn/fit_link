// 워치 연동 — Health Connect (F-HOME-19)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/watch.dart';
import 'package:fit_link/screens/home/watch_section.dart';
import 'package:fit_link/services/health_data.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

class _Fake implements HealthSource {
  HealthState st = HealthState.available;
  bool allow = true;
  int installs = 0, reads = 0;
  WatchToday? data;
  @override
  Future<HealthState> state() async => st;
  @override
  Future<void> install() async {
    installs++;
    st = HealthState.available;
  }

  @override
  Future<bool> connect() async => allow;
  @override
  Future<WatchToday> read(DateTime now) async {
    reads++;
    return data ?? WatchToday(syncedAt: now);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 4, 15, 30);

  test('오늘 운동 시간 · 운동 이름 · 빈 기록', () {
    final t = WatchToday(syncedAt: now, workouts: [
      WatchWorkout('RUNNING', DateTime(2026, 12, 4, 7), 32),
      WatchWorkout('WEIGHTLIFTING', DateTime(2026, 12, 4, 12), 45),
      WatchWorkout('WALKING', DateTime(2026, 12, 3, 19), 20),
    ]);
    expect(t.exerciseMinutes(now), 77);
    expect(t.empty, isFalse);
    expect(WatchToday(syncedAt: now).empty, isTrue);
    expect(workoutName('RUNNING_TREADMILL'), '러닝머신');
    expect(workoutName('SKIING'), '운동');
  });

  test('연결 여부 저장 · 예전 저장본은 꺼짐', () {
    final store = MemoryStore();
    final s = AppState.fresh()..attachStore(store);
    s.setHealthLinked(true);
    expect((AppState.fresh()..attachStore(MemoryStore(store.data))).healthLinked, isTrue);
    final old = AppState.fresh().toJson()..remove('healthLinked');
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(old)))).healthLinked, isFalse);
    expect(s.backupJson()['data'], containsPair('healthLinked', true));
  });

  group('홈 워치 섹션', () {
    final s = AppState.I;
    late _Fake fake;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      fake = _Fake();
      healthSource = fake;
      s.now = () => now;
      s.healthLinked = false;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.healthLinked = false;
    });

    Future<void> pump(WidgetTester t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: const Scaffold(body: SingleChildScrollView(child: WatchSection()))));
      await t.pump();
      await t.pump();
    }

    testWidgets('고정 숫자 없음 · 쓸 수 없는 기기 안내', (t) async {
      fake.st = HealthState.unsupported;
      await pump(t);
      expect(find.textContaining('이 기기에서는 워치 연동을 쓸 수 없어요'), findsOneWidget);
      for (final fakeValue in ['142', '384', '6,240', 'Zone 4 · 무산소', '⌚ Apple Watch']) {
        expect(find.textContaining(fakeValue), findsNothing, reason: fakeValue);
      }
    });

    testWidgets('설치 필요 → 설치 → 연결 → 오늘 기록', (t) async {
      fake.st = HealthState.needsInstall;
      fake.data = WatchToday(
        syncedAt: now,
        steps: 6240,
        heartRate: 72,
        heartAt: DateTime(2026, 12, 4, 15, 18),
        activeKcal: 384,
        workouts: [WatchWorkout('RUNNING', DateTime(2026, 12, 4, 7, 5), 32)],
      );
      await pump(t);
      await t.tap(find.text('Health Connect 설치하기'));
      await t.pump();
      await t.pump();
      expect(fake.installs, 1);
      expect(find.text('Health Connect 연결'), findsOneWidget);

      await t.tap(find.text('Health Connect 연결'));
      await t.pump();
      await t.pump();
      expect(s.healthLinked, isTrue);
      expect(find.text('6,240'), findsOneWidget);
      expect(find.text('72 bpm'), findsOneWidget);
      expect(find.text('12분 전'), findsOneWidget);
      expect(find.text('384 kcal'), findsOneWidget);
      expect(find.text('32 분'), findsOneWidget);
      expect(find.text('달리기'), findsOneWidget);
      expect(find.text('12/4 07:05 · 32분'), findsOneWidget);
      expect(find.text('워치 기록을 불러왔어요'), findsOneWidget);

      await t.tap(find.text('연결 해제'));
      await t.pump();
      expect(s.healthLinked, isFalse);
      expect(find.text('Health Connect 연결'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('이미 연결돼 있으면 바로 읽고, 기록이 없으면 동기화 안내 · 권한 거부는 연결 안 됨', (t) async {
      s.healthLinked = true;
      await pump(t);
      expect(fake.reads, 1);
      expect(find.text('—'), findsNWidgets(3));
      expect(find.textContaining('오늘 기록이 없어요'), findsOneWidget);

      s.healthLinked = false;
      fake.allow = false;
      await t.pumpWidget(const SizedBox()); // 섹션을 새로 만든다
      await pump(t);
      await t.tap(find.text('Health Connect 연결'));
      await t.pump();
      expect(s.healthLinked, isFalse);
      expect(find.textContaining('허용된 항목이 없어요'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
