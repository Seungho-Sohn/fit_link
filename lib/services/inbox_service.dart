// 알림함 · 푸시 토큰 (D-037) — 서버 server/src/push-api.ts
import 'gear_cloud_ncp.dart' show GymviaApi;

/// 알림 하나 (서버 notifications)
class InboxItem {
  final int id;
  final String kind; // pt.request · pt.accepted · pt.rejected · pt.canceled · operator.* · community.*
  final String title;
  final String body;
  final String target; // pt.mine · pt.gym:{id} · operator · comm(:{postId})
  final DateTime at;
  final bool read;
  const InboxItem({required this.id, required this.kind, required this.title, this.body = '', this.target = '', required this.at, this.read = false});

  InboxItem copyWith({bool? read}) => InboxItem(id: id, kind: kind, title: title, body: body, target: target, at: at, read: read ?? this.read);

  static InboxItem? fromJson(Object? j) {
    if (j is! Map || j['id'] is! int || j['kind'] is! String || j['title'] is! String) return null;
    final at = j['at'] is String ? DateTime.tryParse(j['at'] as String)?.toLocal() : null;
    if (at == null) return null;
    return InboxItem(
      id: j['id'] as int,
      kind: j['kind'] as String,
      title: j['title'] as String,
      body: j['body'] is String ? j['body'] as String : '',
      target: j['target'] is String ? j['target'] as String : '',
      at: at,
      read: j['read'] == true,
    );
  }
}

typedef Inbox = ({List<InboxItem> items, int unread});

abstract class InboxService {
  bool get ready;
  Future<Inbox> list();
  /// [ids]가 없으면 모두 읽음
  Future<void> markRead([List<int>? ids]);
  Future<void> putToken(String token, {String platform = 'android'});
  Future<void> removeToken(String token);
}

/// 서버 연결 전 (웹 데모·테스트)
class NoInbox implements InboxService {
  const NoInbox();
  @override
  bool get ready => false;
  @override
  Future<Inbox> list() async => (items: const <InboxItem>[], unread: 0);
  @override
  Future<void> markRead([List<int>? ids]) async {}
  @override
  Future<void> putToken(String token, {String platform = 'android'}) async {}
  @override
  Future<void> removeToken(String token) async {}
}

class ServerInbox implements InboxService {
  final GymviaApi api;
  ServerInbox(this.api);
  @override
  bool get ready => true;

  @override
  Future<Inbox> list() async {
    final r = await api.call('GET', '/notifications');
    return (
      items: [for (final j in r['items'] as List? ?? const []) ?InboxItem.fromJson(j)],
      unread: r['unread'] is int ? r['unread'] as int : 0,
    );
  }

  @override
  Future<void> markRead([List<int>? ids]) => api.call('PUT', '/notifications/read', body: {'ids': ?ids});

  @override
  Future<void> putToken(String token, {String platform = 'android'}) => api.call('PUT', '/push/token', body: {'token': token, 'platform': platform});

  // DELETE 대신 PUT + remove (게이트웨이가 DELETE 본문을 넘기는지 확인하지 않아서)
  @override
  Future<void> removeToken(String token) => api.call('PUT', '/push/token', body: {'token': token, 'remove': true});
}
