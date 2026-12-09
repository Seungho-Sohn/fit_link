// 공지 — 앱 /app-config로 나감 (시작~끝 사이에만 보임)
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/notices')),
    builder: (context, d, reload) {
      final rows = (d['notices'] as List).cast<Json>();
      final edit = session.me!.canEdit;
      return ListView(
        children: [
          PageHeader(
            '공지',
            subtitle: '앱에 시작~끝 사이에만 보여요',
            actions: [
              if (edit) FilledButton.tonalIcon(onPressed: () async => (await _edit(context, session, null)) ? reload() : null, icon: const Icon(Icons.add), label: const Text('공지 쓰기')),
              IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침'),
            ],
          ),
          if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('공지가 없어요.')),
          for (final n in rows)
            ListTile(
              title: Text(n['title'] as String),
              subtitle: Text('${when(n['startsAt'] as String?)} ~ ${n['endsAt'] == null ? '계속' : when(n['endsAt'] as String?)}\n${n['body']}', maxLines: 3, overflow: TextOverflow.ellipsis),
              isThreeLine: true,
              onTap: edit ? () async => (await _edit(context, session, n)) ? reload() : null : null,
              trailing: edit
                  ? IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: '지우기',
                      onPressed: () async {
                        final reason = await askReason(context, title: '공지 지우기', action: '지우기');
                        if (reason == null || !context.mounted) return;
                        if (await runAction(context, () => session.call((api) => api.delete('/admin/notices/${n['id']}', {'reason': reason})), done: '지웠어요')) reload();
                      },
                    )
                  : null,
            ),
        ],
      );
    },
  );
}

Future<bool> _edit(BuildContext context, Session session, Json? n) async {
  final title = TextEditingController(text: n?['title'] as String? ?? ''), body = TextEditingController(text: n?['body'] as String? ?? '');
  String local(String? iso) => iso == null ? '' : when(iso);
  final starts = TextEditingController(text: local(n?['startsAt'] as String?)), ends = TextEditingController(text: local(n?['endsAt'] as String?));
  String? error;
  String? toIso(String t) {
    if (t.trim().isEmpty) return null;
    final d = DateTime.tryParse(t.trim().replaceFirst(' ', 'T'));
    if (d == null) throw const FormatException('날짜는 2026-12-20 09:00 형식으로 적어 주세요.');
    return d.toUtc().toIso8601String();
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Disposer(
      [title, body, starts, ends],
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(n == null ? '공지 쓰기' : '공지 고치기'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Field(title, '제목 (100자까지)'),
                  Field(body, '본문', lines: 6),
                  Row(
                    children: [
                      Expanded(child: Field(starts, '시작 (비우면 지금)', hint: '2026-12-20 09:00')),
                      const SizedBox(width: 8),
                      Expanded(child: Field(ends, '끝 (비우면 계속)', hint: '2026-12-31 23:59')),
                    ],
                  ),
                  if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              onPressed: () async {
                try {
                  final b = {'title': title.text.trim(), 'body': body.text.trim(), 'startsAt': toIso(starts.text), 'endsAt': toIso(ends.text)};
                  await session.call((api) => n == null ? api.post('/admin/notices', b) : api.put('/admin/notices/${n['id']}', b));
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  set(() => error = e.message);
                } on FormatException catch (e) {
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
