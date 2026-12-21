// 헬스장 운영자 (N7-2, D-035) — 앱 운영자 전용관에서 온 신청을 서류·전화로 확인해 승인 · 해제,
// 운영자가 바꾼 보유 기구 기록 · 되돌리기, 확인 필요(운영자 목록에 있는데 회원 "없어요" 2명 이상)
// 신청서의 사업자등록번호·연락처는 확인 전화용이라 ops 이상만 봐요.
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const _statusLabels = {'pending': '확인 대기', 'approved': '승인됨', 'rejected': '거절됨', 'revoked': '해제됨'};
const _views = {'pending': '확인 대기', 'approved': '승인됨', 'all': '전체 신청', 'gear': '보유 기구 기록'};

class OperatorsScreen extends StatefulWidget {
  const OperatorsScreen({super.key, required this.session});
  final Session session;

  @override
  State<OperatorsScreen> createState() => _OperatorsScreenState();
}

class _OperatorsScreenState extends State<OperatorsScreen> {
  late String _view = widget.session.me!.canEdit ? 'pending' : 'gear';

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final canEdit = session.me!.canEdit;
    final views = {for (final e in _views.entries) if (canEdit || e.key == 'gear') e.key: e.value};
    return Loader<Json>(
      key: ValueKey(_view),
      load: () async {
        final catalog = await session.call((api) => api.get('/admin/catalog'));
        final data = _view == 'gear'
            ? await session.call((api) => api.get('/admin/operator-gear'))
            : await session.call((api) => api.get('/admin/operators', query: {'filter': _view}));
        return {...data, '_gear': catalog['gear']};
      },
      builder: (context, d, reload) {
        final names = {for (final g in (d['_gear'] as List).cast<Json>()) g['id'] as String: '${g['nameKo']} (${g['brand']})'};
        String gearName(String id) => names[id] ?? id;
        return ListView(
          children: [
            PageHeader(
              '운영자',
              subtitle: '신청이 오면 사업자등록증(이메일)이나 전화로 그 헬스장 운영자인지 확인한 뒤 승인해 주세요 — 승인된 운영자가 바꾼 보유 기구는 앱에 바로 반영돼요',
              actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SegmentedButton<String>(
                segments: [for (final e in views.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                selected: {_view},
                onSelectionChanged: (v) => setState(() => _view = v.first),
              ),
            ),
            const SizedBox(height: 8),
            if (_view == 'gear') ..._gear(context, d, gearName, reload) else ..._applications(context, d, reload),
          ],
        );
      },
    );
  }

  List<Widget> _applications(BuildContext context, Json d, VoidCallback reload) {
    final items = (d['items'] as List).cast<Json>();
    if (items.isEmpty) return [ListTile(title: Text(_view == 'pending' ? '확인할 신청이 없어요' : '없어요'))];
    return [for (final it in items) _Application(item: it, session: widget.session, reload: reload)];
  }

  List<Widget> _gear(BuildContext context, Json d, String Function(String) gearName, VoidCallback reload) {
    final check = (d['check'] as List).cast<Json>();
    final gyms = (d['gyms'] as List).cast<Json>();
    final log = (d['log'] as List).cast<Json>();
    final canEdit = widget.session.me!.canEdit;
    String list(Object? v) => v == null ? '기본 목록' : (v as List).isEmpty ? '없음' : [for (final id in v.cast<String>()) gearName(id)].join(', ');
    return [
      const _Title('확인 필요'),
      if (check.isEmpty) const ListTile(title: Text('없어요 — 운영자 목록과 회원 제보가 크게 다른 기구가 없어요')),
      for (final c in check)
        ListTile(
          leading: Icon(Icons.warning_amber_outlined, color: Theme.of(context).colorScheme.error),
          title: Text('${c['name']} · ${gearName(c['gear'] as String)}'),
          subtitle: Text('운영자 목록에는 있는데 회원 "없어요" ${c['missing']}명 · "있어요" ${c['present']}명 — 운영자에게 확인해 주세요 (앱 검색은 운영자 목록대로)'),
        ),
      const _Title('운영자가 등록한 헬스장'),
      if (gyms.isEmpty) const ListTile(title: Text('아직 없어요 — 모든 헬스장이 기본 목록(헬스장 · 기구 화면)을 써요')),
      for (final g in gyms)
        ListTile(
          title: Text('${g['name']} — 기구 ${(g['gear'] as List).length}대'),
          subtitle: Text('${list(g['gear'])}\n${when(g['updatedAt'] as String?)} · ${g['by'] ?? '탈퇴한 회원'}'),
          isThreeLine: true,
        ),
      const _Title('바뀐 기록 (최근 100개)'),
      if (log.isEmpty) const ListTile(title: Text('없어요')),
      for (final l in log)
        ListTile(
          title: Text('${l['name']} · ${when(l['at'] as String?)} · ${l['by']}'),
          subtitle: Text('전: ${list(l['prev'])}\n후: ${list(l['gear'])}'),
          isThreeLine: true,
          trailing: canEdit
              ? OutlinedButton(
                  onPressed: () async {
                    final reason = await askReason(context,
                        title: '이 변경 되돌리기', warning: '${l['name']}의 보유 기구를 "${list(l['prev'])}"(으)로 바꿔요. 앱에 바로 반영돼요.', action: '되돌리기');
                    if (reason == null || !context.mounted) return;
                    if (await runAction(context, () => widget.session.call((api) => api.post('/admin/operator-gear/${l['id']}/revert', {'reason': reason})), done: '되돌렸어요')) reload();
                  },
                  child: const Text('되돌리기'),
                )
              : null,
        ),
    ];
  }
}

class _Application extends StatelessWidget {
  const _Application({required this.item, required this.session, required this.reload});
  final Json item;
  final Session session;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final status = item['status'] as String;
    final note = item['note'] as String? ?? '';
    final reason = item['reason'] as String?;
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 6, 24, 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${item['gymName']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              Chip(label: Text(_statusLabels[status] ?? status), visualDensity: VisualDensity.compact),
              Text('신청 ${when(item['createdAt'] as String?)}', style: Theme.of(context).textTheme.bodySmall),
            ]),
            const SizedBox(height: 6),
            SelectableText('사업자등록번호 ${item['businessNo']} · 연락처 ${item['contact']}${item['nickname'] == null ? '' : ' · 닉네임 ${item['nickname']}'}'),
            if (note.isNotEmpty) Text('메모: $note'),
            if (reason != null) Text('사유: $reason', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (item['gear'] != null && status == 'approved') Text('이 헬스장 운영자 등록 기구 ${item['gear']}대'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (status == 'pending') ...[
                FilledButton.icon(icon: const Icon(Icons.check), label: const Text('승인'), onPressed: () => _decide(context, 'approved')),
                OutlinedButton.icon(icon: const Icon(Icons.close), label: const Text('거절'), onPressed: () => _decide(context, 'rejected')),
              ],
              if (status == 'approved') OutlinedButton.icon(icon: const Icon(Icons.block), label: const Text('운영자 해제'), onPressed: () => _decide(context, 'revoked')),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _decide(BuildContext context, String to) async {
    final path = '/admin/operators/${item['id']}';
    if (to == 'approved') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${item['gymName']} 운영자로 승인'),
          content: const Text('사업자등록증이나 전화로 이 헬스장 운영자인지 확인했나요? 승인하면 이 회원이 바꾼 보유 기구가 앱에 바로 반영돼요.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('승인')),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      if (await runAction(context, () => session.call((api) => api.put(path, {'status': 'approved'})), done: '승인했어요')) reload();
      return;
    }
    final reason = await askReason(context,
        title: to == 'rejected' ? '신청 거절' : '운영자 해제',
        warning: to == 'rejected' ? '사유는 신청한 회원에게 보여요.' : '해제하면 더는 보유 기구를 바꿀 수 없어요. 지금 등록된 목록은 그대로 남아요(필요하면 "보유 기구 기록"에서 되돌리기). 사유는 회원에게 보여요.',
        action: to == 'rejected' ? '거절' : '해제');
    if (reason == null || !context.mounted) return;
    if (await runAction(context, () => session.call((api) => api.put(path, {'status': to, 'reason': reason})), done: to == 'rejected' ? '거절했어요' : '해제했어요')) reload();
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 4), child: Text(text, style: Theme.of(context).textTheme.titleMedium));
}
