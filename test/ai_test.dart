// N6 AI — 서버 호출 형식(MockClient), 코치 화면(AI 답 · 실패하면 규칙 답), 인바디 결과지 사진으로 채우기.
import 'dart:convert';
import 'dart:typed_data';

import 'package:fit_link/data/app_config.dart';
import 'package:fit_link/data/body.dart';
import 'package:fit_link/data/coach_context.dart';
import 'package:fit_link/data/routine.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/screens/coach_screen.dart';
import 'package:fit_link/screens/inbody_screen.dart';
import 'package:fit_link/services/ai_service.dart';
import 'package:fit_link/services/gear_cloud_ncp.dart';
import 'package:fit_link/services/location.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 화면 시험용 가짜 AI — 보낸 질문·기록 요약을 남긴다
class FakeAi implements AiService {
  AiException? fail;
  final asked = <({String q, Map<String, Object> ctx})>[];
  InbodyRead read = (weight: 72.3, muscle: 33.1, fatPct: null, remaining: 2);
  @override
  bool get ready => true;
  @override
  Future<CoachReply> coach(String question, Map<String, Object> context) async {
    asked.add((q: question, ctx: context));
    if (fail != null) throw fail!;
    return (answer: 'AI 답: 오늘은 가볍게 하체를 해 보세요.', remaining: 4);
  }

  @override
  Future<InbodyRead> inbody(Uint8List jpgOrPng, String mediaType) async {
    if (fail != null) throw fail!;
    return read;
  }

  GearRead gearRead = (candidates: [(id: 'no-such-gear', confidence: .9), (id: 'hs-sel-pulldown', confidence: .7)], remaining: 9);
  @override
  Future<GearRead> gear(Uint8List jpgOrPng, String mediaType) async {
    if (fail != null) throw fail!;
    return gearRead;
  }
}

http.Response _json(int status, Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  test('앱 설정의 ai — 켜짐·횟수, 모르면 켜진 것으로', () {
    final c = ServerConfig.fromJson({
      'config': {
        'ai': {
          'coach': {'on': true, 'perUser': 5, 'dailyCap': 1000},
          'gear': {'on': false, 'perUser': 10},
          'bad': 3,
        },
      },
    });
    expect(c.ai['coach'], (on: true, perUser: 5));
    expect(c.aiOn('coach'), isTrue);
    expect(c.aiOn('gear'), isFalse);
    expect(c.aiOn('inbody'), isTrue); // 모름 → 서버가 판단
    expect(ServerConfig.none.aiOn('coach'), isTrue);
  });

  test('코치에게 보내는 기록 요약 — 숫자와 짧은 글만, 서버 규칙 안', () {
    final now = DateTime(2026, 12, 14, 12); // 월요일
    final log = <String, Map<String, List<SetLog>>>{
      'leg-press': {dayKey(now): [const SetLog(60, 10, done: true), const SetLog(60, 8, done: true)]},
    };
    final c = coachContext(log: log, now: now, goal: goalNames[0], freq: 1, interest: 0, body: const BodyRecord(72.3, muscle: 33.1));
    expect(c['이번 주 세트'], 2);
    expect(c['이번 주 운동한 날'], 1);
    expect(c['최근 체중(kg)'], 72.3);
    expect(c['골격근량(kg)'], 33.1);
    expect(c.containsKey('체지방률(%)'), isFalse);
    expect(c.length, lessThanOrEqualTo(20));
    for (final e in c.entries) {
      expect(e.key.length, inInclusiveRange(1, 30), reason: e.key);
      final v = e.value;
      expect(v is num || (v is String && v.length <= 60), isTrue, reason: '${e.key}: $v');
    }
  });

  group('서버 호출 (ServerAi)', () {
    late List<http.Request> sent;
    late http.Response Function(String path, Map body) reply;
    late ServerAi ai;

    setUp(() {
      sent = [];
      reply = (_, _) => _json(200, {});
      final client = MockClient((req) async {
        sent.add(req);
        final path = req.headers['X-Gymvia-Path']!;
        if (path == '/auth/anonymous') return _json(200, {'token': 't1', 'userId': 'u1'});
        return reply(path, jsonDecode(req.body) as Map);
      });
      ai = ServerAi(GymviaApi('https://api.example/gymvia/dev', 'device-0123456789abcdef', client: client));
    });

    test('코치 — 질문과 기록 요약을 보내고 답·남은 횟수를 받는다', () async {
      reply = (path, body) {
        expect(path, '/ai/coach');
        expect(body, {'question': '하체 뭐 할까', 'context': {'이번 주 세트': 3}});
        return _json(200, {'answer': ' 스쿼트부터 해 보세요. ', 'remaining': 4});
      };
      expect(await ai.coach('하체 뭐 할까', {'이번 주 세트': 3}), (answer: '스쿼트부터 해 보세요.', remaining: 4));
      expect(sent.last.headers['Authorization'], 'Bearer t1');
    });

    test('코치 — 기록 요약을 끄면 context 없이', () async {
      reply = (_, body) {
        expect(body.containsKey('context'), isFalse);
        return _json(200, {'answer': '네', 'remaining': 1});
      };
      await ai.coach('질문', const {});
    });

    test('서버 오류는 AiException (코드·문구 그대로)', () async {
      reply = (_, _) => _json(429, {'code': 'ai-limit', 'message': '오늘 AI 코치 질문을 모두 썼어요 (하루 5회).'});
      await expectLater(ai.coach('q', const {}), throwsA(isA<AiException>().having((e) => e.limitReached, 'limit', isTrue).having((e) => e.message, 'message', contains('하루 5회'))));
      reply = (_, _) => _json(200, {'answer': '', 'remaining': 1});
      await expectLater(ai.coach('q', const {}), throwsA(isA<AiException>().having((e) => e.code, 'code', 'ai-failed')));
    });

    test('결과지 — jpg로 보내고 읽은 숫자를 받는다, 큰 사진·다른 형식은 보내지 않음', () async {
      final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, ...List.filled(200, 1)]);
      reply = (path, body) {
        expect(path, '/ai/inbody');
        expect(body['format'], 'jpg');
        expect(base64Decode(body['image'] as String), jpg);
        return _json(200, {'values': {'weight': 72.3, 'muscle': null, 'fatPct': 21}, 'found': 2, 'remaining': 2});
      };
      expect(await ai.inbody(jpg, 'image/jpeg'), (weight: 72.3, muscle: null, fatPct: 21.0, remaining: 2));
      final n = sent.length;
      await expectLater(ai.inbody(jpg, 'image/webp'), throwsA(isA<AiException>()));
      await expectLater(ai.inbody(Uint8List(800000), 'image/jpeg'), throwsA(isA<AiException>().having((e) => e.message, 'm', contains('너무 커요'))));
      expect(sent.length, n); // 서버로 안 감
    });

    test('기구 사진 — jpg로 보내고 후보 ID·확신도를 받는다, 이상한 값은 버림', () async {
      final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, ...List.filled(200, 1)]);
      reply = (path, body) {
        expect(path, '/ai/gear');
        expect(body.keys.toSet(), {'image', 'format'});
        return _json(200, {
          'candidates': [
            {'id': 'hs-pl-pulldown', 'confidence': 0.82},
            {'id': 3, 'confidence': 0.5},
            {'id': 'x', 'confidence': 'high'},
            {'id': 'hs-sel-pulldown', 'confidence': 1.7},
          ],
          'category': '랫풀다운',
          'remaining': 8,
        });
      };
      final r = await ai.gear(jpg, 'image/jpeg');
      expect(r.candidates, [(id: 'hs-pl-pulldown', confidence: .82), (id: 'hs-sel-pulldown', confidence: 1.0)]);
      expect(r.remaining, 8);
      final n = sent.length;
      await expectLater(ai.gear(jpg, 'image/webp'), throwsA(isA<AiException>()));
      expect(sent.length, n);
    });
  });

  group('기구 사진 인식 고르기', () {
    final s = AppState.I;
    tearDown(() {
      s.ai = const NoAi();
      s.applyServerConfig(ServerConfig.none);
    });
    ServerConfig gearOn(bool on) => ServerConfig.fromJson({
          'config': {
            'ai': {'gear': {'on': on, 'perUser': 10}},
          },
        });

    test('서버 AI가 있고 관리자 웹에서 켰을 때만 AI, 아니면 데모', () async {
      expect(s.gearRecognizer.isDemo, isTrue); // 서버 없음
      s.ai = FakeAi();
      expect(s.gearRecognizer.isDemo, isTrue); // 설정을 못 받음 → 데모 (켜진 것으로 보지 않음)
      s.applyServerConfig(gearOn(false));
      expect(s.gearRecognizer.isDemo, isTrue);
      s.applyServerConfig(gearOn(true));
      final r = s.gearRecognizer;
      expect(r.isDemo, isFalse);
      final c = await r.recognize(Uint8List(4), 'image/jpeg');
      expect([for (final x in c) (x.model.id, x.confidence)], [('hs-sel-pulldown', .7)]); // 카탈로그에 없는 ID는 뺌
    });
  });

  test('내 기록 참고 끄기는 저장된다 (예전 저장본은 켜짐)', () async {
    final a = AppState.fresh(), store = MemoryStore();
    a.attachStore(store);
    a.setAiRecords(false);
    final b = AppState.fresh();
    b.attachStore(store);
    expect(b.aiRecords, isFalse);
    final old = AppState.fresh()..attachStore(MemoryStore(jsonEncode({'schema': a.toJson()['schema'], 'onboarded': true})));
    expect(old.aiRecords, isTrue);
  });

  group('화면', () {
    final s = AppState.I;
    late FakeAi ai;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      ai = FakeAi();
      s.ai = ai;
      s.aiRecords = true;
    });
    tearDown(() {
      s.ai = const NoAi();
      s.now = DateTime.now;
    });

    Future<void> open(WidgetTester t) async {
      s.now = () => DateTime(2026, 12, 14, 12);
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: CoachScreen(locate: () async => (pos: gangnamStation, real: false)))));
      await t.pump();
    }

    Future<void> type(WidgetTester t, String text) async {
      await t.enterText(find.byType(TextField), text);
      await t.tap(find.bySemanticsLabel('질문 보내기'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    testWidgets('직접 쓴 질문은 AI가 답한다 (기록 요약 함께)', (t) async {
      await open(t);
      expect(find.textContaining('AI 답변은 일반 정보'), findsOneWidget);
      await type(t, '어깨 운동 순서 알려줘');
      expect(find.text('AI 답: 오늘은 가볍게 하체를 해 보세요.'), findsOneWidget);
      expect(ai.asked.single.q, '어깨 운동 순서 알려줘');
      expect(ai.asked.single.ctx.containsKey('목표·계획'), isTrue);
    });

    testWidgets('내 기록 참고를 끄면 요약 없이 보낸다', (t) async {
      await open(t);
      await t.tap(find.text('내 기록 참고 ✓'));
      await t.pump();
      expect(find.text('내 기록 참고 안 함'), findsOneWidget);
      await type(t, '스트레칭 알려줘');
      expect(ai.asked.single.ctx, isEmpty);
    });

    testWidgets('AI가 실패하면 규칙 답으로 (헬스장 질문은 헬스장 안내)', (t) async {
      ai.fail = const AiException('ai-failed', 'AI가 지금 답하지 못했어요.');
      await open(t);
      await type(t, '지금 헬스장 가도 돼');
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('스틸핏 강남점'), findsOneWidget);
    });

    testWidgets('서버에 연결되지 않으면 AI를 부르지 않고 안내 문구도 숨김', (t) async {
      s.ai = const NoAi();
      await open(t);
      expect(find.textContaining('AI 답변은 일반 정보'), findsNothing);
      await type(t, '안녕');
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('추천 질문을 눌러 보세요'), findsOneWidget);
    });

    testWidgets('인바디 — 결과지 사진으로 칸을 채우고, 저장은 확인 후', (t) async {
      t.view.physicalSize = const Size(390 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      s.now = () => DateTime(2026, 12, 14, 12);
      final before = Map.of(s.bodyLog);
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => editBody(c, pick: (_) async => (bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0]), mediaType: 'image/jpeg')),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('열기'));
      await t.pumpAndSettle();
      await t.tap(find.text('📷 결과지 사진으로 채우기'));
      await t.pump();
      await t.pump();
      expect(find.text('72.3'), findsOneWidget);
      expect(find.text('33.1'), findsOneWidget);
      expect(find.textContaining('2개를 읽었어요'), findsOneWidget);
      expect(s.bodyLog, before); // 아직 저장 안 함
    });
  });
}
