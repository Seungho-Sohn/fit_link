// 위쪽 GYMFIND 머리말의 종(알림함)은 회원에게 오른쪽 끝에 보인다 (2.24.0 — 머리말 폭이 글자만큼이라 종이 글자 뒤에 숨던 문제)
import 'package:fit_link/main.dart';
import 'package:fit_link/services/inbox_service.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _ReadyInbox extends NoInbox {
  const _ReadyInbox();
  @override
  bool get ready => true;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('회원이면 종이 화면 오른쪽 끝에, GYMFIND 글자와 겹치지 않게', (t) async {
    t.view.physicalSize = const Size(412 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = AppState.I;
    s.finishOnboard(0);
    s.inbox = const _ReadyInbox();
    s.member = true;
    addTearDown(() {
      s.member = false;
      s.inbox = const NoInbox();
    });
    await t.pumpWidget(const FitLinkApp());
    await t.pump(const Duration(milliseconds: 500));
    final bell = find.byIcon(Icons.notifications_none);
    expect(bell, findsOneWidget);
    final b = t.getRect(bell);
    final word = t.getRect(find.text('GYMFIND').first);
    expect(b.left, greaterThan(412 - 60), reason: '종은 오른쪽 끝');
    expect(b.overlaps(word), isFalse);
    expect(t.hitTestOnBinding(b.center).path.any((e) => e.target is RenderObject), isTrue);
  });
}
