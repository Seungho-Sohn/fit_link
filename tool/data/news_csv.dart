// data/news.csv (오늘의 헬스 소식 기사) 검사와 lib/data/news_data.dart 생성 — 순수 Dart (테스트에서도 사용)
import 'package:fit_link/data/gym_data_csv.dart' show parseCsv;

const newsFile = 'news.csv';
const newsCols = ['기사ID', '분류', '아이콘', '제목', '요약', '본문', '참고 자료', '관심 운동'];

/// '관심 운동' 칸에 쓸 수 있는 값 (온보딩 3단계 보기 순서와 같다). 비워 두면 모든 회원에게.
const newsInterests = ['웨이트', '홈트', '유산소'];
const newsCategories = ['가이드라인', '운동팁', '영양', '회복'];
const maxTitle = 40, maxSummary = 100, maxBody = 1500;

typedef NewsRow = ({String id, String category, String emoji, String title, String summary, String body, String source, List<int> interests});

final _id = RegExp(r'^news-\d{2,}$');

({List<NewsRow>? rows, List<String> errors}) importNews(String text) {
  final errors = <String>[];
  final all = parseCsv(text);
  if (all.isEmpty) return (rows: null, errors: ['$newsFile: 내용이 없어요 (첫 줄은 머리글: ${newsCols.join(',')})']);
  final head = all.first.cells;
  final missing = [for (final c in newsCols) if (!head.contains(c)) c];
  if (missing.isNotEmpty) {
    return (rows: null, errors: ['$newsFile 1행: 머리글에 ${missing.map((c) => '"$c"').join(', ')} 열이 없어요 (필요한 열: ${newsCols.join(',')})']);
  }
  String cell(List<String> cells, String c) => head.indexOf(c) < cells.length ? cells[head.indexOf(c)] : '';
  final rows = <NewsRow>[];
  final ids = <String>{};
  for (final r in all.skip(1)) {
    final at = '$newsFile ${r.line}행';
    final v = {for (final c in newsCols) c: cell(r.cells, c)};
    final row = (
      id: v['기사ID']!,
      category: v['분류']!,
      emoji: v['아이콘']!,
      title: v['제목']!,
      summary: v['요약']!,
      body: v['본문']!.replaceAll('\r\n', '\n'),
      source: v['참고 자료']!,
      interests: [for (final t in v['관심 운동']!.split('·').map((t) => t.trim()).where((t) => t.isNotEmpty)) newsInterests.indexOf(t)],
    );
    final before = errors.length;
    if (!_id.hasMatch(row.id)) errors.add('$at: 기사ID "${row.id}"는 news-01 같은 형식이어야 해요');
    if (!ids.add(row.id)) errors.add('$at: 기사ID "${row.id}"가 앞에서 이미 쓰였어요');
    if (!newsCategories.contains(row.category)) errors.add('$at: 분류 "${row.category}"는 ${newsCategories.join('·')} 중 하나여야 해요');
    final badTags = v['관심 운동']!.split('·').map((t) => t.trim()).where((t) => t.isNotEmpty && !newsInterests.contains(t));
    if (badTags.isNotEmpty) errors.add('$at: 관심 운동 "${badTags.join('·')}"는 ${newsInterests.join('·')} 중에서 ·로 나눠 적어야 해요 (비우면 모든 회원)');
    if (row.emoji.isEmpty) errors.add('$at: 아이콘(이모지)이 비어 있어요');
    for (final (name, value, max) in [('제목', row.title, maxTitle), ('요약', row.summary, maxSummary), ('본문', row.body, maxBody)]) {
      if (value.isEmpty) errors.add('$at: $name이(가) 비어 있어요');
      if (value.length > max) errors.add('$at: $name은(는) $max자까지예요 (지금 ${value.length}자)');
    }
    if (errors.length == before) rows.add(row);
  }
  if (all.length < 2) errors.add('$newsFile: 기사가 하나도 없어요');
  return errors.isEmpty ? (rows: rows, errors: errors) : (rows: null, errors: errors);
}

String _str(String s) => "'${s.replaceAll(r'\', r'\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}'";

String generateNews(List<NewsRow> rows) {
  final b = StringBuffer()
    ..writeln('// 자동 생성 파일 — 직접 고치지 마세요.')
    ..writeln('// 원본: data/news.csv → dart run tool/data/import_news.dart')
    ..writeln("import 'news.dart';")
    ..writeln()
    ..writeln('const newsItems = <NewsItem>[');
  for (final r in rows) {
    b.writeln('  NewsItem(${_str(r.id)}, ${_str(r.category)}, ${_str(r.emoji)}, ${_str(r.title)}, ${_str(r.summary)}, ${_str(r.body)}, ${_str(r.source)}${r.interests.isEmpty ? '' : ', interests: ${r.interests}'}),');
  }
  b.writeln('];');
  return b.toString();
}
