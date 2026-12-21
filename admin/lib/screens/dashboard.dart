// 대시보드 — 집계만 (D-022: 개인 기록은 보여 주지 않음)
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/dashboard')),
    builder: (context, d, reload) {
      final tiles = <(String, Object?, String)>[
        ('사용자 (익명 포함)', d['users'], '앱을 한 번이라도 연 기기'),
        ('회원', d['members'], '카카오로 로그인'),
        ('기록 보관 동의', d['recordsConsent'], '서버에 기록을 두는 회원'),
        ('오늘 AI 사용', d['aiToday'], '코치·결과지·기구 (한국 날짜)'),
        ('처리할 신고', d['communityReported'], '커뮤니티 글·댓글'),
        ('오늘 새 글', d['posts1d'], '최근 24시간'),
        ('운영자 확인 대기', d['operatorsPending'], '운영자 메뉴에서 승인'),
        ('PT 요청 대기', d['ptPending'], '헬스장 운영자가 수락·거절'),
        ('푸시 받는 회원', d['pushMembers'], '알림을 켠 기기가 있는 회원'),
        ('오늘 보낸 푸시', d['pushSent1d'], '최근 24시간 · 실패 ${d['pushFailed1d'] ?? 0} · 대기 ${d['pushPending'] ?? 0}'),
        ('오늘 활성', d['active1d'], '최근 24시간'),
        ('7일 활성', d['active7d'], '최근 7일'),
        ('기구 제보', d['reports'], '전체'),
        ('7일 제보', d['reports7d'], '최근 7일'),
        ('헬스장', d['gyms'], '등록된 곳'),
        ('기구 모델', d['gear'], '카탈로그'),
        ('기준 데이터 버전', d['catalogVersion'], '바꿀 때마다 1씩 올라감'),
      ];
      return ListView(
        children: [
          PageHeader(
            '대시보드',
            subtitle: '숫자 집계만 보여요 — 개인 기록은 보여 주지 않아요',
            actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
          ),
          if (d['kakaoKeyMiss'] != null)
            Card(
              margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              color: Theme.of(context).colorScheme.errorContainer,
              child: const ListTile(
                leading: Icon(Icons.warning_amber),
                title: Text('카카오 로그인이 안 되고 있어요 — 카카오가 공개키를 바꾼 것 같아요'),
                subtitle: Text('로그인 설정 → [카카오 설정 바꾸기]에서 공개키를 다시 붙여 넣어 주세요.'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (label, value, note) in tiles)
                  SizedBox(
                    width: 200,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: Theme.of(context).textTheme.labelMedium),
                            const SizedBox(height: 6),
                            Text('${value ?? '—'}', style: Theme.of(context).textTheme.headlineMedium),
                            Text(note, style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
