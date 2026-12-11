// 로그인 설정 (N5, full만) — 카카오 앱 키 + 카카오 공개키(JWKS)
// 서버 함수는 인터넷에 못 나가서(N5-0) 카카오 공개키를 직접 받지 못한다 → 여기서 붙여 넣는다.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const kakaoJwksUrl = 'https://kauth.kakao.com/.well-known/jwks.json';

class LoginSettingsScreen extends StatelessWidget {
  const LoginSettingsScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/login-settings')),
    builder: (context, d, reload) {
      final kakao = d['kakao'] as Json?;
      final miss = d['kakaoKeyMiss'] as Json?;
      final kids = kakao == null ? const [] : [for (final k in ((kakao['jwks'] as Json)['keys'] as List).cast<Json>()) k['kid']];
      return ListView(
        children: [
          PageHeader(
            '로그인 설정',
            subtitle: '카카오 로그인 확인에 쓰는 값 — 둘 다 공개돼도 되는 값이에요 (REST API 키·시크릿은 넣지 않아요)',
            actions: [
              FilledButton.tonalIcon(
                onPressed: () async => (await _editKakao(context, session, kakao)) ? reload() : null,
                icon: const Icon(Icons.edit),
                label: Text(kakao == null ? '카카오 설정 넣기' : '카카오 설정 바꾸기'),
              ),
              IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침'),
            ],
          ),
          if (miss != null)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.warning_amber),
                title: const Text('카카오가 공개키를 바꾼 것 같아요 — 지금 카카오 로그인이 안 돼요'),
                subtitle: Text('모르는 키 ${miss['kid']} · ${when(miss['at'] as String?)}\n[카카오 설정 바꾸기]에서 공개키를 다시 붙여 넣어 주세요.'),
                isThreeLine: true,
              ),
            ),
          ListTile(
            title: const Text('카카오 앱 키'),
            subtitle: Text(kakao == null ? '아직 없음 — 카카오 로그인을 쓸 수 없어요' : (kakao['appKeys'] as List).map(_mask).join(', ')),
          ),
          ListTile(
            title: const Text('카카오 공개키'),
            subtitle: Text(kakao == null ? '아직 없음' : '${kids.length}개 (${kids.join(', ')}) · 넣은 때 ${when(kakao['updatedAt'] as String?)}'),
          ),
        ],
      );
    },
  );
}

String _mask(Object? k) {
  final s = '$k';
  return s.length <= 8 ? s : '${s.substring(0, 4)}…${s.substring(s.length - 4)}';
}

/// 붙여 넣은 공개키 글을 { keys: [...] }로 — 틀리면 null
Json? parseJwks(String text) {
  try {
    final v = jsonDecode(text.trim());
    if (v is Map<String, dynamic> && v['keys'] is List && (v['keys'] as List).isNotEmpty) return v;
  } on FormatException {
    return null;
  }
  return null;
}

Future<bool> _editKakao(BuildContext context, Session session, Json? current) async {
  final keys = TextEditingController(text: current == null ? '' : (current['appKeys'] as List).join('\n'));
  final jwks = TextEditingController(text: current == null ? '' : jsonEncode(current['jwks']));
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Disposer(
      [keys, jwks],
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('카카오 설정'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1. 카카오 개발자 사이트 → [앱] → [플랫폼 키] → 네이티브 앱 키를 붙여 넣어요 (여러 개면 줄마다 하나).'),
                  const SizedBox(height: 8),
                  Field(keys, '앱 키 (영문 소문자·숫자 32자)', lines: 2),
                  const Text('2. 새 탭에서 아래 주소를 열고, 보이는 글 전체를 복사해 붙여 넣어요.'),
                  const SelectableText(kakaoJwksUrl),
                  const SizedBox(height: 8),
                  Field(jwks, '카카오 공개키 ({"keys":[ … ]})', lines: 6),
                  if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              onPressed: () async {
                final appKeys = keys.text.split(RegExp(r'[\s,]+')).where((s) => s.isNotEmpty).toList();
                final parsed = parseJwks(jwks.text);
                if (parsed == null) {
                  set(() => error = '공개키는 {"keys":[ … ]}로 시작하는 글 전체를 붙여 넣어 주세요.');
                  return;
                }
                try {
                  await session.call((api) => api.put('/admin/login-settings/kakao', {
                    'value': {'appKeys': appKeys, 'jwks': parsed},
                  }));
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  set(() => error = e.message);
                }
              },
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}
