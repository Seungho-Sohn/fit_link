// 카카오 로그인 (N5, D-030) — 앱이 카카오에서 ID 토큰(OpenID Connect)을 받아 우리 서버에 보낸다.
// Android는 [SdkKakaoAuth](카카오 SDK), 웹·테스트·SDK 준비 실패는 [NoKakaoAuth] ("준비 중").
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

abstract class KakaoAuth {
  /// 이 기기에서 카카오 로그인을 쓸 수 있는지
  bool get available;

  /// 카카오 로그인 → ID 토큰. 사용자가 취소하면 null.
  Future<({String idToken, String? nonce})?> login();

  /// 카카오 쪽 로그아웃 (실패해도 우리 로그아웃은 진행)
  Future<void> logout();
}

class NoKakaoAuth implements KakaoAuth {
  const NoKakaoAuth();
  @override
  bool get available => false;
  @override
  Future<({String idToken, String? nonce})?> login() async => null;
  @override
  Future<void> logout() async {}
}

/// 카카오 개발자 앱 "짐비아"의 네이티브 앱 키 — 앱 안에 들어가는 공개값 (2026-12-15 등록).
/// 카카오 콘솔에서 패키지명 kr.gymvia.app + 키 해시(정식·개발)로 묶여 있어 다른 앱은 쓸 수 없다.
/// REST API 키·어드민 키·시크릿은 쓰지 않는다 (서버는 ID 토큰을 공개키로만 확인, N5-0).
const kakaoNativeAppKey = '359303aaa33f146fee45aa13ebaa40ea';

/// 카카오 SDK로 로그인 (Android만 — 웹·그 밖의 플랫폼은 [NoKakaoAuth])
class SdkKakaoAuth implements KakaoAuth {
  SdkKakaoAuth._();

  /// SDK를 준비한다. 지원하지 않는 플랫폼이거나 실패하면 "준비 중" ([NoKakaoAuth]).
  static Future<KakaoAuth> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return const NoKakaoAuth();
    try {
      await KakaoSdk.init(nativeAppKey: kakaoNativeAppKey);
      return SdkKakaoAuth._();
    } catch (e) {
      debugPrint('카카오 SDK를 준비하지 못했어요: $e');
      return const NoKakaoAuth();
    }
  }

  @override
  bool get available => true;

  @override
  Future<({String idToken, String? nonce})?> login() async {
    final nonce = randomNonce();
    final OAuthToken token;
    try {
      token = await _login(nonce);
    } catch (e) {
      if (isKakaoCancel(e)) return null;
      rethrow;
    }
    final id = token.idToken;
    // OpenID Connect가 꺼져 있으면 ID 토큰이 없다 → 서버가 회원을 확인할 수 없음
    if (id == null || id.isEmpty) throw StateError('카카오가 ID 토큰을 주지 않았어요 (OpenID Connect 설정 확인)');
    return (idToken: id, nonce: nonce);
  }

  /// 카카오톡이 있으면 카카오톡으로, 없거나 (취소가 아닌 이유로) 실패하면 카카오계정 웹 로그인으로 — 카카오 권장 순서
  Future<OAuthToken> _login(String nonce) async {
    if (await isKakaoTalkInstalled()) {
      try {
        return await UserApi.instance.loginWithKakaoTalk(nonce: nonce);
      } catch (e) {
        if (isKakaoCancel(e)) rethrow;
      }
    }
    return UserApi.instance.loginWithKakaoAccount(nonce: nonce);
  }

  @override
  Future<void> logout() async {
    // SDK의 logout()은 Future<UserIdResponse> — 그대로 넘기면 호출하는 쪽의 catchError((_) {})가 null을 돌려줄 수 없어
    // 오류가 다시 터진다(카카오 토큰이 없거나 만료되면 항상 실패 → 우리 로그아웃까지 실패하던 문제, 2.24.0). 여기서 삼킨다.
    try {
      await UserApi.instance.logout();
    } catch (e) {
      debugPrint('카카오 로그아웃 실패(무시): $e');
    }
  }
}

/// 사용자가 로그인 창을 닫은 경우 (오류 안내 없이 조용히 끝냄)
bool isKakaoCancel(Object e) =>
    (e is PlatformException && e.code == 'CANCELED') ||
    (e is KakaoClientException && e.reason == ClientErrorCause.cancelled) ||
    (e is KakaoAuthException && e.error == AuthErrorCause.accessDenied);

/// ID 토큰 재사용을 막는 무작위 값 (카카오가 ID 토큰에 그대로 넣고, 서버가 비교)
String randomNonce() {
  final r = Random.secure();
  return base64UrlEncode(List<int>.generate(24, (_) => r.nextInt(256))).replaceAll('=', '');
}
