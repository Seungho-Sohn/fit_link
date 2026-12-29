import 'package:flutter/material.dart';
import '../../data/news.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 오늘의 헬스 소식 (F-HOME-10) — 짐파인드가 직접 쓴 기사, 날짜마다 차례로 ================= */
class NewsSection extends StatelessWidget {
  const NewsSection({super.key});

  String _fmt(DateTime d) => '${d.month}월 ${d.day}일';

  @override
  Widget build(BuildContext context) {
    final now = _s.now();
    final n = newsFor(now, interest: _s.interest);
    final feat = n.today;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Row(children: [
          const LiveDot(size: 6),
          const SizedBox(width: 7),
          Expanded(child: Text('오늘의 헬스 소식', style: F.inter(size: 12, w: FontWeight.w500))),
          Text('${_fmt(now)} · ${_s.interest == null ? '매일 바뀌어요' : '관심 운동 맞춤'}', style: F.inter(size: 9.5, color: C.textFaint)),
        ]),
      ),
      TapArea(
        label: '오늘의 헬스 소식, ${feat.title}, 자세히 보기',
        onTap: () => openNews(context, feat),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: C.goldDim), gradient: softGold(.10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              height: 120,
              decoration: const BoxDecoration(color: C.panel, border: Border(bottom: BorderSide(color: C.hairlineSoft))),
              child: Stack(children: [
                Center(child: Text(feat.emoji, style: const TextStyle(fontSize: 44))),
                Positioned(top: 0, left: 0, child: Container(color: C.gold, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), child: Text(feat.category, style: F.inter(size: 8.5, w: FontWeight.w700, color: C.ink, ls: .08)))),
                Positioned(top: 9, right: 11, child: Text('TODAY', style: F.serif(size: 11.5, w: FontWeight.w600, color: C.textDim, ls: .05))),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(feat.title, style: F.inter(size: 14.5, w: FontWeight.w500, h: 1.4)),
                const SizedBox(height: 8),
                Text(feat.summary, style: F.inter(size: 11, color: C.textDim, w: FontWeight.w300, h: 1.6)),
                const SizedBox(height: 11),
                Text('자세히 보기 ›', style: F.inter(size: 10, color: C.goldBright, ls: .06)),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      for (final p in n.past) _pastRow(context, p.day, p.item),
    ]);
  }

  Widget _pastRow(BuildContext context, DateTime d, NewsItem n) => TapArea(
        label: '${_fmt(d)} 소식, ${n.title}, 자세히 보기',
        onTap: () => openNews(context, n),
        child: Divided(
          top: true,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Row(children: [
            EmojiTile(n.emoji, size: 38, font: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.category, style: F.inter(size: 8.5, color: C.gold, ls: .1)),
                const SizedBox(height: 3),
                Text(n.title, style: F.inter(size: 11.5, h: 1.4)),
              ]),
            ),
            Text(_fmt(d), style: F.inter(size: 9, color: C.textFaint)),
          ]),
        ),
      );
}

/// 기사 전체 보기
void openNews(BuildContext context, NewsItem n) {
  showGoldSheet<void>(
    context,
    title: '${n.emoji} ${n.category}',
    body: (ctx, _) => SizedBox(
      width: double.infinity,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(n.title, style: F.serif(size: 20, h: 1.35)),
        const SizedBox(height: 14),
        for (final para in n.body.split('\n\n'))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(para, style: F.inter(size: 12.5, color: C.ivory, w: FontWeight.w300, h: 1.7)),
          ),
        if (n.source.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.hairlineSoft))),
            child: Text('참고: ${n.source}', style: F.inter(size: 10, color: C.textFaint, h: 1.5)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('짐파인드가 공개된 지침·연구를 바탕으로 쓴 일반 정보예요. 질환이나 부상이 있다면 의사·전문가와 상의하세요.', style: F.inter(size: 10, color: C.textFaint, h: 1.5)),
        ),
      ]),
    ),
  );
}
