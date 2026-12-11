// 서버의 앱 설정·공지 (GET /app-config, 관리자 웹에서 고침 — N4).
//   config.minAppVersion  이보다 낮은 앱은 홈에서 업데이트 안내
//   notices               게시 기간 안의 공지 (홈 맨 위, 닫으면 그 공지는 다시 안 보임)

/// 이 앱의 버전 — 출시 빌드(release.yml)가 --dart-define=APP_VERSION=X.Y.Z 로 넣는다. 개발 빌드는 '' (업데이트 안내 안 함).
const appVersion = String.fromEnvironment('APP_VERSION');

/// 앱을 내려받는 곳 (GitHub Releases의 APK)
const appDownloadUrl = 'https://github.com/Seungho-Sohn/fit_link/releases/latest';

class AppNotice {
  final int id;
  final String title, body;
  const AppNotice(this.id, this.title, this.body);
}

class ServerConfig {
  final String? minAppVersion;
  final List<AppNotice> notices;
  const ServerConfig({this.minAppVersion, this.notices = const []});

  static const none = ServerConfig();

  /// 서버 응답 → 설정. 모르는 키·틀린 항목은 건너뛴다.
  factory ServerConfig.fromJson(Map<String, dynamic> j) {
    final config = j['config'] is Map ? j['config'] as Map : const {};
    final min = config['minAppVersion'];
    return ServerConfig(
      minAppVersion: min is String && parseVersion(min) != null ? min : null,
      notices: [
        for (final n in j['notices'] as List? ?? const [])
          if (n case {'id': final int id, 'title': final String title, 'body': final String body}) AppNotice(id, title, body),
      ],
    );
  }
}

/// 'X.Y.Z' → [X, Y, Z] (형식이 틀리면 null)
List<int>? parseVersion(String v) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(v.trim());
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}

/// [current]가 [min]보다 낮으면 true. 둘 중 하나라도 모르면 false (안내하지 않음).
bool needsUpdate(String current, String? min) {
  final a = parseVersion(current), b = min == null ? null : parseVersion(min);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return false;
}
