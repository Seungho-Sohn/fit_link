// 운영자 전용관 견적 요청서 입력 검사 (F-B2B-3.1). 사업자 진위확인(국세청)은 서버가 생긴 뒤 — 여기서는 형식만 본다.

/// 사업자등록번호 10자리와 검증 숫자(마지막 자리) — 하이픈·공백은 무시한다
bool bizNoValid(String v) {
  final d = v.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^\d{10}$').hasMatch(d)) return false;
  final n = [for (final c in d.split('')) int.parse(c)];
  const w = [1, 3, 7, 1, 3, 7, 1, 3, 5];
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += n[i] * w[i];
  }
  sum += n[8] * 5 ~/ 10;
  return (10 - sum % 10) % 10 == n[9];
}

final _phone = RegExp(r'0\d{1,2}[\s-]?\d{3,4}[\s-]?\d{4}');

/// 연락처(휴대폰·지역번호 전화)가 들어 있는지
bool hasPhone(String v) => _phone.hasMatch(v);

typedef QuoteInput = ({String name, String bizNo, String contact});

/// 칸 이름 → 오류 문구 (문제가 없으면 빈 맵)
Map<String, String> quoteErrors(QuoteInput f) => {
      if (f.name.trim().isEmpty) 'name': '상호명을 적어 주세요',
      if (f.bizNo.trim().isEmpty)
        'bizNo': '사업자등록번호를 적어 주세요'
      else if (!bizNoValid(f.bizNo))
        'bizNo': '사업자등록번호 10자리를 확인해 주세요 (000-00-00000 형식, 숫자가 맞는지도 확인)',
      if (f.contact.trim().isEmpty)
        'contact': '대표자명과 연락처를 적어 주세요'
      else if (!hasPhone(f.contact))
        'contact': '연락처(전화번호)를 함께 적어 주세요 (예: 010-1234-5678)',
    };
