// CSV 가져오기 — data/*.csv 4개를 골라 앱과 같은 규칙으로 검사 → 미리 보기(무엇이 지워지는지) → 사유 적고 적용
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../csv_import.dart';
import '../session.dart';
import '../widgets.dart';

/// 파일 고르기 (테스트에서 바꿔 끼움)
typedef PickCsv = Future<Map<String, String>> Function();

Future<Map<String, String>> pickCsvFiles() async {
  final files = await openFiles(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'CSV', extensions: ['csv']),
    ],
  );
  return {for (final f in files) f.name: await f.readAsString()};
}

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.session, this.pick = pickCsvFiles});
  final Session session;
  final PickCsv pick;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  List<String> _errors = const [];
  Json? _body, _preview, _done;
  bool _busy = false;

  Future<void> _choose() async {
    final files = await widget.pick();
    if (files.isEmpty) return;
    final r = csvToImport(files);
    setState(() {
      _errors = r.errors;
      _body = r.body;
      _preview = _done = null;
    });
    if (r.body != null) await _dryRun();
  }

  Future<void> _dryRun() async {
    setState(() => _busy = true);
    try {
      final p = await widget.session.call((api) => api.post('/admin/catalog/import', {..._body!, 'dryRun': true}));
      setState(() => _preview = p);
    } on ApiException catch (e) {
      setState(() => _errors = [e.message]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final removed = (_preview!['removed'] as Map).values.fold<int>(0, (n, v) => n + (v as int));
    final reason = await askReason(
      context,
      title: '기준 데이터 바꾸기',
      warning: removed > 0 || (_preview!['reportsRemoved'] as int) > 0 ? '지워지는 항목 $removed개, 함께 지워지는 회원 제보 ${_preview!['reportsRemoved']}건이 있어요.' : null,
      action: '적용',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await widget.session.call((api) => api.post('/admin/catalog/import', {..._body!, 'reason': reason}));
      setState(() {
        _done = r;
        _preview = null;
      });
    } on ApiException catch (e) {
      setState(() => _errors = [e.message]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _summary(Json p) {
    final removed = p['removed'] as Map;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('헬스장 ${p['gyms']}곳 · 기구 ${p['gear']}종 · 운동 ${p['exercises']}개 · 보유 기록 ${p['gymGear']}건'),
            Text('지워지는 것: 헬스장 ${removed['gyms']} · 기구 ${removed['gear']} · 운동 ${removed['exercises']} · 회원 제보 ${p['reportsRemoved']}건'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('CSV 가져오기', subtitle: 'data/ 폴더의 gear_catalog.csv · gyms.csv · gym_gear.csv · exercises.csv 4개를 함께 골라 주세요 (앱과 같은 규칙으로 검사해요)'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilledButton.icon(onPressed: _busy ? null : _choose, icon: const Icon(Icons.upload_file), label: const Text('CSV 파일 고르기')),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            if (_errors.isNotEmpty) ...[
              Text(
                '고칠 곳 ${_errors.length}개',
                style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
              ),
              for (final e in _errors) Text('· $e'),
            ],
            if (_preview != null) ...[
              Text('미리 보기 — 아직 바뀌지 않았어요', style: Theme.of(context).textTheme.titleMedium),
              _summary(_preview!),
              const SizedBox(height: 8),
              FilledButton(onPressed: _busy ? null : _apply, child: const Text('적용하기')),
            ],
            if (_done != null) ...[Text('적용했어요', style: Theme.of(context).textTheme.titleMedium), _summary(_done!)],
          ],
        ),
      ),
    ],
  );
}
