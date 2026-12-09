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
