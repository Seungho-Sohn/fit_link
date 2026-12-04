// 운동·물 알림 예약 (flutter_local_notifications). 휴대폰 안에서만 예약하고 서버를 쓰지 않는다.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/reminders.dart';

abstract class ReminderScheduler {
  /// 이 기기에서 알림을 예약할 수 있는지 (웹·데스크톱은 false)
  bool get supported;

  /// 알림 표시 권한 (Android 13+ 처음 한 번 묻는다). 허용됐으면 true.
  Future<bool> requestPermission();

  /// 예약을 모두 지우고 [s]대로 다시 건다.
  Future<void> apply(ReminderSettings s);
}

/// 알림을 쓰지 않는 곳(웹·테스트)
class NoReminders implements ReminderScheduler {
  @override
  bool get supported => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> apply(ReminderSettings s) async {}
}

class LocalReminders implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_gymvia'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
      )
      .then((_) {});

  @override
  bool get supported => true;

  @override
  Future<bool> requestPermission() async {
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', '운동·물 알림', channelDescription: '정한 요일·시간에 운동과 물 마시기를 알려요', icon: 'ic_stat_gymvia'),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<void> apply(ReminderSettings s) async {
    await _init();
    await _plugin.cancelAll();
    final now = DateTime.now();
    for (final slot in reminderSlots(s)) {
      // 기기 시간대 대신 UTC 시각으로 예약 — 한국처럼 서머타임이 없는 곳에서는 같은 시각에 울린다
      final at = nextTime(slot, now).toUtc();
      await _plugin.zonedSchedule(
        id: slot.id,
        title: slot.title,
        body: slot.body,
        scheduledDate: tz.TZDateTime.utc(at.year, at.month, at.day, at.hour, at.minute),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, // 정확한 알람 권한 없이 몇 분 안팎
        matchDateTimeComponents: slot.weekday == null ? DateTimeComponents.time : DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }
}

/// 지금 쓰는 예약기 (테스트에서 바꿔 끼움)
ReminderScheduler reminderScheduler =
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) ? LocalReminders() : NoReminders();
