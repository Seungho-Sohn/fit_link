// 관리자 계정 (전체 권한만) — 추가, 권한 바꾸기, 끄기, OTP 초기화, 임시 비밀번호
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const _roles = {'full': '전체 (+ 관리자 계정)', 'ops': '운영 (기준 데이터·제보·공지·설정)', 'view': '보기만'};

class AdminsScreen extends StatelessWidget {
  const AdminsScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/admins')),
    builder: (context, d, reload) {
      final rows = (d['admins'] as List).cast<Json>();
      Future<void> act(Future<Json> Function(AdminApi api) f, String done) async {
        if (await runAction(context, () => session.call(f), done: done)) reload();
      }

      return ListView(
        children: [
          PageHeader(
            '관리자 계정',
            subtitle: '모든 관리자는 OTP(2차 인증)로 로그인해요',
            actions: [
              FilledButton.tonalIcon(onPressed: () async => (await _create(context, session)) ? reload() : null, icon: const Icon(Icons.person_add_alt), label: const Text('관리자 추가')),
              IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침'),
            ],
          ),
          for (final a in rows)
            ListTile(
              leading: Icon(a['disabled'] == true ? Icons.block : Icons.person),
              title: Text('${a['email']}${a['id'] == session.me!.id ? ' (나)' : ''}'),
              subtitle: Text(
                [
                  '권한 ${_roles[a['role']]}',
                  a['otp'] == true ? 'OTP 등록됨' : 'OTP 미등록',
                  if (a['disabled'] == true) '꺼짐',
                  if (a['locked'] == true) '잠김',
                  '마지막 로그인 ${when(a['lastLoginAt'] as String?)}',
                ].join(' · '),
              ),
              trailing: a['id'] == session.me!.id
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: '관리',
                      onSelected: (v) async {
                        final id = a['id'];
                        switch (v) {
                          case 'full' || 'ops' || 'view':
                            await act((api) => api.put('/admin/admins/$id', {'role': v}), '권한을 바꿨어요');
                          case 'toggle':
                            await act((api) => api.put('/admin/admins/$id', {'disabled': a['disabled'] != true}), a['disabled'] == true ? '다시 켰어요' : '껐어요 — 바로 로그아웃돼요');
                          case 'otp':
                            final reason = await askReason(context, title: 'OTP 초기화', warning: '다음 로그인 때 OTP를 다시 등록해야 하고, 지금 로그인은 끊겨요.', action: '초기화');
                            if (reason != null) await act((api) => api.post('/admin/admins/$id/reset-otp', {'reason': reason}), 'OTP를 초기화했어요');
                          case 'password':
                            if (!context.mounted) return;
                            final pw = await _askPassword(context);
                            if (pw == null || !context.mounted) return;
                            final reason = await askReason(context, title: '임시 비밀번호 설정', action: '설정');
                            if (reason != null) await act((api) => api.post('/admin/admins/$id/password', {'password': pw, 'reason': reason}), '임시 비밀번호를 정했어요 — 본인에게 따로 알려 주세요');
                        }
                      },
                      itemBuilder: (_) => [
                        for (final r in _roles.entries)
                          if (r.key != a['role']) PopupMenuItem(value: r.key, child: Text('권한: ${r.value}')),
                        PopupMenuItem(value: 'toggle', child: Text(a['disabled'] == true ? '다시 켜기' : '끄기')),
                        const PopupMenuItem(value: 'otp', child: Text('OTP 초기화')),
                        const PopupMenuItem(value: 'password', child: Text('임시 비밀번호 정하기')),
                      ],
                    ),
            ),
        ],
      );
    },
  );
}

Future<String?> _askPassword(BuildContext context) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => Disposer(
      [c],
      child: AlertDialog(
        title: const Text('임시 비밀번호'),
        content: SizedBox(width: 400, child: Field(c, '12자 이상', obscure: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('다음')),
        ],
      ),
    ),
  );
  return r;
}

Future<bool> _create(BuildContext context, Session session) async {
  final email = TextEditingController(), pw = TextEditingController();
  var role = 'ops';
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Disposer(
      [email, pw],
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('관리자 추가'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Field(email, '이메일'),
                Field(pw, '임시 비밀번호 (12자 이상 — 본인에게 따로 알려 주세요)', obscure: true),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: '권한', border: OutlineInputBorder(), isDense: true),
                  items: [for (final r in _roles.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
                  onChanged: (v) => set(() => role = v!),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              onPressed: () async {
                try {
                  await session.call((api) => api.post('/admin/admins', {'email': email.text.trim(), 'password': pw.text, 'role': role}));
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  set(() => error = e.message);
                }
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}
