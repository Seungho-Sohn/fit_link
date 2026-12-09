// 제보 검토 — 헬스장·기구별 "있어요/없어요" 수, 이상한 제보 정리(사유 필수)
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/reports')),
    builder: (context, d, reload) {
      final rows = (d['reports'] as List).cast<Json>();
      return ListView(
        children: [
          PageHeader(
            '제보 검토',
            subtitle: '"없어요"가 2명 이상이고 "있어요"보다 많으면 앱에서 그 기구가 빠져요 (D-006)',
            actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
          ),
          if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('아직 제보가 없어요.')),
          for (final r in rows)
            ListTile(
              leading: Icon((r['no'] as int) >= 2 && (r['no'] as int) > (r['yes'] as int) ? Icons.warning_amber : Icons.check_circle_outline),
              title: Text('${r['gymName']} — ${r['gearName']}'),
              subtitle: Text('있어요 ${r['yes']} · 없어요 ${r['no']} · 마지막 ${when(r['lastAt'] as String?)}'),
              trailing: session.me!.canEdit
                  ? TextButton(
                      onPressed: () async {
                        final reason = await askReason(context, title: '제보 정리', warning: '이 기구의 제보 ${(r['yes'] as int) + (r['no'] as int)}건을 모두 지워요.', action: '정리');
                        if (reason == null || !context.mounted) return;
                        if (await runAction(context, () => session.call((api) => api.delete('/admin/reports/${r['gym']}/${r['gear']}', {'reason': reason})), done: '정리했어요')) reload();
                      },
                      child: const Text('정리'),
                    )
                  : null,
            ),
        ],
      );
    },
  );
}
