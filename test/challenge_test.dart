// 홈 리워드 챌린지 (F-HOME-8 · 8.1) — 인증 = 운동 기록에 세트를 완료한 날
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/challenge.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/home_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const done = SetLog(50, 10, done: true);
  Map<String, Map<String, List<SetLog>>> logOn(Iterable<String> days, {bool isDone = true}) => {
        'lat-pulldown': {for (final d in days) d: [isDone ? done : const SetLog(50, 10)]},
      };

  group('진행 계산', () {
    test('기간 14일 안에 운동한 날만 센다 (같은 날 여러 종목은 하루)', () {
      final log = logOn(['2026-11-30', '2026-12-01', '2026-12-08', '2026-12-13', '2026-12-14'])
        ..['leg-press'] = {'2026-12-08': [done]};
      final c = challengeProgress('2026-12-01', log, DateTime(2026, 12, 8, 20));
      expect((c.end, c.done, c.daysLeft, c.todayDone, c.finished, c.over), ('2026-12-14', 2, 7, true, false, false));
      expect(ddayLabel(c.daysLeft), 'D-6');
      final last = challengeProgress('2026-12-01', log, DateTime(2026, 12, 14));
      expect((last.done, ddayLabel(last.daysLeft)), (4, 'D-DAY')); // 12-01 · 12-08 · 12-13 · 12-14
      final after = challengeProgress('2026-12-01', log, DateTime(2026, 12, 20));
      expect((after.over, after.daysLeft, after.done), (true, 0, 4));
    });

    test('완료하지 않은 세트는 인증이 아니다', () {
      final c = challengeProgress('2026-12-01', logOn(['2026-12-01'], isDone: false), DateTime(2026, 12, 1));
      expect((c.done, c.todayDone), (0, false));
    });

    test('8일 운동하면 완주 · 페이스는 오늘을 아직 안 했으면 어제까지로', () {
      final days = [for (var i = 1; i <= 8; i++) '2026-12-${i.toString().padLeft(2, '0')}'];
      expect(challengeProgress('2026-12-01', logOn(days), DateTime(2026, 12, 9)).finished, isTrue);
      expect(challengesWon(['2026-11-01', '2026-12-01'], logOn(days), DateTime(2026, 12, 9)), 1);
      // 4일째 아침, 3일 중 2일 운동 → 3일 × 8/14 = 1.7 이상이라 성공 페이스
      expect(challengeProgress('2026-12-01', logOn(['2026-12-01', '2026-12-02']), DateTime(2026, 12, 4, 8)).onPace, isTrue);
      expect(challengeProgress('2026-12-01', logOn(['2026-12-01']), DateTime(2026, 12, 5, 8)).onPace, isFalse);
    });
  });

  group('AppState', () {
    var clock = DateTime(2026, 12, 1, 9);
    AppState fresh([StateStore? store]) {
      final s = AppState.fresh()..now = (() => clock);
      if (store != null) s.attachStore(store);
      return s;
    }

    setUp(() => clock = DateTime(2026, 12, 1, 9));

    test('참가 · 진행 중에는 다시 참가 못 함 · 그만두기 · 완주 후 새로 참가', () {
      final s = fresh();
      expect(s.challenge, isNull);
      expect(s.joinChallenge(), isTrue);
      expect(s.joinChallenge(), isFalse);
      expect(s.challengeActive, isTrue);
      s.quitChallenge();
      expect(s.challenges, isEmpty);
      expect(s.challengeActive, isFalse);

      s.joinChallenge();
      for (var i = 1; i <= 8; i++) {
        s.saveSets('lat-pulldown', '2026-12-0$i', const [done]);
      }
      clock = DateTime(2026, 12, 9);
      expect((s.challenge!.finished, s.challengeActive, s.challengesDone), (true, false, 1));
      s.quitChallenge(); // 완주한 챌린지는 그만둘 수 없음
      expect(s.challengesDone, 1);
      expect(s.joinChallenge(), isTrue);
      expect((s.challenges.length, s.challengeActive), (2, true));
    });

    test('저장·복원 · 예전 저장본과 깨진 값', () {
      final store = MemoryStore();
      final a = fresh(store)..joinChallenge();
      final b = fresh(MemoryStore(store.data));
      expect(b.challenges, ['2026-12-01']);
      final old = fresh().toJson()..remove('challenges');
      expect(fresh(MemoryStore(jsonEncode(old))).challenges, isEmpty);
      final bad = a.toJson()..['challenges'] = ['2026-12-05', 'x', 3, '2026-11-01', '2026-12-05'];
      expect(fresh(MemoryStore(jsonEncode(bad))).challenges, ['2026-11-01', '2026-12-05']);
    });
  });

  group('홈 카드', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      s.now = () => DateTime(2026, 12, 3, 9);
      s.challenges.clear();
      s.workoutLog.clear();
    });
    tearDown(() => s.now = DateTime.now);

    Future<void> openHome(WidgetTester t) async {
      t.view.physicalSize = const Size(430 * 3, 1600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => HomeScreen(locate: () async => (pos: gangnamStation, real: false)))),
      ));
      await t.pump(const Duration(milliseconds: 300));
      await t.scrollUntilVisible(find.text(challengeName), 300, scrollable: find.byType(Scrollable).first);
    }

    testWidgets('참가 전 → 참가 → 운동 기록이 인증으로 잡힌다 (고정 순위·참가자 수 없음)', (t) async {
      await openHome(t);
      expect(find.text('참가 전'), findsOneWidget);
      expect(find.textContaining('위'), findsNothing); // "현재 12위" 같은 순위 없음
      expect(find.textContaining('1,284'), findsNothing);
      await Scrollable.ensureVisible(t.element(find.text('챌린지 참가하기 (무료)')), alignment: .5);
      await t.pump();
      await t.tap(find.text('챌린지 참가하기 (무료)'));
      await t.pump();
      expect(s.challenges, ['2026-12-03']);
      expect(find.text('D-13'), findsOneWidget);
      expect(find.text('오늘 운동 인증하기'), findsOneWidget);

      s.saveSets('lat-pulldown', '2026-12-03', const [done]);
      await t.pump();
      expect(find.text('✓ 오늘 운동 인증 완료'), findsOneWidget);
      expect(find.text('인증 1 / 8회 · 13% 달성'), findsOneWidget);
    });
  });
}
