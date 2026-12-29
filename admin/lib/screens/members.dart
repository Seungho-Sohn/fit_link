// 회원 (N5) — 개수만 보여요 (D-022: 개인 기록 내용·카카오 회원번호는 보여 주지 않음), 탈퇴 처리는 full만
// 웹 탈퇴 요청(web/account-delete.html)은 닉네임으로 와요 — 닉네임으로 찾고 가입·마지막 접속 시기로 본인인지 확인
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key, required this.session});
  final Session session;

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _q = TextEditingController();
  String _query = '';
  int _seq = 0;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _search() => setState(() {
    _query = _q.text.trim();
    _seq++;
  });

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Loader<Json>(
      key: ValueKey('$_query-$_seq'),
      load: () => session.call((api) => api.get('/admin/members', query: _query.isEmpty ? null : {'q': _query})),
      builder: (context, d, reload) {
        final rows = (d['members'] as List).cast<Json>();
        return ListView(
          children: [
            PageHeader(
              '회원',
              subtitle: '로그인한 회원 (최근 가입 100명) — 기록은 개수만, 내용은 보여 주지 않아요',
              actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _q,
                      onSubmitted: (_) => _search(),
                      decoration: const InputDecoration(labelText: '회원 ID 전체 또는 닉네임(정확히)으로 찾기', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(onPressed: _search, child: const Text('찾기')),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty) const ListTile(title: Text('회원이 없어요')),
            for (final m in rows)
              ListTile(
                title: SelectableText(m['nickname'] is String ? '${m['nickname']} · ${m['id']}' : m['id'] as String),
                subtitle: Text(
                  '${(m['providers'] as List).map(_provider).join(', ')} · 가입 ${when(m['createdAt'] as String?)} · 마지막 접속 ${when(m['lastSeen'] as String?)}\n'
                  '기록 보관 ${m['recordsConsent'] == true ? '동의' : '안 함'} · 기록 ${m['records']}줄 · 기구 제보 ${m['reports']}건',
                ),
                isThreeLine: true,
                trailing: session.me!.isFull
                    ? IconButton(
                        icon: const Icon(Icons.person_remove_outlined),
                        tooltip: '탈퇴 처리',
                        onPressed: () async {
                          final reason = await askReason(
                            context,
                            title: '회원 탈퇴 처리',
                            warning: '로그인 정보·서버 기록·기구 제보가 모두 지워지고 되돌릴 수 없어요. 본인 요청을 확인한 뒤에만 하세요.',
                            action: '탈퇴 처리',
                          );
                          if (reason == null || !context.mounted) return;
                          if (await runAction(context, () => session.call((api) => api.delete('/admin/members/${m['id']}', {'reason': reason})), done: '탈퇴 처리했어요')) reload();
                        },
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }
}

String _provider(Object? p) => p == 'kakao' ? '카카오' : '$p';
