// 카카오 로그인 (N5, D-030) — 앱이 카카오에서 ID 토큰(OpenID Connect)을 받아 우리 서버에 보낸다.
// 실제 카카오 SDK 연결은 카카오 개발자 앱(네이티브 앱 키)이 생기면 붙인다 — 그 전에는 [NoKakaoAuth] ("준비 중").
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
