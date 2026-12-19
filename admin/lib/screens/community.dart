// 커뮤니티 관리 (N7-1) — 신고된 글·댓글 처리: 되돌리기 · 숨기기 · 지우기 · 작성자 이용 제한
// 회원 ID는 보여 주지 않아요 (닉네임만). 바꾸는 일은 ops 이상, 지우기·이용 제한은 사유가 필요해요.
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

const _reasonLabels = {'spam': '광고·도배', 'abuse': '욕설·비방', 'adult': '음란', 'privacy': '개인정보', 'other': '기타'};
const _filters = {'reported': '신고됨', 'hidden': '숨김', 'recent': '최근 글·댓글'};

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.session});
  final Session session;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  String _filter = 'reported';

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Loader<Json>(
      key: ValueKey(_filter),
      load: () => session.call((api) => api.get('/admin/community', query: {'filter': _filter})),
      builder: (context, d, reload) {
        final items = (d['items'] as List).cast<Json>();
        return ListView(
          children: [
            PageHeader(
              '커뮤니티',
              subtitle: '신고 3명이면 앱에서 자동으로 숨겨져요 — 확인 후 되돌리거나 지워 주세요 (최대 100개)',
              actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SegmentedButton<String>(
                segments: [for (final e in _filters.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                selected: {_filter},
                onSelectionChanged: (v) => setState(() => _filter = v.first),
              ),
            ),
            const SizedBox(height: 8),
            if (items.isEmpty) ListTile(title: Text(_filter == 'reported' ? '처리할 신고가 없어요' : '없어요')),
            for (final it in items) _Item(item: it, session: session, reload: reload),
          ],
        );
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.session, required this.reload});
  final Json item;
  final Session session;
  final VoidCallback reload;

  String get _kind => item['kind'] as String;
  String get _what => _kind == 'post' ? '글' : '댓글';
  String get _path => '/admin/community/$_kind/${item['id']}';

  @override
  Widget build(BuildContext context) {
    final hidden = item['hidden'] as String?;
    final reasons = (item['reasons'] as Map).cast<String, Object?>();
    final banned = item['authorBannedUntil'] as String?;
    final canEdit = session.me!.canEdit;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 6, 24, 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(label: Text(_kind == 'post' ? '글 · ${item['tag']}' : '댓글'), visualDensity: VisualDensity.compact),
                Text('${item['nickname']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(when(item['createdAt'] as String?), style: Theme.of(context).textTheme.bodySmall),
                if (hidden != null)
                  Chip(
                    label: Text(hidden == 'reports' ? '신고로 자동 숨김' : '관리자가 숨김'),
                    backgroundColor: scheme.errorContainer,
                    visualDensity: VisualDensity.compact,
                  ),
                if (banned != null) Chip(label: Text('작성자 이용 제한 ~${banned.substring(0, 10)}'), visualDensity: VisualDensity.compact),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(item['text'] as String),
            if ((item['reports'] as int) > 0) ...[
              const SizedBox(height: 8),
              Text(
                '신고 ${item['reports']}건 — ${reasons.entries.map((e) => '${_reasonLabels[e.key] ?? e.key} ${e.value}').join(' · ')}',
                style: TextStyle(color: scheme.error),
              ),
            ],
            if (canEdit) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hidden != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('되돌리기 (문제 없음)'),
                      onPressed: () => _setHidden(context, false),
                    )
                  else
                    OutlinedButton.icon(
                      icon: const Icon(Icons.visibility_off_outlined),
                      label: const Text('숨기기'),
                      onPressed: () => _setHidden(context, true),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: Text('$_what 지우기'),
                    onPressed: () => _delete(context),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.block),
                    label: Text(banned == null ? '작성자 이용 제한' : '이용 제한 바꾸기·풀기'),
                    onPressed: () => _ban(context),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _setHidden(BuildContext context, bool hidden) async {
    if (await runAction(context, () => session.call((api) => api.put(_path, {'hidden': hidden})), done: hidden ? '숨겼어요' : '되돌렸어요 — 지금까지의 신고는 처리됨으로 바뀌어요')) reload();
  }

  Future<void> _delete(BuildContext context) async {
    final reason = await askReason(context, title: '$_what 지우기', warning: '지우면 되돌릴 수 없어요${_kind == 'post' ? ' (댓글·좋아요도 함께 지워져요)' : ''}.', action: '지우기');
    if (reason == null || !context.mounted) return;
    if (await runAction(context, () => session.call((api) => api.delete(_path, {'reason': reason})), done: '지웠어요')) reload();
  }

  Future<void> _ban(BuildContext context) async {
    final days = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('작성자 이용 제한 기간'),
        children: [
          for (final (d, label) in const [(1, '1일'), (7, '7일'), (30, '30일'), (365, '1년'), (0, '제한 풀기')])
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, d), child: Text(label)),
        ],
      ),
    );
    if (days == null || !context.mounted) return;
    final reason = await askReason(
      context,
      title: days == 0 ? '이용 제한 풀기' : '이용 제한 $days일',
      warning: days == 0 ? null : '그동안 이 회원은 글·댓글·좋아요·신고를 할 수 없어요.',
      action: days == 0 ? '풀기' : '제한하기',
    );
    if (reason == null || !context.mounted) return;
    if (await runAction(context, () => session.call((api) => api.put('$_path/ban', {'days': days, 'reason': reason})), done: days == 0 ? '이용 제한을 풀었어요' : '이용을 제한했어요')) reload();
  }
}
