// 오늘의 헬스 소식 (F-HOME-10) — 짐파인드가 직접 쓴 기사. 원본은 data/news.csv (책임자 검토),
// 앱 코드 news_data.dart 는 dart run tool/data/import_news.dart 로 만든다.
import 'news_data.dart';

export 'news_data.dart';

class NewsItem {
  final String id, category, emoji, title, summary, body, source;

  /// 이 기사를 골라 보여 줄 관심 운동 (온보딩 3단계 보기 번호: 0 웨이트 · 1 홈트 · 2 유산소). 비어 있으면 모두에게.
  final List<int> interests;
  const NewsItem(this.id, this.category, this.emoji, this.title, this.summary, this.body, this.source, {this.interests = const []});
}

/// [now] 날짜의 기사와 지난 [past]일의 기사 (날짜마다 차례로 돈다).
/// [interest]가 있으면 그 관심 운동에 맞는 기사(관심 운동이 비어 있는 공통 기사 포함)만 돈다 — 일주일 분량이 안 되면 전체.
({NewsItem today, List<({DateTime day, NewsItem item})> past}) newsFor(DateTime now, {int past = 3, int? interest, List<NewsItem> items = newsItems}) {
  if (interest != null) {
    final mine = [for (final n in items) if (n.interests.isEmpty || n.interests.contains(interest)) n];
    if (mine.length >= 7) items = mine;
  }
  final day = DateTime(now.year, now.month, now.day);
  int index(DateTime d) => (d.difference(DateTime(2026, 1, 1)).inDays % items.length + items.length) % items.length;
  return (
    today: items[index(day)],
    past: [
      for (var k = 1; k <= past && k < items.length; k++)
        (day: DateTime(day.year, day.month, day.day - k), item: items[index(DateTime(day.year, day.month, day.day - k))]),
    ],
  );
}
