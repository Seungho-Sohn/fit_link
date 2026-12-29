// N7-1 커뮤니티 공유 (구축계획서 4-18) — 우리 서버의 /community/* 를 부른다.
// 보기는 앱 토큰만 있으면 되고, 쓰기·좋아요·신고는 카카오 회원만 (서버가 확인). 다른 회원의 ID는 받지 않는다.
// 실패하면 CommunityException(code: 서버 코드 또는 network/not-ready) — 화면은 안내 문구를 보여 준다.
import 'gear_cloud_ncp.dart' show GymviaApi, GymviaApiException;

class CommunityException implements Exception {
  /// 서버 코드(member-only · nickname-required · nickname-taken · banned · too-many · not-found · invalid-argument …) 또는 network · not-ready
  final String code;
  final String message;
  const CommunityException(this.code, this.message);
  @override
  String toString() => 'CommunityException($code)';
}

const postTags = ['운동 인증', '식단 인증', '꿀팁', '질문'];
const reportReasons = {'spam': '광고 · 도배', 'abuse': '욕설 · 비방', 'adult': '음란 · 선정적', 'privacy': '개인정보 노출', 'other': '기타'};
const maxPostChars = 1000, maxCommentChars = 300;

/// 서버 글 (사진은 아직 없음)
class CommunityPost {
  final String id, nickname, tag, text;
  final DateTime at;
  final int likes, comments;
  final bool liked, mine, hidden;
  const CommunityPost({
    required this.id,
    required this.nickname,
    required this.tag,
    required this.text,
    required this.at,
    this.likes = 0,
    this.comments = 0,
    this.liked = false,
    this.mine = false,
    this.hidden = false,
  });

  CommunityPost copyWith({int? likes, int? comments, bool? liked}) => CommunityPost(
    id: id,
    nickname: nickname,
    tag: tag,
    text: text,
    at: at,
    likes: likes ?? this.likes,
    comments: comments ?? this.comments,
    liked: liked ?? this.liked,
    mine: mine,
    hidden: hidden,
  );

  static CommunityPost? fromJson(Object? j) {
    if (j case {'id': final String id, 'tag': final String tag, 'text': final String text, 'at': final String at}) {
      final t = DateTime.tryParse(at);
      if (t == null) return null;
      return CommunityPost(
        id: id,
        nickname: j['nickname'] is String ? j['nickname'] as String : '회원',
        tag: tag,
        text: text,
        at: t.toLocal(),
        likes: j['likes'] is int ? j['likes'] as int : 0,
        comments: j['comments'] is int ? j['comments'] as int : 0,
        liked: j['liked'] == true,
        mine: j['mine'] == true,
        hidden: j['hidden'] == true,
      );
    }
    return null;
  }
}

class CommunityComment {
  final String id, nickname, text;
  final DateTime at;
  final bool mine, hidden;
  const CommunityComment({required this.id, required this.nickname, required this.text, required this.at, this.mine = false, this.hidden = false});

  static CommunityComment? fromJson(Object? j) {
    if (j case {'id': final String id, 'text': final String text, 'at': final String at}) {
      final t = DateTime.tryParse(at);
      if (t == null) return null;
      return CommunityComment(
        id: id,
        nickname: j['nickname'] is String ? j['nickname'] as String : '회원',
        text: text,
        at: t.toLocal(),
        mine: j['mine'] == true,
        hidden: j['hidden'] == true,
      );
    }
    return null;
  }
}

/// 내가 차단한 회원 — 상대 회원 ID는 받지 않고 차단 번호(id)와 지금 닉네임만
class CommunityBlock {
  final String id, nickname;
  final DateTime at;
  const CommunityBlock({required this.id, required this.nickname, required this.at});

  static CommunityBlock? fromJson(Object? j) {
    if (j case {'id': final String id, 'at': final String at}) {
      final t = DateTime.tryParse(at);
      if (t == null) return null;
      return CommunityBlock(id: id, nickname: j['nickname'] is String ? j['nickname'] as String : '회원', at: t.toLocal());
    }
    return null;
  }
}

typedef PostPage = ({List<CommunityPost> posts, DateTime? next});

abstract class CommunityService {
  bool get ready;
  Future<PostPage> posts({DateTime? before});
  Future<CommunityPost> create(String tag, String text);
  Future<void> deletePost(String id);
  Future<({bool liked, int likes})> like(String id, bool liked);
  Future<List<CommunityComment>> comments(String postId);
  Future<CommunityComment> comment(String postId, String text);
  Future<void> deleteComment(String id);
  /// 신고 — 숨겨졌으면 true
  Future<bool> report(String kind, String id, String reason);
  Future<String> setNickname(String nickname);
  /// 차단 — kind 'post' · 'comment'의 글쓴이를 차단 (회원만)
  Future<CommunityBlock> block(String kind, String id);
  Future<void> unblock(String blockId);
  Future<List<CommunityBlock>> blocks();
}

/// 서버 연결 전 · 웹 시험
class NoCommunity implements CommunityService {
  const NoCommunity();
  static const _e = CommunityException('not-ready', '커뮤니티 서버에 연결되지 않았어요. 인터넷 연결을 확인하고 앱을 다시 열어 주세요');
  @override
  bool get ready => false;
  @override
  Future<PostPage> posts({DateTime? before}) => Future.error(_e);
  @override
  Future<CommunityPost> create(String tag, String text) => Future.error(_e);
  @override
  Future<void> deletePost(String id) => Future.error(_e);
  @override
  Future<({bool liked, int likes})> like(String id, bool liked) => Future.error(_e);
  @override
  Future<List<CommunityComment>> comments(String postId) => Future.error(_e);
  @override
  Future<CommunityComment> comment(String postId, String text) => Future.error(_e);
  @override
  Future<void> deleteComment(String id) => Future.error(_e);
  @override
  Future<bool> report(String kind, String id, String reason) => Future.error(_e);
  @override
  Future<String> setNickname(String nickname) => Future.error(_e);
  @override
  Future<CommunityBlock> block(String kind, String id) => Future.error(_e);
  @override
  Future<void> unblock(String blockId) => Future.error(_e);
  @override
  Future<List<CommunityBlock>> blocks() => Future.error(_e);
}

class ServerCommunity implements CommunityService {
  final GymviaApi api;
  ServerCommunity(this.api);

  @override
  bool get ready => true;

  Future<Map<String, dynamic>> _call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    try {
      return await api.call(method, path, body: body, query: query);
    } on GymviaApiException catch (e) {
      throw CommunityException(e.code, e.message);
    } catch (_) {
      throw const CommunityException('network', '인터넷 연결을 확인해 주세요');
    }
  }

  static Never _bad() => throw const CommunityException('bad-response', '서버 응답을 읽지 못했어요');

  @override
  Future<PostPage> posts({DateTime? before}) async {
    final r = await _call('GET', '/community/posts', query: {if (before != null) 'before': before.toUtc().toIso8601String()});
    return (
      posts: [for (final p in r['posts'] as List? ?? const []) ?CommunityPost.fromJson(p)],
      next: r['next'] is String ? DateTime.tryParse(r['next'] as String) : null,
    );
  }

  @override
  Future<CommunityPost> create(String tag, String text) async =>
      CommunityPost.fromJson((await _call('POST', '/community/posts', body: {'tag': tag, 'text': text}))['post']) ?? _bad();

  @override
  Future<void> deletePost(String id) => _call('DELETE', '/community/posts/$id');

  @override
  Future<({bool liked, int likes})> like(String id, bool liked) async {
    final r = await _call('PUT', '/community/posts/$id/like', body: {'liked': liked});
    return (liked: r['liked'] == true, likes: r['likes'] is int ? r['likes'] as int : 0);
  }

  @override
  Future<List<CommunityComment>> comments(String postId) async =>
      [for (final c in (await _call('GET', '/community/posts/$postId/comments'))['comments'] as List? ?? const []) ?CommunityComment.fromJson(c)];

  @override
  Future<CommunityComment> comment(String postId, String text) async =>
      CommunityComment.fromJson((await _call('POST', '/community/posts/$postId/comments', body: {'text': text}))['comment']) ?? _bad();

  @override
  Future<void> deleteComment(String id) => _call('DELETE', '/community/comments/$id');

  @override
  Future<bool> report(String kind, String id, String reason) async =>
      (await _call('POST', '/community/${kind == 'comment' ? 'comments' : 'posts'}/$id/report', body: {'reason': reason}))['hidden'] == true;

  @override
  Future<String> setNickname(String nickname) async => (await _call('PUT', '/me/nickname', body: {'nickname': nickname}))['nickname'] as String? ?? _bad();

  @override
  Future<CommunityBlock> block(String kind, String id) async =>
      CommunityBlock.fromJson((await _call('PUT', '/community/blocks', body: {kind == 'comment' ? 'comment' : 'post': id}))['block']) ?? _bad();

  /// 게이트웨이가 DELETE 본문을 넘기지 않아 PUT {id, remove: true}
  @override
  Future<void> unblock(String blockId) => _call('PUT', '/community/blocks', body: {'id': blockId, 'remove': true});

  @override
  Future<List<CommunityBlock>> blocks() async =>
      [for (final b in (await _call('GET', '/community/blocks'))['blocks'] as List? ?? const []) ?CommunityBlock.fromJson(b)];
}

/// 닉네임 규칙 (서버 community-api.ts와 같음 — 서버가 최종 확인)
final nicknamePattern = RegExp(r'^[가-힣A-Za-z0-9_]{2,12}$');
String? nicknameError(String v) => nicknamePattern.hasMatch(v.trim()) ? null : '한글·영문·숫자·밑줄(_)로 2~12자로 정해 주세요';
