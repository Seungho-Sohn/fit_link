// AI 코치(데모)에 직접 입력한 글을 추천 질문([coachQ])과 연결한다. 진짜 AI가 아니라 핵심 단어 규칙이다.
import 'mock_data.dart';

/// 주간 리포트는 글 답변이 아니라 카드로 보여 주므로 [coachQ]에 없다.
const coachReportKey = 'report';

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^0-9a-z가-힣]'), '');

/// 위에서부터 먼저 맞는 규칙을 쓴다. 공백·문장부호를 뺀 글에 모든 정규식이 있어야 한다.
final _rules = <({String key, List<RegExp> all})>[
  (key: 'gym', all: [RegExp('헬스장|체육관'), RegExp('가도|갈까|갈만|가볼|어디|어느|근처|가까|열었|열린|여는|문연|문열|문닫|영업|운영|추천|지금|몇시')]),
  (key: 'gym', all: [RegExp('문연|문열|영업'), RegExp('곳|데')]),
  (key: 'today', all: [RegExp('오늘'), RegExp('운동'), RegExp('뭐|뭘|무슨|어떤|무엇|추천')]),
  (key: 'legs', all: [RegExp('하체'), RegExp('어떻게|채우|채워|부족|늘리|늘려|보완')]),
  (key: 'protein', all: [RegExp('단백질'), RegExp('얼마|몇|먹|섭취|권장|필요')]),
  (key: 'pr', all: [RegExp('1rm|원알엠'), RegExp('올리|올려|늘리|늘려|높이|높여')]),
  (key: coachReportKey, all: [RegExp('주간'), RegExp('리포트|보고서')]),
];

/// [text]에 맞는 추천 질문의 key. 없으면 null.
String? coachMatch(String text) {
  final t = _plain(text);
  if (t.isEmpty) return null;
  for (final q in coachQ) {
    if (_plain(q.question) == t) return q.key;
  }
  for (final r in _rules) {
    if (r.all.every((p) => p.hasMatch(t))) return r.key;
  }
  return null;
}
