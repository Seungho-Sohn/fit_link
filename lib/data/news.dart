// 오늘의 헬스 소식 (F-HOME-10) — 짐비아가 직접 쓴 기사. 원본은 data/news.csv (책임자 검토),
// 앱 코드 news_data.dart 는 dart run tool/data/import_news.dart 로 만든다.
import 'news_data.dart';

export 'news_data.dart';

class NewsItem {
  final String id, category, emoji, title, summary, body, source;
  const NewsItem(this.id, this.category, this.emoji, this.title, this.summary, this.body, this.source);
}

/// [now] 날짜의 기사와 지난 [past]일의 기사 (날짜마다 차례로 돈다)
({NewsItem today, List<({DateTime day, NewsItem item})> past}) newsFor(DateTime now, {int past = 3, List<NewsItem> items = newsItems}) {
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
