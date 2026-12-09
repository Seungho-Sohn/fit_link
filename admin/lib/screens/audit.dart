// 감사 기록 — 누가·언제·무엇을·대상·사유 (최신부터, 더 보기)
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const actionLabels = {
  'admin.bootstrap': '첫 관리자 만들기',
  'admin.login': '로그인',
  'admin.login-failed': '로그인 실패',
  'admin.otp-enrolled': 'OTP 등록',
  'admin.otp-failed': 'OTP 실패',
  'admin.otp-reset': 'OTP 초기화',
  'admin.password-changed': '비밀번호 변경',
  'admin.password-reset': '임시 비밀번호',
  'admin.create': '관리자 추가',
  'admin.update': '관리자 변경',
  'gym.save': '헬스장 저장',
  'gym.delete': '헬스장 삭제',
  'gear.save': '기구 저장',
  'gear.delete': '기구 삭제',
  'exercise.save': '운동 저장',
  'exercise.delete': '운동 삭제',
  'catalog.import': 'CSV 가져오기',
  'reports.clear': '제보 정리',
  'notice.create': '공지 쓰기',
  'notice.update': '공지 고치기',
  'notice.delete': '공지 삭제',
  'config.set': '설정 저장',
  'config.delete': '설정 삭제',
};

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key, required this.session});
  final Session session;

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final _logs = <Json>[];
  int? _next;
  bool _busy = false, _started = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    setState(() => _busy = true);
    try {
      final r = await widget.session.call((api) => api.get('/admin/audit', query: {'limit': '50', if (_next != null) 'before': '$_next'}));
      setState(() {
        _logs.addAll((r['logs'] as List).cast<Json>());
        _next = r['next'] as int?;
        _started = true;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      PageHeader(
        '감사 기록',
        subtitle: '관리자 웹에서 한 모든 변경·로그인이 남아요 (지울 수 없어요)',
        actions: [
          IconButton(
            onPressed: () {
              _logs.clear();
              _next = null;
              _more();
            },
            icon: const Icon(Icons.refresh),
            tooltip: '새로고침',
          ),
        ],
      ),
      if (_error != null) Padding(padding: const EdgeInsets.all(24), child: Text(_error!)),
      for (final l in _logs)
        ListTile(
          dense: true,
          title: Text('${when(l['at'] as String?)}  ${actionLabels[l['action']] ?? l['action']}${l['target'] == null ? '' : '  ·  ${l['target']}'}'),
          subtitle: Text(
            [l['admin'] ?? '(지워진 관리자)', if (l['reason'] != null) '사유: ${l['reason']}', if (l['detail'] != null) jsonEncode(l['detail'])].join('  ·  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_busy)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      if (_started && _next != null && !_busy)
        Center(
          child: TextButton(onPressed: _more, child: const Text('더 보기')),
        ),
    ],
  );
}
