import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/screens/gear_flow.dart';
import 'package:fit_link/services/ai_service.dart';
import 'package:fit_link/services/gear_recognizer.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/services/photo_picker.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('거리 표시', () {
    test('1km 미만은 m, 이상은 km, 도보 1시간 넘으면 도보 시간 생략', () {
      expect(distanceLabel(gangnamStation, gangnamStation), '0m · 도보 0분');

      final m = metersBetween(gangnamStation, gymByName('스틸핏 강남점').pos);
      expect(m, inInclusiveRange(200, 600)); // 목업 좌표가 강남역 근처인지
      expect(distanceLabel(gangnamStation, gymByName('스틸핏 강남점').pos), matches(RegExp(r'^\d+0m · 도보 \d+분$')));

      expect(distanceLabel(gangnamStation, gymByName('아이언짐 삼성').pos), matches(RegExp(r'^3\.\dkm · 도보 \d+분$')));
      expect(distanceLabel(gangnamStation, const LatLng(35.1796, 129.0756)), matches(RegExp(r'^3\d\d\.\dkm$'))); // 부산
    });
  });

  Future<PickedPhoto?> picked(BuildContext _) async => (bytes: _png, mediaType: 'image/png');

  Future<void> openFlow(WidgetTester t, Future<MyLocation> Function() locate) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: GearFlow(pick: picked, locate: locate, mapTiles: false))));
  }

  Future<void> tapText(WidgetTester t, String s, {Duration wait = const Duration(milliseconds: 400)}) async {
    await t.tap(find.text(s.toUpperCase()));
    await t.pump();
    await t.pump(wait);
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  testWidgets('AI 인식 — 데모 표시 없이 AI 후보, 횟수를 다 쓰면 안내 + 직접 찾기', (t) async {
    final ai = _GearAi();
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: GearFlow(recognizer: AiGearRecognizer(ai), pick: picked, locate: () async => (pos: gangnamStation, real: false), mapTiles: false))));
    await tapText(t, '사진으로 계속하기');
    await tapText(t, '분석 결과 보기');
    expect(find.text('이 기구가 맞나요?'), findsOneWidget);
    expect(find.text('데모 후보'), findsNothing);
    expect(find.textContaining('예시 후보'), findsNothing);
    expect(find.text('64%'), findsOneWidget);

    ai.fail = const AiException('ai-limit', '오늘 기구 사진 인식을(를) 모두 썼어요 (하루 10회).');
    await tapText(t, '다시 촬영하기');
    await tapText(t, '사진으로 계속하기');
    expect(find.textContaining('하루 10회'), findsOneWidget);
    expect(find.textContaining('직접 찾아 주세요'), findsOneWidget);
    await t.pump(const Duration(seconds: 5)); // 분석 화면 연출 끝내기
  });

  testWidgets('사진 → 분석(끝나야 진행) → 후보 확인 → 매칭·필터 → 지도 핀 → 확정', (t) async {
    var located = 0;
    await openFlow(t, () async {
      located++;
      return (pos: gangnamStation, real: true);
    });

    // 1 → 2: 고른 사진으로 분석. 분석이 끝나기 전에는 결과 버튼이 꺼져 있다
    await tapText(t, '사진으로 계속하기');
    expect(find.text('분석 중…'), findsOneWidget);
    await t.tap(find.text('분석 중…'));
    await t.pump();
    expect(find.text('이 기구가 맞나요?'), findsNothing);
    await t.pump(const Duration(seconds: 4));

    // 3: 데모 후보 확인 — 첫 후보가 기본 선택, 다른 후보를 고르면 요약이 바뀐다
    await tapText(t, '분석 결과 보기');
    expect(find.text('이 기구가 맞나요?'), findsOneWidget);
    expect(find.text('데모 후보'), findsOneWidget);
    expect(rich('동일 모델 3곳.'), findsOneWidget); // Hammer Strength 프론트 풀다운 (스틸핏 2곳 · 머슬팩토리)
    await t.tap(find.text('뉴텍 · PLATE'));
    await t.pump();
    expect(rich('동일 모델 1곳.'), findsOneWidget);
    await t.tap(find.text('HAMMER STRENGTH · PLATE-LOADED'));
    await t.pump();

    // 4: 매칭 — 실제 거리, 일치 정도, 필터
    await tapText(t, '이 기구가 있는 헬스장 찾기');
    expect(located, 1);
    expect(find.text('같은 기구가 있는 헬스장 3곳'), findsOneWidget);
    final steelDist = distanceLabel(gangnamStation, gymByName('스틸핏 강남점').pos);
    expect(find.text('$steelDist · 4.8'), findsOneWidget);
    expect(find.text('같은 브랜드 · Hammer Strength 랫 풀다운'), findsNWidgets(2)); // 코어짐24 역삼 · 선릉
    expect(find.text('바디스퀘어 논현'), findsOneWidget);

    await t.tap(find.text('동일 모델만'));
    await t.pump();
    expect(find.text('스틸핏 강남점'), findsOneWidget);
    expect(find.text('머슬팩토리 선릉'), findsOneWidget);
    expect(find.text('코어짐24 역삼'), findsNothing);

    await t.tap(find.text('24시간').first);
    await t.pump();
    expect(find.text('코어짐24 역삼'), findsOneWidget);
    expect(find.text('스틸핏 강남점'), findsNothing);

    // 5: 지도 핀으로 선택 변경
    await tapText(t, '지도에서 보기');
    expect(find.text('내 위치'), findsOneWidget);
    await t.tap(find.text('바디스퀘어 · 60'));
    await t.pump();
    expect(find.text('바디스퀘어 논현'), findsOneWidget); // 하단 카드

    // 6: 확정 — 대체 기구 문구와 을/를
    await tapText(t, '이 헬스장 선택');
    expect(rich('같은 종류의 Life Fitness 랫 풀다운을 보유 중이며'), findsOneWidget);
    expect(find.text('06:00–23:00'), findsOneWidget);
    expect(located, 1); // 위치는 한 번만 조회
  });

  testWidgets('사진 없이 직접 찾기 → 종류·모델 선택 → 매칭', (t) async {
    await openFlow(t, () async => (pos: gangnamStation, real: false));
    await tapText(t, '사진 없이 직접 찾기');
    expect(find.text('어떤 기구를 찾으세요?'), findsOneWidget);
    expect(find.text('기구를 골라 주세요'.toUpperCase()), findsOneWidget); // 고르기 전에는 진행 불가

    await t.tap(find.text('레그 프레스').first); // 종류 칩
    await t.pump();
    await t.tap(find.text('MATRIX · AURA'));
    await t.pump();
    await tapText(t, '이 기구가 있는 헬스장 찾기');
    expect(find.text('같은 기구가 있는 헬스장 1곳'), findsOneWidget); // 바디스퀘어 논현만 Matrix 보유
    expect(find.textContaining('강남역 기준'), findsOneWidget);
  });

  testWidgets('확정 화면에서 "없어요"라고 하면 그 헬스장이 매칭에서 빠진다', (t) async {
    addTearDown(AppState.I.gearReports.clear);
    await openFlow(t, () async => (pos: gangnamStation, real: false));
    await tapText(t, '사진 없이 직접 찾기');
    await t.tap(find.text('레그 프레스').first);
    await t.pump();
    await t.tap(find.text('MATRIX · AURA'));
    await t.pump();
    await tapText(t, '이 기구가 있는 헬스장 찾기');
    await tapText(t, '바디스퀘어 논현'); // 목록에서 선택 → 지도
    await tapText(t, '이 헬스장 선택');
    expect(find.text('이 기구가 실제로 있나요?'), findsOneWidget);
    expect(find.text('등록 정보'), findsOneWidget); // 정보 출처

    await t.tap(find.textContaining('없어요'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(AppState.I.gearReport('바디스퀘어 논현', 'matrix-leg-press'), isFalse);
    expect(find.textContaining('비슷한 기구가 있는 헬스장'), findsOneWidget); // 동일 모델 0곳 → 대체 기구 목록
    expect(find.text('바디스퀘어 논현'), findsNothing);
  });

  testWidgets('오늘 할 운동으로 찾기: 전부 되는 헬스장이 가까운 순으로, 못 하는 운동 표시 (F-SIG-7)', (t) async {
    await openFlow(t, () async => (pos: gangnamStation, real: true));
    await t.tap(find.text('오늘 할 운동으로 찾기'));
    await t.pump();
    expect(find.text('오늘 할 운동을 고르세요'), findsOneWidget);
    expect(find.text('운동을 골라 주세요'.toUpperCase()), findsOneWidget); // 고르기 전에는 진행 불가

    for (final e in ['랫풀다운', '시티드 로우', '머신 체스트 프레스', '레그 프레스']) {
      await t.tap(find.text(e));
      await t.pump();
    }
    await tapText(t, '운동 4개가 되는 헬스장 찾기');
    expect(find.text('오늘 루틴이 전부 되는 헬스장 4곳'), findsOneWidget);
    // 전부 되는 곳 중 가장 가까운 곳이 먼저 선택된다 (강남역 기준 스틸핏 강남점)
    expect(find.text('스틸핏 강남점 길찾기'), findsOneWidget);
    // 목록(지도 아래)에서 다른 헬스장을 고르면 길찾기 대상이 바뀐다
    final list = find.byType(Scrollable).first;
    final body = find.text('바디스퀘어 논현');
    await t.scrollUntilVisible(body, 200, scrollable: list);
    await t.tap(body);
    await t.pump();
    expect(find.text('바디스퀘어 논현 길찾기'), findsOneWidget);
    // 일부만 되는 헬스장은 아래에, 못 하는 운동과 함께
    final muscle = find.text('기구 없음 · 머신 체스트 프레스'); // 머슬팩토리 선릉
    await t.scrollUntilVisible(muscle, 200, scrollable: list);
    expect(muscle, findsOneWidget);

    // 운동 다시 고르기 → 선택이 남아 있다
    await t.tap(find.text('← 운동 다시 고르기'));
    await t.pump();
    expect(find.text('운동 4개가 되는 헬스장 찾기'.toUpperCase()), findsOneWidget);
  });

  testWidgets('내 이용권: 고른 체인 지점만 찾고, 전체 보기로 되돌린다 (F-SIG-8)', (t) async {
    addTearDown(AppState.I.myChains.clear);
    await openFlow(t, () async => (pos: gangnamStation, real: false));
    expect(find.textContaining('모든 헬스장에서 찾아요'), findsOneWidget);
    await t.ensureVisible(find.text('스틸핏'));
    await t.tap(find.text('스틸핏'));
    await t.pump();
    expect(AppState.I.myChains, {'스틸핏'});
    expect(find.text('스틸핏 지점에서만 찾아요.'), findsOneWidget);

    // 기구로 찾기: Matrix 레그 프레스(바디스퀘어 논현만 보유) → 스틸핏 지점의 대체 기구만
    await tapText(t, '사진 없이 직접 찾기');
    await t.tap(find.text('레그 프레스').first);
    await t.pump();
    await t.tap(find.text('MATRIX · AURA'));
    await t.pump();
    await tapText(t, '이 기구가 있는 헬스장 찾기');
    expect(find.text('비슷한 기구가 있는 헬스장 2곳'), findsOneWidget);
    expect(find.text('내 이용권 · 스틸핏 지점만'), findsOneWidget);
    expect(find.text('바디스퀘어 논현'), findsNothing);
    expect(find.text('스틸핏 역삼점'), findsOneWidget);

    await t.tap(find.text('전체 보기 ›'));
    await t.pump();
    expect(AppState.I.myChains, isEmpty);
    expect(find.text('같은 기구가 있는 헬스장 1곳'), findsOneWidget);
    expect(find.text('바디스퀘어 논현'), findsOneWidget);
  });
}

/// 화면에 실제로 그릴 수 있는 1×1 PNG
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class _GearAi implements AiService {
  AiException? fail;
  @override
  bool get ready => true;
  @override
  Future<CoachReply> coach(String question, Map<String, Object> context) => throw UnimplementedError();
  @override
  Future<InbodyRead> inbody(Uint8List jpgOrPng, String mediaType) => throw UnimplementedError();
  @override
  Future<GearRead> gear(Uint8List jpgOrPng, String mediaType) async {
    if (fail != null) throw fail!;
    return (candidates: [(id: 'hs-sel-pulldown', confidence: .64)], remaining: 9);
  }
}
