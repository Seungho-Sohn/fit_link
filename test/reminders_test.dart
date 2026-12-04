// 운동·물 알림 (F-HOME-9) — 기기 안 예약 알림
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/reminders.dart';
import 'package:fit_link/screens/home/reminder_card.dart';
import 'package:fit_link/services/notifications.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

class _FakeScheduler implements ReminderScheduler {
  bool allow = true;
  int asked = 0;
  final applied = <ReminderSettings>[];
  @override
  bool get supported => true;
  @override
  Future<bool> requestPermission() async {
    asked++;
    return allow;
  }

  @override
  Future<void> apply(ReminderSettings s) async => applied.add(s);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final thu = DateTime(2026, 12, 3, 20, 30); // 목요일 저녁

  test('요일 · 시간 표시와 예약 목록', () {
    expect(defaultReminderDays(0), {2, 5});
    expect(defaultReminderDays(null), {1, 3, 5});
    expect(defaultReminderDays(2), {1, 2, 3, 4, 5});
    expect(daysLabel({5, 1, 3}), '월·수·금');
    expect(daysLabel({1, 2, 3, 4, 5}), '평일');
    expect(daysLabel({1, 2, 3, 4, 5, 6, 7}), '매일');
    expect(timeLabel(7, 5), '07:05');

    const off = ReminderSettings();
    expect(off.any, isFalse);
    expect(reminderSlots(off), isEmpty);
    expect(nextReminder(off, thu), isNull);

    const s = ReminderSettings(workout: true, days: {1, 3, 5}, hour: 19, minute: 0, water: true);
    final slots = reminderSlots(s);
    expect([for (final x in slots) x.id], [101, 103, 105, 200, 201, 202, 203]);
    expect(slots.first.weekday, 1);
    expect(slots.last.weekday, isNull);

    // 목 20:30 → 운동은 금 19:00, 물은 금 10:00 → 다음은 물
    final next = nextReminder(s, thu)!;
    expect(next.at, DateTime(2026, 12, 4, 10));
    expect(next.slot.weekday, isNull);
    expect(whenLabel(next.at, thu), '내일 10:00');
    expect(nextTime(slots.first, thu), DateTime(2026, 12, 7, 19)); // 다음 월요일
    expect(whenLabel(DateTime(2026, 12, 7, 19), thu), '월 19:00');
    expect(nextTime(slots[2], DateTime(2026, 12, 4, 18, 59)), DateTime(2026, 12, 4, 19)); // 같은 날 아직 전
  });

  test('저장 · 복원, 예전 저장본·깨진 값은 꺼짐', () {
    final store = MemoryStore();
    final s = AppState.fresh()..attachStore(store);
    const r = ReminderSettings(workout: true, days: {2, 4}, hour: 6, minute: 30, water: false);
    s.setReminders(r);
    expect((AppState.fresh()..attachStore(MemoryStore(store.data))).reminders, r);

    final old = AppState.fresh().toJson()..remove('reminders');
    expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(old)))).reminders.any, isFalse);
    for (final bad in [
      {'workout': true, 'days': [8], 'hour': 19, 'minute': 0, 'water': false},
      {'workout': true, 'days': [1], 'hour': 24, 'minute': 0, 'water': false},
      {'workout': 'yes', 'days': [1], 'hour': 19, 'minute': 0, 'water': false},
    ]) {
      final j = AppState.fresh().toJson()..['reminders'] = bad;
      expect((AppState.fresh()..attachStore(MemoryStore(jsonEncode(j)))).reminders.any, isFalse, reason: '$bad');
    }
  });

  group('홈 리마인더 카드', () {
    final s = AppState.I;
    late _FakeScheduler fake;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      fake = _FakeScheduler();
      reminderScheduler = fake;
      s.now = () => thu;
      s.reminders = const ReminderSettings();
      s.freq = 1;
    });
    tearDown(() {
      s.now = DateTime.now;
      s.reminders = const ReminderSettings();
      s.freq = null;
    });

    Future<void> pump(WidgetTester t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(scaffoldMessengerKey: s.messengerKey, home: const Scaffold(body: ReminderCard())));
      await t.pump();
    }

    testWidgets('켜기 → 요일 기본값 → 권한 → 예약 → 카드에 다음 알림', (t) async {
      await pump(t);
      expect(find.textContaining('알림이 꺼져 있어요'), findsOneWidget);
      expect(find.text('🔕'), findsOneWidget);

      await t.tap(find.text('알림 켜기 ›'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch).first); // 운동 알림
      await t.pump();
      for (final d in ['월', '수', '금']) {
        expect(t.widget<Semantics>(find.ancestor(of: find.text(d), matching: find.byType(Semantics)).first).properties.selected, isTrue, reason: d);
      }
      await t.tap(find.text('화')); // 화요일 추가
      await t.pump();
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();
      expect(fake.asked, 1);
      expect(fake.applied.single, const ReminderSettings(workout: true, days: {1, 2, 3, 5}, hour: 19, minute: 0));
      expect(s.reminders.workout, isTrue);
      expect(find.textContaining('월·화·수·금 19:00 운동 알림이 켜져 있어요'), findsOneWidget);
      expect(find.textContaining('다음: 내일 19:00 운동 알림'), findsOneWidget);
      expect(find.text('알림 저장했어요 · 다음 내일 19:00'), findsNothing);
      expect(find.text('알림을 저장했어요 · 다음 내일 19:00'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('권한 거부 · 요일 없음은 저장하지 않음', (t) async {
      fake.allow = false;
      await pump(t);
      await t.tap(find.text('알림 켜기 ›'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch).last); // 물 알림
      await t.pump();
      await t.tap(find.text('저장'));
      await t.pump();
      expect(find.textContaining('알림 권한이 꺼져 있어요'), findsOneWidget);
      expect(fake.applied, isEmpty);
      expect(s.reminders.any, isFalse);

      await t.tap(find.byType(Switch).first); // 운동 알림
      await t.pump();
      for (final d in ['월', '수', '금']) {
        await t.tap(find.text(d));
      }
      await t.pump();
      await t.tap(find.text('저장'));
      await t.pump();
      expect(find.text('운동 알림을 받을 요일을 하나 이상 골라 주세요'), findsOneWidget);
      expect(fake.asked, 1);
    });

    testWidgets('끄기도 저장 (권한은 묻지 않음, 예약 모두 지움)', (t) async {
      s.reminders = const ReminderSettings(water: true);
      await pump(t);
      expect(find.textContaining('물 하루 4번 알림이 켜져 있어요'), findsOneWidget);
      await t.tap(find.text('알림 바꾸기 ›'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch).last);
      await t.pump();
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();
      expect(fake.asked, 0);
      expect(fake.applied.single.any, isFalse);
      expect(find.text('알림을 껐어요'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
