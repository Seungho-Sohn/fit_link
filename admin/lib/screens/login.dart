// 로그인: 이메일·비밀번호 → (처음이면 OTP 앱 등록 — QR) → OTP 6자리. 첫 관리자 만들기도 여기서.
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

enum _Step { password, enroll, totp, bootstrap }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});
  final Session session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _server = TextEditingController(text: widget.session.api.base);
  final _email = TextEditingController(), _password = TextEditingController(), _code = TextEditingController(), _bootstrap = TextEditingController();
  _Step _step = _Step.password;
  String? _error, _otpUri, _otpSecret;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_server, _email, _password, _code, _bootstrap]) {
      c.dispose();
    }
    super.dispose();
  }

  AdminApi get _api => widget.session.api..base = _server.text.trim();

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() => _run(() async {
    _api.token = null;
    final r = await _api.post('/admin/login', {'email': _email.text.trim(), 'password': _password.text});
    _api.token = r['ticket'] as String;
    _code.clear();
    if (r['next'] == 'enroll') {
      final e = await _api.post('/admin/totp/enroll');
      setState(() {
        _otpUri = e['otpauthUri'] as String;
        _otpSecret = e['secret'] as String;
        _step = _Step.enroll;
      });
    } else {
      setState(() => _step = _Step.totp);
    }
  });

  Future<void> _verify() => _run(() async {
    final r = await _api.post('/admin/totp/verify', {'code': _code.text.trim()});
    _password.clear();
    widget.session.signIn(r['token'] as String, Admin.fromJson(r['admin'] as Json));
  });

  Future<void> _createFirst() => _run(() async {
    _api.token = null;
    await _api.post('/admin/bootstrap', {'token': _bootstrap.text.trim(), 'email': _email.text.trim(), 'password': _password.text});
    _bootstrap.clear();
    setState(() {
      _step = _Step.password;
      _error = '첫 관리자를 만들었어요. 콘솔에서 ADMIN_BOOTSTRAP 값을 지운 뒤 로그인해 주세요.';
    });
  });

  void _back() => setState(() {
    _step = _Step.password;
    _error = null;
    _api.token = null;
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final children = switch (_step) {
      _Step.password || _Step.bootstrap => [
        Field(_server, '서버 주소 (API Gateway)', hint: 'https://…/gymvia-api/dev'),
        if (_step == _Step.bootstrap) Field(_bootstrap, '준비 값 (ADMIN_BOOTSTRAP)', obscure: true),
        Field(_email, '이메일'),
        Field(_password, _step == _Step.bootstrap ? '비밀번호 (12자 이상)' : '비밀번호', obscure: true),
        FilledButton(onPressed: _busy ? null : (_step == _Step.bootstrap ? _createFirst : _login), child: Text(_step == _Step.bootstrap ? '첫 관리자 만들기' : '다음')),
        TextButton(
          onPressed: () => setState(() {
            _step = _step == _Step.bootstrap ? _Step.password : _Step.bootstrap;
            _error = null;
          }),
          child: Text(_step == _Step.bootstrap ? '로그인으로 돌아가기' : '처음 설치: 첫 관리자 만들기'),
        ),
      ],
      _Step.enroll => [
        Text('OTP 앱 등록 (처음 한 번)', style: t.titleMedium),
        const SizedBox(height: 8),
        const Text('휴대폰의 OTP 앱(Google Authenticator 등)에서 QR을 찍거나 아래 키를 직접 넣은 뒤, 앱에 보이는 6자리 코드를 적어 주세요.'),
        const SizedBox(height: 12),
        Center(
          child: QrImageView(data: _otpUri!, size: 200, backgroundColor: Colors.white),
        ),
        SelectableText('키: ${_otpSecret!}', textAlign: TextAlign.center, style: t.bodySmall),
        const SizedBox(height: 12),
        Field(_code, 'OTP 6자리', number: true),
        FilledButton(onPressed: _busy ? null : _verify, child: const Text('등록하고 로그인')),
        TextButton(onPressed: _back, child: const Text('처음으로')),
      ],
      _Step.totp => [
        Text('OTP 코드', style: t.titleMedium),
        const SizedBox(height: 8),
        const Text('OTP 앱에 보이는 6자리 코드를 적어 주세요.'),
        const SizedBox(height: 12),
        Field(_code, 'OTP 6자리', number: true),
        FilledButton(onPressed: _busy ? null : _verify, child: const Text('로그인')),
        TextButton(onPressed: _back, child: const Text('처음으로')),
      ],
    };
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('GYMFIND 관리자', style: t.headlineSmall, textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    ...children,
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                    if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
