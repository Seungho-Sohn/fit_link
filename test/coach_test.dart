// AI 코치: AI를 쓸 수 없을 때(서버 연결 전·실패) 직접 입력한 질문도 추천 질문과 같은 답을 한다. AI 답은 ai_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/coach_match.dart';
import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/screens/coach_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  test('추천 질문은 띄어쓰기·문장부호가 달라도 같은 질문으로 본다', () {
    for (final q in coachQ) {
      expect(coachMatch(q.question), q.key);
      expect(coachMatch('  ${q.question.replaceAll(' ', '').replaceAll('?', '')}!! '), q.key);
    }
  });

  test('핵심 단어로 찾는다', () {
    const cases = {
      '헬스장 어디 가?': 'gym',
      '지금 문 연 곳 있어?': 'gym',
      '근처 헬스장 추천해줘': 'gym',
      '지금 영업하는 헬스장': 'gym',
      '오늘은 무슨 운동 하지': 'today',
      '하체가 부족한데': 'legs',
      '단백질 몇 g 먹어야 해': 'protein',
      '1rm 늘리고 싶어': 'pr',
      '주간 리포트 보여줘': coachReportKey,
    };
    cases.forEach((text, key) => expect(coachMatch(text), key, reason: text));
  });

  test('모르는 질문에 엉뚱한 답을 하지 않는다', () {
    for (final text in ['', '???', '안녕', '헬스장 가격 알려줘', '어깨가 아파', '단백질 쉐이크 브랜드', '오늘 날씨']) {
      expect(coachMatch(text), isNull, reason: text);
    }
  });

  group('화면', () {
    final s = AppState.I;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    tearDown(() => s.now = DateTime.now);

    Future<void> open(WidgetTester t) async {
      s.now = () => DateTime(2026, 11, 30, 12);
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: CoachScreen(locate: () async => (pos: gangnamStation, real: false)))));
      await t.pump();
    }

    Future<void> type(WidgetTester t, String text) async {
      await t.enterText(find.byType(TextField), text);
      await t.tap(find.bySemanticsLabel('질문 보내기'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
    }

    // 실제 글꼴에서는 폭 380에서도 다 보인다. 테스트 글꼴은 글자가 더 넓어 화면 좌표 대신 순서로 확인한다.
    testWidgets('헬스장 질문이 추천 질문 중 맨 앞에 있다', (t) async {
      await open(t);
      final gym = t.getRect(find.text('지금 헬스장 가도 돼?'));
      for (final q in coachQ.where((q) => q.key != 'gym')) {
        expect(gym.left, lessThan(t.getRect(find.text(q.question)).left), reason: q.key);
      }
    });

    testWidgets('직접 입력해도 헬스장을 안내하고, 쓴 글이 그대로 남는다', (t) async {
      await open(t);
      await type(t, '지금 헬스장 가도 돼');
      expect(find.text('지금 헬스장 가도 돼'), findsOneWidget);
      expect(find.textContaining('스틸핏 강남점(290m'), findsOneWidget);
      expect(find.textContaining('추천 질문을 눌러 보세요'), findsNothing);
    });

    testWidgets('AI 없이 모르는 질문에는 추천 질문 안내', (t) async {
      await open(t);
      await type(t, '어깨가 아파');
      expect(find.textContaining('추천 질문을 눌러 보세요'), findsOneWidget);
    });
  });
}
