// 아래에서 올라오는 창의 마지막 버튼이 안드로이드 버튼 줄(3버튼 탐색)에 가려지지 않는다 (2.24.0)
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('시트 맨 아래 버튼이 버튼 줄 위에 있다', (t) async {
    t.view.physicalSize = const Size(412 * 3, 860 * 3);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 24 * 3, bottom: 48 * 3); // 상태 표시줄 · 3버튼 탐색 줄
    t.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: 48 * 3);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      scaffoldMessengerKey: AppState.I.messengerKey,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showGoldSheet<void>(
                context,
                title: '로그아웃',
                body: (_, _) => const Text('안내'),
                foot: (_, _) => Column(children: [
                  GoldButton('로그아웃', upper: false, onTap: () {}),
                  GoldButton('취소', ghost: true, upper: false, onTap: () {}),
                ]),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('열기'));
    await t.pumpAndSettle();
    final cancel = t.getRect(find.text('취소'));
    expect(cancel.bottom, lessThanOrEqualTo(860 - 48), reason: '취소 버튼이 버튼 줄 밑으로 들어가면 안 됨');
  });
}
