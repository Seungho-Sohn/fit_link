// PT 예약 (N7-3, D-036) — 운영자가 올린 트레이너 목록과 헬스장별 요청 수 (최근 30일)
// 회원 전화번호·메모는 그 헬스장 운영자만 봐요 (여기엔 없음). 문제가 있는 트레이너는 숨기기(사유, ops 이상).
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

String won(Object? v) {
  if (v is! int) return '상담 후';
  final s = v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '회당 $s원';
}

class PtScreen extends StatelessWidget {
  const PtScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final canEdit = session.me!.canEdit;
    return Loader<Json>(
      load: () => session.call((api) => api.get('/admin/pt')),
      builder: (context, d, reload) {
        final gyms = (d['gyms'] as List).cast<Json>();
        final trainers = (d['trainers'] as List).cast<Json>();
        final scheme = Theme.of(context).colorScheme;
        return ListView(
          children: [
            PageHeader(
              'PT 예약',
              subtitle: '승인된 헬스장 운영자가 트레이너를 올리고, 회원 요청을 직접 수락·거절해요 — 결제는 현장 · 회원 연락처는 그 헬스장 운영자만 봐요',
              actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
            ),
            const _Title('헬스장별 요청 (최근 30일 + 기다리는 요청)'),
            if (gyms.isEmpty) const ListTile(title: Text('아직 요청이 없어요')),
            for (final g in gyms)
              ListTile(
                title: Text('${g['name']}'),
                subtitle: Text('기다림 ${g['pending']} · 수락 ${g['accepted']} · 거절 ${g['rejected']} · 회원 취소 ${g['canceled']}'),
                trailing: (g['pending'] as int) > 0 ? Icon(Icons.hourglass_top, color: scheme.primary) : null,
              ),
            const _Title('트레이너'),
            if (trainers.isEmpty) const ListTile(title: Text('아직 없어요 — 운영자가 앱 운영자 전용관에서 올려요')),
            for (final t in trainers)
              ListTile(
                title: Text('${t['name']} · ${t['gymName']}${t['hidden'] == true ? ' (숨김)' : ''}'),
                subtitle: Text([
                  [...(t['specialties'] as List).cast<String>(), won(t['price'])].join(' · '),
                  if ((t['intro'] as String).isNotEmpty) t['intro'] as String,
                  '최근 30일 요청 ${t['requests30d']}건 · 고친 때 ${when(t['updatedAt'] as String?)}',
                ].join('\n')),
                isThreeLine: true,
                trailing: canEdit
                    ? OutlinedButton(
                        onPressed: () async {
                          final hide = t['hidden'] != true;
                          final why = await askReason(context,
                              title: hide ? '${t['name']} 트레이너 숨기기' : '${t['name']} 트레이너 다시 보이기',
                              warning: hide ? '숨기면 앱 목록에서 빠지고 새 요청을 받지 않아요. 운영자는 숨김 표시로 봐요.' : null,
                              action: hide ? '숨기기' : '보이기');
                          if (why == null || !context.mounted) return;
                          if (await runAction(context, () => session.call((api) => api.put('/admin/pt/trainers/${t['id']}', {'hidden': hide, 'reason': why})),
                              done: hide ? '숨겼어요' : '다시 보이게 했어요')) {
                            reload();
                          }
                        },
                        child: Text(t['hidden'] == true ? '보이기' : '숨기기'),
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 4), child: Text(text, style: Theme.of(context).textTheme.titleMedium));
}
