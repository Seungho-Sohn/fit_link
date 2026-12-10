// 관리자 API 호출 (서버 server/src/admin-api.ts) — 응답 JSON, 오류는 {code, message}
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  const ApiException(this.status, this.code, this.message);
  @override
  String toString() => message;
}

typedef Json = Map<String, dynamic>;

class AdminApi {
  AdminApi(this.base, {http.Client? client}) : _client = client ?? http.Client();

  /// API Gateway 주소 (스테이지까지, 끝의 / 없이) — 예: https://xxxx.apigw.ntruss.com/gymvia-api/dev
  String base;

  /// 로그인 중간 단계(티켓) 또는 로그인 토큰
  String? token;
  final http.Client _client;

  Future<Json> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<Json> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<Json> put(String path, [Object? body]) => _send('PUT', path, body: body);
  Future<Json> delete(String path, [Object? body]) => _send('DELETE', path, body: body);

  Future<Json> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final root = base.trim().replaceAll(RegExp(r'/+$'), '');
    if (root.isEmpty) throw const ApiException(0, 'no-server', '서버 주소를 먼저 적어 주세요.');
    final uri = Uri.parse('$root$path').replace(queryParameters: query == null || query.isEmpty ? null : query);
    final req = http.Request(method, uri)..headers['Accept'] = 'application/json';
    // NCP API Gateway는 요청 주소를 함수에 넘겨주지 않아서 머리글로 한 번 더 보낸다 (server/src/http.ts)
    req.headers['X-Gymvia-Path'] = path;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req));
    } catch (_) {
      throw const ApiException(0, 'network', '서버에 연결할 수 없어요. 주소와 인터넷 연결을 확인해 주세요.');
    }
    Object? data;
    try {
      data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    final j = data is Map<String, dynamic> ? data : <String, dynamic>{};
    if (res.statusCode >= 400) {
      throw ApiException(res.statusCode, j['code'] as String? ?? 'http-${res.statusCode}', j['message'] as String? ?? '요청이 실패했어요 (${res.statusCode}).');
    }
    return j;
  }
}
