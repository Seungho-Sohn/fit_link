import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fit_link/services/kakao_auth.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

void main() {
  test('로그인 창을 닫은 경우만 취소로 본다', () {
    expect(isKakaoCancel(PlatformException(code: 'CANCELED')), isTrue);
    expect(isKakaoCancel(KakaoClientException(ClientErrorCause.cancelled, 'User Cancelled')), isTrue);
    expect(isKakaoCancel(KakaoAuthException(AuthErrorCause.accessDenied, 'denied')), isTrue);
    expect(isKakaoCancel(PlatformException(code: 'NotSupportError')), isFalse);
    expect(isKakaoCancel(KakaoAuthException(AuthErrorCause.misconfigured, 'key hash')), isFalse);
    expect(isKakaoCancel(StateError('x')), isFalse);
  });

  test('nonce — 매번 다르고 주소에 써도 되는 글자만', () {
    final a = randomNonce(), b = randomNonce();
    expect(a, isNot(b));
    expect(a.length, 32);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(a), isTrue);
  });

  test('네이티브 앱 키는 32자 16진수 (REST API 키 등 다른 값과 섞이지 않게 한 곳에만)', () {
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(kakaoNativeAppKey), isTrue);
  });
}
