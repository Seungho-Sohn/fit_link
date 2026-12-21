// N7-3 PT 예약 요청 — 화면이 함께 쓰는 규칙 (서버 server/src/pt-api.ts와 같은 범위)
// 희망 시간: 1~3개, 지금 이후 ~ 30일 안, 30분 단위 (앱은 정시만 보여 줌) · 전화번호: 0으로 시작 9~11자리

const ptMaxSlots = 3, ptDaysAhead = 14;
const ptHours = [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22];
const ptGoals = ['근력·근비대', '다이어트', '체형교정', '재활·통증', '체력·건강'];
const ptSpecialties = ['웨이트', '근비대', '다이어트', '체형교정', '재활', '파워리프팅', '코어', '시니어', '여성 전문', '유산소'];

/// 고를 수 있는 날짜 (오늘부터 [ptDaysAhead]일)
List<DateTime> ptDays(DateTime now) => [for (int i = 0; i < ptDaysAhead; i++) DateTime(now.year, now.month, now.day + i)];

const _wd = ['월', '화', '수', '목', '금', '토', '일'];

String ptDayLabel(DateTime day, DateTime now) {
  final d = DateTime(day.year, day.month, day.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  return d == 0 ? '오늘' : d == 1 ? '내일' : _wd[day.weekday - 1];
}

/// 12월 23일(수) 18:00
String ptWhen(DateTime t) => '${t.month}월 ${t.day}일(${_wd[t.weekday - 1]}) ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// 숫자만 남긴 전화번호 (올바르지 않으면 null)
String? ptPhone(String v) {
  final d = v.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^0\d{8,10}$').hasMatch(d) ? d : null;
}

/// 01012345678 → 010-1234-5678
String ptPhoneLabel(String d) => switch (d.length) {
      11 => '${d.substring(0, 3)}-${d.substring(3, 7)}-${d.substring(7)}',
      10 when d.startsWith('02') => '${d.substring(0, 2)}-${d.substring(2, 6)}-${d.substring(6)}',
      10 => '${d.substring(0, 3)}-${d.substring(3, 6)}-${d.substring(6)}',
      9 => '${d.substring(0, 2)}-${d.substring(2, 5)}-${d.substring(5)}',
      _ => d,
    };

String ptPrice(int? won) => won == null ? '가격 상담' : '회당 ${won.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원';
