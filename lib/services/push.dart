// 푸시 받기 (D-037) — 전달에만 FCM(Firebase)을 쓴다. 기록·데이터는 Firebase에 두지 않는다.
// Firebase 설정값(firebase_options.dart)이 비어 있거나 Android가 아니면 NoPush (앱 안 알림함만).
import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'firebase_options.dart';

/// 받은 푸시 (앱이 열려 있을 때 · 눌러서 열었을 때)
typedef PushTap = ({int? id, String target, String title});

abstract class PushChannel {
  bool get supported;
  /// 알림 표시 권한 (Android 13+는 처음 한 번 묻는다)
  Future<bool> requestPermission();
  Future<String?> token();
  Future<void> deleteToken();
  Stream<String> get tokenRefresh;
  /// 앱이 열려 있을 때 받은 푸시
  Stream<PushTap> get received;
  /// 푸시를 눌러 앱을 열었을 때 (꺼진 상태에서 연 것도 한 번)
  Stream<PushTap> get opened;
}

class NoPush implements PushChannel {
  const NoPush();
  @override
  bool get supported => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Future<void> deleteToken() async {}
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
  @override
  Stream<PushTap> get received => const Stream.empty();
  @override
  Stream<PushTap> get opened => const Stream.empty();
}

PushTap _tap(RemoteMessage m) =>
    (id: int.tryParse(m.data['id']?.toString() ?? ''), target: m.data['target']?.toString() ?? '', title: m.notification?.title ?? '');

/// 서버가 보내는 알림 채널 (server/src/fcm.ts의 channel_id와 같게)
const pushChannelId = 'gymvia_push';

class FcmPush implements PushChannel {
  final _opened = StreamController<PushTap>.broadcast();
  FcmPush._();

  /// Firebase 연결 — 설정이 없거나 실패하면 NoPush
  static Future<PushChannel> init() async {
    final options = firebaseOptions;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || options == null) return const NoPush();
    try {
      await Firebase.initializeApp(options: options);
      // 백그라운드 푸시는 시스템이 이 채널로 띄운다 (AndroidManifest의 default_notification_channel_id)
      await FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(pushChannelId, '짐파인드 소식', description: 'PT 예약 결과, 운영자 신청 결과, 내 글의 댓글을 알려요', importance: Importance.high));
      final p = FcmPush._();
      FirebaseMessaging.onMessageOpenedApp.listen((m) => p._opened.add(_tap(m)));
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) scheduleMicrotask(() => p._opened.add(_tap(first)));
      return p;
    } catch (e) {
      debugPrint('푸시를 켜지 못했어요: $e');
      return const NoPush();
    }
  }

  @override
  bool get supported => true;

  @override
  Future<bool> requestPermission() async {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
  }

  // 등록 토큰 방식 — firebase_messaging 17은 FID(register)를 권하지만 따로 켜야 하고 서버 보내기가 아직 확인되지 않아 토큰을 그대로 쓴다
  @override
  // ignore: deprecated_member_use
  Future<String?> token() => FirebaseMessaging.instance.getToken();

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;

  @override
  Stream<PushTap> get received => FirebaseMessaging.onMessage.map(_tap);

  @override
  Stream<PushTap> get opened => _opened.stream;
}

/// 지금 쓰는 푸시 (main에서 FcmPush.init, 테스트에서 바꿔 끼움)
PushChannel pushChannel = const NoPush();
