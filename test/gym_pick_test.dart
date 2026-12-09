// 홈 "오늘 가볼만한 헬스장" 추천 (F-HOME-6): 영업 상태 해석 · 정렬 · 화면
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import 'package:fit_link/data/gym_pick.dart';
import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/screens/coach_screen.dart';
import 'package:fit_link/screens/home_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  DateTime at(int h, [int m = 0]) => DateTime(2026, 11, 30, h, m);

  group('영업 상태', () {
    test('여닫는 시각의 경계', () {
      const h = '06:00–23:00';
      expect(openStatus(h, at(5, 59)), OpenStatus.closed);
      expect(openStatus(h, at(6)), OpenStatus.open);
      expect(openStatus(h, at(21, 59)), OpenStatus.open);
      expect(openStatus(h, at(22)), OpenStatus.closingSoon);
      expect(openStatus(h, at(22, 59)), OpenStatus.closingSoon);
      expect(openStatus(h, at(23)), OpenStatus.closed);
    });

    test('24시간 · 24:00 마감 · 자정을 넘기는 영업', () {
      expect(openStatus('24시간', at(3)), OpenStatus.open);
      expect(openStatus('06:00–24:00', at(23, 30)), OpenStatus.closingSoon);
      expect(openStatus('06:00–24:00', at(0)), OpenStatus.closed);
      expect(openStatus('10:00–02:00', at(0, 30)), OpenStatus.open);
      expect(openStatus('10:00–02:00', at(1, 30)), OpenStatus.closingSoon);
      expect(openStatus('10:00–02:00', at(2)), OpenStatus.closed);
      expect(openStatus('06:00 ~ 23:00', at(12)), OpenStatus.open);
    });

    test('해석할 수 없으면 열렸다고도 닫혔다고도 하지 않는다', () {
      for (final h in ['', '문의', '평일 06:00–23:00', '25:00–26:00', '06:00–24:30', '06:00–06:00']) {
        expect(openStatus(h, at(12)), OpenStatus.unknown, reason: h);
      }
    });

    test('헬스장 데이터의 운영 시간은 모두 해석된다', () {
      for (final g in gyms) {
        expect(openStatus(g.hours, at(12)), isNot(OpenStatus.unknown), reason: g.name);
      }
    });
  });

  group('추천 순서', () {
    const here = LatLng(37.5, 127.0);
    Gym gym(String n, double lat, String hours) => Gym(n, 100, LatLng(lat, 127.0), rating: 4, hours: hours, perk: '', id: 'g-${n.hashCode.abs()}');
    final from = [gym('먼 24시간', 37.53, '24시간'), gym('가까운 주간', 37.501, '06:00–22:00'), gym('중간', 37.51, '24시간')];
    final gear = {'먼 24시간': ['hs-pl-pulldown', 'hs-pl-low-row'], '가까운 주간': ['hs-pl-pulldown'], '중간': <String>[]};
    List<String> names(GymSort s, DateTime t) => [for (final p in pickGyms(s, here: here, at: t, from: from, gear: gear)) p.gym.name];

    test('거리순 · 기구순', () {
      expect(names(GymSort.near, at(12)), ['가까운 주간', '중간', '먼 24시간']);
      expect(names(GymSort.gear, at(12)), ['먼 24시간', '가까운 주간', '중간']);
    });

    test('영업이 끝난 곳은 가까워도 뒤로 간다', () {
      expect(names(GymSort.near, at(23)), ['중간', '먼 24시간', '가까운 주간']);
      expect(names(GymSort.gear, at(23)), ['먼 24시간', '중간', '가까운 주간']);
    });
  });

  group('AI 코치 헬스장 답변', () {
    String advice(DateTime t, {bool real = false}) => visitAdvice(pickGyms(GymSort.near, here: gangnamStation, at: t), here: gangnamStation, real: real);

    test('지금 갈 수 있는 가장 가까운 곳과 운영 시간을 알려 준다', () {
      expect(advice(at(12)), '강남역 기준으로 지금 영업 중인 가장 가까운 곳은 스틸핏 강남점(290m · 도보 4분)이에요. 운영 시간은 06:00–24:00, 등록된 기구는 5종이에요.');
      expect(advice(at(12), real: true), startsWith('내 위치 기준으로'));
      expect(advice(at(23, 30)), contains('곧 마감하니'));
      expect(advice(at(3)), contains('코어짐24 역삼'));
    });

    test('모두 영업 종료이거나 갈 곳이 없을 때', () {
      final closed = [for (final p in pickGyms(GymSort.near, here: gangnamStation, at: at(3))) if (p.status == OpenStatus.closed) p];
      expect(visitAdvice(closed, here: gangnamStation, real: false), contains('모두 영업이 끝났어요'));
      expect(visitAdvice(const [], here: gangnamStation, real: false), contains('찾지 못했어요'));
    });

    test('답변에 인원·혼잡도를 말하지 않는다', () {
      for (final q in coachQ) {
        expect(q.answer, isNot(matches(RegExp(r'\d+명|한산|혼잡|1인당'))), reason: q.key);
      }
    });

    testWidgets('"지금 헬스장 가도 돼?"를 누르면 계산한 답이 나온다', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      AppState.I.now = () => at(12);
      addTearDown(() => AppState.I.now = DateTime.now);
      t.view.physicalSize = const Size(430 * 3, 1600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: CoachScreen(locate: () async => (pos: gangnamStation, real: false)))));
      await t.pump();
      final chip = find.text('지금 헬스장 가도 돼?');
      await t.ensureVisible(chip);
      await t.tap(chip);
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('스틸핏 강남점(290m'), findsOneWidget);
      expect(find.textContaining(visitAdviceSlot), findsNothing);
    });
  });

  group('홈 화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    tearDown(() {
      s.now = DateTime.now;
      s.clearChains();
    });

    Future<void> open(WidgetTester t, {LatLng pos = gangnamStation, bool real = false}) async {
      t.view.physicalSize = const Size(430 * 3, 2600 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: HomeScreen(locate: () async => (pos: pos, real: real)))));
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('인원 대신 영업 상태·거리·기구를 보여 준다', (t) async {
      s.now = () => at(12);
      await open(t);
      expect(find.text('강남역 기준'), findsOneWidget);
      expect(find.text('지금 영업 중 · 가장 가까워요'), findsOneWidget);
      expect(find.textContaining('밀집도'), findsNothing);
      expect(find.textContaining('1인당'), findsNothing);
      await t.tap(find.text('기구가 많은 곳'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('지금 영업 중 · 등록된 기구가 5종으로 많아요'), findsOneWidget);
    });

    testWidgets('위치를 허용했으면 내 위치에서 가까운 곳이 1위', (t) async {
      s.now = () => at(12);
      await open(t, pos: gymByName('아이언짐 삼성').pos, real: true);
      expect(find.text('내 위치 기준'), findsOneWidget);
      final pick = t.getTopLeft(find.text('PICK')).dy;
      expect((t.getTopLeft(find.text('아이언짐 삼성')).dy - pick).abs(), lessThan(20));
    });

    testWidgets('새벽에는 24시간 헬스장이 1위', (t) async {
      s.now = () => at(3);
      await open(t);
      final pick = t.getTopLeft(find.text('PICK')).dy;
      expect((t.getTopLeft(find.text('코어짐24 역삼')).dy - pick).abs(), lessThan(20));
      expect(find.text('영업 종료'), findsWidgets);
    });

    testWidgets('내 이용권을 고르면 그 체인 지점만', (t) async {
      s.now = () => at(12);
      s.toggleChain('스틸핏');
      await open(t);
      expect(find.text('내 이용권 · 스틸핏 지점만'), findsOneWidget);
      expect(find.text('스틸핏 역삼점'), findsOneWidget);
      expect(find.text('코어짐24 선릉'), findsNothing);
    });
  });
}
