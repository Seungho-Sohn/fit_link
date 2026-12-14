// AI 사용량 (N6) — 횟수·토큰만 (질문·답·사진은 서버에 저장하지 않음). 기능 켜기·끄기와 하루 횟수는 ops 이상이 바꾼다.
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const aiFeatures = {'coach': 'AI 코치 질문', 'inbody': '결과지 사진 읽기', 'gear': '기구 사진 인식'};

class AiUsageScreen extends StatelessWidget {
  const AiUsageScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/ai-usage')),
    builder: (context, d, reload) {
      final settings = (d['settings'] as Map).cast<String, dynamic>();
      final days = (d['days'] as List).cast<Json>();
      final users = {for (final u in (d['usersToday'] as List).cast<Json>()) u['feature'] as String: u};
      final today = {for (final r in days.where((r) => r['day'] == d['today'])) r['feature'] as String: r};
      return ListView(
        children: [
          PageHeader(
            'AI 사용량',
            subtitle: '횟수와 토큰 수만 보여요 — 질문·답·사진은 서버에 남지 않아요 (오늘 = 한국 날짜 ${d['today']})',
            actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final f in aiFeatures.keys)
                  SizedBox(
                    width: 280,
                    child: Card(
                      child: ListTile(
                        title: Text(aiFeatures[f]!),
                        subtitle: Text(
                          '오늘 ${today[f]?['calls'] ?? 0} / ${(settings[f] as Map)['dailyCap']}회 (실패 ${today[f]?['failures'] ?? 0})\n'
                          '쓴 사람 ${users[f]?['users'] ?? 0}명 · 한도까지 쓴 사람 ${users[f]?['reachedLimit'] ?? 0}명\n'
                          '${(settings[f] as Map)['on'] == true ? '켜짐' : '꺼짐'} · 사람별 하루 ${(settings[f] as Map)['perUser']}회',
                        ),
                        isThreeLine: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (session.me!.canEdit) _SettingsEditor(session: session, settings: settings, onSaved: reload),
          const Padding(padding: EdgeInsets.fromLTRB(24, 16, 24, 4), child: Text('최근 14일')),
          if (days.isEmpty) const ListTile(title: Text('아직 사용 기록이 없어요')),
          if (days.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('날짜')),
                  DataColumn(label: Text('기능')),
                  DataColumn(label: Text('호출'), numeric: true),
                  DataColumn(label: Text('실패'), numeric: true),
                  DataColumn(label: Text('입력 토큰'), numeric: true),
                  DataColumn(label: Text('출력 토큰'), numeric: true),
                ],
                rows: [
                  for (final r in days)
                    DataRow(cells: [
                      DataCell(Text(r['day'] as String)),
                      DataCell(Text(aiFeatures[r['feature']] ?? '${r['feature']}')),
                      DataCell(Text('${r['calls']}')),
                      DataCell(Text('${r['failures']}')),
                      DataCell(Text('${r['promptTokens']}')),
                      DataCell(Text('${r['completionTokens']}')),
                    ]),
                ],
              ),
            ),
          const SizedBox(height: 24),
        ],
      );
    },
  );
}

/// 켜기·끄기, 사람별 하루 횟수, 전체 하루 상한 — 앱 설정의 'ai' 값을 바꾼다 (감사 기록에 남음)
class _SettingsEditor extends StatefulWidget {
  const _SettingsEditor({required this.session, required this.settings, required this.onSaved});
  final Session session;
  final Map<String, dynamic> settings;
  final VoidCallback onSaved;

  @override
  State<_SettingsEditor> createState() => _SettingsEditorState();
}

class _SettingsEditorState extends State<_SettingsEditor> {
  late final Map<String, bool> _on = {for (final f in aiFeatures.keys) f: (widget.settings[f] as Map)['on'] == true};
  late final Map<String, TextEditingController> _per = {
    for (final f in aiFeatures.keys) f: TextEditingController(text: '${(widget.settings[f] as Map)['perUser']}'),
  };
  late final Map<String, TextEditingController> _cap = {
    for (final f in aiFeatures.keys) f: TextEditingController(text: '${(widget.settings[f] as Map)['dailyCap']}'),
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [..._per.values, ..._cap.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final value = <String, Object>{};
    for (final f in aiFeatures.keys) {
      final per = int.tryParse(_per[f]!.text.trim()), cap = int.tryParse(_cap[f]!.text.trim());
      if (per == null || per < 0 || per > 100 || cap == null || cap < 0 || cap > 100000) {
        toast(context, '${aiFeatures[f]}: 사람별은 0~100, 전체 상한은 0~100000으로 적어 주세요');
        return;
      }
      value[f] = {'on': _on[f]!, 'perUser': per, 'dailyCap': cap};
    }
    setState(() => _saving = true);
    try {
      await widget.session.call((api) => api.put('/admin/config/ai', {'value': value}));
      if (!mounted) return;
      toast(context, 'AI 설정을 저장했어요');
      widget.onSaved();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('설정 (Q-06 — 사람별 하루 횟수는 익명 사용자 포함, 한국 자정에 다시 채워짐)'),
          const SizedBox(height: 8),
          for (final f in aiFeatures.keys)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(width: 150, child: Text(aiFeatures[f]!)),
                  Switch(value: _on[f]!, onChanged: (v) => setState(() => _on[f] = v)),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 130,
                    child: TextField(controller: _per[f], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '사람별 하루', isDense: true, border: OutlineInputBorder())),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 150,
                    child: TextField(controller: _cap[f], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '전체 하루 상한', isDense: true, border: OutlineInputBorder())),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('저장')),
        ],
      ),
    ),
  );
}
