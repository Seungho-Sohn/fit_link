// 내 기록 백업 파일 (서버 없이 기기 변경 대비)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/body.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/my_screen.dart';
import 'package:fit_link/services/backup.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 4, 9);

  tearDown(customLogExercises.clear);

  AppState filled() {
    final s = AppState.fresh()..now = (() => now);
    s.attachStore(MemoryStore());
    s.saveSets('lat-pulldown', '2026-12-01', [SetLog(50, 10, done: true), const SetLog(55, 8)]);
    s.saveSets('treadmill', '2026-12-03', [SetLog(5, 30, done: true)]);
    s.saveBody('2026-12-02', const BodyRecord(72.3, fatPct: 14.2));
    s.addCustomExercise('케이블 크런치', '복근', bodyweight: true);
    s.setBodyPhoto('2026-12-02', 'photo-1');
    s.gearReports['강남 스틸핏|g1'] = false;
    return s;
  }

  test('백업: 이 기기 전용 항목은 빼고, 요약과 함께 다른 기기에서 그대로 복원', () {
    final a = filled();
    final file = jsonEncode(a.backupJson());
    expect(a.backupFileName(), 'gymvia-backup-2026-12-04.json');
    final data = (jsonDecode(file) as Map)['data'] as Map;
    expect(data.keys, isNot(contains('bodyPhotos')));
    expect(data.keys, isNot(contains('gearReports')));
    expect(data.keys, isNot(contains('uploadedLocal')));

    customLogExercises.clear();
    final b = AppState.fresh()..now = (() => now);
    b.attachStore(MemoryStore());
    b.setBodyPhoto('2026-11-30', 'photo-9'); // 새 휴대폰에서 찍은 사진은 그대로
    final r = b.readBackup(file);
    expect(r.error, isNull);
    expect(r.summary, '2026.12.04 백업 · 운동한 날 2일 · 인바디 1회 · 물 기록 0일 · 식단 기록 0일 · 직접 만든 종목 1개 · 내 글 0개');
    expect(b.importBackup(r.data!), isTrue);
    expect(b.workoutLog['lat-pulldown']!['2026-12-01']!.length, 2);
    expect(b.bodyLog['2026-12-02']!.fatPct, 14.2);
    expect(customLogExercises.single.name, '케이블 크런치');
    expect(b.logExercise, a.logExercise);
    expect(b.bodyPhotos, {'2026-11-30': 'photo-9'});
    expect(b.gearReports, isEmpty);
  });

  test('잘못된 파일은 거절하고 지금 기록을 바꾸지 않음', () {
    final s = filled();
    for (final text in ['', 'hello', '[]', '{"kind":"other","data":{}}', '{"kind":"gymvia-backup"}']) {
      expect(s.readBackup(text).error, '짐비아 백업 파일이 아니에요', reason: text);
    }
    final future = jsonEncode({'kind': 'gymvia-backup', 'data': {'schema': 99}});
    expect(s.readBackup(future).error, contains('업데이트'));

    final broken = (s.backupJson()['data'] as Map<String, Object?>)..['onboarded'] = 'yes';
    final before = jsonEncode(s.toJson());
    expect(s.importBackup(jsonDecode(jsonEncode(broken)) as Map<String, dynamic>), isFalse);
    expect(jsonEncode(s.toJson()), before);
  });

  group('마이 화면', () {
    final s = AppState.I;
    String? shared;
    String? picked;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => now;
      s.workoutLog.clear();
      s.bodyLog.clear();
      shared = null;
      saveBackup = (name, json) async {
        shared = '$name\n$json';
        return true;
      };
      openBackup = () async => picked;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.workoutLog.clear();
      s.bodyLog.clear();
    });

    Future<void> open(WidgetTester t) async {
      t.view.physicalSize = const Size(390 * 3, 2000 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: const Scaffold(body: MyScreen())));
      await t.pump();
    }

    testWidgets('백업하기 → 파일 공유, 불러오기 → 요약 확인 후 바꿈', (t) async {
      s.saveSets('lat-pulldown', '2026-12-01', [SetLog(50, 10, done: true)]);
      await open(t);
      await t.tap(find.text('내 기록 백업하기'));
      await t.pump();
      expect(shared, startsWith('gymvia-backup-2026-12-04.json\n'));

      picked = shared!.split('\n').last;
      s.workoutLog.clear();
      await t.tap(find.text('백업 불러오기'));
      await t.pumpAndSettle();
      expect(find.textContaining('운동한 날 1일'), findsOneWidget);
      await t.tap(find.text('불러오기'));
      await t.pump();
      expect(s.workoutLog['lat-pulldown']!['2026-12-01']!.single.done, isTrue);
      expect(find.text('백업을 불러왔어요'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('백업이 아닌 파일은 안내만', (t) async {
      picked = '{"hello": 1}';
      await open(t);
      await t.tap(find.text('백업 불러오기'));
      await t.pump();
      expect(find.text('짐비아 백업 파일이 아니에요'), findsOneWidget);
      expect(find.text('불러오기'), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
