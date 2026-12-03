// 눈바디 사진 (F-HOME-14) — 기기에만 저장
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/body.dart';
import 'package:fit_link/screens/home/body_section.dart';
import 'package:fit_link/services/body_photos.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

/// 1×1 PNG
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('사진 id 저장 · 바꾸기 · 지우기 · 복원', () {
    final store = MemoryStore();
    final s = AppState.fresh()..attachStore(store);
    expect(s.setBodyPhoto('2026-12-04', 'photo-1'), isNull);
    expect(s.setBodyPhoto('2026-12-04', 'photo-2'), 'photo-1'); // 같은 날 다시 찍으면 앞 사진을 지우도록
    expect(s.setBodyPhoto('2026-12-04', 'photo-2'), isNull);
    expect(s.setBodyPhoto('어제', 'photo-3'), isNull);
    expect(s.setBodyPhoto('2026-12-01', '../etc/passwd'), isNull); // 파일 이름으로 쓰이므로 형식 검사
    s.setBodyPhoto('2026-11-20', 'photo-4');
    expect(s.bodyPhotos, {'2026-12-04': 'photo-2', '2026-11-20': 'photo-4'});

    final b = AppState.fresh()..attachStore(MemoryStore(store.data));
    expect(b.bodyPhotos, {'2026-12-04': 'photo-2', '2026-11-20': 'photo-4'});
    expect(b.removeBodyPhoto('2026-11-20'), 'photo-4');
    expect(b.removeBodyPhoto('2026-11-20'), isNull);

    final j = AppState.fresh().toJson()..['bodyPhotos'] = {'2026-12-01': 'photo-9', '2026-12-02': 'x/y', 'bad': 'photo-1', '2026-12-03': 5};
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(j)))).bodyPhotos, {'2026-12-01': 'photo-9'});
    final old = AppState.fresh().toJson()..remove('bodyPhotos'); // 2.9.0 저장본
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(old)))).bodyPhotos, isEmpty);
  });

  group('홈 눈바디', () {
    final s = AppState.I;
    late MemoryBodyPhotoStore files;
    var picks = 0;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      files = MemoryBodyPhotoStore();
      bodyPhotoStore = files;
      clearBodyPhotoCache();
      picks = 0;
      s.now = () => DateTime(2026, 12, 4, 9);
      s.bodyPhotos.clear();
      s.bodyLog.clear();
    });
    tearDown(() {
      s.now = DateTime.now;
      s.bodyPhotos.clear();
      s.bodyLog.clear();
    });

    Future<void> pump(WidgetTester t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BodySection(pick: (_) async {
              picks++;
              return (bytes: Uint8List.fromList(_png), mediaType: 'image/png');
            }),
          ),
        ),
      ));
      await t.pump();
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('찍기 → 시작 사진 → 다시 찍기는 바꾸고 앞 파일 지움 → 크게 보기에서 지우기', (t) async {
      await pump(t);
      expect(find.text('시작 · 기록 없음'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.textContaining('이 휴대폰에만 저장'), findsOneWidget);

      await t.tap(find.text('📷 오늘 눈바디 찍기'));
      await settle(t);
      expect(picks, 1);
      expect(s.bodyPhotos.keys, ['2026-12-04']);
      expect(files.files.length, 1);
      expect(find.text('시작 · 12월 4일'), findsOneWidget);
      expect(find.text('최근 · 기록 없음'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('오늘 눈바디를 저장했어요'), findsOneWidget);

      final first = s.bodyPhotos['2026-12-04'];
      await t.tap(find.text('📷 오늘 사진 다시 찍기'));
      await settle(t);
      expect(s.bodyPhotos['2026-12-04'], isNot(first));
      expect(files.files.keys, [s.bodyPhotos['2026-12-04']]); // 앞 사진 파일은 지움

      s.saveBody('2026-12-04', const BodyRecord(72.3));
      await settle(t);
      await t.tap(find.bySemanticsLabel('12월 4일 눈바디 사진 크게 보기'));
      await t.pumpAndSettle();
      expect(find.text('12월 4일 눈바디 · 72.3kg'), findsOneWidget);
      await t.tap(find.text('이 사진 지우기'));
      await settle(t);
      expect(s.bodyPhotos, isEmpty);
      expect(files.files, isEmpty);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('사진 두 장이면 처음 · 최근 사진, 무게는 그 날 인바디 기록', (t) async {
      await saveBodyPhoto('photo-1', Uint8List.fromList(_png));
      await saveBodyPhoto('photo-2', Uint8List.fromList(_png));
      s.setBodyPhoto('2026-10-01', 'photo-1');
      s.setBodyPhoto('2026-12-01', 'photo-2');
      s.saveBody('2026-10-01', const BodyRecord(76.5));
      await pump(t);
      await settle(t);
      expect(find.text('시작 · 10월 1일'), findsOneWidget);
      expect(find.text('최근 · 12월 1일'), findsOneWidget);
      expect(find.text('76.5 kg'), findsOneWidget); // 시작 사진 날의 체중
      expect(find.text('— kg'), findsOneWidget); // 최근 사진 날은 기록 없음
      expect(find.byType(Image), findsNWidgets(2));
    });

    testWidgets('파일이 없어진 사진은 안내만', (t) async {
      s.setBodyPhoto('2026-12-01', 'photo-7');
      await pump(t);
      await settle(t);
      expect(find.text('사진을 찾지 못했어요'), findsOneWidget);
    });
  });
}
