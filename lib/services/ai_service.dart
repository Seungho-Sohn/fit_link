// N6 AI 1차 (구축계획서 4-17) — 우리 서버의 /ai/* 를 부른다. AI 키는 서버에만 있다 (D-024 · D-027).
// 실패·한도 초과·준비 전이면 AiException — 화면은 지금의 규칙 답·직접 입력으로 돌아간다.
import 'dart:convert';
import 'dart:typed_data';

import 'gear_cloud_ncp.dart' show GymviaApi, GymviaApiException;

class AiException implements Exception {
  final String code; // ai-not-ready · ai-off · ai-limit · ai-busy · ai-failed · network
  final String message;
  const AiException(this.code, this.message);

  /// 오늘 횟수를 다 썼는지 (안내 문구를 보여 줄 때)
  bool get limitReached => code == 'ai-limit';
  @override
  String toString() => 'AiException($code)';
}

typedef CoachReply = ({String answer, int remaining});

/// 기구 사진 → 카탈로그 기구 ID 후보 (확신도 높은 순, 목록에 없는 기구면 빈 목록)
typedef GearRead = ({List<({String id, double confidence})> candidates, int remaining});

/// 결과지에서 읽은 숫자 — 못 읽은 칸은 null (회원이 확인·고친 뒤 저장)
typedef InbodyRead = ({double? weight, double? muscle, double? fatPct, int remaining});

abstract class AiService {
  /// 서버에 연결됐는지 (아니면 부르지 않고 규칙 답)
  bool get ready;
  Future<CoachReply> coach(String question, Map<String, Object> context);
  Future<InbodyRead> inbody(Uint8List jpgOrPng, String mediaType);
  Future<GearRead> gear(Uint8List jpgOrPng, String mediaType);
}

/// 서버 연결 전 · 웹 시험 — 언제나 준비 중
class NoAi implements AiService {
  const NoAi();
  static const _e = AiException('ai-not-ready', 'AI 기능을 준비하고 있어요');
  @override
  bool get ready => false;
  @override
  Future<CoachReply> coach(String question, Map<String, Object> context) => Future.error(_e);
  @override
  Future<InbodyRead> inbody(Uint8List jpgOrPng, String mediaType) => Future.error(_e);
  @override
  Future<GearRead> gear(Uint8List jpgOrPng, String mediaType) => Future.error(_e);
}

/// 서버가 받는 사진 크기 (server/src/ai.ts maxImageChars — base64 글자 수)
const maxAiImageChars = 1000000;

class ServerAi implements AiService {
  final GymviaApi api;
  ServerAi(this.api);

  @override
  bool get ready => true;

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    try {
      return await api.call('POST', path, body: body);
    } on GymviaApiException catch (e) {
      throw AiException(e.code, e.message);
    } catch (_) {
      throw const AiException('network', '인터넷 연결을 확인해 주세요');
    }
  }

  static int _remaining(Map<String, dynamic> r) => r['remaining'] is int ? r['remaining'] as int : 0;

  @override
  Future<CoachReply> coach(String question, Map<String, Object> context) async {
    final r = await _post('/ai/coach', {'question': question, if (context.isNotEmpty) 'context': context});
    final a = r['answer'];
    if (a is! String || a.trim().isEmpty) throw const AiException('ai-failed', 'AI가 답하지 못했어요');
    return (answer: a.trim(), remaining: _remaining(r));
  }

  @override
  Future<InbodyRead> inbody(Uint8List bytes, String mediaType) async {
    final format = switch (mediaType) { 'image/jpeg' => 'jpg', 'image/png' => 'png', _ => null };
    if (format == null) throw const AiException('invalid-argument', 'JPG·PNG 사진만 읽을 수 있어요');
    final data = base64Encode(bytes);
    if (data.length > maxAiImageChars) throw const AiException('invalid-argument', '사진이 너무 커요. 결과지만 가깝게 다시 찍어 주세요');
    final r = await _post('/ai/inbody', {'image': data, 'format': format});
    final v = r['values'] is Map ? r['values'] as Map : const {};
    double? n(Object? x) => x is num && x.isFinite ? x.toDouble() : null;
    return (weight: n(v['weight']), muscle: n(v['muscle']), fatPct: n(v['fatPct']), remaining: _remaining(r));
  }

  @override
  Future<GearRead> gear(Uint8List bytes, String mediaType) async {
    final format = switch (mediaType) { 'image/jpeg' => 'jpg', 'image/png' => 'png', _ => null };
    if (format == null) throw const AiException('invalid-argument', 'JPG·PNG 사진만 인식할 수 있어요');
    final data = base64Encode(bytes);
    if (data.length > maxAiImageChars) throw const AiException('invalid-argument', '사진이 너무 커요');
    final r = await _post('/ai/gear', {'image': data, 'format': format});
    final list = r['candidates'] is List ? r['candidates'] as List : const [];
    return (
      candidates: [
        for (final c in list)
          if (c is Map && c['id'] is String && c['confidence'] is num && (c['confidence'] as num).isFinite)
            (id: c['id'] as String, confidence: (c['confidence'] as num).toDouble().clamp(0.0, 1.0)),
      ],
      remaining: _remaining(r),
    );
  }
}
