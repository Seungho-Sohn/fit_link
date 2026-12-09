// 로그인 상태 — 토큰은 메모리에만 (새로고침하면 다시 로그인, 8시간 뒤 만료)
import 'package:flutter/foundation.dart';

import 'api.dart';

/// 서버 주소 기본값: 빌드할 때 --dart-define=API_BASE=... (배포 작업이 넣음)
const defaultApiBase = String.fromEnvironment('API_BASE');

class Admin {
  final String id, email, role; // role: full · ops · view
  const Admin(this.id, this.email, this.role);
  factory Admin.fromJson(Json j) => Admin(j['id'] as String, j['email'] as String, j['role'] as String);

  bool get canEdit => role == 'ops' || role == 'full';
  bool get isFull => role == 'full';
  String get roleLabel => const {'full': '전체', 'ops': '운영', 'view': '보기'}[role] ?? role;
}

class Session extends ChangeNotifier {
  Session(this.api);
  final AdminApi api;
  Admin? me;

  bool get signedIn => me != null;

  void signIn(String token, Admin admin) {
    api.token = token;
    me = admin;
    notifyListeners();
  }

  void signOut() {
    api.token = null;
    me = null;
    notifyListeners();
  }

  /// API 호출 — 401(로그인 만료·계정 꺼짐)이면 로그인 화면으로
  Future<T> call<T>(Future<T> Function(AdminApi api) f) async {
    try {
      return await f(api);
    } on ApiException catch (e) {
      if (e.status == 401 && signedIn) signOut();
      rethrow;
    }
  }
}
