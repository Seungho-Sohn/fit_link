# GYMVIA-5 기능 추적표 r2 (Excel) — 짐비아 2.x 기준 (현재 2.24.0)
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DOCS = os.path.join(ROOT, 'docs')
FIG = os.path.join(DOCS, '_그림')
sys.path.insert(0, HERE)
import re
from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.datavalidation import DataValidation
from openpyxl.formatting.rule import FormulaRule

OUT = os.path.join(DOCS, 'GYMVIA-5_기능추적표_r2.xlsx')
PROTO = os.path.join(ROOT, 'FIT_LINK_prototype.html')
FONT = '맑은 고딕'
WEB = 'https://seungho-sohn.github.io/fit_link/'

# ---------------- 기존 데이터(기능_구현현황 수정본) ----------------
from feature_rows import R as ROWS  # (번호, 기능, 실행 방법, 구현 상태, 세부 구분, 1.0.3 동작, 미구현 내용, 웹 주소)
import scope_v2  # 2.0.0 범위 조정(보류·변경·신규) 덧씌우기
ROWS = scope_v2.rows(ROWS)

AREA = {  # 번호: (코드, 원본 위치 기본값, 코드 위치 기본값)
    '1': ('APP', '온보딩 오버레이 · renderOb()', 'lib/screens/onboarding.dart'),
    '2': ('HOME', 'tab-home', 'lib/screens/home_screen.dart'),
    '3': ('SIG', 'tab-gear · goTo()', 'lib/screens/gear_flow.dart'),
    '4': ('COACH', 'tab-coach', 'lib/screens/coach_screen.dart'),
    '5': ('INB', 'tab-inbody · openInbody()', 'lib/screens/inbody_screen.dart'),
    '6': ('COMM', 'tab-comm · commView()', 'lib/screens/community_screen.dart'),
    '7': ('MKT', 'tab-market · goMarket()', 'lib/screens/market_screen.dart'),
    '8': ('B2B', "tab-market · goMarket('b2b')", 'lib/screens/b2b_screen.dart'),
    '9': ('DLV', 'tab-delivery · goDeliv()', 'lib/screens/delivery_screen.dart'),
    '10': ('CAL', 'tab-cal · goCal()', 'lib/screens/calorie_screen.dart'),
    '11': ('MY', 'tab-my · tab-points', 'lib/screens/my_screen.dart'),
    '12': ('SYS', '— (원본에 없음)', ''),
}

NEW_ = '— (원본에 없음)'
DONE = '현재 유지'
# 번호: (원본 위치, 코드 위치, 목표 동작, 설계 위치, 인터페이스·데이터, 비용, 단계, 결정, 비고)
# None = 기본값 사용
X = {
 '1.1': ('renderOb() · obNext()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '1.1.1': ('fpick() · obNext()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '1.1.2': ('fpick()', None, '선택한 운동 빈도를 루틴 추천(F-HOME-11)에 반영', '3-2', 'AppState(온보딩 답변)', '없음', '3단계 AI', '', '원본도 반영 안 함'),
 '1.1.3': ('fpick()', None, '관심 운동을 루틴·피드 추천에 반영', '3-2', 'AppState(온보딩 답변)', '없음', '3단계 AI', '', '원본도 반영 안 함'),
 '1.1.4': ('obNext()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '1.1.5': ('finishOnboard()', 'lib/screens/onboarding.dart · lib/state/app_state.dart', DONE, '3-2', 'AppState(goal)', '—', '완료', '', ''),
 '1.2': (NEW_, 'lib/state/app_state.dart · lib/state/persistence.dart', '계정 서버 동기화로 기기 변경 시에도 복원, 운동 기록·챌린지·물 섭취 저장 추가', '3-2, 3-4', 'shared_preferences → Firestore users/{uid}', 'C-2', '1단계 기반', '', ''),
 '1.3': (NEW_, 'lib/main.dart · lib/services/gear_cloud.dart', '익명 계정 → 카카오·이메일 계정 연결', '3-3, 3-6', 'Firebase Auth', 'C-2, C-12', '1단계 기반', 'D-004', ''),
 '1.4': ('— (원본은 switchTab()만, 주소 없음)', 'lib/state/routes.dart · lib/state/router.dart', DONE, '3-2, 3-5', '웹 주소(#/…)', '—', '완료', '', ''),
 '2.1': ('tab-home 상단 인사', None, '시간대별 인사, 출석·운동 기록으로 연속 일수 계산', '3-2', 'AppState 출석·운동 기록', '없음', '1단계 기반', '', ''),
 '2.2': ('tab-home 오늘 목표 카드', None, '칼로리 기록(F-CAL-3)과 연결해 섭취·목표 실제 계산', '3-2', 'AppState 식사 기록', '없음', '3단계 AI', '', ''),
 '2.3': ('openGear()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '2.4': ('openCoach()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '2.5': ("switchTab('cal'·'comm'·'market')", None, DONE, '3-2', '—', '—', '완료', '', ''),
 '2.6': ('renderGyms() · setPref()', 'lib/screens/home_screen.dart · lib/data/gym_data.dart', '실시간 인원 없이 거리·운영 시간·보유 기구 기준 추천 (범위 결정 필요)', '3-2, 3-4', 'Firestore gyms', '없음', '미정', 'D-007', '4번 3장 Q-08'),
 '2.6.1': ('setPref()', None, DONE, '3-2', '—', '—', '완료', '', '인원 값은 고정 데이터'),
 '2.6.2': ('renderGyms()', 'lib/screens/home_screen.dart · lib/services/location.dart', DONE, '3-2', '—', '—', '완료', '', '인원 값은 고정 데이터'),
 '2.6.3': ('renderGyms()', 'data/gyms.csv', '만들지 않음', '—', '—', '없음', '범위 제외', 'D-007', ''),
 '2.7': ('tab-home 운동 메이트', None, '같은 헬스장·목표의 실제 회원 매칭', '3-3, 3-4', '매칭 함수 · Firestore mates', 'C-2', '2단계 공유', '', ''),
 '2.7.1': ('mateReq()', None, '신청 전달·수락, 푸시 알림', '3-3, 3-5', 'Firestore mate_requests · FCM', 'C-2', '2단계 공유', '', ''),
 '2.8': ('tab-home 리워드 챌린지', None, '참여·진행률·순위 서버 집계', '3-3, 3-4', 'Firestore challenges', 'C-2', '2단계 공유', '', ''),
 '2.8.1': ('tab-home 오늘 운동 인증하기', None, '운동 인증 글(F-COMM-1.1)과 연결해 진행률·포인트 지급', '3-3', 'Firestore challenges · 포인트 함수', 'C-2', '2단계 공유', '', ''),
 '2.9': ('tab-home 스마트 리마인더', None, '설정한 시간에 푸시 알림', '3-3, 3-5', '예약 함수 · FCM', 'C-2, C-12', '2단계 공유', '', ''),
 '2.10': ('renderNews()', 'lib/screens/home/news_section.dart', '직접 작성 기사 또는 제휴 기사 연결', '3-4', 'Firestore news', 'C-10', '2단계 공유', '', '직접 작성 시 비용 없음'),
 '2.11': ('tab-home AI 적응형 루틴', None, '목표·기구 카탈로그 기반 규칙 생성 루틴', '3-2, 3-3', 'gear_catalog · 운동 기록', 'C-1', '3단계 AI', 'D-008', 'B안: 규칙 기반 → AI 비용 없음'),
 '2.12': ('toggleSet() · startRest() · addSet()', 'lib/screens/home/workout_log_section.dart', '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '2.12.1': ('toggleSet() · startRest() · skipRest() · endRest()', 'lib/screens/home/workout_log_section.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '2.12.2': ('toggleSet()', 'lib/screens/home/workout_log_section.dart · lib/state/app_state.dart', DONE, '3-2', 'AppState 미션', '—', '완료', '', ''),
 '2.12.3': ('addSet()', 'lib/screens/home/workout_log_section.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '2.12.4': ('—', 'lib/screens/home/workout_log_section.dart', '세트·무게 기록 저장, 운동 종목 선택', '3-2, 3-4', 'AppState → Firestore workouts', 'C-2', '1단계 기반', '', ''),
 '2.13': ('tab-home 이번 주 운동', 'lib/screens/home/progress_section.dart', '저장된 운동 기록(F-HOME-12.4)으로 주간 볼륨·PR·순위 계산', '3-2', '운동 기록', '없음', '1단계 기반', '', ''),
 '2.14': ('tab-home 눈바디', 'lib/screens/home/body_section.dart', '눈바디 사진 + ML Kit 포즈 정렬, 체성분은 Health Connect·직접 입력', '3-2', 'ML Kit · Health Connect', 'C-1, C-9', '3단계 AI', 'D-008', 'B안: ML Kit·Health Connect → 비용 없음'),
 '2.14.1': ('openInbody()', 'lib/screens/home/body_section.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '2.15': ('calc1RM() · renderPlates()', 'lib/screens/home/strength_tools.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '2.16': ('renderTrainers()', 'lib/screens/home/trainer_section.dart', '제휴 트레이너 실제 데이터', '3-4', 'Firestore trainers', 'C-2', '4단계 결제', '', ''),
 '2.16.1': ('openBook() · pickDay() · pickSlot() · renderBkDate() · renderBkSlots()', 'lib/screens/home/trainer_section.dart', '실제 예약 가능 시간 조회', '3-4, 3-5', 'Firestore trainers/{id}/slots', 'C-2', '4단계 결제', '', ''),
 '2.16.2': ('confirmBook() · updateBookBtn() · closeBook()', 'lib/screens/home/trainer_section.dart', '예약 저장·트레이너 알림, 유료 PT 결제', '3-3, 3-5', 'createBooking 함수 · 토스페이먼츠', 'C-2, C-3, C-4', '4단계 결제', '', ''),
 '2.17': ('tab-home 근육 밸런스', 'lib/screens/home/muscle_map.dart', '운동 기록으로 부위별 세트 수 계산', '3-2', '운동 기록', '없음', '1단계 기반', '', ''),
 '2.18': ('applyProg()', 'lib/screens/home/programs_section.dart', '선택 프로그램을 루틴·운동 기록에 반영·저장', '3-2', 'AppState 루틴', '없음', '1단계 기반', '', ''),
 '2.19': ('pickWatch() · syncWatch()', 'lib/screens/home/watch_section.dart', '갤럭시워치는 Health Connect, 애플워치는 HealthKit 연동', '3-2, 3-5', 'Health Connect · HealthKit', 'C-7, C-12', '3단계 AI', 'D-008', ''),
 '3.1': ('goTo(1)', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '3.1.1': ('goTo(1) 사진 영역', 'lib/screens/gear_flow.dart · lib/services/photo_picker.dart', DONE, '3-2', 'image_picker', '—', '완료', '', ''),
 '3.1.2': (NEW_, None, DONE, '3-2', '—', '—', '완료', '', ''),
 '3.2': ('goTo(2) · replayLog()', None, '실제 인식 결과가 나올 때까지 진행 표시', '3-2', 'GearRecognizer', '—', '3단계 AI', '', ''),
 '3.2.1': ('goTo(2) 분석 로그', 'lib/services/gear_recognizer.dart', 'ML Kit 로고 글자 인식 + 실패 시 서버 Claude Haiku', '3-2, 3-3, 3-5', 'recognizeGear 함수 · Claude API · ML Kit', 'C-1, C-2', '3단계 AI', 'D-008', '사람 확인 단계(3.3) 유지'),
 '3.3': ('— (원본은 결과 바로 표시)', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '3.3.1': (NEW_, 'lib/screens/gear_flow.dart · lib/data/equipment.dart', DONE, '3-2', 'gear_catalog', '—', '완료', '', ''),
 '3.3.2': (NEW_, 'lib/screens/gear_flow.dart · lib/data/equipment.dart', DONE, '3-2', 'gear_catalog', '—', '완료', '', ''),
 '3.3.3': ('— (원본은 화면 안 고정값)', 'data/gear_catalog.csv → lib/data/gym_data.dart', '실제 기구 카탈로그를 서버에서 관리', '3-4, 3-7', 'Firestore gear_catalog (CSV 가져오기)', 'C-2', '2단계 공유', 'D-003', ''),
 '3.4': ('goTo(4)', 'lib/screens/gear_flow.dart · lib/data/equipment.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '3.4.1': ('goTo(4) 매칭 목록', 'lib/data/equipment.dart (matchGyms · matchLevel)', DONE, '3-2', 'gymGearNow', '—', '완료', '', ''),
 '3.4.2': ('goTo(4) 필터', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '3.4.3': ('goTo(4) 거리 표시', 'lib/services/location.dart', DONE, '3-2', 'geolocator', '—', '완료', '', ''),
 '3.4.4': (NEW_, 'lib/state/app_state.dart (gearSource)', DONE, '3-2', 'GearSource', '—', '완료', 'D-005', ''),
 '3.4.5': ('— (원본은 화면 안 고정값)', 'data/gyms.csv · data/gym_gear.csv', '제휴 헬스장 실제 데이터 + 운영자 등록', '3-4, 3-7', 'Firestore gyms · gym_gear', 'C-2', '2단계 공유', 'D-003', ''),
 '3.5': ('goTo(5)', 'lib/widgets/gym_map.dart', '상용 지도 타일 제공 업체로 교체', '3-2, 3-5', '지도 타일 API', 'C-8', '5단계 출시', 'D-002', '현재 OpenStreetMap 공개 타일'),
 '3.6': ('goTo(6)', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '3.6.1': ('goTo(6) 길찾기', None, DONE, '3-5', '카카오맵 길찾기 링크', 'C-12', '완료', '', ''),
 '3.6.2': ("switchTab('market')", None, '인식한 기구와 관련된 상품 추천', '3-2', 'Firestore products', '없음', '4단계 결제', '', ''),
 '3.6.3': (NEW_, 'lib/screens/gear_flow.dart · lib/state/app_state.dart (reportGear)', DONE, '3-2', 'AppState gearReports', '—', '완료', 'D-006', ''),
 '3.6.4': (NEW_, 'lib/services/gear_cloud.dart · firestore.rules', DONE, '3-4, 3-6', 'Firestore gear_reports', 'C-2', '완료', 'D-005, D-006', 'Firebase 무료 한도 안'),
 '3.6.5': (NEW_, 'lib/screens/my_screen.dart · web/privacy.html (feat/privacy 브랜치)', '내 제보 지우기, 개인정보 처리방침 공개', '3-6', 'gear_reports 삭제 (deleteMine)', '없음', '1단계 기반', '', '1.0.4 포함 예정 — 문의처 확정 필요'),
 '4.1': ('askCoach()', None, '추천 질문은 템플릿 답변', '3-2', '—', 'C-1', '3단계 AI', 'D-008', 'B안: 템플릿 → AI 비용 없음'),
 '4.2': ('coachSend() · coachAppend()', None, '서버 askCoach 함수 → Claude Haiku, 하루 질문 수 제한', '3-3, 3-5', 'askCoach 함수 · Claude API', 'C-1, C-2', '3단계 AI', 'D-008', ''),
 '4.3': ('coachReport()', None, '운동 기록 기반 템플릿 리포트 + Batch Haiku 문장 다듬기', '3-3', '예약 함수(주 1회) · Claude Batch', 'C-1, C-2', '3단계 AI', 'D-008', ''),
 '4.4': ('openLive() · renderLive()', 'lib/screens/coach_screen.dart', '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '4.4.1': ('liveAction() · liveEndRest()', 'lib/screens/coach_screen.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '4.4.2': ('renderLive()', 'lib/screens/coach_screen.dart', '워치 심박(Health Connect) + 존별 문구 템플릿, 자세는 ML Kit', '3-2', 'Health Connect · ML Kit', 'C-1, C-7', '3단계 AI', 'D-008', 'B안: 템플릿·ML Kit → AI 비용 없음'),
 '5.1': ('openInbody()', None, '결과지 글자 인식·Health Connect·직접 입력으로 체성분 입력', '3-2, 3-4', 'ML Kit 글자 인식 · Health Connect', 'C-9', '3단계 AI', 'D-008', 'B안: 인바디 API 불필요'),
 '5.2': ('askInbodyCoach()', None, '표준 범위 비교 규칙 기반 해설', '3-2', '—', 'C-1', '3단계 AI', 'D-008', 'B안: 규칙 기반 → AI 비용 없음'),
 '6.1': ('renderFeed()', None, '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '6.1.1': ('openCompose() · pickCompTag() · postCompose() · closeCompose()', 'lib/screens/community_screen.dart · lib/state/app_state.dart (addPost)', DONE, '3-2', 'AppState posts', '—', '완료', '', ''),
 '6.1.2': ('openCompose() 사진 버튼', None, '사진 업로드·썸네일 자동 생성', '3-3, 3-4', 'Cloud Storage', 'C-2', '2단계 공유', '', ''),
 '6.1.3': ('toggleLike()', None, DONE, '3-2', 'AppState likes', '—', '완료', '', ''),
 '6.1.4': ('openCmt() · renderCmt() · postCmt() · closeCmt()', None, DONE, '3-2', 'AppState comments', '—', '완료', '', ''),
 '6.1.5': ('renderFeed() 공유 버튼', None, '글 공유 링크(웹 주소)', '3-5', '웹 주소 #/comm/…', '없음', '2단계 공유', '', ''),
 '6.1.6': ('—', None, '글·댓글·좋아요 서버 공유, 신고', '3-3, 3-4, 3-6', 'Firestore posts · comments', 'C-2', '2단계 공유', '', ''),
 '6.2': ('renderChal() · joinChal()', None, '참여·진행률 저장, 인증·보상 서버 처리', '3-3, 3-4', 'Firestore challenges', 'C-2', '2단계 공유', '', ''),
 '6.3': ('renderGroup() · joinGroup()', None, '그룹 참여 저장, 그룹 게시판', '3-3, 3-4', 'Firestore groups', 'C-2', '2단계 공유', '', ''),
 '6.4': ('renderRank()', None, '포인트·운동량 기반 지역 랭킹 집계', '3-3, 3-4', '집계 함수 · Firestore rankings', 'C-2', '2단계 공유', '', ''),
 '7.1': ('renderProducts() · pickCat() · productCard()', None, DONE, '3-2', '—', '—', '완료', '', '상품 데이터는 목업(F-MKT-4)'),
 '7.2': ("goMarket('b2b')", None, DONE, '3-2', '—', '—', '완료', '', ''),
 '7.3': ('renderDeals() · tickDeal()', None, '특가 가격을 장바구니·주문에 적용, 서버가 가격 확인', '3-3', 'createOrder 함수', 'C-2', '4단계 결제', '', '원본도 정가로 담김'),
 '7.4': ('renderSellers() · openStore()', None, '실제 판매자·상품 데이터', '3-4', 'Firestore sellers · products', 'C-2', '4단계 결제', '', ''),
 '7.5': ("openProduct() · openStoreFromPdp() · goMarket('detail')", None, '실제 리뷰 작성·표시', '3-4', 'Firestore reviews', 'C-2', '4단계 결제', '', ''),
 '7.5.1': ('addToCart() · changeQty() · updateBadge()', None, DONE, '3-2', 'AppState cart', '—', '완료', '', ''),
 '7.6': ("renderCart() · removeItem() · cartTotal() · goMarket('cart')", None, DONE, '3-2', 'AppState cart', '—', '완료', '', ''),
 '7.7': ("checkout() · goMarket('done')", None, '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '7.7.1': ('checkout()', None, '토스페이먼츠 결제창 + 서버 결제 승인', '3-3, 3-5, 3-6', 'createOrder · confirmPayment 함수 · 토스페이먼츠', 'C-2, C-3, C-4, C-5', '4단계 결제', '', ''),
 '7.7.2': ("goMarket('done') 배송 안내", None, '주문·배송 상태 관리, 택배 조회', '3-3, 3-5', 'Firestore orders · 택배 조회 API', 'C-2, C-11', '4단계 결제', '', ''),
 '8.1': ('renderB2B() · pickB2B()', None, '실제 상업용 기구 데이터', '3-4', 'Firestore b2b_products', 'C-2', '4단계 결제', '', ''),
 '8.1.1': ('renderB2B() 견적담기', None, '견적 목록을 견적 요청서에 자동 포함', '3-2, 3-4', 'Firestore quotes', 'C-2', '4단계 결제', '', ''),
 '8.2': (NEW_, 'lib/screens/market_b2b.dart · lib/state/app_state.dart (registerGymGear)', DONE, '3-2', 'AppState operatorGear', '—', '완료', 'D-005', '기기 저장'),
 '8.2.1': (NEW_, 'lib/state/app_state.dart (myGym)', '국세청 사업자 진위확인 후 운영자 권한 부여, 등록 기구 서버 공유', '3-3, 3-6', 'verifyBusiness 함수 · 국세청 API · Firestore gym_gear', 'C-2, C-12', '2단계 공유', 'D-005', ''),
 '8.3': ("goMarket('b2bform') · fpick() · fmulti()", None, '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '8.3.1': ("goMarket('b2bdone')", None, '필수 항목·형식 검사', '3-2', '—', '없음', '2단계 공유', '', '원본도 검사 없음'),
 '8.3.2': ("goMarket('b2bdone')", None, '견적 요청 저장·담당자 알림, 접수번호 발급', '3-3, 3-5', 'submitQuote 함수 · Firestore quotes', 'C-2', '2단계 공유', '', ''),
 '8.4': ("renderUsed() · pickUsed() · goMarket('used')", None, '실제 매물 등록·사진', '3-3, 3-4', 'Firestore used_items · Cloud Storage', 'C-2', '2단계 공유', '', ''),
 '8.4.1': ('renderUsed() 채팅 버튼', None, '판매자 채팅', '3-3, 3-4', 'Firestore chats · FCM', 'C-2', '2단계 공유', '', ''),
 '8.4.2': ("goMarket('b2bform')", None, '매물 등록 양식', '3-2, 3-4', 'Firestore used_items', 'C-2', '2단계 공유', '', ''),
 '8.5': ("goMarket('b2bform')", None, '인테리어·시공, 트레이너 채용 전용 양식 (범위 결정 필요)', '3-2', '—', '없음', '미정', '', '4번 3장 Q-09'),
 '8.6': ("goMarket('dash')", None, '실제 매출·회원 데이터 연동 (헬스장 관리 시스템 제휴)', '3-4, 3-5', '제휴 API', '미집계', '미정', '', '제휴 조건 필요 · 4번 3장 Q-09'),
 '8.6.1': (NEW_, 'lib/screens/market_b2b.dart', DONE, '3-2', 'gearReportCount', '—', '완료', '', ''),
 '8.6.2': ("goMarket('dash') A/S·회원 버튼", None, 'A/S 접수·회원 관리', '3-3, 3-4', 'Firestore as_requests', 'C-2', '미정', '', '4번 3장 Q-09'),
 '9.1': ('renderDShops()', None, '실제 매장·메뉴 데이터', '3-4', 'Firestore stores · menus', 'C-2', '4단계 결제', '', ''),
 '9.1.1': ('setDSort() · renderDShops()', None, DONE, '3-2', '—', '—', '완료', '', ''),
 '9.1.2': ('favToggle() · toggleFavView() · dShopFav()', None, DONE, '3-2', 'AppState favorites', '—', '완료', '', ''),
 '9.2': ('tab-delivery FIT 클럽 배너', None, '정기 구독 결제·회원 상태 관리', '3-3, 3-5', '토스페이먼츠 자동결제 · Firestore subscriptions', 'C-3, C-4, C-5', '4단계 결제', '', ''),
 '9.3': ("goDeliv('store') · renderDMenu()", None, DONE, '3-2', '—', '—', '완료', '', '매장·메뉴는 목업(F-DLV-1)'),
 '9.3.1': ('dAdd() · updateDFoot()', None, DONE, '3-2', 'AppState dCart', '—', '완료', '', ''),
 '9.3.2': ('reorderLast()', None, DONE, '3-2', 'AppState dCart', '—', '완료', '', ''),
 '9.4': ("renderDCart() · dQty() · goDeliv('cart')", None, DONE, '3-2', 'AppState dCart', '—', '완료', '', ''),
 '9.5': ("goDeliv('pay') · renderDPay()", None, '하위 기능 참조', '3-2', '—', '—', '—', '', ''),
 '9.5.1': ('delivMode()', None, '선택값을 주문 정보로 전달', '3-5', 'createOrder 함수', 'C-2', '4단계 결제', '', ''),
 '9.5.2': ('dTotal() · toggleDPts() · placeDOrder() · spendPoints() · earnPoints()', 'lib/screens/delivery_screen.dart · lib/state/app_state.dart (payCalc)', '포인트 차감·적립을 서버에서 처리 (조작 방지)', '3-3, 3-4', '포인트 함수 · Firestore point_logs', 'C-2', '1단계 기반', '', ''),
 '9.5.3': ('placeDOrder()', None, '결제 승인 + 매장·배달 대행 주문 전달', '3-3, 3-5', 'confirmPayment 함수 · 토스페이먼츠 · 배달 대행 API', 'C-2, C-3, C-4, C-5', '4단계 결제', '', ''),
 '9.6': ("goDeliv('done')", None, '실시간 배달 상태 (배달 대행 연동)', '3-5', '배달 대행 API · FCM', '미집계', '4단계 결제', '', '제휴 조건 필요'),
 '10.1': ('goCal(1)', None, '사진 선택 연결 (photo_picker 재사용)', '3-2', 'image_picker', '없음', '3단계 AI', '', ''),
 '10.2': ('goCal(2) · goCal(3)', None, '휴대폰 안 분류 + 식약처 DB, 실패 시 Claude Haiku', '3-2, 3-3, 3-5', 'recognizeFood 함수 · 식약처 DB · Claude API', 'C-1, C-2, C-12', '3단계 AI', 'D-008', '사람 확인 단계 유지'),
 '10.3': ('goCal(4)', None, '식사 기록 저장·하루 합계 계산', '3-2, 3-4', 'AppState → Firestore meals', 'C-2', '3단계 AI', '', ''),
 '10.3.1': ('renderWater() · setWater()', None, '물 섭취 저장', '3-2', 'AppState', '없음', '1단계 기반', '', ''),
 '10.3.2': ("switchTab('market')", None, DONE, '3-2', '—', '—', '완료', '', ''),
 '11.1': ('tab-my 프로필 · myName', None, '배지 획득 조건 계산', '3-2', 'AppState', '없음', '2단계 공유', '', ''),
 '11.2': ('tab-my 메뉴 · myReorder() · myOrders', None, '각 메뉴를 실제 기록(챌린지·찜·인식 이력·식단·알림 설정)과 연결', '3-2', 'AppState · Firestore', '없음', '2단계 공유', '', ''),
 '11.3': ('openPoints() · renderPoints()', None, '포인트 원장을 서버에서 관리', '3-3, 3-4', 'Firestore point_logs', 'C-2', '1단계 기반', '', ''),
 '11.3.1': ('updatePointsUI() · curTierIdx() · lvOf()', None, '서버 포인트 원장 기준 등급', '3-3, 3-4', '포인트 함수 · Firestore point_logs', 'C-2', '1단계 기반', '', ''),
 '11.3.2': ('attendCheck()', 'lib/screens/my_screen.dart · lib/state/app_state.dart (attend)', '출석 확인·적립을 서버에서 처리', '3-3', '포인트 함수', 'C-2', '1단계 기반', '', ''),
 '11.3.3': ('renderMissions() · claimStamp()', 'lib/screens/my_screen.dart · lib/state/app_state.dart (missions)', '미션 진행·보너스 지급을 서버에서 처리', '3-3', '포인트 함수', 'C-2', '1단계 기반', '', ''),
 '11.3.4': ('renderPtDeals() · redeemDeal()', None, '서버 차감 + 실제 상품 발송', '3-3, 3-5', 'redeemPoints 함수', 'C-2', '4단계 결제', '', ''),
 '11.3.5': ('earnPoints() 리뷰 미션', None, '리뷰 작성 화면(F-MKT-5)과 연결', '3-2', 'Firestore reviews', 'C-2', '4단계 결제', '', ''),
 '11.3.6': ("switchTab('comm')", None, DONE, '3-2', '—', '—', '완료', '', ''),
 '11.3.7': ('tab-points 친구 초대', None, '초대 코드·가입 보상', '3-3, 3-4', '보상 함수 · Firestore invites', 'C-2', '2단계 공유', '', ''),
 '11.3.8': ('renderPoints() · fmtP()', None, '서버 원장 기준 내역', '3-4', 'Firestore point_logs', 'C-2', '1단계 기반', '', ''),
 '12.1': (NEW_, 'android/app/build.gradle.kts · .github/workflows/release.yml', 'Play 스토어 출시', '3-7', 'Google Play', 'C-6', '5단계 출시', '', ''),
 '12.2': (NEW_, '.github/workflows/ci.yml', DONE, '3-7', 'GitHub Pages', '—', '완료', '', ''),
 '12.3': (NEW_, 'lib/state/routes.dart (AppPage.parent) · lib/main.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '12.4': (NEW_, 'lib/widgets/common.dart (TapArea) · test/a11y_test.dart', DONE, '3-2', '—', '—', '완료', '', 'WCAG 2.2 AA'),
 '12.5': (NEW_, 'lib/state/app_state.dart · lib/services/gear_cloud.dart', DONE, '3-2', '—', '—', '완료', '', ''),
 '12.6': (NEW_, '—', 'App Check(Play Integrity) 적용', '3-6', 'App Check', 'C-6', '5단계 출시', '', 'Play 배포 앱만 지원'),
 '12.7': (NEW_, '—', '카카오·이메일 로그인, 기기 데이터 이전, 계정 삭제', '3-3, 3-6', 'Firebase Auth · 카카오 로그인', 'C-2, C-12', '1단계 기반', 'D-004', ''),
}
X.update(scope_v2.NEW_X)

# ---------------- 상태 변환 (기존 3단계 + 세부 → 5단계) ----------------
def status(num, old, kind):
    if num == '2.6.3':
        return '범위 제외'
    if old == '구현':
        return '화면 동작' if kind == '화면 동작' else '실동작'
    if old == '부분 구현':
        return '데모' if kind == '데모' else '화면 동작'
    if old == '미구현':
        return '데모' if kind == '데모' else '미구현'
    return ''


STATUSES = ['실동작', '화면 동작', '데모', '미구현', '범위 제외']
SCOL = {'실동작': ('DFF0E3', '1E6B34'), '화면 동작': ('FFF1D6', '8A5A00'), '데모': ('ECECEC', '4A4A4A'),
        '미구현': ('F6E0E0', '9A2B2B'), '범위 제외': ('F4F4F4', '6E6E6E')}
STAGES = ['완료', '1단계 기반', '2단계 공유', '3단계 AI', '4단계 결제', '5단계 출시', '미정', '보류', '범위 제외', '—']

# ---------------- 행 만들기 ----------------
data = []
area_name = ''
for num, name, how, old, kind, does, missing, url in ROWS:
    url = scope_v2.URLS.get(url, url)
    top = num.split('.')[0]
    code, proto_d, code_d = AREA[top]
    level = num.count('.') + 1
    if level == 1:
        SHORT = {'APP': '앱 시작', 'HOME': '홈', 'SIG': '헬스장 찾기', 'COACH': 'AI 코치', 'INB': '인바디', 'COMM': '커뮤니티',
                 'MKT': '마켓 (보류)', 'B2B': '운영자 전용관', 'DLV': '배달 (보류)', 'CAL': '칼로리', 'MY': '마이', 'SYS': '공통·운영'}
        area_name = f'{code} · {SHORT[code]}'
        data.append(dict(id=f'F-{code}', num=num, lv=1, area=area_name, name=name, how=how, proto='', origin='', st='',
                         does='', code='', left='', target='', design='', iface='', cost='', stage='', dec='', test='',
                         url=(WEB + url) if url.startswith('#') else url, note=''))
        scope_v2.apply(data[-1], num)
        continue
    if num not in X:
        raise SystemExit(f'누락: {num}')
    p, c, tgt, des, ifc, cost, stg, dec, note = X[num]
    st = status(num, old, kind)
    rest = num.split('.', 1)[1]
    l2 = rest.split('.')[0]
    test = f'T-{code}-{l2}' if st in ('실동작', '화면 동작', '데모') else '—'
    if kind == '1.0.4 예정':
        note = note or '1.0.4 포함 예정'
    if kind == '목업 데이터':
        note = ('목업 데이터' + (' · ' + note if note else ''))
    data.append(dict(
        id=f'F-{code}-{rest}', num=num, lv=level, area=area_name, name=name, how=how,
        proto=p if p is not None else proto_d, origin='신규' if (kind == '신규' or (p or '').startswith('— (원본에 없음')) else '원본',
        st=st, does=does, code=c if c is not None else code_d, left=missing, target=tgt, design=des, iface=ifc,
        cost=cost, stage=stg, dec=dec, test=test, url=(WEB + url) if url.startswith('#') else url, note=note))
    d = scope_v2.apply(data[-1], num)
    d['test'] = f'T-{code}-{l2}' if d['st'] in ('실동작', '화면 동작', '데모') else '—'

for d in data:  # 덧씌운 주소(#/…)에 웹 주소 붙이기
    if d['url'].startswith('#'):
        d['url'] = WEB + d['url']

# ---------------- NCP 전환 반영 (D-020~D-025) — 목표 열을 네이버클라우드 상품으로 ----------------
# [현재] 열(지금 동작)은 실제 그대로 두고, 목표 동작·인터페이스만 바꾼다.
NCP_MAP = [
    ('Firebase Auth', 'API 서버 로그인(JWT 토큰)'),
    ('Claude Batch', 'CLOVA Studio'),
    ('Claude API', 'CLOVA Studio'),
    ('서버 Claude Haiku', '서버 NCP CLOVA Studio'),
    ('Batch Haiku', 'CLOVA Studio'),
    ('Claude Haiku', 'NCP CLOVA Studio'),
    ('Cloud Storage', 'Object Storage'),
    ('Firestore', 'Cloud DB'),
    ('Cloud DB workouts', 'Cloud DB workout_sets (동의한 회원)'),
    ('서버 askCoach 함수', '서버 API /ai/coach'),
    ('askCoach 함수', 'API /ai/coach'),
    ('recognizeGear 함수', 'API /ai/gear'),
    ('recognizeFood 함수', 'API /recognize/food'),
    ('verifyBusiness 함수', 'API /business/verify'),
    ('submitQuote 함수', 'API /quotes'),
]
NCP_ROW = {
    '1.3': dict(target='현재 유지 — 카카오 회원 연결 완료(2.17.0), 이메일 로그인은 도메인 마련 후 (D-032)', iface='[현재] API 서버 익명 토큰(JWT, POST /auth/anonymous, 2.15.0)', dec='D-004, D-023'),
    '3.6.4': dict(iface='[현재] Cloud DB gear_reports (API /gear-reports, 2.15.0)', dec='D-005, D-006, D-023',
                  note='N4 완료(2026-12-11): 2.15.0 출시 · Firebase 프로젝트 삭제 · 옛 제보 5건은 옮기지 않음(A안)'),
    '12.7': dict(dec='D-023, D-030, D-032', st='실동작', test='T-SYS-7', how='마이 → 카카오 로그인 카드(프로필 아래, 2.20.0) · 회원 · 기록 보관',
                 does='카카오 로그인(카카오톡 → 카카오계정, Android 앱) → 지금 익명 사용자에 연결(제보 유지) · 기록 서버 보관 동의(따로) → 날짜별 기록 자동 동기화(10초 뒤)·다른 기기에서 이어 받기 · 로그아웃 · 탈퇴 (2.17.0, N5)',
                 left='이메일 로그인은 도메인 마련 후 (D-032) · 웹 데모는 "준비 중" · 탈퇴는 실기기 시험 전 · 앱 없이 하는 웹 계정 삭제 요청 페이지(account-delete.html, 이메일 → 7일 안 삭제) 게시 2026-12-29',
                 code='lib/services/kakao_auth.dart (SdkKakaoAuth) · lib/data/record_sync.dart · lib/state/app_state.dart (loginKakao · syncRecords) · server/src/member-api.ts',
                 target='카카오 로그인 → 동의한 회원만 운동·체성분·물·식단 기록 서버 저장, 기기 변경 시 이어 쓰기 (N5)', iface='API /auth/kakao · /me · /me/consent · /me/records (Cloud DB)',
                 stage='1단계 기반', note='2026-12-15 실기기 확인 (탈퇴 제외)'),
    # 기구 사진 AI — 4차 85% → D-038 판단 서버(NCP) 구축·연결 (2026-12-26), 2.25.0-rc1 실기기 확인 (12-27), 정식 앱은 아직 데모
    '3.2.1': dict(target='사진 → 판단 서버(SigLIP 2 + 종류 분류기, NCP 사설 서버, D-038) → 카탈로그 후보(1순위 종류 3개 + 2순위 2개) → 지금의 확인 화면 · 관리자 웹에서 켜고 끄기', iface='[서버 준비 완료] API /ai/gear → 판단 서버 POST /classify (10.10.3.10:8080, X-Gear-Key) · 앱 AiGearRecognizer(ai.gear.on일 때) — 정식 앱 2.24.0은 DemoGearRecognizer', dec='D-008, D-024, D-033, D-038',
                  left='4차 실제 헬스장 사진 47장 85%(후보 2개 94%) 기준 통과 → 판단 서버 구축·api 연결·관리자 웹 켬(12-26) → 2.25.0-rc1 휴대폰 실제 인식 확인(12-27) · 남은 것: 헬스장 실사용 시험(5종류 × 5장), 처리방침(사진은 판단만·저장 안 함), 제조사 사진 학습 허락, 정식 출시', cost='C-2', note='시험 기록: 4번 4-17 자 · 구축: 4-22 · 기구 사진 AI 시험 보고서(2026-12-26)'),
    # 2.16.0 (N6 AI 1차, 2026-12-15 실기기 확인)
    '4.2': dict(st='실동작', does='직접 쓴 질문 → 우리 서버 → HyperCLOVA X 답 (켜 두면 이번 주 세트·연속 주·부위 밸런스·최근 체중 등 숫자 요약을 함께), 하루 5회 · 다 쓰거나 실패·오프라인이면 규칙 답 (2.16.0)',
                left='정식 서비스 전 CLOVA Studio 서비스 API 키로 교체 · 대화 이어 가기(앞 질문 기억) 없음', code='lib/screens/coach_screen.dart · lib/services/ai_service.dart · lib/data/coach_context.dart · server/src/ai-api.ts',
                target='현재 유지 (서비스 키 · 사용량 보고 한도 조정)', iface='[현재] API /ai/coach → API Gateway "clova" → CLOVA Studio HCX-005 (2.16.0)', dec='D-008, D-024, D-033',
                note='2026-12-15 실기기 확인 · 질문·답은 저장 안 함, 횟수·토큰만'),
    '5.1': dict(does='체중(필수)·골격근량·체지방률 입력 또는 "결과지 사진으로 채우기"(CLOVA OCR → 칸만 채우고 저장은 직접, 하루 3회, 2.16.0), 측정한 날 선택·같은 날 덮어쓰기, 지난 기록·처음 기록 대비 변화, 체지방량·기초대사량 추정, 기록 고치기·지우기, 저장 (2.9.0)',
                left='인바디 기기·Health Connect 연동 없음, 표준 범위·부위별 근육 없음', code='lib/data/body.dart · lib/screens/inbody_screen.dart · lib/services/ai_service.dart · server/src/ai.ts (parseInbody)',
                iface='[현재] AppState.bodyLog · API /ai/inbody → CLOVA OCR General (2.16.0)', target='Health Connect 체성분 가져오기 (결과지 읽기 2.16.0 · 서버 동기화 2.17.0 완료)', dec='D-008, D-024, D-033', note='2026-12-15 실기기 확인 · 결과지 사진은 저장 안 함'),
    # 2.19.0 (2026-12-17) — 앱만으로 채운 기능 (자동 테스트 test/app_only_219_test.dart, 2026-12-17 실기기 확인 ①~⑨ 정상)
    '4.3': dict(st='실동작', does='이번 주(월~오늘) 내 운동 기록으로 계산 — 운동 일수/주간 목표(적용한 프로그램의 주당 횟수 또는 온보딩 빈도), 총 볼륨과 지난주 같은 요일까지 대비 %, 지난 기록을 넘긴 종목, 유산소 시간, 가장 적은 부위와 채울 운동 (규칙 문장, 2.19.0)',
                left='평균 심박 없음(워치 연동 전) · 총평은 규칙 문장(AI 다듬기 없음)', code='lib/data/weekly_report.dart · lib/screens/coach_screen.dart',
                target='현재 유지 (선택: CLOVA Studio로 총평 문장 다듬기)', iface='AppState.workoutLog · weeklyTarget', note='2026-12-17 실기기 확인 · 2.19.0 — 고정 숫자(42,800·185kg·심박 138) 제거'),
    '4.4.1': dict(does='5세트 진행, 휴식 카운트다운, 완료 후 요약 — 실제 걸린 운동 시간 (2.19.0, 고정 심박·칼로리 제거)', note='2026-12-17 실기기 확인 (2.19.0)'),
    '2.18': dict(does='적용하면 홈 맞춤 루틴이 프로그램 분할을 따름, 시작한 날이 1일차·N주차, 카드에 진행률 막대·"이번 주 N/M회"·"진행률 %·N/전체일"(운동 기록으로 계산, 주마다 주당 횟수까지만 셈, 2.19.0), 해제하면 온보딩 답으로, 저장 (2.5.0)',
                 left='프로그램 완주 배지는 기간 경과 기준(진행률과 별개)', code='lib/data/program_progress.dart · lib/data/routine.dart (programs) · lib/screens/home/programs_section.dart',
                 target='현재 유지', stage='완료', note='2026-12-17 실기기 확인 (2.19.0 진행률)'),
    '1.1.3': dict(does='관심 운동을 저장하고 홈 맞춤 루틴의 운동 종류(2.2.0)와 오늘의 헬스 소식 기사 고르기(data/news.csv 관심 운동 열, 2.19.0)에 반영',
                  left='커뮤니티 피드 추천은 공유 피드가 생긴 뒤 (F-COMM-1.6)', target='현재 유지 (공유 피드가 생기면 피드 추천에도)', stage='2단계 공유', note='2026-12-01 실기기 확인 · 소식 맞춤 2026-12-17 확인'),
    '1.2': dict(does='커뮤니티 공유 전 기기에 쓴 내 글(2.21.0부터 읽기만 — 공유 글은 서버에), 커뮤니티 챌린지·그룹 참여(2.19.0), 운영자 등록, 내 기구 제보, 내 이용권, 온보딩 답(목표·빈도·관심), 운동 기록 세트·물 섭취·식단 기록·홈 챌린지 참가 복원',
                left='', target='현재 유지 (기기를 바꿀 때는 회원 기록 동기화 F-SYS-7 · 백업 F-MY-4)', stage='완료'),
    '6.2': dict(st='실동작', does='혼자 하는 챌린지 4개 — 참여·인증을 기기에 저장, 스쿼트 세트·단백질 목표·물 8잔은 기록으로 자동 인증, 아침 운동은 오전 9시 전 직접 인증, D-day·진행률·놓친 날, 그만두기·다시 도전 (2.19.0) — 가짜 참가자 수·상금 제거',
                left='다른 회원과의 참가자 수·순위·보상 없음(서버 필요) · 서버 동기화 안 함(백업 파일에는 포함)', code='lib/data/comm_challenge.dart · lib/screens/community_screen.dart',
                target='회원이 함께하는 챌린지·순위·보상 서버 처리 (N7)', iface='AppState.commJoined · morningChecks', note='2026-12-17 실기기 확인 (2.19.0)'),
    '6.3': dict(does='참여/나가기를 기기에 저장 (2.19.0) — 멤버 수는 예시 값 + 내 참여', left='실제 멤버·그룹 게시판 없음(서버 필요)',
                code='lib/screens/community_screen.dart · lib/data/mock_data.dart (seedGroups)', target='그룹 게시판·실제 멤버 (N7)', iface='AppState.groupsJoined', note='2026-12-17 실기기 확인 (2.19.0 참여 저장)'),
    # 2.23.0 (2026-12-23) — N7-3 PT 예약 요청 (자동 테스트 server/test/pt.test.ts · test/pt_test.dart · admin PT 예약, 2026-12-21 실기기 확인 2.23.0-rc1)
    '2.16': dict(st='실동작', does='승인된 헬스장 운영자가 전용관 "PT 예약 관리"에서 올린 트레이너(이름·전문 분야·회당 가격 또는 가격 상담·소개)를 내 헬스장(체인 패스) 먼저 보여 줌, 가짜 평점·리뷰 수·MATCH 제거 · 운영자는 고치기·내리기, 관리자 웹에서 숨기기 · 웹 데모(서버 연결 없음)는 예시 4명 (2.23.0)',
                 left='목표·자주 가는 헬스장에 맞춘 추천 없음(내 헬스장 먼저만) · 사진·자격 확인 없음', code='lib/screens/home/trainer_section.dart · lib/screens/b2b_pt.dart · lib/services/pt_service.dart · server/src/pt-api.ts',
                 target='트레이너 사진·자격 표시, 목표에 맞춘 추천 (N7 이후)', iface='[현재] API GET /pt/trainers · /operator/gyms/{gym}/trainers · /operator/trainers/{id} · /admin/pt · Cloud DB trainers (2.23.0)',
                 stage='완료', test='T-HOME-16', dec='D-017, D-036', note='2026-12-21 실기기 확인 (2.23.0-rc1)'),
    '2.16.1': dict(st='실동작', does='"PT 요청하기" → 날짜(오늘부터 14일)·시간(06~22시, 지난 시간 제외)에서 희망 시간 1~3개, 목표(선택)·연락받을 전화번호(필수)·메모(선택) → 카카오 회원만, 답 기다리는 요청 3개·하루 5번 (2.23.0)',
                   left='정시만 고름 · 트레이너의 실제 빈 시간은 모름(운영자가 확인 후 수락)', code='lib/screens/home/trainer_section.dart (openPtRequest) · lib/data/pt.dart · server/src/pt-api.ts',
                   target='현재 유지 (일정 관리는 헬스장)', iface='[현재] API POST /pt/requests · Cloud DB pt_requests (2.23.0)', stage='완료', test='T-HOME-16', dec='D-017, D-036', note='2026-12-21 실기기 확인 (2.23.0-rc1)'),
    '2.16.2': dict(st='실동작', does='요청 → 그 헬스장의 승인된 운영자가 전용관에서 희망 시간·연락처·메모를 보고 시간 하나로 수락 또는 사유를 적어 거절 → 회원은 홈 "내 예약 요청" 카드·마이 "내 PT 예약 요청"에서 확정 시간·거절 사유 확인, 기다리는 중·확정 요청 취소 · 전화번호는 그 헬스장 운영자만 봄 · 결제는 현장 (2.23.0)',
                   left='결제·노쇼 관리 없음 · 문자 알림 없음(푸시·알림함은 2.24.0, F-SYS-9)', code='lib/screens/home/trainer_section.dart (MyPtCard · openMyPtRequests) · lib/screens/b2b_pt.dart · lib/state/app_state.dart (requestPt · decidePt) · server/src/pt-api.ts · admin/lib/screens/pt.dart',
                   target='현재 유지 (수락·거절·취소 알림은 F-SYS-9, 2.24.0)', iface='[현재] API GET /pt/requests/mine · DELETE /pt/requests/{id} · GET /operator/gyms/{gym}/pt · PUT /operator/pt-requests/{id} (2.23.0)',
                   cost='C-2', stage='완료', test='T-HOME-16', dec='D-017, D-036', note='2026-12-21 실기기 확인 (2.23.0-rc1: 요청·수락·거절·취소)'),
    # 2.22.0 (2026-12-22) — N7-2 헬스장 운영자 (자동 테스트 server/test/operator.test.ts · test/operator_test.dart · admin 운영자, 2026-12-21 실기기 확인 2.22.0-rc1)
    '8.2': dict(does='승인된 운영자가 우리 헬스장 보유 기구를 체크 → 저장하면 서버 기준 데이터에 바로 반영(모든 회원의 기구 매칭), "운영자 등록" 표시, 관리 중인 헬스장이 여럿이면 골라서 · 이 기기에만 등록해 둔 목록은 처음 한 번 불러옴 · 웹 데모(서버 연결 없음)는 예전처럼 데모 헬스장을 기기에만 (2.22.0)',
                code='lib/screens/b2b_screen.dart (_gymGear · _gearEditor) · lib/state/app_state.dart (saveOperatorGear) · server/src/operator-api.ts', iface='[현재] API PUT /operator/gyms/{gym}/gear · Cloud DB operator_gyms (2.22.0)', dec='D-005, D-035', note='2026-12-21 실기기 확인 (2.22.0-rc1)'),
    '8.2.1': dict(st='실동작', does='카카오 회원이 앱에서 운영자 신청(헬스장·사업자등록번호 검증 숫자·담당자 연락처·메모, 한 회원 최대 5곳) → 책임자가 서류(이메일)·전화로 확인해 관리자 웹 "운영자"에서 승인·거절(사유)·해제(사유) → 승인된 운영자의 등록이 모든 회원에게 공유, 검색에서는 운영자 목록이 다른 회원 "없어요"보다 우선, 바뀐 기록·관리자 되돌리기, 회원 2명 이상 "없어요"는 관리자 웹 "확인 필요" (2.22.0)',
                  left='국세청 진위확인 없음(책임자 직접 확인, D-035) · 헬스장 목록에 없는 곳은 신청 불가 · 승인·거절·해제 알림은 2.24.0(F-SYS-9)', code='server/src/operator-api.ts · server/db/migrations/006_operators.sql · admin/lib/screens/operators.dart · lib/services/operator_service.dart',
                  target='다지점 관리·헬스장 직접 추가 (N7 이후)', iface='[현재] API /operator/me · /operator/apply · /operator/gyms/{gym}/gear · /admin/operators · /admin/operator-gear · Cloud DB operators · operator_gyms · operator_gear_log (2.22.0)',
                  stage='완료', test='T-B2B-2', dec='D-005, D-035', note='2026-12-21 실기기 확인 (2.22.0-rc1: 신청·승인·등록·반영·되돌리기) · 확인 필요 목록은 서버 자동 시험'),
    '8.6.1': dict(does='보유 기구 수, 운영자 등록 여부(서버 운영자 목록 포함), 회원 확인·없음 제보 수 → 보유 기구 등록으로 이동 · 운영자 승인 전이면 "운영자 신청" 카드 (2.22.0)', note='2.22.0 운영자 신청 연결'),
    '3.4.4': dict(does='등록 정보 / 운영자 등록 / 이용자 확인 — 승인된 운영자가 서버에 등록한 헬스장은 모든 회원에게 "운영자 등록" (2.22.0)'),
    # 2.21.0 (2026-12-21) — N7-1 커뮤니티 공유 (자동 테스트 server/test/community.test.ts · test/community_test.dart, 2026-12-21 실기기 확인 2.21.0-rc1)
    '6.1.1': dict(does='카카오 회원이 닉네임을 정한 뒤 태그(운동 인증·식단 인증·꿀팁·질문)를 골라 1,000자까지 게시 → 서버에 저장되어 모든 이용자 피드 맨 위, 내 글 지우기, 하루 20개, 글쓰기 창에서 운영 정책 보기 (2.21.0) — 예전에 기기에만 쓴 글은 "이 기기에만 있는 내 글"로 읽기만 · 인증 보상 포인트는 보류(D-015)',
                  code='lib/screens/community_screen.dart · lib/services/community_service.dart · server/src/community-api.ts', iface='[현재] API /community/posts · /me/nickname (2.21.0)', note='2026-12-21 실기기 확인 (2.21.0-rc1)'),
    '6.1.3': dict(does='♡ 누르면 바로 수 증감(서버 실패 시 되돌림), 회원끼리 같은 수 (2.21.0)', code='lib/state/app_state.dart (likeCommunity) · server/src/community-api.ts',
                  iface='[현재] API PUT /community/posts/{id}/like (2.21.0)', note='2026-12-21 실기기 확인 (2.21.0-rc1)'),
    '6.1.4': dict(does='댓글 창에서 300자까지 등록 → 서버 저장, 회원끼리 보임, 내 댓글 지우기·남의 댓글 신고, 하루 100개 (2.21.0) · 내 글에 남이 댓글을 달면 알림함·푸시 (댓글 내용은 보내지 않음, 2.24.0)', code='lib/screens/community_screen.dart (_openComments) · server/src/community-api.ts',
                  iface='[현재] API /community/posts/{id}/comments · /community/comments/{id} (2.21.0)', note='2026-12-21 실기기 확인 (2.21.0-rc1)'),
    '6.1.5': dict(st='미구현', does='가짜 "공유 링크 복사" 알림 버튼을 뺌 (2.21.0)', left='글 공유 링크는 웹에서 글을 볼 수 있게 된 뒤', note='2.21.0에서 버튼 제거'),
    '6.1.6': dict(st='실동작', does='글·댓글·좋아요를 우리 서버(네이버클라우드)로 회원끼리 공유 — 읽기는 누구나, 쓰기·좋아요·신고는 카카오 회원(닉네임 2~12자, 겹침·사칭 금지), 신고(사유 5가지, 신고한 사람 화면에서 바로 사라짐, 서로 다른 3명이면 자동 숨김 — 작성자에게는 "숨겨진 글"), 관리자 웹에서 숨김·되돌리기·삭제(사유)·작성자 이용 제한(0~365일), 운영 정책 페이지 (2.21.0)',
                  left='사진 첨부 없음(F-COMM-1.2) · 새 글 알림(푸시) 없음 · 회원 차단은 서버 반영(2026-12-29), 앱은 2.25.0', code='server/src/community-api.ts · server/db/migrations/005_community.sql · 009_blocks.sql · admin/lib/screens/community.dart · web/community.html',
                  target='사진 첨부·푸시 알림 추가 (N7 이후)', iface='[현재] API /community/* · Cloud DB posts · comments · post_likes · post_reports · comment_reports (2.21.0)', stage='완료', test='T-COMM-1', dec='D-023, D-034',
                  note='2026-12-21 실기기 확인 (2.21.0-rc1, 관리자 숨김·이용 제한 포함) · 신고 3명 자동 숨김은 서버 자동 시험'),
    '8.1.1': dict(st='실동작', does='"담김 ✓" 표시·다시 누르면 빼기, 전용관 버튼이 "담은 기구 N종 견적 요청하기", 요청서 맨 위에 담은 기구 (2.19.0)',
                  left='요청서가 실제로 전송되지는 않음 (F-B2B-3.2)', code='lib/screens/b2b_screen.dart (B2BFilters.cart)', target='현재 유지 (전송은 F-B2B-3.2)', stage='완료', note='2026-12-17 실기기 확인 (2.19.0)'),
    '8.3.1': dict(st='실동작', does='상호명·사업자등록번호(10자리·검증 숫자)·대표자 연락처(전화번호) 검사 — 틀린 칸은 빨간 안내, 모두 맞아야 접수 화면 (2.19.0)',
                  left='국세청 진위확인 없음 (F-B2B-2.1, 서버 필요)', code='lib/data/b2b_form.dart · lib/screens/b2b_screen.dart', target='현재 유지 (진위확인은 F-B2B-2.1)', stage='완료', note='2026-12-17 실기기 확인 (2.19.0)'),
    '8.3': dict(does='입력칸(필수 항목 검사, 2.19.0), 오픈 유형·매장 규모(하나), 관심 품목(여러 개) 선택, 담은 기구 표시'),
    '2.10': dict(does='짐파인드가 직접 쓴 기사 14개(공개 지침·논문 근거, 책임자 검토 2026-12-08)를 날짜마다 차례로 — 온보딩 관심 운동에 맞는 기사 먼저(맞는 기사가 7개 미만이면 전체, 2.19.0), 지난 3일 기사, 누르면 본문·참고 자료·전문가 상담 안내 (2.14.0)',
                 target='관리자 웹에서 기사 배포 (관심 운동별 추천은 2.19.0 완료)', note='2026-12-08 실기기 확인 · 2.19.0 관심 운동 맞춤 2026-12-17 확인'),
    # 2.20.0 (2026-12-17) — 디자인 적용(디자이너 최종안 + 시안 A 밝은 금, #113), 2026-12-17 실기기 확인 ①~⑨ 정상
    '1.1': dict(does='금박 위치 핀 엠블럼 · GYMFIND · 짐파인드 · "특허 등록 기술" 배지 · 기능 2×2(기구로 헬스장 찾기·운동 기록·식단 기록·AI 코치) 소개 화면(2.20.0 디자인) → 3단계 질문, 선택하면 다음 단계', note='2.20.0 디자인 · 2026-12-17 실기기 확인'),
    '1.1.5': dict(does='목표를 저장 — 홈 맞춤 루틴 카드 설명(목표·빈도·관심)과 하루 목표 칼로리에 반영, 앱을 다시 켜도 유지 · 홈 첫 카드의 "목표 · ○○" 표시는 2.20.0 디자인에서 빠짐', note='2.20.0 디자인 · 2026-12-17 실기기 확인'),
    '2.1': dict(does='인사("좋은 아침이에요 · 회원님") + 불꽃 아이콘 "N주 연속" 칩 — 월~일에 1세트라도 완료한 주가 이어진 수, 이번 주는 끝날 때까지 끊기지 않음 (2.4.1, 사용자 결정 2026-12-03 · 2.20.0 디자인) · 인사 문구는 고정'),
    '2.2': dict(name='오늘 기록 · 식단 바로가기 (원본: 오늘 목표 카드)', how='홈 바로가기 "식단 기록" · "오늘 기록" 3칸',
                does='바로가기 "식단 기록"에 오늘 섭취 / 하루 목표 kcal, "오늘 기록" 3칸에 운동 세트 · 섭취 kcal · 물(잔) — 모두 오늘 기록으로 계산, 누르면 칼로리 탭 오늘의 식단 (2.20.0 디자인) · 칼로리 링·남은 칼로리·단백질 %는 칼로리 탭에서',
                code='lib/screens/home_screen.dart (_shortcuts · _todayStats) · lib/data/meals.dart', note='2.20.0 디자인 — 목표 카드 대신 바로가기·오늘 기록 · 2026-12-17 실기기 확인'),
    '2.3': dict(name='시그니처 메인 카드', does='"GYMVIA SIGNATURE" 둥근 메인 카드 — "기구 사진 한 장으로 같은 기구 있는 헬스장 찾기", 촬영 → AI 매칭 → 가까운 헬스장, "기구 촬영하고 찾기" → 헬스장 찾기 탭 (2.20.0 디자인) · 특허 표시는 시작 화면 "특허 등록 기술" 배지'),
    '2.4': dict(name='AI 코치 바로가기', how='홈 바로가기 "AI 코치"', does='AI 코치(4번)로 이동 — 2.20.0 디자인에서 카드 대신 바로가기 칸'),
    '2.5': dict(name='바로가기 4칸', how='홈 "바로가기"', does='오늘 할 운동으로(헬스장 찾기 → 운동 고르기 바로, 2.20.1) · AI 코치 · 식단 기록(오늘 kcal) · 챌린지(홈 리워드 챌린지 카드로 내려감, 2.20.1) — 2.20.0 디자인 (마켓 바로가기는 보류, D-010)',
                left='', target='', code='lib/screens/home_screen.dart (_shortcuts · _showChallenge) · AppState.goGearRoutine', test='T-HOME-5', note='2.20.1 바로가기 다듬기 (#117) · 2026-12-18 실기기 확인'),
    '10.1': dict(how='"사진으로 칼로리 계산 (베타)" 또는 업로드 영역'),
    '12.1': dict(note='앱 아이콘: 블랙 + 금박 위치 핀(덤벨) + GYMFIND(2026-12-29 이름 변경, 이전 GYMVIA), Android 13 테마 아이콘 · Play 스토어 등록 준비 중(등록정보·그래픽·설문 답안 초안 2026-12-29, AAB 빌드 추가 예정)'),
    # 이미 이룬 옛 목표 문구 바로잡기 (2026-12-17)
    '2.2': dict(target='현재 유지 (식단 기록은 동의한 회원 서버 동기화, 2.17.0)'),
    '2.12.4': dict(target='운동 중 워치 심박·페이스 (서버 동기화는 2.17.0 완료)'),
    '11.1': dict(target='현재 유지 (배지는 동기화된 운동 기록으로 계산, 2.17.0)', left='커뮤니티 배지 없음 — 기기를 바꾸면 동기화된 기록으로 다시 계산'),
    '11.4': dict(target='현재 유지 — 회원 기록 서버 동기화(2.17.0)와 병행'),
}
for d in data:
    if d['lv'] == 1 or d['stage'] in ('보류', '범위 제외'):
        continue
    for k in ('target', 'iface'):
        if d[k].startswith('[현재]'):
            continue
        for a, b in NCP_MAP:
            d[k] = d[k].replace(a, b)
    if 'D-008' in d['dec'] and 'CLOVA' in d['iface'] + d['target']:
        d['dec'] = d['dec'].replace('D-008', 'D-008, D-024')
    num = d['num']
    if num in NCP_ROW:
        d.update(NCP_ROW[num])
    elif d['stage'] != '완료' and 'Cloud DB' in d['iface'] and 'D-023' not in d['dec']:
        d['dec'] = (d['dec'] + ', D-023') if d['dec'] else 'D-023'

# 설계 동작 · 설계 대비 (design_rows.py, 2026-12-17)
from design_rows import DESIGN, HELD, MARK
for d in data:
    num = d['num']
    if d['lv'] == 1:
        d['spec'] = HELD.get(num, '')
        continue
    if num in DESIGN:
        spec, mk, diff = DESIGN[num]
    elif num in HELD:
        spec, mk, diff = HELD[num], 'H', ''
    else:
        raise SystemExit(f'design_rows.py에 설계 동작 없음: {num} {d["name"]}')
    if d['st'] == '범위 제외':
        mk = 'H'
    d['spec'] = spec
    does = d['does'] or '—'
    d['does'] = f'[{MARK[mk]}] {does}' + (f' ▶ 설계 대비: {diff}' if diff and diff not in does else '')


ids = [d['id'] for d in data]
assert len(ids) == len(set(ids)), 'ID 중복'
assert all(d['stage'] in STAGES for d in data if d['lv'] > 1), [d['num'] for d in data if d['lv'] > 1 and d['stage'] not in STAGES]

# ---------------- 서식 ----------------
thin = Side(style='thin', color='C9C1AE')
BORDER = Border(left=thin, right=thin, top=thin, bottom=thin)
HFILL = PatternFill('solid', fgColor='3A3226')
GFILL = {'기준선': '5B6F8C', '현재': '4E7A57', '목표': '6E5B8C', '공통': '7A6A4A', '연결': '8A6A1F'}
L1 = PatternFill('solid', fgColor='EFE6D2')
L2 = PatternFill('solid', fgColor='FAF7F0')


def f(size=9.5, bold=False, color='222222', **kw):
    return Font(name=FONT, size=size, bold=bold, color=color, **kw)


def head_row(ws, r, heads, widths, fill=HFILL, height=32):
    for c, (h, w) in enumerate(zip(heads, widths), 1):
        ws.column_dimensions[get_column_letter(c)].width = w
        cell = ws.cell(r, c, h)
        cell.font = f(10, True, 'FFFFFF')
        cell.fill = fill
        cell.alignment = Alignment(horizontal='center', vertical='center', wrap_text=True)
        cell.border = BORDER
    ws.row_dimensions[r].height = height


wb = Workbook()

# ================= 시트 1: 기능 목록 =================
ws = wb.active
ws.title = '기능 목록'
COLS = [  # (머리글, 키, 너비, 묶음)
    ('기능 ID', 'id', 13, '연결'), ('번호', 'num', 7, '연결'), ('수준', 'lv', 5, '연결'), ('영역', 'area', 16, '연결'),
    ('기능명 (실행 순서)', 'name', 34, '연결'), ('실행 방법 (누르는 곳)', 'how', 26, '연결'),
    ('원본 위치\n(HTML 화면·함수)', 'proto', 28, '기준선'), ('설계 동작\n(원본 화면·신규 계획)', 'spec', 44, '기준선'), ('원본 / 신규', 'origin', 8, '기준선'),
    ('상태', 'st', 10, '현재'), ('현재 동작\n([설계 대비] 현재 ▶ 다른 점)', 'does', 50, '현재'), ('코드 위치', 'code', 30, '현재'), ('남은 일 · 필요한 것', 'left', 34, '현재'),
    ('목표 동작', 'target', 34, '목표'), ('설계 위치\n(3번 장)', 'design', 10, '목표'), ('인터페이스 · 데이터', 'iface', 28, '목표'),
    ('비용 항목\n(4번 1장)', 'cost', 11, '목표'), ('단계\n(4번 2장)', 'stage', 11, '목표'), ('관련 결정\n(4번 3장)', 'dec', 10, '공통'),
    ('테스트\n(2번 2부)', 'test', 11, '공통'), ('웹 바로가기', 'url', 30, '공통'), ('비고', 'note', 26, '공통'), ('점검 (자동)', 'chk', 18, '공통'),
]
NC = len(COLS)
KEYCOL = {k: get_column_letter(i + 1) for i, (_, k, _, _) in enumerate(COLS)}
ws['A1'] = 'GYMVIA-5 기능 추적표 r2 — 짐파인드(이전 짐비아) 2.24.0 기준 + 출시 전 서버 반영(2026-12-29) · 기능 ID 하나로 원본 · 현재 · 목표 · 설계 · 비용 · 단계 · 결정 · 테스트 연결 (2026-12-17 · 목표는 네이버클라우드 기준, D-020~D-025)'
ws['A1'].font = f(13, True)
ws['A2'] = '수준 1 = 영역, 2 = 화면·단계, 3 = 세부 동작 · 왼쪽 [1][2][3] 버튼으로 접고 펼치기 · 상태·단계는 목록에서 선택 → 요약·점검 시트 자동 재계산 · 각 열의 뜻은 "범례" 시트'
ws['A2'].font = f(9, color='666666')
# 묶음 머리글 (3행) + 열 머리글 (4행)
GROUPS = {'연결': '식별', '기준선': '[기준선] 원본 설계', '현재': '[현재] 2.24.0', '목표': '[목표] 앞으로', '공통': '연결 · 관리'}
start = 1
for i in range(1, NC + 1):
    grp = COLS[i - 1][3]
    nxt = COLS[i][3] if i < NC else None
    if nxt != grp:
        ws.merge_cells(start_row=3, start_column=start, end_row=3, end_column=i)
        cell = ws.cell(3, start, GROUPS[grp])
        cell.font = f(10, True, 'FFFFFF')
        cell.fill = PatternFill('solid', fgColor=GFILL[grp])
        cell.alignment = Alignment(horizontal='center', vertical='center')
        for c in range(start, i + 1):
            ws.cell(3, c).border = BORDER
            ws.cell(3, c).fill = PatternFill('solid', fgColor=GFILL[grp])
        start = i + 1
head_row(ws, 4, [h for h, *_ in COLS], [w for _, _, w, _ in COLS])
HR = 4
FIRST = HR + 1
LAST = FIRST + len(data) - 1
C = KEYCOL
for i, d in enumerate(data):
    r = FIRST + i
    for j, (_, k, _, _) in enumerate(COLS, 1):
        if k == 'chk':
            if d['lv'] == 1:
                v = ''
            else:
                st, cd, tg, ds, sg, cs, dc, idc = (f'${C[x]}{r}' for x in ('st', 'code', 'target', 'design', 'stage', 'cost', 'dec', 'id'))
                v = ('=TRIM(' + f'IF({st}="","상태 ","")'
                     + f'&IF(AND(OR({st}="실동작",{st}="화면 동작",{st}="데모"),{cd}=""),"코드위치 ","")'
                     + f'&IF({tg}="","목표 ","")&IF({ds}="","설계 ","")&IF({sg}="","단계 ","")'
                     + f'&IF(AND({st}<>"실동작",{cs}=""),"비용 ","")'
                     + f'&IF(AND({st}="범위 제외",{dc}=""),"결정 ","")'
                     + f'&IF(AND({st}<>"실동작",{sg}="완료"),"단계불일치 ","")'
                     + f'&IF(COUNTIF(${C["id"]}${FIRST}:${C["id"]}${LAST},{idc})>1,"ID중복 ",""))')
        else:
            v = d[k]
        cell = ws.cell(r, j, v)
        cell.font = f(9.5, bold=(d['lv'] == 1))
        cell.alignment = Alignment(vertical='top', wrap_text=True,
                                   horizontal='center' if k in ('num', 'lv', 'origin', 'st', 'design', 'cost', 'stage', 'dec', 'test') else 'left')
        cell.border = BORDER
        if d['lv'] == 1:
            cell.fill = L1
        elif d['lv'] == 2:
            cell.fill = L2
    ws.cell(r, 2).number_format = '@'
    ws.cell(r, 5).alignment = Alignment(vertical='top', wrap_text=True, indent=d['lv'] - 1)
    if d['lv'] == 1:
        ws.cell(r, 5).font = f(10.5, True)
    if d['url']:
        uc = ws.cell(r, list(KEYCOL).index('url') + 1)
        uc.hyperlink = d['url']
        uc.font = f(9, color='1F4E8C', underline='single', bold=(d['lv'] == 1))
    ws.cell(r, list(KEYCOL).index('chk') + 1).font = f(9, True, '9A2B2B')
    ws.row_dimensions[r].outline_level = d['lv'] - 1
ws.sheet_properties.outlinePr.summaryBelow = False
ws.freeze_panes = f'{C["proto"]}{FIRST}'
ws.auto_filter.ref = f'A{HR}:{get_column_letter(NC)}{LAST}'
srng = f'{C["st"]}{FIRST}:{C["st"]}{LAST}'
for label, (bg, fg) in SCOL.items():
    ws.conditional_formatting.add(srng, FormulaRule(formula=[f'${C["st"]}{FIRST}="{label}"'],
                                  fill=PatternFill('solid', fgColor=bg), font=Font(name=FONT, bold=True, color=fg)))
dv = DataValidation(type='list', formula1='"' + ','.join(STATUSES) + '"', allow_blank=True)
ws.add_data_validation(dv)
dv.add(srng)
dv2 = DataValidation(type='list', formula1='"' + ','.join(STAGES) + '"', allow_blank=True)
ws.add_data_validation(dv2)
dv2.add(f'{C["stage"]}{FIRST}:{C["stage"]}{LAST}')
dv3 = DataValidation(type='list', formula1='"원본,신규"', allow_blank=True)
ws.add_data_validation(dv3)
dv3.add(f'{C["origin"]}{FIRST}:{C["origin"]}{LAST}')

SRC = "'기능 목록'!"
def col(k):
    return f"{SRC}${C[k]}${FIRST}:${C[k]}${LAST}"

# ================= 시트 2: 요약 =================
sm = wb.create_sheet('요약')
sm['A1'] = '요약 — 영역별 · 상태별 · 단계별 집계 (기능 목록의 수준 2·3 기준, 자동 계산)'
sm['A1'].font = f(13, True)
sm['A2'] = '→ 2번 버전 보고서 1부 "영역별 구현 현황"의 출처'
sm['A2'].font = f(9, color='666666')
areas = [d['area'] for d in data if d['lv'] == 1]
heads = ['영역'] + STATUSES + ['합계', '실동작 비율 (범위 안)', '원본 기능', '신규 기능']
head_row(sm, 4, heads, [26, 10, 10, 10, 10, 10, 9, 11, 10, 10])
r0 = 5
for i, a in enumerate(areas):
    r = r0 + i
    sm.cell(r, 1, a)
    for j, s in enumerate(STATUSES):
        sm.cell(r, 2 + j, f'=COUNTIFS({col("area")},$A{r},{col("st")},"{s}")')
    sm.cell(r, 7, f'=SUM(B{r}:F{r})')
    sm.cell(r, 8, f'=IF(G{r}-F{r}=0,0,B{r}/(G{r}-F{r}))')
    sm.cell(r, 9, f'=COUNTIFS({col("area")},$A{r},{col("origin")},"원본")')
    sm.cell(r, 10, f'=COUNTIFS({col("area")},$A{r},{col("origin")},"신규")')
tot = r0 + len(areas)
sm.cell(tot, 1, '전체')
for c in range(2, 11):
    L = get_column_letter(c)
    sm.cell(tot, c, f'=IF(G{tot}-F{tot}=0,0,B{tot}/(G{tot}-F{tot}))' if c == 8 else f'=SUM({L}{r0}:{L}{tot - 1})')
for r in range(r0, tot + 1):
    for c in range(1, 11):
        cell = sm.cell(r, c)
        cell.font = f(10, r == tot)
        cell.border = BORDER
        cell.alignment = Alignment(horizontal='left' if c == 1 else 'center', vertical='center')
        if r == tot:
            cell.fill = L1
    sm.cell(r, 8).number_format = '0%'
for j, s in enumerate(STATUSES):
    bg, fg = SCOL[s]
    sm.cell(4, 2 + j).fill = PatternFill('solid', fgColor=bg)
    sm.cell(4, 2 + j).font = f(10, True, fg)

# 설계 대비 표 (오른쪽, 2026-12-17)
sm.cell(3, 12, '설계 대비 (현재 동작 앞 표시, 수준 2·3)').font = f(11, True)
for c, (h, w) in enumerate([('설계 대비', 14), ('기능 수', 9), ('뜻', 60)]):
    cell = sm.cell(4, 12 + c, h)
    cell.font = f(10, True, 'FFFFFF'); cell.fill = PatternFill('solid', fgColor='3A3226'); cell.border = BORDER
    sm.column_dimensions[get_column_letter(12 + c)].width = w
MEAN = {'O': '설계한 동작을 실제로 함', 'P': '핵심은 되지만 일부가 빠짐', 'C': '결정으로 설계와 다르게 만듦', 'D': '화면만 — 결과는 고정값·알림', 'X': '기능 없음', 'H': '범위 조정으로 뺌'}
for i, (k, v) in enumerate(MARK.items()):
    r = 5 + i
    sm.cell(r, 12, v); sm.cell(r, 13, f'=COUNTIFS({col("does")},"[{v}]*",{col("lv")},">1")'); sm.cell(r, 14, MEAN[k])
    for c in range(12, 15):
        sm.cell(r, c).border = BORDER; sm.cell(r, c).font = f(10)
r = 5 + len(MARK)
sm.cell(r, 12, '합계'); sm.cell(r, 13, f'=SUM(M5:M{r - 1})')
for c in range(12, 15):
    sm.cell(r, c).border = BORDER; sm.cell(r, c).font = f(10, True); sm.cell(r, c).fill = L1

# 단계별 표
s0 = tot + 3
sm.cell(s0 - 1, 1, '단계별 남은 기능 (상태별)').font = f(11, True)
stg_rows = [s for s in STAGES if s != '—']
head_row(sm, s0, ['단계 (4번 2장)'] + STATUSES + ['합계'], [26, 10, 10, 10, 10, 10, 9])
for i, s in enumerate(stg_rows):
    r = s0 + 1 + i
    sm.cell(r, 1, s)
    for j, st in enumerate(STATUSES):
        sm.cell(r, 2 + j, f'=COUNTIFS({col("stage")},$A{r},{col("st")},"{st}")')
    sm.cell(r, 7, f'=SUM(B{r}:F{r})')
    for c in range(1, 8):
        sm.cell(r, c).font = f(10)
        sm.cell(r, c).border = BORDER
        sm.cell(r, c).alignment = Alignment(horizontal='left' if c == 1 else 'center')
for j, s in enumerate(STATUSES):
    bg, fg = SCOL[s]
    sm.cell(s0, 2 + j).fill = PatternFill('solid', fgColor=bg)
    sm.cell(s0, 2 + j).font = f(10, True, fg)
n = s0 + 1 + len(stg_rows) + 1
sm.cell(n, 1, '※ 단계 "—"는 하위 기능에 위임한 묶음 행 · 수준 1(영역) 행은 세지 않음').font = f(9, color='666666')

# 비용 항목별 기능 수
c0 = n + 3
sm.cell(c0 - 1, 1, '비용 항목별 관련 기능 수').font = f(11, True)
head_row(sm, c0, ['비용 항목 (4번 1장)', '관련 기능 수'], [26, 10])
COSTS = [
    ('C-1', 'AI 사용료 (NCP CLOVA, D-024)'), ('C-2', '서버 (Firebase → NCP, D-020)'), ('C-3', 'PG 결제 계약'), ('C-4', '결제 수수료'),
    ('C-5', '사업자등록 · 통신판매업 신고'), ('C-6', 'Google Play 개발자 등록'), ('C-7', 'Apple 개발자 등록 (선택)'),
    ('C-8', '지도 제공 업체'), ('C-9', '인바디 데이터 연동 API'), ('C-10', '기사 콘텐츠 제휴'), ('C-11', '택배 배송 조회 API'),
    ('C-12', '무료로 해결되는 항목'),
]
for i, (k, nm) in enumerate(COSTS):
    r = c0 + 1 + i
    sm.cell(r, 1, f'{k} {nm}')
    # "C-1"이 "C-10"·"C-11"·"C-12"와 섞이지 않도록 쉼표 경계로 찾기
    sm.cell(r, 2, f'=SUMPRODUCT(--ISNUMBER(SEARCH(", {k},",", "&{col("cost")}&",")))')
    for c in (1, 2):
        sm.cell(r, c).font = f(10)
        sm.cell(r, c).border = BORDER
    sm.cell(r, 2).alignment = Alignment(horizontal='center')

# ================= 시트 3: 점검 =================
ck = wb.create_sheet('점검')
ck['A1'] = '점검 — 빈 칸 · 불일치 · 원본 누락 자동 표시'
ck['A1'].font = f(13, True)
head_row(ck, 3, ['점검 항목', '문제 행 수', '설명'], [34, 11, 80])
CHECKS = [
    ('문제가 있는 행 (전체)', f'=COUNTIF({col("chk")},"?*")', '기능 목록 "점검" 열이 비어 있지 않은 행 — 필터로 찾기'),
    ('상태 빈 칸', f'=COUNTIF({col("chk")},"*상태*")', '수준 2·3 행은 상태 필수'),
    ('코드 위치 빈 칸', f'=COUNTIF({col("chk")},"*코드위치*")', '실동작·화면 동작·데모 행은 코드 위치 필수'),
    ('목표 동작 빈 칸', f'=COUNTIF({col("chk")},"*목표*")', '"현재 유지" 또는 "하위 기능 참조"도 값으로 인정'),
    ('설계 위치 빈 칸', f'=COUNTIF({col("chk")},"*설계*")', '3번 시스템 설계서의 장 번호'),
    ('단계 빈 칸', f'=COUNTIF({col("chk")},"*단계 *")', '4번 2장 단계'),
    ('단계 불일치', f'=COUNTIF({col("chk")},"*단계불일치*")', '실동작이 아닌데 단계가 "완료"'),
    ('비용 빈 칸', f'=COUNTIF({col("chk")},"*비용*")', '실동작이 아닌 행은 비용 항목 또는 "없음" 필수'),
    ('범위 제외 결정 누락', f'=COUNTIF({col("chk")},"*결정*")', '범위 제외는 4번 3장 결정 번호 필수'),
    ('기능 ID 중복', f'=COUNTIF({col("chk")},"*ID중복*")', '한 번 부여한 ID는 재사용 금지'),
    ('"미정" 단계 기능', f'=COUNTIF({col("stage")},"미정")', '4번 3장 미결정 목록에 올라가야 함'),
]
for i, (a, fx, b) in enumerate(CHECKS):
    r = 4 + i
    ck.cell(r, 1, a)
    ck.cell(r, 2, fx)
    ck.cell(r, 3, b)
    for c in (1, 2, 3):
        ck.cell(r, c).font = f(10, c == 1)
        ck.cell(r, c).border = BORDER
        ck.cell(r, c).alignment = Alignment(vertical='top', wrap_text=True, horizontal='center' if c == 2 else 'left')
last_chk = 4 + len(CHECKS) - 1
ck.conditional_formatting.add(f'B4:B{last_chk - 1}', FormulaRule(formula=['B4>0'], fill=PatternFill('solid', fgColor='F6E0E0'), font=Font(name=FONT, bold=True, color='9A2B2B')))
ck.conditional_formatting.add(f'B4:B{last_chk - 1}', FormulaRule(formula=['B4=0'], fill=PatternFill('solid', fgColor='DFF0E3'), font=Font(name=FONT, bold=True, color='1E6B34')))

# 원본 함수 대조
if os.path.exists(PROTO):
    html = open(PROTO, encoding='utf-8').read()
    funcs = sorted(set(re.findall(r'function ([A-Za-z0-9_]+)', html)))
else:  # 원본 HTML이 저장소에 없을 때 (Q-13) — 추출해 둔 함수 목록 사용
    from prototype_functions import FUNCS as funcs
HELPER = {  # 화면 기능이 아닌 공통 도구 함수
    'toast': '알림 표시 공통', 'switchTab': '탭 이동 공통', 'goTo': '기구 찾기 단계 이동', 'goCal': '칼로리 단계 이동',
    'goMarket': '마켓 화면 이동', 'goDeliv': '배달 화면 이동', 'commView': '커뮤니티 화면 전환', 'rmStep': '단계 표시 공통',
    'updateRest': '휴식 타이머 표시 공통', 'renderPlates': '1RM 계산기 원판 표시', 'productCard': '상품 카드 공통',
}
p0 = last_chk + 3
ck.cell(p0 - 1, 1, f'원본 HTML 함수 대조 — 원본의 함수 {len(funcs)}개가 기능 목록 "원본 위치"에 나오는지 (누락 = 원본 기능이 추적표에 없을 가능성)').font = f(11, True)
head_row(ck, p0, ['원본 함수', '추적표 언급 수', '구분'], [34, 11, 80])
for i, fn in enumerate(funcs):
    r = p0 + 1 + i
    ck.cell(r, 1, fn + '()')
    ck.cell(r, 2, f'=COUNTIF({col("proto")},"*{fn}(*")')
    ck.cell(r, 3, ('공통 도구 — ' + HELPER[fn]) if fn in HELPER else '화면 기능')
    for c in (1, 2, 3):
        ck.cell(r, c).font = f(9.5)
        ck.cell(r, c).border = BORDER
    ck.cell(r, 2).alignment = Alignment(horizontal='center')
pl = p0 + len(funcs)
ck.conditional_formatting.add(f'B{p0 + 1}:B{pl}', FormulaRule(formula=[f'AND(B{p0 + 1}=0,LEFT(C{p0 + 1},2)="화면")'],
                              fill=PatternFill('solid', fgColor='F6E0E0'), font=Font(name=FONT, bold=True, color='9A2B2B')))
ck.cell(5 + len(CHECKS) - 1 + 1, 1)  # 자리 유지
sumr = last_chk + 1
ck.cell(sumr, 1, '원본 화면 함수 중 추적표 미언급')
ck.cell(sumr, 2, f'=COUNTIFS(B{p0 + 1}:B{pl},0,C{p0 + 1}:C{pl},"화면 기능")')
ck.cell(sumr, 3, '아래 "원본 HTML 함수 대조" 표에서 빨간 행 확인')
for c in (1, 2, 3):
    ck.cell(sumr, c).font = f(10, c == 1)
    ck.cell(sumr, c).border = BORDER
ck.cell(sumr, 2).alignment = Alignment(horizontal='center')
ck.conditional_formatting.add(f'B{sumr}', FormulaRule(formula=[f'B{sumr}>0'], fill=PatternFill('solid', fgColor='F6E0E0'), font=Font(name=FONT, bold=True, color='9A2B2B')))
ck.conditional_formatting.add(f'B{sumr}', FormulaRule(formula=[f'B{sumr}=0'], fill=PatternFill('solid', fgColor='DFF0E3'), font=Font(name=FONT, bold=True, color='1E6B34')))

# ================= 시트 4: 문서 목록 =================
dl = wb.create_sheet('문서 목록')
dl['A1'] = '문서 목록 — 짐파인드(GYMFIND) 문서 체계 5종 (최신 판)'
dl['A1'].font = f(13, True)
head_row(dl, 3, ['번호', '문서', '시점', '파일명 (docs/)', '판', '상태', '마지막 갱신', '담당', '원천 자료 (기존 파일)'], [6, 22, 12, 40, 8, 10, 12, 14, 60])
DOCS = [
    ('1', '서비스·기능 정의서', '[기준선]', 'GYMVIA-1_서비스기능정의서_r2.docx', 'r2', '작성 완료', '2026-12-28', '책임자',
     'FIT_LINK_prototype.html, 범위 조정안(2026-11-21), 이 추적표, README 대응표'),
    ('2', '버전 보고서', '[현재]', 'GYMVIA-2_버전보고서_v2.24.0.docx', 'v2.24.0', '작성 완료', '2026-12-24', '릴리스 담당',
     '이전 판 v2.23.0 · v2.22.0 · v2.21.0 · v2.20.1 · v2.20.0 · v2.19.0 · v2.17.0 · v2.16.0 · v2.15.0 · v2.14.0 · v2.13.0 · v2.12.0 · v2.11.0 · v2.10.0 · v2.9.0 · v2.8.0 · v2.7.0 · v2.6.0 · v2.5.0 · v2.4.1 · v2.4.0 · v2.3.0 · v2.2.0 · v2.1.0 · v2.0.2 · v2.0.1 · v2.0.0 · FITLINK-2 v1.0.3(_보관), 이 추적표 "요약" 시트, GitHub Releases'),
    ('2 부록', '실동작 테스트 가이드', '[현재]', 'GYMVIA-2_부록_실동작테스트가이드_v2.24.0.docx', 'v2.24.0', '작성 완료', '2026-12-24', '릴리스 담당',
     '이 추적표의 실동작 기능 전부 (tool/docs/make_test_guide.py) · 이전 판 v2.23.0 · v2.22.0 · v2.21.0 · v2.20.1 · v2.20.0(_보관)'),
    ('3', '시스템 설계서', '[현재→목표]', 'GYMVIA-3_시스템설계서_r2.docx', 'r2', '작성 완료', '2026-12-28', '개발',
     '이전 판 FITLINK-3 r1(_보관), CLAUDE.md, data/README.md, firestore.rules, server/ (NCP 서버 코드) — 목표 구조는 NCP (D-020~D-025)'),
    ('4', '구축 계획서', '[목표]', 'GYMVIA-4_구축계획서_r2.docx', 'r2', '작성 완료', '2026-12-28', '책임자',
     '이전 판 FITLINK-4 r1(_보관), 범위조정 영향보고서·네이버클라우드 전환방안(2026-11-21, _보관)'),
    ('5', '기능 추적표', '공통', 'GYMVIA-5_기능추적표_r2.xlsx', 'r2', '작성 완료', '2026-12-28', '개발',
     'FITLINK-5 r1 (152행) + 범위 조정안 넣기/빼기 + 신규 3행'),
]
for i, row in enumerate(DOCS):
    r = 4 + i
    for c, v in enumerate(row, 1):
        cell = dl.cell(r, c, v)
        cell.font = f(10, c == 2)
        cell.border = BORDER
        cell.alignment = Alignment(vertical='top', wrap_text=True, horizontal='center' if c in (1, 3, 5, 6, 7) else 'left')
dl.cell(10, 1, '문서 안내: docs/README (1쪽) — 이 시트와 같은 목록 · 이전 판(FITLINK-n)은 docs/_보관/').font = f(9, color='666666')

# ================= 시트 5: 범례 =================
lg = wb.create_sheet('범례')
lg.column_dimensions['A'].width = 20
lg.column_dimensions['B'].width = 100
LEG = [
    ('상태 (5단계)', None),
    ('실동작', '실제 계산·저장·연동으로 동작'),
    ('화면 동작', '화면·버튼은 동작하나 결과가 고정값(목업)이거나 일부만 반영·저장'),
    ('데모', '흉내만 냄 — 정해진 결과나 안내 알림만 표시(가짜 인식·가짜 결제 등)'),
    ('미구현', '화면이나 기능 자체가 없음'),
    ('범위 제외', '만들지 않기로 결정 — 관련 결정 번호 필수'),
    ('기능 ID', None),
    ('형식', 'F-영역코드-번호 — 번호는 영역 안 계층 번호 (예: 번호 3.4.2 → F-SIG-4.2), 영역 행은 F-영역코드'),
    ('규칙', '한 번 부여한 ID는 변경·재사용 금지 · 삭제 기능은 비고에 "폐기" 표시 · 새 기능은 다음 번호'),
    ('영역 코드', 'APP 앱 시작 · HOME 홈 · SIG 헬스장 찾기(시그니처) · COACH AI 코치 · INB 인바디 · COMM 커뮤니티 · MKT 마켓 · B2B 운영자 전용관 · DLV 배달 · CAL 칼로리 · MY 마이·포인트 · SYS 공통'),
    ('테스트 번호', 'T-영역코드-화면번호 (예: T-SIG-4 = 기구 찾기 4단계 시나리오) · 실동작·화면 동작·데모만 부여, 나머지 "—"'),
    ('열 묶음', None),
    ('[기준선] 원본 설계', '원본 위치: FIT_LINK_prototype.html의 화면(tab-…)·함수 이름 · 설계 동작: 원본 화면·문구가 약속한 동작(신규는 [신규] — 정의서·계획서에서 정한 동작, 2026-12-17 원본 HTML 확인) · 원본/신규: 원본에 없던 기능은 "신규"'),
    ('설계 대비 (현재 동작 앞 표시)', None),
] + [(v, t) for v, t in [
    ('○ 설계대로', '설계한 동작을 실제로 함 (원본보다 넓힌 것 포함, 넓힌 점은 ▶ 뒤에)'),
    ('△ 일부', '핵심은 되지만 설계의 일부가 빠짐 — 빠진 것은 ▶ 뒤에'),
    ('⇄ 바꿈', '결정(D-nnn)이나 사용자 결정으로 설계와 다르게 만듦 — 바꾼 내용은 ▶ 뒤에'),
    ('◇ 데모', '화면만 있고 결과는 고정값·알림 — 설계의 실제 동작 없음'),
    ('× 없음', '기능이 없음'),
    ('— 보류', '범위 조정으로 앱에서 뺌 (D-010 보류 · D-014 빼기 · D-007 실시간 인원)'),
]] + [
    ('[현재] 2.24.0', '상태 · 현재 동작 · 코드 위치(저장소 경로) · 남은 일'),
    ('[목표] 앞으로', '목표 동작("현재 유지" = 더 할 일 없음, "하위 기능 참조" = 묶음 행) · 설계 위치(3번 시스템 설계서 장) · 인터페이스·데이터 · 비용 항목 · 단계'),
    ('연결 · 관리', '관련 결정 · 테스트 · 웹 바로가기 · 비고 · 점검(자동 — 빈 칸·불일치 표시)'),
    ('설계 위치 (3번 장)', None),
    ('3-1 ~ 3-8', '3-1 아키텍처 개요 · 3-2 앱 · 3-3 서버 · 3-4 데이터베이스 · 3-5 인터페이스 · 3-6 보안·개인정보 · 3-7 운영·배포 · 3-8 처리 흐름 (절 번호는 3번 작성 시 추가)'),
    ('비용 항목 (4번 1장)', None),
] + [(k, nm + ' — 4번 구축 계획서 1-3') for k, nm in COSTS] + [
    ('없음 / — / 미집계', '"없음" = 남은 일이 있으나 비용 없음 · "—" = 남은 일 없음 · "미집계" = 제휴·견적 필요'),
    ('단계 (4번 2장)', None),
    ('완료', '현재 버전(2.24.0)까지 끝남(더 할 일 없음)'),
    ('1단계 기반', '계정·로그인, 기기 기록 저장, 네이버 지도, 개발·운영 서버 분리'),
    ('2단계 공유', '헬스장·기구 데이터 서버 이전, 사업자 인증, 커뮤니티·챌린지·랭킹, 푸시'),
    ('3단계 AI', '휴대폰 안 AI(ML Kit·Health Connect), 서버 AI(코치·기구·음식 인식), 리포트'),
    ('4단계 결제', '결제가 필요한 기능 — 마켓·배달 재개 시 (현재 보류)'),
    ('5단계 출시', 'Play 스토어, App Check, 상용 지도, iOS(선택)'),
    ('미정 / 보류 / 범위 제외 / —', '미정 = 범위·제휴 결정 필요(4번 3장 미결정) · 보류 = 인지도가 생긴 뒤 추가(D-010, 코드는 태그 보관) · 범위 제외 = 만들지 않음 · — = 하위 기능에 위임'),
    ('관련 결정 (4번 3장)', None),
    ('D-001 (2026-11-12)', 'Flutter 단일 코드로 Android·웹(이후 iOS) 제작'),
    ('D-002 (2026-11-12)', '지도: 공개 OpenStreetMap 사용, 상용 시 타일 제공자 교체 → D-016(네이버 지도)으로 구체화'),
    ('D-003 (2026-11-14)', '헬스장·기구 데이터는 CSV로 관리 → 앱 코드 자동 생성'),
    ('D-004 (2026-11-14)', 'Firebase 익명 로그인 + Firestore, 서울 리전'),
    ('D-005 (2026-11-14)', '서버 공유는 회원 제보만, 운영자 등록은 사업자 인증 전까지 기기 저장'),
    ('D-006 (2026-11-14)', '"없어요" 제보는 다른 회원 2명 이상 + "있어요"보다 많을 때만 전체 반영'),
    ('D-007 (2026-11-17)', '헬스장 실시간 인원("현재 인원")은 범위 제외'),
    ('D-008 (2026-11-17)', 'AI는 휴대폰 안 처리 우선, 서버 AI는 Claude Haiku 최소 사용'),
    ('D-009 (2026-11-21, 11-24 갱신)', '개인정보 처리방침 문의처: 짐비아 운영팀 · gymvia.cs@gmail.com'),
    ('D-010 (2026-11-21)', '범위 조정: 마켓·배달·포인트 허브와 연결 버튼 보류(인지도가 생긴 뒤), 코드는 태그 보관 후 삭제'),
    ('D-011 (2026-11-24)', '이름 짐비아(GYMVIA), 앱 ID kr.gymvia.app, WILD WEAR 표기 제거'),
    ('D-012 (2026-11-24)', '하단 탭: 홈 · 헬스장 찾기 · 커뮤니티 · 칼로리 · 마이'),
    ('D-013 (2026-11-24)', '운영자 전용관 진입: 마이 메뉴 + 확정 화면 링크'),
    ('D-014 (2026-11-24)', '칼로리 "마켓 보기" 빼기'),
    ('D-015 (2026-11-24)', '포인트 전체 보류, 보상은 배지·연속 기록'),
    ('D-016 (2026-11-21)', '지도·길찾기는 네이버 지도 — 길찾기는 앱 URL Scheme(키 없음, 2.0.1), 지도 화면은 NCP Maps (Android 앱 2.2.0)'),
    ('D-017 (2026-11-24)', 'PT 예약은 예약 요청만, 결제는 현장'),
    ('D-018 (2026-11-21)', '신규 기능: 오늘 할 운동으로 찾기, 내 이용권(체인), 헬스 소개팅(조건부)'),
    ('D-019 (2026-11-30)', '오늘 가볼만한 헬스장은 영업 상태·거리·보유 기구 기준 (실시간 인원 없음)'),
    ('D-020 (2026-12-04)', '서버는 네이버클라우드(NCP)로 단계 전환 — 4번 구축 계획서 4장'),
    ('D-021 (2026-12-04)', '서버 데이터는 관리자 웹에서 관리, 헬스장 운영자는 운영자 포털을 따로'),
    ('D-022 (2026-12-04)', '건강 기록은 기본은 집계, 개인 기록은 제한 열람'),
    ('D-023 (2026-12-04)', 'NCP 구성: Cloud DB for PostgreSQL + API 서버, 기구 제보는 한 번에 이전 후 Firebase 즉시 종료'),
    ('D-024 (2026-12-04)', '서버 AI도 네이버클라우드(CLOVA Studio·OCR·Speech·Voice 등)로 — 4번 구축 계획서 4-4'),
    ('D-025 (2026-12-04)', '클라우드 DB는 1개만 — 개발·테스트는 노트북·CI의 PostgreSQL'),
    ('기준', None),
    ('기준 버전', '2.24.0 (2026-12-24 배포, Android 앱 · 웹 데모는 지도만 OpenStreetMap) · 원본 FIT_LINK_prototype.html 대비 · 출시 전 서버 변경: 기구 사진 판단 서버 연결(2026-12-26, F-SIG-2.1)'),
    ('출처', 'FIT_LINK_1.0.3_기능_구현현황_수정본.xlsx의 152행을 이어받아 열 추가 · 상태 변환: 구현→실동작(화면만 동작하면 화면 동작), 부분 구현→화면 동작(데모면 데모), 미구현→데모 또는 미구현'),
    ('2.0.0 변경', 'tool/docs/scope_v2.py — 범위 조정안(2026-11-21) 넣기/빼기와 Q-14~Q-23 결정을 1.0.3 행 위에 덧씌움 · 보류 기능은 ID 유지(재사용 금지), 상태 "범위 제외" + 단계 "보류"'),
]
for r, (k, v) in enumerate(LEG, 1):
    a, b = lg.cell(r, 1, k), lg.cell(r, 2, v)
    if v is None:
        a.font = f(11, True, '8A6A1F')
        continue
    a.font = f(10, True)
    b.font = f(10)
    a.border = b.border = BORDER
    a.alignment = Alignment(vertical='top', wrap_text=True)
    b.alignment = Alignment(wrap_text=True, vertical='top')
    if k in SCOL:
        bg, fg = SCOL[k]
        a.fill = PatternFill('solid', fgColor=bg)
        a.font = f(10, True, fg)
        a.alignment = Alignment(horizontal='center')

for sh in wb.worksheets:
    sh.sheet_view.zoomScale = 90
wb.move_sheet('요약', offset=-1)
wb.active = 0
wb.save(OUT)
print('saved', len(data), 'rows; funcs', len(funcs))
missing = [fn for fn in funcs if fn not in HELPER and not any((fn + '(') in d['proto'] for d in data)]
print('uncovered:', missing)
