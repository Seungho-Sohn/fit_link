// 2.20.1 — 홈 바로가기가 해당 화면으로 바로 간다 (F-HOME-5):
// "오늘 할 운동으로" → 헬스장 찾기의 운동 고르기(F-SIG-7), "챌린지" → 홈 리워드 챌린지 카드(F-HOME-8)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/screens/gear_flow.dart';
import 'package:fit_link/screens/home_screen.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';

void main() {
  final s = AppState.I;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() {
    s.gearRoutineNext = false;
    s.go(AppPage.home);
  });

  Future<void> phone(WidgetTester t, Widget body) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: Scaffold(body: body)));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<MyLocation> here() async => (pos: gangnamStation, real: false);

  testWidgets('"오늘 할 운동으로" → 헬스장 찾기가 운동 고르기부터 열리고, 다음 방문은 사진 단계부터', (t) async {
    await phone(t, HomeScreen(locate: here));
    await t.tap(find.text('오늘 할 운동으로'));
    await t.pump();
    expect(s.page, AppPage.gear);
    expect(s.gearRoutineNext, isTrue);

    await phone(t, GearFlow(key: UniqueKey(), locate: here, mapTiles: false));
    expect(find.text('오늘 할 운동을 고르세요'), findsOneWidget);
    expect(s.gearRoutineNext, isFalse);

    await phone(t, GearFlow(key: UniqueKey(), locate: here, mapTiles: false)); // 탭으로 다시 들어온 경우
    expect(find.text('오늘 할 운동을 고르세요'), findsNothing);
    expect(find.text('사진 없이 직접 찾기'), findsOneWidget);
  });

  testWidgets('"챌린지" → 홈에 머문 채 리워드 챌린지 카드까지 내려간다', (t) async {
    s.go(AppPage.home);
    await phone(t, HomeScreen(locate: here));
    expect(find.text('챌린지 참가하기 (무료)').hitTestable(), findsNothing); // 처음엔 화면 밖
    await t.tap(find.text('챌린지').first);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50)); // 홈에는 계속 도는 애니메이션이 있어 pumpAndSettle 대신
    }
    expect(s.page, AppPage.home);
    expect(find.text('챌린지 참가하기 (무료)').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
