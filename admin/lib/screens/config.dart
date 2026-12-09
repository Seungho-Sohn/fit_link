// 앱 설정 — 최소 지원 버전, 기능 켜기·끄기 등 (값은 JSON)
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

/// 자주 쓰는 설정 (이름 · 설명 · 예)
const knownConfig = [('minAppVersion', '이보다 낮은 앱은 업데이트 안내 (N4부터)', '"2.15.0"'), ('features', '기능 켜기·끄기', '{"ncpReports": true}')];

class ConfigScreen extends StatelessWidget {
  const ConfigScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/config')),
    builder: (context, d, reload) {
      final rows = (d['config'] as List).cast<Json>();
      final edit = session.me!.canEdit;
      return ListView(
        children: [
          PageHeader(
            '앱 설정',
            subtitle: '앱이 /app-config로 받아 가요 — 값은 JSON (글자는 "따옴표")',
            actions: [
              if (edit) FilledButton.tonalIcon(onPressed: () async => (await _edit(context, session, null, null)) ? reload() : null, icon: const Icon(Icons.add), label: const Text('설정 추가')),
              IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침'),
            ],
          ),
          for (final (key, note, example) in knownConfig)
            if (!rows.any((r) => r['key'] == key)) ListTile(dense: true, title: Text('$key (아직 없음)'), subtitle: Text('$note · 예: $example')),
          for (final r in rows)
            ListTile(
              title: Text(r['key'] as String),
              subtitle: Text('${jsonEncode(r['value'])}  ·  ${when(r['updatedAt'] as String?)}'),
              onTap: edit ? () async => (await _edit(context, session, r['key'] as String, r['value'])) ? reload() : null : null,
              trailing: edit
                  ? IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: '지우기',
                      onPressed: () async {
                        final reason = await askReason(context, title: '설정 "${r['key']}" 지우기', action: '지우기');
                        if (reason == null || !context.mounted) return;
                        if (await runAction(context, () => session.call((api) => api.delete('/admin/config/${r['key']}', {'reason': reason})), done: '지웠어요')) reload();
                      },
                    )
                  : null,
            ),
        ],
      );
    },
  );
}

Future<bool> _edit(BuildContext context, Session session, String? key, Object? value) async {
  final k = TextEditingController(text: key ?? ''), v = TextEditingController(text: key == null ? '' : const JsonEncoder.withIndent('  ').convert(value));
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Disposer(
      [k, v],
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(key == null ? '설정 추가' : '설정 고치기'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Field(k, '이름 (영문)', enabled: key == null, hint: 'minAppVersion'),
                Field(v, '값 (JSON)', lines: 5, hint: '"2.15.0" 또는 {"ncpReports": true}'),
                if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              onPressed: () async {
                Object? parsed;
                try {
                  parsed = jsonDecode(v.text);
                } on FormatException {
                  set(() => error = '값이 JSON 형식이 아니에요. 글자는 "따옴표"로 감싸 주세요.');
                  return;
                }
                try {
                  await session.call((api) => api.put('/admin/config/${k.text.trim()}', {'value': parsed}));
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
