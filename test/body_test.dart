// 인바디 직접 입력 (F-INB-1)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/body.dart';
import 'package:fit_link/screens/home/body_section.dart';
import 'package:fit_link/screens/inbody_screen.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 3, 10);

  test('입력 검사: 체중 필수, 범위, 골격근 < 체중, 소수 첫째 자리', () {
    expect(parseBody('', '30', '15').error, '체중을 숫자로 적어 주세요');
    expect(parseBody('abc', '', '').error, '체중을 숫자로 적어 주세요');
    expect(parseBody('70', 'x', '').error, '숫자만 적어 주세요');
    expect(parseBody('19', '', '').error, contains('20~300kg'));
    expect(parseBody('70', '71', '').error, '골격근량은 체중보다 작아야 해요');
    expect(parseBody('70', '', '80').error, contains('2~70%'));
    final r = parseBody(' 72.34 ', '34,6', '').record!;
    expect((r.weight, r.muscle, r.fatPct), (72.3, 34.6, null));
    expect(r.fatMass, isNull);
    expect(r.bmr, isNull);
    final f = parseBody('80', '', '20').record!;
    expect(f.fatMass, 16);
    expect(f.bmr, (370 + 21.6 * 64).round()); // Katch-McArdle
  });

  test('변화 표시와 코치 답', () {
    expect(changeLabel(-4.2, unit: 'kg'), '▼ 4.2kg');
    expect(changeLabel(1.8), '▲ 1.8');
    expect(changeLabel(0), '변화 없음');
    expect(bodyChange(76.5, 72.3), -4.2);
    expect(bodyChange(null, 72.3), isNull);
    expect(dayLabel('2026-12-03'), '12월 3일');

    expect(proteinAdvice(null), contains('1kg당'));
    expect(proteinAdvice(const BodyRecord(72.3)), startsWith('체중 72.3kg 기준 근성장엔 하루 약 116~145g'));

    expect(bodyAdvice(const {}), contains('아직 인바디 기록이 없어요'));
    expect(bodyAdvice({'2026-12-03': const BodyRecord(70)}), contains('기록이 하나라'));
    final grow = bodyAdvice({
      '2026-09-01': const BodyRecord(76.5, muscle: 32.8, fatPct: 17.3),
      '2026-12-03': const BodyRecord(72.3, muscle: 34.6, fatPct: 14.2),
    });
    expect(grow, contains('9월 1일부터 체중 ▼ 4.2kg, 골격근 ▲ 1.8kg, 체지방률 ▼ 3.1%p'));
    expect(grow, contains('근육은 늘고 체지방은 줄었어요'));
    expect(bodyAdvice({'2026-09-01': const BodyRecord(70, muscle: 33), '2026-12-03': const BodyRecord(70, muscle: 32)}), contains('골격근이 줄었어요'));
  });

  test('저장 · 같은 날 덮어쓰기 · 미래 거절 · 지우기 · 복원', () {
    final store = MemoryStore();
    final s = AppState.fresh()..now = (() => now);
    s.attachStore(store);
    expect(s.saveBody('2026-12-03', const BodyRecord(72.3, muscle: 34.6)), isTrue);
    expect(s.saveBody('2026-12-03', const BodyRecord(72.0, fatPct: 14)), isTrue);
    expect(s.saveBody('2026-12-04', const BodyRecord(72)), isFalse); // 미래
    expect(s.saveBody('2026-12-01', const BodyRecord(500)), isFalse); // 범위 밖
    s.saveBody('2026-11-01', const BodyRecord(75));
    expect(s.bodyLog.length, 2);
    expect(s.latestBody!.weight, 72.0);
    expect(s.latestBody!.muscle, isNull);

    final b = AppState.fresh()..attachStore(MemoryStore(store.data));
    expect(b.bodyLog.keys.toSet(), {'2026-11-01', '2026-12-03'});
    expect(b.bodyLog['2026-12-03']!.fatPct, 14);
    b.removeBody('2026-11-01');
    expect(b.bodyLog.length, 1);
  });

  test('복원: 2.8.0 저장본(body 없음)은 빈 기록, 깨진 항목은 버림', () {
    final j = AppState.fresh().toJson();
    expect(AppState.fresh()..attachStore(MemoryStore(jsonEncode(j))), isA<AppState>());
    j['body'] = {
      '2026-12-01': {'w': 70.5, 'm': 33, 'f': 15},
      '2026-12-02': {'w': 'x'},
      '2026-12-03': {'w': 70, 'm': 80}, // 골격근 > 체중
      'yesterday': {'w': 70},
      '2026-12-04': {'w': 10},
    };
    final s = AppState.fresh()..attachStore(MemoryStore(jsonEncode(j)));
    expect(s.bodyLog.keys, ['2026-12-01']);
    expect(s.bodyLog['2026-12-01']!.muscle, 33);
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => now;
      s.bodyLog.clear();
    });
    tearDown(() {
      s.now = DateTime.now;
      s.bodyLog.clear();
    });

    Future<void> pump(WidgetTester t, Widget Function() w) async {
      t.view.physicalSize = const Size(390 * 3, 1600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => w())),
      ));
      await t.pump();
    }

    testWidgets('인바디: 빈 상태 → 입력(체중 필수) → 저장 → 고치기', (t) async {
      await pump(t, () => InbodyScreen(key: UniqueKey()));
      expect(find.textContaining('아직 기록이 없어요', findRichText: true), findsOneWidget);
      expect(find.text('82'), findsNothing); // 고정 점수 없음

      await t.tap(find.text('＋ 측정값 입력'));
      await t.pumpAndSettle();
      await t.tap(find.text('저장'));
      await t.pump();
      expect(find.text('체중을 숫자로 적어 주세요'), findsOneWidget);

      await t.enterText(find.byType(TextField).at(0), '72.3');
      await t.enterText(find.byType(TextField).at(2), '14.2');
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();
      expect(s.bodyLog['2026-12-03']!.fatPct, 14.2);
      expect(find.text('첫 기록이에요 — 다음 기록부터 변화가 보여요'), findsOneWidget);
      expect(find.text('72.3kg · 체지방 14.2%'), findsOneWidget);
      expect(find.text('기초대사량 (추정)'), findsOneWidget);

      s.saveBody('2026-09-01', const BodyRecord(76.5, fatPct: 17.3));
      await t.pump();
      expect(find.text('▼ 4.2kg'), findsWidgets);
      expect(find.text('▼ 3.1%p'), findsWidgets);

      await t.tap(find.text('72.3kg · 체지방 14.2%'));
      await t.pumpAndSettle();
      expect(find.text('12월 3일 기록'), findsOneWidget);
      await t.tap(find.text('이 날 기록 지우기'));
      await t.pumpAndSettle();
      expect(s.bodyLog.keys, ['2026-09-01']);
    });

    testWidgets('홈 눈바디: 고정 숫자 대신 처음 · 최근 기록', (t) async {
      await pump(t, () => SingleChildScrollView(child: BodySection(key: UniqueKey())));
      expect(find.text('72.3'), findsNothing);
      expect(find.text('시작 · 기록 없음'), findsOneWidget);
      expect(find.text('기록 없음'), findsNWidgets(3));

      s.saveBody('2026-09-01', const BodyRecord(76.5, muscle: 32.8, fatPct: 17.3));
      s.saveBody('2026-12-03', const BodyRecord(72.3, muscle: 34.6, fatPct: 14.2));
      await t.pump();
      expect(find.text('시작 · 9월 1일'), findsOneWidget);
      expect(find.text('최근 · 12월 3일'), findsOneWidget);
      expect(find.text('▼ 4.2'), findsOneWidget);
      expect(find.text('▼ 3.1%p'), findsOneWidget);
      expect(find.text('▲ 1.8'), findsOneWidget);
    });

    testWidgets('글자 150%에서도 넘치지 않는다', (t) async {
      s.saveBody('2026-09-01', const BodyRecord(76.5, muscle: 32.8, fatPct: 17.3));
      s.saveBody('2026-12-03', const BodyRecord(172.3, muscle: 34.6, fatPct: 44.2));
      t.view.physicalSize = const Size(320 * 3, 1600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
        home: const Scaffold(body: InbodyScreen()),
      ));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });
}
