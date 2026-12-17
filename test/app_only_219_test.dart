// 2.19.0 — 앱만으로 채운 기능: 주간 리포트(F-COACH-3), 실시간 코칭 요약(F-COACH-4.1), 프로그램 진행률(F-HOME-18),
// 관심 운동별 헬스 소식(F-APP-1.3), 커뮤니티 챌린지·그룹 저장(F-COMM-2·3, F-APP-2), 견적 담기·필수 항목 검사(F-B2B-1.1·3.1)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/b2b_form.dart';
import 'package:fit_link/data/comm_challenge.dart';
import 'package:fit_link/data/meals.dart';
import 'package:fit_link/data/news.dart';
import 'package:fit_link/data/program_progress.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/weekly_report.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/b2b_screen.dart';
import 'package:fit_link/screens/coach_screen.dart';
import 'package:fit_link/screens/community_screen.dart';
import 'package:fit_link/screens/home/programs_section.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const done = SetLog(50, 10, done: true);

  group('주간 리포트 (F-COACH-3)', () {
    // 2026-12-17은 목요일 → 이번 주 = 12-14(월) ~ 12-17
    final now = DateTime(2026, 12, 17, 20);

    test('이번 주 운동일·볼륨·지난주 대비·신기록·유산소·부족한 부위', () {
      final log = <String, Map<String, List<SetLog>>>{
        'lat-pulldown': {
          '2026-12-08': const [SetLog(50, 10, done: true)], // 지난주 화요일 (같은 요일까지 비교 대상)
          '2026-12-14': const [SetLog(55, 10, done: true), SetLog(55, 8, done: true)], // 신기록
          '2026-12-16': const [SetLog(50, 10, done: true), SetLog(60, 5)], // 안 끝낸 세트는 안 셈
        },
        'leg-press': {'2026-12-16': const [SetLog(100, 10, done: true)]}, // 처음 한 종목 → 신기록 아님
        'running': {'2026-12-15': const [SetLog(5, 30, done: true)]}, // 유산소 30분 5km
      };
      final r = weeklyReport(log, now, target: 3);
      expect((r.days, r.target, r.sets), (3, 3, 5));
      expect(r.volume, 550 + 440 + 500 + 1000);
      expect(r.change!.round(), 398); // 2490 / 500 − 1
      expect(r.prs, ['랫풀다운']);
      expect((r.cardio.minutes, r.cardio.km), (30, 5.0));
      final text = weeklyReportText(r, bodyweight: false);
      expect(text, contains('목표(주 3회)를 채웠어요'));
      expect(text, contains('398% 늘었어요'));
      expect(text, contains('랫풀다운에서 지난 기록을 넘겼어요'));
      expect(text, contains('유산소는 30분 · 5km'));
      expect(text, contains('가장 적어요'));
    });

    test('기록이 없으면 안내만 · 목표는 온보딩 빈도 또는 프로그램', () {
      final r = weeklyReport(const {}, now, target: weeklyTargetDays(null));
      expect((r.days, r.target, r.change, r.prs.length), (0, 3, null, 0));
      expect(weeklyReportText(r, bodyweight: false), contains('아직 운동 기록이 없어요'));
      expect([weeklyTargetDays(0), weeklyTargetDays(1), weeklyTargetDays(2)], [2, 3, 5]);
      final s = AppState.fresh()..freq = 2;
      expect(s.weeklyTarget, 5);
      s.applyProgram('upper-lower');
      expect(s.weeklyTarget, 4);
    });

    testWidgets('코치 화면의 리포트는 고정 숫자가 아니라 내 기록', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final s = AppState.I
        ..now = (() => now)
        ..workoutLog.clear()
        ..workoutLog['lat-pulldown'] = {'2026-12-15': const [done, done]};
      addTearDown(() {
        s.now = DateTime.now;
        s.workoutLog.clear();
      });
      t.view.physicalSize = const Size(430 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: CoachScreen(locate: () async => (pos: gangnamStation, real: false)))));
      await t.tap(find.text('📊 주간 리포트'));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('12월 14일 – 12월 17일'), findsOneWidget);
      expect(find.textContaining('1,000'), findsOneWidget); // 50kg × 10 × 2세트
      expect(find.textContaining('42,800'), findsNothing); // 예전 고정값
      expect(find.textContaining('185kg'), findsNothing);
    });
  });

  test('실시간 코칭 요약 시간 (F-COACH-4.1)', () {
    expect(liveDuration(const Duration(seconds: 40)), '40초');
    expect(liveDuration(const Duration(minutes: 12)), '12분');
    expect(liveDuration(const Duration(minutes: 12, seconds: 5)), '12분 5초');
  });

  group('프로그램 진행률 (F-HOME-18)', () {
    final p = programById('beginner-3')!; // 주 3회 · 8주
    Map<String, Map<String, List<SetLog>>> on(List<String> days) => {'lat-pulldown': {for (final d in days) d: const [done]}};

    test('시작한 날부터 7일씩, 주마다 주당 횟수까지만 센다', () {
      // 1주차 12-01~12-07에 4일(3일만 셈), 2주차 12-08~ 에 1일
      final log = on(['2026-11-30', '2026-12-01', '2026-12-02', '2026-12-03', '2026-12-05', '2026-12-09']);
      final r = programProgress(p, '2026-12-01', log, DateTime(2026, 12, 10));
      expect((r.week, r.weekDays, r.perWeek, r.doneDays, r.targetDays), (2, 1, 3, 4, 24));
      expect(programRatio(r), closeTo(4 / 24, 1e-9));
    });

    test('기간이 끝나면 기간 안의 주만 · 상시 프로그램은 목표 없음', () {
      final days = [for (var i = 0; i < 70; i++) dayKey(DateTime(2026, 10, 1 + i))];
      final r = programProgress(p, '2026-10-01', on(days), DateTime(2026, 12, 20));
      expect((r.doneDays, programRatio(r)), (24, 1.0));
      final ppl = programProgress(programById('ppl')!, '2026-12-01', on(['2026-12-01']), DateTime(2026, 12, 2));
      expect((ppl.targetDays, programRatio(ppl), ppl.doneDays), (null, null, 1));
    });

    testWidgets('적용 중 카드에 진행률 · 글자 150%에서도 넘치지 않는다', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final s = AppState.I
        ..now = (() => DateTime(2026, 12, 10))
        ..workoutLog.clear();
      s.applyProgram('beginner-3');
      s.programStart = '2026-12-01';
      s.workoutLog['lat-pulldown'] = {'2026-12-01': const [done], '2026-12-09': const [done]};
      addTearDown(() {
        s.clearProgram();
        s.now = DateTime.now;
        s.workoutLog.clear();
      });
      t.view.physicalSize = const Size(390 * 3, 900 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: const Scaffold(body: SingleChildScrollView(child: ProgramsSection())),
        ),
      ));
      expect(find.text('적용 중 · 2주차'), findsOneWidget);
      expect(find.textContaining('이번 주 1/3회'), findsOneWidget);
      expect(find.textContaining('진행률 8% · 2/24일'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    test('AppState.programStatus', () {
      final s = AppState.fresh()..now = () => DateTime(2026, 12, 3);
      expect(s.programStatus, isNull);
      s.applyProgram('beginner-3');
      s.workoutLog['lat-pulldown'] = {'2026-12-03': const [done]};
      expect((s.programStatus!.week, s.programStatus!.weekDays), (1, 1));
    });
  });

  group('관심 운동별 헬스 소식 (F-APP-1.3)', () {
    test('관심 운동에 맞는 기사(공통 기사 포함)만 돈다', () {
      final now = DateTime(2026, 12, 17);
      for (final i in [0, 1, 2]) {
        final mine = newsItems.where((n) => n.interests.isEmpty || n.interests.contains(i)).toList();
        expect(mine.length, greaterThanOrEqualTo(7), reason: '관심 운동 $i 기사가 일주일 분량은 있어야 함');
        for (var d = 0; d < 14; d++) {
          final n = newsFor(DateTime(now.year, now.month, now.day + d), interest: i);
          expect(mine, contains(n.today));
          expect(mine, containsAll(n.past.map((p) => p.item)));
        }
      }
      // 유산소 관심이면 크레아틴(웨이트 전용) 기사는 나오지 않는다
      final cardio = {for (var d = 0; d < 30; d++) newsFor(DateTime(2026, 12, 1 + d), interest: 2).today.id};
      expect(cardio, isNot(contains('news-07')));
      expect(cardio, contains('news-10'));
      // 답하지 않았으면 전체
      expect({for (var d = 0; d < 14; d++) newsFor(DateTime(2026, 12, 1 + d)).today.id}.length, 14);
    });
  });

  group('커뮤니티 챌린지·그룹 (F-COMM-2·3)', () {
    final squat = commChallengeById('squat-30')!, morning = commChallengeById('morning-7')!;
    final protein = commChallengeById('protein-14')!, water = commChallengeById('water-14')!;
    CommRecords rec({Map<String, Map<String, List<SetLog>>> w = const {}, Map<String, List<Meal>> meals = const {}, Map<String, int> water = const {}, Set<String> morning = const {}}) =>
        (workouts: w, meals: meals, water: water, morning: morning, proteinGoal: 120, waterGoal: 8);

    test('내 기록으로 인증 — 스쿼트 세트·단백질 목표·물 8잔·아침 직접 인증', () {
      final r = rec(
        w: {
          'barbell-squat': {'2026-12-01': const [done], '2026-12-02': const [SetLog(60, 5)]},
          'bw-squat': {'2026-12-03': const [SetLog(0, 20, done: true)]},
          'lat-pulldown': {'2026-12-02': const [done]},
        },
        meals: {
          '2026-12-01': const [Meal('meal-1', '점심', '닭가슴살', 600, protein: 80), Meal('meal-2', '저녁', '연어', 500, protein: 45)],
          '2026-12-02': const [Meal('meal-3', '점심', '샐러드', 300, protein: 20)],
        },
        water: {'2026-12-01': 8, '2026-12-02': 7},
        morning: {'2026-12-02'},
      );
      final now = DateTime(2026, 12, 3, 20);
      final sq = commProgress(squat, '2026-12-01', r, now);
      expect((sq.done, sq.todayDone, sq.daysLeft, sq.finished, sq.over), (2, true, 28, false, false));
      expect(commProgress(protein, '2026-12-01', r, now).done, 1);
      expect(commProgress(water, '2026-12-01', r, now).done, 1);
      expect(commProgress(morning, '2026-12-01', r, now).done, 1);
      final after = commProgress(morning, '2026-12-01', r, DateTime(2026, 12, 10));
      expect((after.over, after.daysLeft), (true, 0));
    });

    test('참여·그만두기·아침 인증(9시 전, 하루 한 번)·그룹 — 저장되고 다시 켜도 남는다', () {
      var clock = DateTime(2026, 12, 3, 7);
      final store = MemoryStore();
      final a = AppState.fresh()
        ..now = (() => clock)
        ..attachStore(store);
      a.joinComm(morning);
      a.joinComm(squat);
      a.quitComm(squat);
      expect(a.checkMorning(), isTrue);
      expect(a.checkMorning(), isFalse); // 같은 날 두 번
      clock = DateTime(2026, 12, 4, 10);
      expect(a.checkMorning(), isFalse); // 9시 이후
      a.toggleGroup('3대 500 클럽');
      final b = AppState.fresh()
        ..now = (() => clock)
        ..attachStore(MemoryStore(store.data));
      expect(b.commJoined, {'morning-7': '2026-12-03'});
      expect(b.morningChecks, {'2026-12-03'});
      expect(b.groupsJoined, {'3대 500 클럽'});
      expect(b.commStatus(morning)!.done, 1);
      // 예전 저장본(키 없음)과 모르는 값
      final old = b.toJson()
        ..remove('commChallenges')
        ..remove('morningChecks')
        ..remove('groups');
      final c = AppState.fresh()..attachStore(MemoryStore(jsonEncode(old)));
      expect((c.commJoined.length, c.morningChecks.length, c.groupsJoined.length), (0, 0, 0));
      final bad = b.toJson()
        ..['commChallenges'] = {'nope': '2026-12-01', 'water-14': 'x', 'squat-30': '2026-12-02'}
        ..['groups'] = ['없는 그룹', 3, '러닝 크루 강남'];
      final d = AppState.fresh()..attachStore(MemoryStore(jsonEncode(bad)));
      expect(d.commJoined, {'squat-30': '2026-12-02'});
      expect(d.groupsJoined, {'러닝 크루 강남'});
    });

    testWidgets('화면 — 참여하면 진행률이 생기고, 고정 참가자 수·상금은 없다', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final s = AppState.I
        ..now = (() => DateTime(2026, 12, 3, 20))
        ..commJoined.clear()
        ..groupsJoined.clear()
        ..workoutLog.clear();
      addTearDown(() {
        s.now = DateTime.now;
        s.commJoined.clear();
        s.groupsJoined.clear();
        s.workoutLog.clear();
      });
      t.view.physicalSize = const Size(430 * 3, 2400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => CommunityScreen()))));
      await t.tap(find.text('챌린지'));
      await t.pump();
      expect(find.textContaining('참여중'), findsNothing);
      expect(find.textContaining('상금'), findsNothing);
      expect(find.textContaining('3,204'), findsNothing);
      await t.tap(find.text('챌린지 참여하기').first);
      await t.pump();
      expect(s.commJoined, {'squat-30': '2026-12-03'});
      expect(find.text('0 / 30일 인증'), findsOneWidget);
      s.saveSets('barbell-squat', '2026-12-03', const [done]);
      await t.pump();
      expect(find.text('1 / 30일 인증'), findsOneWidget);
      expect(find.text('✓ 오늘 자동 인증됨'), findsOneWidget);

      await t.tap(find.text('그룹'));
      await t.pump();
      expect(find.text('참여중'), findsNothing); // 처음부터 참여 중인 그룹은 없다
      await t.tap(find.text('참여').first);
      await t.pump();
      expect(s.groupsJoined, {'강남 아침 헬스 모임'});
      expect(find.text('멤버 129명'), findsOneWidget);
    });
  });

  group('견적 담기·필수 항목 검사 (F-B2B-1.1·3.1)', () {
    test('사업자등록번호 검증 숫자 · 연락처', () {
      expect(bizNoValid('123-45-67891'), isTrue);
      expect(bizNoValid('1234567891'), isTrue);
      expect(bizNoValid('123-45-67890'), isFalse); // 검증 숫자가 다름
      expect(bizNoValid('123-45-6789'), isFalse);
      expect(bizNoValid('abc-de-fghij'), isFalse);
      expect(hasPhone('홍길동 · 010-1234-5678'), isTrue);
      expect(hasPhone('홍길동 02 123 4567'), isTrue);
      expect(hasPhone('홍길동'), isFalse);
      expect(quoteErrors((name: '', bizNo: '1', contact: '홍길동')).keys, ['name', 'bizNo', 'contact']);
      expect(quoteErrors((name: '스틸핏', bizNo: '123-45-67891', contact: '홍길동 010-1234-5678')), isEmpty);
    });

    testWidgets('담은 기구가 요청서에 들어가고, 빈칸이면 접수되지 않는다', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final s = AppState.I..goB2B(B2BPage.home);
      addTearDown(() => s.goB2B(B2BPage.home));
      t.view.physicalSize = const Size(430 * 3, 3000 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: const Scaffold(body: B2BScreen())));
      await t.tap(find.text('견적담기').first);
      await t.pump();
      expect(find.text('담김 ✓'), findsOneWidget);
      expect(find.text('🧾 담은 기구 1종 견적 요청하기'), findsOneWidget);
      await t.tap(find.text('🧾 담은 기구 1종 견적 요청하기'));
      await t.pump();
      expect(s.b2bPage, B2BPage.quote);
      expect(find.text('견적 담은 기구 (1종)'), findsOneWidget);

      await t.tap(find.text('견적·상담 신청하기'));
      await t.pump();
      expect(s.b2bPage, B2BPage.quote); // 빈칸이면 그대로
      expect(find.text('상호명을 적어 주세요'), findsOneWidget);

      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), '스틸핏 강남점');
      await t.enterText(fields.at(1), '123-45-67890');
      await t.enterText(fields.at(2), '홍길동 010-1234-5678');
      await t.pump();
      await t.tap(find.text('견적·상담 신청하기'));
      await t.pump();
      expect(s.b2bPage, B2BPage.quote);
      expect(find.textContaining('사업자등록번호 10자리를 확인'), findsWidgets);
      await t.enterText(fields.at(1), '123-45-67891');
      await t.pump();
      await t.tap(find.text('견적·상담 신청하기'));
      await t.pump();
      expect(s.b2bPage, B2BPage.quoteDone);
    });
  });
}
