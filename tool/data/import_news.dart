// data/news.csv 를 검사하고 lib/data/news_data.dart 를 다시 만든다.
//
//   dart run tool/data/import_news.dart
//
// 오류가 있으면 행 번호와 함께 알려 주고, 앱 코드는 바꾸지 않는다.
import 'dart:io';

import 'news_csv.dart';

const outFile = 'lib/data/news_data.dart';

void main() {
  final f = File('data/$newsFile');
  if (!f.existsSync()) {
    stderr.writeln('data/$newsFile 파일이 없어요. 프로젝트 폴더에서 실행했는지 확인해 주세요.');
    exit(2);
  }
  final r = importNews(f.readAsStringSync());
  if (r.rows == null) {
    stderr.writeln('기사에 고칠 곳이 ${r.errors.length}개 있어요. 앱 코드는 바꾸지 않았어요.\n');
    for (final e in r.errors) {
      stderr.writeln('  • $e');
    }
    exit(1);
  }
  final code = generateNews(r.rows!);
  final out = File(outFile);
  final changed = !out.existsSync() || out.readAsStringSync() != code;
  if (changed) out.writeAsStringSync(code);
  stdout.writeln('${changed ? '$outFile 를 새로 만들었어요' : '바뀐 내용이 없어요'} — 기사 ${r.rows!.length}개');
}
