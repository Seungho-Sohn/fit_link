// 내 계정 — 비밀번호 바꾸기 (바꾸면 다시 로그인)
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.session});
  final Session session;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _current = TextEditingController(), _next = TextEditingController(), _again = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_current, _next, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text != _again.text) return setState(() => _error = '새 비밀번호가 서로 달라요.');
    try {
      await widget.session.call((api) => api.post('/admin/password', {'current': _current.text, 'next': _next.text}));
      widget.session.signOut(); // 이전 로그인은 무효 — 새 비밀번호로 다시
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.session.me!;
    return ListView(
      children: [
        PageHeader('내 계정', subtitle: '${me.email} · 권한 ${me.roleLabel}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('비밀번호 바꾸기', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Field(_current, '지금 비밀번호', obscure: true),
                Field(_next, '새 비밀번호 (12자 이상)', obscure: true),
                Field(_again, '새 비밀번호 한 번 더', obscure: true),
                FilledButton(onPressed: _save, child: const Text('바꾸고 다시 로그인')),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
