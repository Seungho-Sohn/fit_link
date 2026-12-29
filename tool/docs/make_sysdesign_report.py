# GYMVIA-3 시스템 설계서 r2 (개조식, 짐비아 2.0.0 기준) — 1 개요 · 2 앱 · 3 서버 · 4 DB · 5 인터페이스 · 6 보안 · 7 운영 · 8 처리 흐름
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DOCS = os.path.join(ROOT, 'docs')
FIG = os.path.join(DOCS, '_그림')
sys.path.insert(0, HERE)
from docx.enum.section import WD_ORIENT, WD_SECTION
from docx.shared import Cm
import report_lib
from report_lib import Report

OUT = os.path.join(DOCS, 'GYMVIA-3_시스템설계서_r2.docx')
R = Report()
R.doc.sections[0].footer.paragraphs[0].runs[0].text = 'GYMVIA-3 시스템 설계서 r2 · '
B = R.bullets


def T(h, rows, *a, **k):
    t = R.table(h, [[v if isinstance(v, list) else str(v) for v in r] for r in rows], *a, **k)
    if len(t.rows) <= 9:
        for row in t.rows[:-1]:
            for c in row.cells:
                for p in c.paragraphs:
                    p.paragraph_format.keep_with_next = True
    return t


def flow(title, ids, steps):
    R.h3(title)
    B(['관련 기능: ' + ids], size=8.5)
    R.numbered(steps, size=9.5)


R.title('짐파인드(GYMFIND) 시스템 설계서', '앱 · 서버 · 데이터베이스 · 인터페이스 · 보안 · 운영')
R.meta([
    ['문서 번호 · 판', 'GYMVIA-3 · r2 — 이전 판: FITLINK-3 r1 (docs/_보관/)'],
    ['작성일', '2026-11-25'],
    ['기준 버전', '짐파인드(이전 짐비아) 2.24.0 (2026-12-24 배포) + 출시 전 서버 변경(기구 사진 판단 서버 2026-12-26, 회원 차단·회원 닉네임 찾기 2026-12-29) — [현재] 구조와 [목표] 구조(네이버클라우드, D-020~D-038)를 함께 기록'],
    ['시점 표시', '[현재] = 2.24.0에 있음(서버는 2026-12-28 상태) · [진행 중] = 서버에 만들었지만 앱 출시 전 · [목표] = 앞으로 만들 것 — NCP 단계 N2~N9(4번 4-7) 또는 로드맵 단계 병기 · [보류] = 마켓·배달·포인트 재개 시 (D-010)'],
    ['참조 표기', '"→ 4-2" = 4번 구축 계획서 2장 · "D-004" = 결정 · "Q-01" = 미결정 · "C-2" = 비용 항목 · "F-SIG-6.4" = 기능 ID · "N3" = 4번 4-7의 NCP 단계'],
    ['문서 체계', ['1 서비스·기능 정의서 r2', '2 버전 보고서 v2.24.0', '**3 시스템 설계서 r2 (이 문서)**', '4 구축 계획서 r2', '5 기능 추적표 r2']],
    ['코드와의 관계', '클래스·필드의 세부는 코드가 원천 — 이 문서는 구조·규칙과 파일 경로만 기록'],
])
R.toc()
R.h3('개정 이력')
T(['판', '날짜', '내용'], [
    ['r1', '2026-11-18', ['첫 판 — FIT_LINK_시스템_아키텍처_설계서 1~9장을 장 번호 체계(3-1~3-8)로 재구성',
                         '[현재] 코드 구조·데이터·보안 규칙·주소 목록 보강, 기능 ID·결정·단계 연결',
                         '기능별 매핑(구 10장) → 5번 추적표, 단계 계획(구 11장) → 4번 2장, 미결정(구 12장) → 4번 3장']],
    ['r2', '2026-11-25', ['짐비아 2.0.0 기준 — 5개 탭, 운영자 전용관 #/b2b, 운동·체인 데이터(CSV 4종), 개인정보 처리방침 반영',
                         '마켓·배달·포인트 관련 서버 함수·컬렉션은 [보류] 표시 (설계는 유지)', '길찾기 네이버 지도 앱(2.0.1), 지도 화면 NCP Maps(목표) 반영']],
    ['r2 보완', '2026-12-07', ['[목표] 구조를 Firebase → 네이버클라우드로 전면 개정 (D-020~D-025) — 구성도, 서버(3장), PostgreSQL 표(4장), API(5장), 보안(6장), 운영(7장), 처리 흐름(8장)',
                             '[현재]는 실제대로 유지 — 기구 제보 공유는 Firebase(N4에서 이전 후 종료), 그 밖은 기기 저장 · 2.13.0까지의 기기 기능·코드 구조 반영',
                             '[진행 중] NCP N1 계정·보안 완료, N2 VPC·서브넷 생성(2026-12-07)·Cloud DB 생성 중, server/ health 코드']],
    ['r2 보완', '2026-12-11', ['2.15.0 — N3(앱 API·관리자 웹 v1)·N4(기구 제보 이전) 완료 반영: [현재] 서버 = NCP API Gateway + Cloud Functions + Cloud DB, Firebase 종료',
                             '앱 코드 구조(gear_cloud_ncp · catalog · server_sync · notice_card), 첫 실행·이전 흐름(8장)을 실제대로 갱신 — 이전은 A안(옮기지 않고 기기가 다시 올림)']],
    ['r2 보완', '2026-12-15', ['2.16.0 — N6 AI 1차 [현재]: /ai/coach·/ai/inbody(켜짐)·/ai/gear(꺼짐), CLOVA Studio는 API Gateway "clova" 경유, 사용량 표 ai_usage·ai_daily · 처리 흐름 8-7 · N5 회원 API는 준비 완료(카카오 등록 대기)']],
    ['r2 보완', '2026-12-15', ['2.17.0 — N5 회원 [현재]: 카카오 로그인(SDK, ID 토큰 서버 확인)·기록 동기화, 처리 흐름 8-2']],
    ['r2 보완', '2026-12-16', ['/ai/gear 실제 모양 — 사진은 dataUri.data에 "data:image/…;base64," 표시와 함께, 모델은 종류·보이는 브랜드만 답하고 서버가 카탈로그 후보로 바꿈, 응답에 category·brand · 실패 응답 reason (정확도 시험 중, 앱은 아직 부르지 않음)']],
    ['r2 보완', '2026-12-17', ['2.20.0 디자인 — 색·글꼴 기준(lib/theme.dart) 바뀜, 홈 화면 구성 · 앱 구조·서버·데이터는 그대로']],
    ['r2 보완', '2026-12-28', ['2.21.0~2.24.0 반영 [현재]: 커뮤니티 공유(D-034)·헬스장 운영자(앱 운영자 전용관, D-035)·PT 예약 요청(D-036)·알림함·FCM 푸시(push 액션, D-037) — 3장 자원·API, 4장 표(migration 005~008), 5장 인터페이스, 6장 권한, 8장 흐름',
                             '기구 사진 판단 서버 [진행 중 — 서버 연결 완료, 앱 출시 전]: 서브넷 gymvia-ai · 서버 gymvia-gear(SigLIP 2 + 종류 분류기, D-038) · /ai/gear → POST /classify · 구성도에 추가',
                             '작은 정리(#133): 관리자 웹 배포 뒤 Global Edge 자동 Purge, 주소 / → /index.html']],
    ['r2 보완', '2026-12-29', ['이름 변경 짐파인드(GYMFIND, D-039, #137): 화면 문구·아이콘·관리자 웹·AI 코치 이름·OTP 발급자 "GYMFIND 관리자"만 바뀜 — 앱 ID·패키지·API 머리글·NCP 자원·DB 이름은 그대로',
                             '[진행 중 — 서버 반영, 앱 2.25.0 출시 전] 커뮤니티 회원 차단(#138): migration 009 user_blocks, GET·PUT /community/blocks, 피드·댓글 조회에서 차단한 회원 제외, 댓글 알림 생략',
                             '웹 계정 삭제 요청(#139): web/account-delete.html, 관리자 웹 회원 찾기에 닉네임(정확히) 추가 · 표 버전 9']],
], [1.6, 2.2, 13.2], size=9)
R.page_break()

# =====================================================================
R.h1('1. 아키텍처 개요')
R.h2('1-1. 목적 · 범위')
B(['2.13.0(앱 중심 — 기록은 기기에, 서버는 기구 제보 공유만 Firebase) → 네이버클라우드(NCP) 서버로 실제 회원 서비스를 만드는 전체 구조 (D-020)',
   '대상: 앱(Android·웹, iOS 예정), 관리자 웹·운영자 포털, 서버, 데이터베이스, 외부 서비스, 개발·운영 체계',
   '제외: 비용 금액·일정·결정 과정 → 4번 구축 계획서(NCP 단계는 4장), 기능별 상태 → 5번 기능 추적표'])
R.h2('1-2. 설계 원칙')
T(['원칙', '내용', '근거'], [
    ['관리형 상품 우선', 'NCP 관리형 상품(API Gateway · Cloud Functions · Cloud DB for PostgreSQL) 조합 — 서버 컴퓨터 직접 운영 최소화, 함수로 안 되면 작은 VM', 'D-020, D-023'],
    ['앱은 API만', '앱·관리자 웹·운영자 포털은 HTTPS API만 호출 — DB는 VPC 사설 서브넷에 두고 인터넷에 노출하지 않음', 'D-023'],
    ['권한·돈은 서버만', '로그인 확인, 운영자 권한, 집계(재개 시 결제 승인·주문 확정)는 API 서버에서만 처리 — 결제·포인트는 현재 보류', 'D-010, D-023'],
    ['비밀키는 서버에만', 'DB 비밀번호·AI 키·토큰 서명 키를 앱·저장소에 넣지 않음 → 액션 디폴트 파라미터 + 암호화(D-027), API 서버가 대신 호출', 'D-024, D-027'],
    ['휴대폰 안 처리 우선', '사진·건강 정보는 기기 안 AI(ML Kit 등)로 먼저 → 안 되는 것만 서버 AI(NCP CLOVA)', 'D-008, D-024'],
    ['사람 확인 유지', 'AI 인식 결과는 항상 사용자가 확인·선택 (단정하지 않음)', 'F-SIG-3'],
    ['오프라인 우선', '인터넷 없이 핵심 화면 동작, 연결되면 동기화 ([현재] 기록은 기기 저장, 제보는 연결 시 업로드)', 'F-SYS-5'],
    ['최소 권한', '회원은 자기 데이터만, 운영자는 자기 헬스장만(관리자 승인 후 반영), 건강 기록 개인 열람은 제한·기록', 'D-005, D-021, D-022'],
    ['클라우드는 한 벌', '클라우드 DB 1개 — 출시 전 시험용, N4부터 운영용 · 개발·자동 테스트는 노트북·CI의 PostgreSQL', 'D-025'],
    ['자동화', '테스트·배포를 GitHub Actions로 자동화 — NCP 배포 키는 GitHub Secrets', 'F-SYS-1, F-SYS-2'],
], [3.2, 11.0, 2.8], first_col_bold=True, size=8.5)
R.h2('1-3. [현재] 2.24.0 구조')
T(['영역', '현재 상태'], [
    ['모바일 앱', ['Flutter 단일 코드 → Android APK(kr.gymvia.app, Android 8.0 이상) + 웹(GitHub Pages)', '하단 5개 탭(홈 · 헬스장 찾기 · 커뮤니티 · 칼로리 · 마이), 운영자 전용관은 마이에서 진입',
                  '마켓·배달·포인트 코드 삭제 (태그 archive/store-delivery-points 보관)', '사용자 기록(운동·유산소·체성분·물·식단)은 기기 안 저장 + 동의한 카카오 회원은 서버에도(2.17.0) · 눈바디 사진·알림 예약은 기기에만 · 백업 파일(2.11.0)', '커뮤니티 글·운영자·PT·알림함은 서버(2.21.0~2.24.0), 메이트·랭킹 등은 아직 목업']],
    ['서버', ['NCP (2.15.0): API Gateway + Cloud Functions(api·admin·migrate·health) + Cloud DB for PostgreSQL — 익명 토큰, 기구 제보 공유, 기준 데이터·공지·앱 설정 · 관리자 웹(Object Storage + Global Edge) · Firebase는 2.15.0에서 종료 (D-023)',
             '+ 카카오 회원·기록 동기화(2.17.0) · AI 코치·결과지(CLOVA, 2.16.0) · 커뮤니티(2.21.0) · 운영자(2.22.0) · PT 예약 요청(2.23.0) · 알림함·푸시(push 액션 + FCM, 2.24.0)',
             '[진행 중] 기구 사진 판단 서버 gymvia-gear(NCP 서버 1대, 사설 IP) — api 연결·관리자 웹 켬(2026-12-26), 앱은 다음 판부터',
             '비밀값은 액션 디폴트 파라미터 + KMS 암호화(D-027)']],
    ['데이터', ['헬스장·기구·운동: CSV 4종 → 앱 코드로 생성(빌드에 포함, 기본값) + 서버 판(관리자 웹 CSV 가져오기·수정)이 더 새로우면 받아 씀(2.15.0)', '커뮤니티 글·댓글·신고, 운영자 신청·보유 기구, PT 트레이너·요청, 알림: Cloud DB (2.21.0~2.24.0) · 메이트·챌린지 랭킹 등: 앱 안 목업']],
    ['외부 연동', ['네이버 지도(Android, 2.2.0) · OpenStreetMap(웹·대체), 네이버 지도 앱 길찾기, 기기 위치·카메라', 'Health Connect 읽기(2.13.0), 기기 안 알림(2.12.0)', '카카오 로그인(2.17.0), FCM 푸시(2.24.0, 전달만)']],
    ['개발·배포', ['GitHub + GitHub Actions(앱 분석·테스트·웹 배포, 서버 테스트·빌드, 서명 APK 릴리스)']],
], [3.0, 14.0], first_col_bold=True, size=9)
R.h2('1-4. 구성도 ([현재] 2.24.0 + [진행 중] · [목표])')
B(['다음 쪽 그림 (가로 페이지) · 화살표 = 데이터·호출 방향 · 외부 서비스·AI는 모두 API 서버를 거쳐 호출 (지도 Client ID만 앱에서 직접)'], size=9.5)
sec = R.doc.add_section(WD_SECTION.NEW_PAGE)
sec.orientation = WD_ORIENT.LANDSCAPE
sec.page_width, sec.page_height = Cm(29.7), Cm(21.0)
sec.left_margin = sec.right_margin = Cm(1.5)
sec.top_margin = sec.bottom_margin = Cm(1.3)
R.doc.add_picture(os.path.join(FIG, 'arch.png'), width=Cm(26.5))
sec2 = R.doc.add_section(WD_SECTION.NEW_PAGE)
sec2.orientation = WD_ORIENT.PORTRAIT
sec2.page_width, sec2.page_height = Cm(21.0), Cm(29.7)
sec2.left_margin = sec2.right_margin = Cm(2.0)
sec2.top_margin, sec2.bottom_margin = Cm(2.0), Cm(1.8)
R.h2('1-5. 구성 요소')
T(['계층', '구성 요소', '역할', '상세'], [
    ['사용자 기기', 'Flutter 앱 (Android · 웹 · iOS 예정)', '화면, 기기 저장, 휴대폰 안 AI, 기기 기능', '2장'],
    ['관리 화면', '관리자 웹 · 운영자 포털 (PC 브라우저)', '운영팀 모니터링·데이터 관리 / 헬스장 운영자 (D-021) — 화면 파일은 Object Storage + Global Edge', '3장, 6장'],
    ['API 입구', 'API Gateway', 'HTTPS 주소 하나, 호출 제한 — 앱·관리 화면 공통', '3장, 5장'],
    ['서버 코드', 'API 서버 — Cloud Functions (Node.js 22 · TypeScript, 저장소 server/) · 기구 판단 서버 — NCP 서버 1대 (Python, server/gear-ai/, D-038)', '로그인(JWT)·권한 검사, 데이터 읽기·쓰기, AI 중계, 집계·예약 작업(push 1분마다) / 기구 사진 → 종류별 확률', '3장'],
    ['데이터베이스', 'Cloud DB for PostgreSQL (VPC 사설 서브넷 · KR-2)', '[현재] 회원·헬스장·기구·제보·기록(동의 시)·글·댓글·운영자·트레이너·PT 요청·알림·AI 사용량·관리자·감사 기록', '4장'],
    ['파일 저장', 'Object Storage (+ Global Edge)', '관리 화면 파일, 커뮤니티 사진, DB 내보내기·이전 파일', '4장'],
    ['AI', 'NCP CLOVA Studio · CLOVA OCR [현재] · 기구 판단 서버(SigLIP 2) [진행 중] · CLOVA Speech · Voice [목표]', '코치 대화, 결과지 글자 인식, 기구 사진 종류 판단(D-038), 음성 (D-024)', '5장'],
    ['알림', '[현재] 알림함(Cloud DB) + Google FCM(앱 푸시 전달만, D-037) · [목표] NCP SENS(문자)', 'PT 요청·수락·거절, 운영자 승인, 댓글, 관리자 조치 (2.24.0) — 운동·물 알림은 기기 안 예약', '5장'],
    ['보안', 'Sub Account · 디폴트 파라미터 암호화(D-027) · ACG · Play Integrity', '최소 권한, 비밀키 보관, DB 접근 제한, 우리 앱 확인', '6장'],
    ['외부', '국세청 · 식약처 · 카카오 로그인 · 네이버 지도 (토스·택배·배달은 보류)', '사업자 확인, 영양 정보, 로그인, 지도·길찾기', '5장'],
    ['운영', 'GitHub Actions · Pages · Releases · Cloud Log Analytics · Cloud Insight', '자동 테스트·배포, 웹 데모, 오류·상태·비용 감시', '7장'],
], [2.4, 5.0, 7.8, 1.8], size=8.5)
R.h2('1-6. 데이터가 흐르는 세 가지 길')
B(['**① 앱·관리 화면 → API Gateway → API 서버 → Cloud DB:** 모든 읽기·쓰기 — API 서버가 토큰·권한 검사 [현재 N3~ — 기구 제보·기준 데이터·공지·관리자 웹]',
   '**② API 서버 → NCP AI · 판단 서버:** 비밀키가 필요한 일 — [현재] CLOVA Studio·OCR(API Gateway 경유), 카카오 토큰은 인터넷 없이 공개키로 확인 · [진행 중] 기구 판단 서버(사설망 10.10.3.10) · 결제는 보류',
   '**③ 서버 → 앱:** [현재] push 액션이 1분마다 FCM으로 푸시(API Gateway 통로 gtoken·fcm 경유), 앱은 열 때·당겨서 새로 고침으로 갱신 (제보는 5분마다·내가 쓴 직후, 기준 데이터·공지는 앱 시작 때) · [목표] 문자(SENS)'])
R.h2('1-7. 기술 선택 근거')
T(['영역', '선택', '대안', '근거'], [
    ['앱', 'Flutter', '네이티브 2벌, PWA', 'D-001'],
    ['지도 · 길찾기', '네이버 지도 — 길찾기 앱 URL Scheme [2.0.1], 지도 화면 NCP Maps [현재, Android 2.2.0]', 'OpenStreetMap 유지, 카카오맵, Google Maps, Mapbox', 'D-002, D-016, C-8'],
    ['헬스장·기구 데이터', 'CSV + 생성 도구 [현재] → Cloud DB + 관리자 웹 [N3] (CSV 가져오기 유지)', '코드 직접 작성, 처음부터 서버 DB', 'D-003'],
    ['서버·DB', '네이버클라우드 — API Gateway + Cloud Functions + Cloud DB for PostgreSQL', 'Firebase 유지(D-004, 대체됨), 자체 서버, Supabase', 'D-020, D-023'],
    ['서버 언어', 'TypeScript (Node.js 22) — Cloud Functions 지원 런타임', 'Dart(함수 런타임 없음 → VM 전용)', '4번 4-13'],
    ['AI', '휴대폰 안 AI + NCP CLOVA (크레딧 대상, 국내 처리)', 'Claude Haiku(D-008 당시), Claude Sonnet 전부', 'D-008, D-024, C-1'],
    ['로그인', 'API 서버가 직접 — 익명 토큰(JWT) → 카카오 + 이메일 (D-030)', 'Firebase Auth(NCP에 같은 상품 없음), 카카오만', 'D-023, D-030'],
    ['환경', '클라우드 한 벌 + 노트북·CI PostgreSQL', '개발용·운영용 클라우드 2벌', 'D-025'],
    ['결제 [보류]', '토스페이먼츠 (기준) — 마켓·배달 재개 시', '다른 PG', 'D-010, C-3'],
], [3.0, 5.6, 5.0, 3.4], size=8.5)
R.h2('1-8. 비기능 요구')
T(['구분', '요구', '확인 방법'], [
    ['성능', '첫 화면 3초 이내(중급 Android), 목록 스크롤 끊김 없음, API 응답 2초 이내(AI 제외)', 'Cloud Insight·API 로그, 수동 측정'],
    ['가용성', 'NCP 관리형 상품 가용성 따름 (Cloud DB 고가용성은 끔 — 출시 후 재검토), 서버 장애 시 기기 저장으로 핵심 화면 유지', '오프라인 테스트'],
    ['보안', '권한·역할은 서버만 변경, 비밀키 앱 포함 금지, DB는 사설망, API 권한 자동 테스트', 'CI PostgreSQL 테스트, 코드 검색'],
    ['개인정보', '건강 정보 기기 안 보관 원칙, 서버 보관은 동의한 회원만, 개인 열람 제한·기록(D-022), 삭제 요청 처리([현재] 내 기구 제보 지우기)', '6-4'],
    ['비용', '그린하우스 크레딧 월 약 41만 원 이내, 크레딧 잔액 월 점검 (4번 4-9, Q-10)', 'NCP 사용량·크레딧 화면'],
    ['접근성', 'WCAG 2.2 AA — 화면 낭독 이름, 터치 영역 24×24 이상, 대비 4.5:1, 글자 150%까지 깨짐 없음 [현재]', 'test/a11y_test.dart'],
    ['호환성', 'Android 8.0 이상(2.13.0), 최신 Chrome·Safari·Edge 웹', '기기 테스트'],
], [2.2, 10.4, 4.4], size=8.5)

# =====================================================================
R.page_break()
R.h1('2. 앱')
R.h2('2-1. 기술 구성')
T(['항목', '내용'], [
    ['프레임워크', 'Flutter (Dart) — 단일 코드로 Android · 웹 · iOS [현재: Android·웹]'],
    ['상태 관리', '[현재] AppState(ChangeNotifier) 단일 상태 → [목표 1단계] 기능별 상태 분리(회원·헬스장 찾기·커뮤니티 등)'],
    ['화면 이동', '[현재] go_router — 화면 ↔ 웹 주소 동기화, 딥링크, Android 뒤로 가기 (5-5 주소 목록)'],
    ['로컬 저장', '[현재] shared_preferences(JSON 한 덩어리) + 눈바디 사진 파일(앱 문서 폴더) → [목표] + 보안 저장소(API 토큰), 오프라인 대기열'],
    ['서버 연동', '[현재] HTTPS API 클라이언트(익명 JWT, X-Gymvia-Path 머리글, 2.15.0) · AI 코치·결과지 읽기(AiService → /ai/*, 2.16.0) · 카카오 로그인(kakao_flutter_sdk_user, Android)·기록 동기화(2.17.0) · 커뮤니티(2.21.0)·운영자(2.22.0)·PT(2.23.0)·알림함 + FCM 푸시(firebase_messaging, 전달만, 2.24.0) · 기구 사진 AI(AiGearRecognizer, 켜졌을 때만) → [목표] Play Integrity — Firebase 데이터 상품은 2.15.0에서 제거'],
    ['휴대폰 안 AI', '[목표 3단계] ML Kit 글자 인식·포즈 감지, 음식 분류 모델(TFLite) — 안 되는 것만 서버 NCP CLOVA (D-024)'],
    ['기기 기능', '[현재] 카메라·앨범(image_picker), 위치(geolocator), 외부 링크(url_launcher — 네이버 지도 앱), 기기 안 알림(2.12.0), Health Connect 읽기(2.13.0), 공유·파일 선택(백업, 2.11.0)'],
    ['지도', '[현재] Android: flutter_naver_map(NCP Maps, 야간 지도, 2.2.0) · 웹·대체: flutter_map + OpenStreetMap — GymMap이 선택 (D-016)'],
    ['글꼴', '[현재] 모든 글꼴 앱 내장(실행 중 내려받기 없음), 한글은 Pretendard·Noto Serif KR'],
    ['품질', '[현재] 자동 테스트(위젯·상태·저장·접근성·라우팅·지도·제보 공유), 글자 150% 대응'],
], [3.0, 14.0], first_col_bold=True, size=8.5)
R.h2('2-2. [현재] 코드 구조')
T(['위치', '내용'], [
    ['lib/main.dart', '앱 시작, 글꼴·라이선스 등록, 저장소 연결, 서버 연결(_connectCloud — 화면 표시 후 비동기: 기기 ID → 익명 토큰 → 기준 데이터·공지 → 제보 공유), Shell(화면 선택)'],
    ['lib/state/', 'app_state.dart(전체 상태·화면 이동·제보·운영자 등록·내 이용권), routes.dart(화면 ↔ 주소), router.dart(go_router), persistence.dart(저장)'],
    ['lib/screens/', '탭·흐름별 화면 — home_screen + home/(섹션), gear_flow(헬스장 찾기 탭: 6단계·운동으로 찾기·내 이용권), coach, inbody, community, b2b_screen(운영자 전용관), calorie, my, onboarding'],
    ['lib/services/', 'gear_recognizer(인식 인터페이스 — 데모 / AI), gear_cloud(제보 공유 인터페이스) · gear_cloud_ncp(NCP 구현체·API 클라이언트 GymviaApi) · server_sync(기준 데이터·공지 받기), kakao_auth(카카오 로그인), ai_service(AI), community_service · operator_service · pt_service · inbox_service · push(서버 기능, 서버 없으면 No… 구현체), location(위치·거리), photo_picker(사진), directions(네이버 지도 길찾기), body_photos(눈바디 사진), backup(백업), notifications(알림), health_data(Health Connect)'],
    ['lib/data/', 'equipment.dart(기구·매칭·운동 찾기 규칙), gym_data.dart(헬스장·기구·운동 CSV에서 생성 — 직접 수정 금지), mock_data.dart(원본 목업 데이터·모델)'],
    ['lib/widgets/', 'common.dart(공통 UI·TapArea 등), gym_map.dart(지도)'],
    ['lib/theme.dart', '색(C)·글꼴(F) — 원본 CSS 변수에서 시작, 2.20.0 디자인(디자이너 최종안 + 시안 A 밝은 금: C.gold F5CD62 · goldBright F8D877 · goldDeep D99A2B, 둥근 카드 14)'],
    ['server/', '[현재] NCP 서버 코드(TypeScript, Node.js 22) — 액션 health · api · admin · migrate · push, db/migrations 001~009, node:test 테스트(PGlite·CI PostgreSQL), esbuild 한 파일 빌드 · server/gear-ai/(Python 기구 판단 서버, 설치 스크립트·확인 스크립트)'],
    ['admin/', '[현재] 관리자 웹(Flutter 웹, 이 앱 패키지를 함께 씀 — CSV 검사 규칙 공유) — 대시보드·카탈로그·CSV 가져오기·제보·공지·앱 설정·AI 사용량·회원·커뮤니티·운영자·PT 예약·관리자·감사 기록'],
    ['assets/brand/ · tool/brand/', '브랜드 시안과 생성 스크립트 — 앱 아이콘·시작 화면·웹 공유 이미지·온보딩 소개 이미지 (2.0.2)'],
], [3.2, 13.8], first_col_bold=True, size=8.5)
R.h2('2-3. 앱 내부 계층 [목표]')
B(['**화면 계층:** 5개 탭 + 하위 화면 — 상태를 보여 주고 사용자 입력 전달만 담당',
   '**상태 계층:** 기능별 상태 객체 — 화면에 필요한 값 계산, 로딩·오류 상태 관리',
   '**저장소(Repository) 계층:** 데이터 출처 숨김 — "로컬 캐시 먼저 보여 주고 서버 값으로 갱신"',
   '**서비스 계층:** 서버 함수 호출, 기기 기능(카메라·위치·Health Connect), 휴대폰 안 AI',
   '**교체 가능한 인터페이스:** [현재] GearRecognizer(기구 인식), GearCloud(제보 공유), KakaoAuth, AiService, CommunityService, OperatorService, PtService, InboxService, PushChannel — 서버가 없으면 No… 구현체, 테스트는 가짜 구현'])
R.h2('2-4. 앱 모듈')
T(['모듈', '포함 화면·기능', '기능 ID', '주요 연동 ([목표] API는 3-2)'], [
    ['시작·계정', '온보딩, 저장 복원, 로그인(익명→카카오 [현재], 이메일 보류), 계정 삭제, 알림함·푸시 [현재]', 'F-APP, F-SYS-7, F-SYS-9', 'API 로그인(JWT), 계정 삭제, 알림함·FCM'],
    ['홈', '기구 찾기 메인 카드·바로가기·오늘 기록(2.20.0), 헬스장 추천, 메이트, 챌린지, 소식, 루틴, 운동 기록, 계산기, PT 트레이너·예약 요청(2.23.0), 근육 밸런스, 프로그램, 워치', 'F-HOME', 'API(기준 데이터·기록 동기화·/pt/*), Health Connect, 템플릿'],
    ['헬스장 찾기', '사진 → 인식 → 기구 확인 → 헬스장 매칭 → 지도 → 확정 → 제보, 오늘 할 운동으로 찾기, 내 이용권', 'F-SIG', 'API 기구 인식(판단 서버, 진행 중), API 제보, 네이버 지도'],
    ['AI 코치', '추천 질문, 자유 질문, 주간 리포트, 실시간 코칭', 'F-COACH', 'API 코치(CLOVA Studio), Health Connect, ML Kit 포즈, CLOVA Voice'],
    ['인바디·눈바디', '체성분 입력·변화, 사진 비교', 'F-INB, F-HOME-14', 'CLOVA OCR(결과지), Health Connect'],
    ['커뮤니티', '피드·글쓰기·댓글·좋아요·신고·닉네임 [현재 서버], 사진·랭킹 [목표], 챌린지·그룹(기기 안)', 'F-COMM', 'API /community/* · /me/nickname, [목표] Object Storage(사진)'],
    ['마켓 [보류]', '검색·특가·스토어·상세·장바구니·주문·결제·배송', 'F-MKT', '주문 API, 토스 결제창'],
    ['운영자(B2B)', '전용관(마이·확정 화면에서 진입), 운영자 신청·보유 기구(승인 후 바로 반영) [현재], PT 예약 관리 [현재], 견적·중고·대시보드(아직 전송 없음)', 'F-B2B, F-HOME-16.2', 'API /operator/*, 관리자 웹 승인 (D-035)'],
    ['배달 [보류]', '매장·메뉴·장바구니·결제·주문 추적, FIT 클럽', 'F-DLV', '주문 API, FCM'],
    ['칼로리', '음식 사진·검색 → 결과 → 오늘의 식단, 물 섭취', 'F-CAL', '[목표 N8] 음식 사진(판단 서버 재사용) · 식약처 영양 DB'],
    ['마이', '프로필·배지, 메뉴, 운영자 전용관 진입, 백업, 알림 설정, 개인정보 처리방침·제보 삭제 (포인트 허브는 보류)', 'F-MY-1, F-MY-2, F-MY-4, F-SIG-6.5', 'API 계정 삭제·제보 삭제'],
], [2.4, 7.0, 2.4, 5.2], size=8)
R.h2('2-5. 앱 동작 원칙')
B(['**오프라인:** 읽기는 캐시 우선, 쓰기는 대기열 → 연결되면 전송·재시도 ([현재] 제보는 연결 시 1회 업로드, 성공해야 완료 표시)',
   '**낙관적 표시:** 좋아요·제보는 화면에 바로 반영 → 서버 실패 시 되돌림',
   '**서버 값이 최종:** 권한·제보 집계(재개 시 포인트·주문 상태)는 서버 값만 신뢰, 앱 계산은 미리보기',
   '**권한 요청 시점:** 카메라·위치·건강 데이터·알림 권한은 해당 기능을 처음 쓸 때',
   '**버전 관리:** 서버의 "최소 지원 앱 버전" 확인 → 오래된 앱은 업데이트 안내 [목표]',
   '**접근성 (현재 규칙):** 누를 수 있는 요소는 이름·24×24 이상, 글자 들어간 상자는 고정 높이 금지, 글자 대비 4.5:1'])

# =====================================================================
R.page_break()
R.h1('3. 서버')
R.h2('3-1. 네이버클라우드 자원')
B(['상세 만들기 절차·비용 확인표: 4번 구축 계획서 4-13 · 이름은 클라우드 한 벌 기준(D-025) · 콘솔 작업은 책임자, 배포는 GitHub Actions'], size=9)
T(['항목', '내용'], [
    ['계정', '사업자 회원(와일드웨어) · 파트너 회원 — 메인 계정 2차 인증, 서브 계정 gymvia-admin(콘솔, NCP_INFRA_MANAGER)·gymvia-deploy(API 배포 전용) [현재 N1 완료]'],
    ['리전 · 네트워크', '한국 리전 VPC gymvia-vpc 10.10.0.0/16 — 서브넷 gymvia-db 10.10.1.0/24 · gymvia-fn 10.10.2.0/24 (둘 다 KR-2 · Private) [현재 — 2026-12-07 생성] · gymvia-ai 10.10.3.0/24 (KR-2, 기구 판단 서버) [현재 — 2026-12-26]'],
    ['DB', 'Cloud DB for PostgreSQL gymvia-pg — 최소 사양, 고가용성 끔, 백업 켬, DB gymvia, 사용자 gymvia_app(접근 10.10.2.0/24만) [현재 — 표 버전 9, migration 001~009]'],
    ['접근 규칙 (ACG)', 'DB: TCP 5432 — 출처 10.10.2.0/24(함수 서브넷)만, 그 밖은 모두 막음 [현재] · gymvia-gear-acg: TCP 8080 — 출처 10.10.2.0/24만, 22(설치용)는 설치 뒤 삭제 [현재 2026-12-26]'],
    ['서버 코드', 'Cloud Functions 패키지 gymvia (nodejs:22, gymvia-fn 서브넷 연결) — 원본 server/ (TypeScript → esbuild 한 파일) · 액션 health · api(앱) · admin(관리자 웹) · migrate · push(Cron 1분마다, 2.24.0) [현재]'],
    ['기구 판단 서버', 'gymvia-gear — High CPU 2 vCPU · 4GB, Ubuntu 24.04, 사설 IP 10.10.3.10(공인 IP 없음), systemd 서비스(메모리 상한 3.5GB) · SigLIP 2 so400m ONNX(1.7GB) + 종류 분류기(classifier.json) — 모델 파일은 저장소 밖 · 원본 server/gear-ai/ [진행 중 — 연결 완료, 앱 출시 전, D-038]'],
    ['API 입구', 'API Gateway — 앱·관리자 웹 API gymvia(앱 경로는 하나씩 등록, /admin은 묶음) [현재] · 통로 API clova(CLOVA Studio) · gtoken · fcm(구글 토큰·FCM 발송) — VPC 함수가 인터넷에 직접 못 나가서 [현재]'],
    ['비밀키', '액션 디폴트 파라미터 + 암호화(D-027, 책임자가 콘솔에 입력) — [현재] api: DB_* · JWT_SECRET · CLOVA_* · OCR_* · GEAR_AI_URL · GEAR_AI_KEY (13개) / admin: DB_* · ADMIN_SECRET / push: DB_* · FCM_SERVICE_ACCOUNT · FCM_TOKEN_URL · FCM_SEND_URL · 바꿀 때는 모든 값을 평문으로 다시 넣고 모두 선택해 한 번에 저장(4번 4-17 아) · 카카오 공개키는 관리자 웹 로그인 설정(DB)'],
    ['권한 표시', '[현재] 앱 토큰(JWT)의 종류: anonymous · member(카카오) — 운영자는 토큰 역할이 아니라 승인된 operators 행으로 매 요청 확인(헬스장별) · 관리자 웹 계정은 별도(비밀번호 + OTP, 역할 view · ops · full을 요청마다 DB에서)'],
    ['[종료] Firebase', 'fit-link-6922f — 1.0.3~2.14.0 기구 제보 공유 · 2.15.0 출시와 함께 프로젝트 삭제(2026-12-11, D-023)'],
], [3.0, 14.0], first_col_bold=True, size=8.5)
R.h2('3-2. 서버 API 목록 ([현재] · [목표])')
B(['[현재] 경로는 server/src(app-api · member-api · ai-api · community-api · operator-api · pt-api · push-api)가 원천 · 새 앱 경로는 API Gateway에 리소스·메서드 등록 후 배포 · 입력·출력 → 5-1 · 예약 작업은 Cloud Functions 트리거(정해진 시간)',
   'Firestore 트리거(onPostCreated 등) 대신 API 처리 안에서 같은 트랜잭션으로 집계 — 사진 검사·썸네일은 업로드 확인 API에서'], size=9)
T(['API', '종류', '하는 일', 'NCP 단계', '기능 ID'], [
    ['GET /health', '호출', 'DB 연결 확인 (SELECT 1) — 응답에 주소·오류 원문 없음', 'N2 [현재]', 'F-SYS'],
    ['POST /auth/anonymous', '호출', '기기 익명 계정 + 토큰(JWT) 발급', 'N3 [현재]', 'F-APP-3'],
    ['GET · PUT · DELETE /gear-reports', '호출', '기구 제보 읽기 · 내 제보 쓰기 · 내 제보 모두 지우기', 'N3 [현재]', 'F-SIG-6.3~6.5'],
    ['GET /catalog', '호출', '헬스장·기구·운동·체인 기준 데이터 (버전 비교 후 내려받기, 운영자 목록 반영)', 'N3 [현재]', 'F-SIG-3.3, F-SIG-4.5'],
    ['GET /app-config', '호출', '공지, 최소 지원 버전, 기능 켜기·끄기(ai.gear.on 등)', 'N3 [현재]', 'F-SYS'],
    ['/admin/*', '호출 (관리자 웹)', '대시보드 집계, 헬스장·기구·제보·공지·앱 설정, 관리자 계정·감사 기록', 'N3~ [현재]', '4번 4-8'],
    ['POST /auth/kakao · /auth/refresh', '호출', '카카오 ID 토큰(OIDC)을 공개키로 서버에서 확인 → 익명 계정과 연결 · 토큰 새로 받기 (이메일은 도메인 후, D-032)', 'N5 [현재 2.17.0]', 'F-SYS-7, F-APP-3'],
    ['GET · DELETE /me · PUT /me/consent', '호출', '내 정보 · 탈퇴(회원 데이터·제보 삭제) · 기록 서버 보관 동의(철회하면 기록 삭제)', 'N5 [현재 2.17.0]', 'F-SYS-7'],
    ['GET · PUT /me/records', '호출', '동의한 회원의 날짜별 운동·체성분·물·식단·프로필 기록 동기화', 'N5 [현재 2.17.0]', 'F-HOME-12.4, F-INB-1, D-031'],
    ['POST /ai/coach', '호출', 'AI 코치 자유 질문 — 숫자 기록 요약 → CLOVA Studio(HyperCLOVA X, API Gateway "clova" 경유), 하루 횟수 제한(D-033)', 'N6 [현재 2.16.0]', 'F-COACH-2'],
    ['POST /ai/inbody', '호출', '인바디 결과지 사진 → CLOVA OCR → 체중·골격근량·체지방률 (사진 저장 안 함)', 'N6 [현재 2.16.0]', 'F-INB-1'],
    ['POST /ai/gear', '호출', '기구 사진 → 판단 서버 POST /classify(X-Gear-Key) → 종류별 확률 → 1순위 종류 기구 최대 3개 + 2순위 종류(15% 이상) 최대 2개, "기타"면 종류 없음 · GEAR_AI_* 없으면 예전 HCX-005 방식 · 하루 횟수(D-033)', 'N6 [진행 중 — 서버 켬, 앱은 다음 판]', 'F-SIG-2.1'],
    ['/community/posts (· /{id} · /{id}/comments · /{id}/like · /{id}/report) · /community/comments/{id} (· /report) · PUT /me/nickname', '호출', '글·댓글 읽기(모든 토큰) · 쓰기·좋아요·신고(카카오 회원, 글·댓글은 닉네임도) · 서로 다른 3명 신고 시 자동 숨김 · 하루 글 20·댓글 100 (D-034)', 'N7-1 [현재 2.21.0]', 'F-COMM-1.1~1.6'],
    ['GET /operator/me · POST /operator/apply · PUT /operator/gyms/{gym}/gear', '호출 (앱 운영자 전용관)', '운영자 신청(사업자번호 검사 숫자·연락처, 최대 5) → 관리자 웹 승인 → 승인된 운영자의 보유 기구는 바로 반영(operator_gyms, 변경 기록·되돌리기) (D-035)', 'N7-2 [현재 2.22.0]', 'F-B2B-2, F-B2B-2.1'],
    ['GET /pt/trainers · POST /pt/requests · GET /pt/requests/mine · DELETE /pt/requests/{id}', '호출', '트레이너 목록 · 희망 시간 1~3개 + 전화번호로 요청(답 기다리는 요청 3개·하루 5번) · 내 요청 · 취소 (결제는 현장, D-017·D-036)', 'N7-3 [현재 2.23.0]', 'F-HOME-16, F-HOME-16.1, F-HOME-16.2'],
    ['GET /operator/gyms/{gym}/pt · POST /operator/gyms/{gym}/trainers · PUT · DELETE /operator/trainers/{id} · PUT /operator/pt-requests/{id}', '호출 (승인된 운영자)', '그 헬스장 요청(전화번호는 이 운영자에게만) · 트레이너 올리기·고치기·내리기 · 시간 하나로 수락 또는 사유로 거절', 'N7-3 [현재 2.23.0]', 'F-HOME-16.2'],
    ['GET /notifications · PUT /notifications/read · PUT /push/token', '호출 (카카오 회원)', '알림함(최근 50개·90일·안 읽은 수) · 읽음 표시 · 푸시 토큰 등록·삭제(remove)', '알림 [현재 2.24.0]', 'F-SYS-9'],
    ['push 액션', '예약 (Cron 1분마다)', '보낼 알림을 가져와 기기마다 FCM HTTP v1 발송 · 없는 토큰 삭제 · 5xx·429는 2분 뒤 3번까지 · 24시간 지나면 만료 · 90일 지난 알림 삭제 (D-037)', '알림 [현재 2.24.0]', 'F-SYS-9'],
    ['POST /classify (판단 서버, 사설망)', '호출 (api만)', '사진(base64) → 종류별 확률 · X-Gear-Key 확인 · 사진 저장·로그 안 함 · 큰 요청·깨진 사진 거절', 'D-038 [진행 중]', 'F-SIG-2.1'],
    ['POST /ai/food (가칭)', '호출', '음식 사진 → 음식 이름 후보(판단 서버 재사용 계획) → 식약처 영양 DB 숫자 → 회원이 고르고 양 선택 (계획 2026-12-28, Q-26)', 'N8', 'F-CAL-2'],
    ['POST /quotes', '호출', 'B2B 견적 요청 접수·담당자 알림', 'N7 이후', 'F-B2B-3.2'],
    ['POST · PUT /mate-requests', '호출', '메이트 신청·수락, 상대에게 푸시', 'N7 이후', 'F-HOME-7.1'],
    ['주간 랭킹 확정 · 매일 집계', '예약 (매주 월 00:00 · 매일)', '지난주 랭킹 확정, 챌린지 주차 정리, 지역별 랭킹', 'N7 이후', 'F-COMM-4'],
    ['리마인더 푸시', '예약 (매시)', '회원별 운동 시간에 푸시(FCM) — [현재] 기기 안 알림(2.12.0)', '필요해지면', 'F-HOME-9'],
    ['주간 리포트', '예약 (매주 일)', '템플릿 + 선택적 AI 문장(CLOVA Studio)', 'N6', 'F-COACH-3'],
    ['주문 · 결제 · 포인트 API', '보류', '주문 생성(가격은 서버 계산) → 토스 승인 → 확정 / 출석·미션·특가', '보류', 'F-MKT-7.1, F-DLV-5.3, F-MY-3.x'],
], [4.2, 2.4, 6.4, 1.6, 2.4], size=7.5)
R.h2('3-3. 서버 공통 처리')
B(['**입력 검증:** 모든 API에서 토큰(JWT)·입력 형식 검사, 출시 후 Play Integrity 확인',
   '**중복 방지:** 같은 요청 두 번 처리 안 함 — DB 고유 키 (예: 제보는 회원+헬스장+기구 한 행)',
   '**트랜잭션:** 권한·집계 변경(재개 시 재고·주문 상태)은 PostgreSQL 트랜잭션으로 한 번에 성공 또는 실패',
   '**사용량 제한:** API Gateway 호출 제한 + AI 사람별 하루 횟수 + 서비스 전체 하루 상한(D-033, 관리자 웹에서 변경)',
   '**기록:** 권한 부여·운영자 승인·관리자 변경 내역, 개인 건강 기록 열람(누가·언제·누구·사유, D-022) — 감사 기록 표',
   '**오류 응답:** 사용자용 한국어 메시지 + 내부 오류 코드 — DB 주소·오류 원문은 응답에 넣지 않고 로그에만',
   '**DB 연결:** 함수 실행마다 짧게 연결, 연결 수 제한 — 부족하면 VM 방식 검토(N2 시험 결과)',
   '**시간:** 서버 시각 기준, 주 단위는 한국 시간 월요일 ([현재] 앱의 weekKey와 같은 규칙)'])

# =====================================================================
R.page_break()
R.h1('4. 데이터베이스')
R.h2('4-1. 저장 위치')
T(['위치', '저장하는 것', '이유'], [
    ['기기 안 (앱)', '[현재] 앱 상태 전체(운동 기록·물 섭취 2.1.0, 체성분 2.9.0, 알림 설정 2.12.0), 눈바디 사진 파일(앱 문서 폴더/body_photos, 2.10.0), 백업은 회원이 .json 파일로 직접 보관(2.11.0) / [목표] + 토큰·오프라인 대기열', '건강 정보 최소 수집, 오프라인 동작'],
    ['Cloud DB for PostgreSQL', '[현재] 회원·헬스장·기구·운동·제보·기록(동의한 회원)·글·댓글·운영자·트레이너·PT 요청·알림·AI 사용량·관리자·감사 기록 (주문·포인트는 보류)', '여러 기기·회원 간 공유, 서버 검증, 관리자 웹'],
    ['[종료] Cloud Firestore', 'gear_reports만 — 2.15.0에서 Cloud DB로 바꾸고 Firebase 종료 (D-023)', '2.14.0까지의 제보 공유'],
    ['Object Storage', '[현재] 관리자 웹 화면 파일(Global Edge) · [목표] 커뮤니티·중고 매물 사진, 썸네일, DB 내보내기', '큰 파일 전용'],
    ['기구 판단 서버 디스크', '[진행 중] 모델 파일(vision.onnx · classifier.json)만 — 회원 사진은 저장하지 않음 (D-038)', '판단에 필요한 모델'],
    ['앱에 포함(빌드)', '[현재] 헬스장·기구 카탈로그(CSV 생성, 기본값) + 서버 판(GET /catalog)이 더 새로우면 받아 씀(2.15.0)', '데이터 수정 시 앱 재배포 불필요'],
], [3.0, 8.4, 5.6], size=8.5)
R.h2('4-2. [현재] 기기 저장 형식')
B(['저장소: shared_preferences, 키 fit_link.app_state 하나에 JSON 한 덩어리 (lib/state/persistence.dart)',
   '저장 시점: 상태가 바뀔 때마다 직렬화 → 바뀐 경우에만 기록',
   '저장 항목: 2.21.0 이전에 쓴 내 글(읽기 전용), 온보딩·목표, 운영자 등록(operatorGear), 내 제보(gearReports), 업로드 완료 표시(uploadedLocal), 내 이용권(myChains), 체성분 기록(body, 2.9.0), 눈바디 사진 id(bodyPhotos, 2.10.0), 알림 설정(reminders, 2.12.0), 워치 연결 여부(healthLinked, 2.13.0 — 건강 데이터 자체는 저장 안 함), 식단 기록(meals)·목표 칼로리(kcalGoal)·홈 챌린지 시작일(challenges, 2.14.0)',
   '운동 기록: 종목 id(logExercises — 바꾸지 않음) → 날짜 → 세트(무게·횟수·완료), 마지막으로 고른 종목(2.3.0), 직접 만든 종목 id·이름·부위·방식(2.6.0, 유산소 2.8.0 — 유산소 세트는 횟수 칸에 분·무게 칸에 km), 최근 365일 · 물 섭취: 날짜 → 컵 수, 최근 90일 (2.1.0)',
   '온보딩 답: 목표 · 빈도 · 관심 운동(2.2.0) — 홈 맞춤 루틴에 사용 · 적용한 운동 프로그램 id와 시작일(2.5.0)',
   '저장 안 함: 화면 이동 상태, 챌린지·그룹 참여',
   '예전(1.0.3) 저장본의 포인트·미션·장바구니·찜 항목은 읽지 않고 버림 — 다음 저장 때 사라짐',
   '호환 규칙: 스키마 번호(_schema) — 호환 안 되는 변경 시 증가, 새 필드는 없어도 복원되게 선택값으로 처리 (이전 버전 저장분 유지)',
   '날짜 판단: AppState.now() 사용 (시계는 교체 가능 — 테스트용)'], size=9)
R.h2('4-3. [현재] 헬스장 · 기구 · 운동 데이터 (CSV)')
T(['파일', '한 줄', '주요 열', '규칙'], [
    ['data/gear_catalog.csv', '기구 모델 하나', '기구ID, 브랜드, 제품라인, 이름(한글·영문), 종류, 구동방식, 타겟부위', '기구ID는 영문 소문자·숫자·하이픈, 변경 금지(제보·등록의 키)'],
    ['data/gyms.csv', '헬스장 하나', '헬스장, 위도·경도, 면적(평), 평점, 운영시간, 대표편의, 체인', '이름 중복 금지, 한국 좌표 범위, 운영시간은 24시간 또는 HH:MM–HH:MM(영업 상태 계산), 체인 비우면 독립 헬스장'],
    ['data/gym_gear.csv', '"이 헬스장에 이 기구" 한 건', '헬스장, 기구ID', '헬스장마다 1개 이상, 중복 금지'],
    ['data/exercises.csv', '운동 하나', '운동ID, 운동, 부위, 필요기구종류(/로 여러 개 — 하나만 있으면 됨)', '오늘 할 운동으로 찾기(F-SIG-7)에 사용'],
], [3.4, 2.6, 6.4, 4.6], size=8)
B(['변환: dart run tool/data/import_gym_data.dart → 검사(오류는 파일·엑셀 행 번호) → lib/data/gym_data.dart 생성 (D-003)',
   '일치 검사: test/gym_data_test.dart — CSV와 생성 파일이 다르면 테스트 실패',
   '매칭 규칙: 동일 모델 100 > 같은 브랜드·종류 85 > 같은 종류 60 (lib/data/equipment.dart, F-SIG-4.1)',
   '덧붙는 데이터: 승인된 운영자의 서버 목록(operator_gyms, 2.22.0)이 해당 헬스장 목록을 대체 — 서버 없는 웹 데모만 기기 안 운영자 등록 · 회원 제보가 "없어요" 제외 (D-006, D-035)'], size=9)
R.h2('4-4. PostgreSQL 표 ([현재] migration 001~009 · [목표])')
B(['접근은 모두 API 서버를 거침 — "읽기·쓰기"는 API가 허용하는 대상 · 공통 열: id, created_at, updated_at · 표 정의는 server/db/migrations(SQL, 번호 순서로 적용)',
   '[종료] Firestore gear_reports/{uid__gym__gear} — 2.15.0부터 아래 gear_reports 표 (옛 제보 5건은 옮기지 않음, A안)'], size=9)
T(['표', '주요 열', '읽기', '쓰기', 'NCP 단계'], [
    ['schema_version', 'version, applied_at', '—', '마이그레이션', 'N2'],
    ['users · user_logins', 'kind(익명·회원), device_hash(익명만), last_seen, records_consent_at, nickname, banned_until / provider(kakao)·subject → user_id', '본인 · 관리자(개수만)', '본인(일부) · 서버', 'N3 · N5 · N7-1 [현재]'],
    ['gear_reports', 'user_id, gym_id, gear_id, present, at — (회원·헬스장·기구) 고유', '모두', '본인(자기 제보만, 삭제 포함)', 'N3 (이전 N4)'],
    ['gyms · exercises · gear_catalog', '헬스장(name, lat, lng, area, rating, hours, perk, chain) · 운동(part, needs[]) · 기구(brand, line, category, drive, target)', '모두', '관리자', 'N3'],
    ['gym_gear', 'gym_id, gear_id — 기본 목록(관리자 웹 CSV) · 운영자 목록은 operator_gyms가 대신함', '모두', '관리자', 'N3 [현재]'],
    ['app_config · notices · news', '최소 앱 버전, 기능 켜기·끄기 / 공지 / 소식', '모두', '관리자', 'N3'],
    ['admins · audit_logs', '관리자(권한: 전체·운영·조회, 2차 인증) / 누가·언제·무엇을·대상·사유', '관리자', '서버만', 'N3'],
    ['login_settings', '카카오 네이티브 앱 키·공개키(JWKS) — 관리자가 붙여 넣음(서버는 인터넷 없이 확인)', '서버', '관리자', 'N5 [현재]'],
    ['user_records', 'user_id, kind(workout·water·body·meal·profile), key(날짜 등), data(null = 지움), updated_at — 동의한 회원만 (D-031)', '본인 · 관리자(개수만)', '본인', 'N5 [현재]'],
    ['ai_usage · ai_daily', '사람별 하루 AI 횟수·토큰 / 서비스 전체 하루 횟수 — 질문·답·사진은 저장 안 함', '관리자(집계)', '서버', 'N6 [현재]'],
    ['operators · operator_gyms · operator_gear_log', '신청(user_id, gym_id, status, business_no, contact, note, reason, decided_by) / 승인된 운영자의 보유 기구 목록 / 변경 기록(되돌리기용 prev)', '본인 · 관리자', '본인(신청·기구) · 관리자(승인)', 'N7-2 [현재]'],
    ['posts · comments · post_likes · post_reports · comment_reports', 'user_id, tag, body, hidden / 댓글 / 좋아요 / 신고(서로 다른 3명 → 자동 숨김)', '모든 토큰(숨김 제외) / 관리자', '카카오 회원 · 관리자(숨김·삭제)', 'N7-1 [현재]'],
    ['trainers · pt_requests', '헬스장 트레이너(이름·전문 분야·가격·소개, 숨김·지움) / 요청(희망 시간 slots, 목표·메모, 전화번호, status, 확정 시간, 사유)', '모두 / 당사자·그 헬스장 운영자(전화번호는 운영자만)', '운영자 / 회원·운영자', 'N7-3 [현재]'],
    ['user_blocks', '차단(차단한 회원 → 차단된 회원, 같은 쌍 1번, 자기 자신 불가, 회원 삭제 시 함께 삭제) — 최대 500명', '본인', '서버', '커뮤니티 차단 [진행 중 2026-12-29, 앱 2.25.0]'],
    ['notifications · push_tokens', '알림(kind, 제목 60자·내용 200자, 이동할 곳, 읽은 시각, 보낼 상태·시도 횟수, 90일) / 기기 푸시 토큰 — 전화번호·메모·댓글 내용은 넣지 않음', '본인', '서버 · 본인(토큰)', '알림 [현재 2.24.0]'],
    ['challenges · groups · group_members · rankings', '제목·기간 / 진행도·가입일 / 지역·주차별 점수', '모두', '관리자 · 서버 · 본인(가입)', 'N7 이후 [목표]'],
    ['mate_profiles · mate_requests', 'gym_id, time_slot, goal / from, to, status', '공개 설정 · 당사자', '본인 / 서버', 'N7 이후 [목표]'],
    ['quotes · used_listings · as_requests', 'B2B 견적 / 중고 매물 / A/S 접수', '본인 · 관리자 (매물은 모두)', '본인 · 서버', 'N7 이후 [목표]'],
    ['sellers · products · deals · reviews · shops · menus · orders · subscriptions · points', '마켓·배달·포인트', '—', '—', '보류'],
], [3.8, 6.4, 2.4, 3.0, 1.4], size=7.5)
R.h2('4-5. Object Storage 경로 [목표]')
T(['경로', '내용', '규칙'], [
    ['admin/ · portal/', '관리자 웹 · 운영자 포털 화면 파일 (정적 웹)', 'Global Edge로 HTTPS 제공 (N3 · N7)'],
    ['posts/{userId}/{postId}/{n}.jpg', '커뮤니티 인증 사진', '업로드 주소는 API가 발급(본인만), 이미지·10MB 이하 (N7)'],
    ['used/{userId}/{listingId}/{n}.jpg · avatars/{userId}.jpg', '중고 매물 · 프로필 사진', '본인만 올리기 (N7)'],
    ['thumbs/...', '썸네일', '서버만 쓰기'],
    ['exports/db/{날짜} · migration/gear_reports-{날짜}.json', 'DB 내보내기, N4 Firestore 이전 파일', '관리자만, 이전 파일은 되돌리기용으로 보관'],
], [5.6, 4.6, 6.8], size=8.5)
R.h2('4-6. 데이터 관리 규칙')
B(['**식별자:** 회원 = 서버가 만든 ID(UUID) (기기 ID의 해시로 찾음), 헬스장·기구 = 고정 ID (앱 안 저장은 아직 헬스장 이름 — API를 오갈 때 고정 ID로 바꾸고, 이름이 바뀌면 앱이 저장 키를 옮김)',
   '**금액(결제 재개 시):** 정수(원), 계산은 서버만',
   '**개인정보 최소화:** 사업자번호는 가려서 저장, 체성분·사진은 기기 안 보관 원칙 — 서버 기록은 동의한 회원만 (D-031, D-022)',
   '**보존·삭제:** 계정 삭제 시 회원 문서·하위 데이터·사진·제보 삭제, 주문 기록은 법정 보존 기간만',
   '**색인·표 변경:** server/db/migrations의 SQL로 관리 — 번호 순서로 적용, schema_version에 기록, CI PostgreSQL로 먼저 시험 (D-025)',
   '**이전 (N3):** CSV 4종 → Cloud DB 가져오기 도구 (같은 검사 규칙 재사용)',
   '**이전 (N4, D-023, 2026-12-11 완료):** 제보 5건은 옮기지 않음(A안) — 2.15.0 앱이 처음 연결할 때 기기에 남은 내 제보를 다시 올림 → 출시·실기기 확인 → Firebase 프로젝트 삭제',
   '**이전 (N5):** 기기 데이터(기록·이용권 등) → 동의한 회원만 첫 로그인 시 서버로 1회 업로드',
   '**백업:** Cloud DB 자동 백업(보관 최소) + 분기마다 복구 시험'], size=9)

# =====================================================================
R.page_break()
R.h1('5. 인터페이스')
R.h2('5-1. 앱 · 관리 화면 ↔ API 서버 ([현재] · [목표])')
B(['공통: HTTPS JSON, Authorization: Bearer 토큰(JWT, /health·/auth 제외), 경로는 X-Gymvia-Path 머리글로(게이트웨이가 경로를 넘기지 않음), 출시 후 Play Integrity, 오류는 code + 한국어 message 반환'], size=9)
T(['API', '입력', '출력', '주요 오류'], [
    ['GET /health [N2]', '없음', 'db(ok · error · not-configured), ms', '503 db 오류(원문 없음)'],
    ['POST /auth/anonymous', 'deviceId', 'token, userId', '—'],
    ['POST /auth/kakao [현재]', '카카오 ID 토큰(OIDC), nonce', 'token, userId, member', 'invalid-login · login-not-ready'],
    ['DELETE /me', '없음 (본인)', 'deletedCounts', '—'],
    ['GET /gear-reports', 'since(선택)', 'reports[{userId, gym, gear, present, at}]', '—'],
    ['PUT /gear-reports/{gym}/{gear}', 'present', 'ok', 'invalid-argument'],
    ['DELETE /gear-reports/mine', '없음', 'deleted', '—'],
    ['GET /catalog', 'version', 'gyms, gear, exercises, chains (바뀐 경우만)', '—'],
    ['POST /ai/coach', 'question(1~500자), context(숫자·짧은 글 20개까지)', 'answer, remaining', 'ai-limit(429) · ai-off · ai-busy · ai-not-ready(503) · ai-failed(502)'],
    ['POST /ai/gear [진행 중]', 'image(base64 jpg·png, 100만 자 이하 — 앱은 긴 변 1024px로 줄여 보냄), format', 'candidates[{id, confidence}], category(1순위 종류 또는 null=기타), remaining', 'ai-off · ai-limit · ai-failed(502, reason에 원인 코드만)'],
    ['POST /ai/inbody', 'image, format', 'values{weight, muscle, fatPct}, found, remaining', 'ai-limit · ai-failed (못 읽은 칸은 null)'],
    ['/community/blocks [진행 중]', 'PUT {post|comment} 차단 · {id, remove: true} 풀기', 'GET → blocks[{id, nickname, at}] (사용자 ID는 주지 않음)', 'member-only · not-found · too-many(500)'],
    ['/community/* [현재]', '글(tag, body) · 댓글 · 좋아요 · 신고(reason)', 'posts[{id, nickname, mine, liked, hidden …}] · 댓글 목록', 'member-only · nickname-required · banned · too-many'],
    ['POST /operator/apply · PUT /operator/gyms/{gym}/gear [현재]', '헬스장, 사업자번호, 연락처, 메모 / 기구 id 목록', '신청 상태 / 반영된 목록(카탈로그 판 올림)', 'member-only · already-applied · not-operator · too-many'],
    ['POST /pt/requests [현재]', 'trainerId, slots(1~3, 30분 단위·30일 안), goal·note(선택), phone', 'request(status=pending)', 'member-only · too-many · wrong-status(취소)'],
    ['GET /notifications · PUT /push/token [현재]', '— / token, platform 또는 remove', 'items[], unread / ok', 'member-only · invalid-argument'],
    ['POST /quotes [목표]', '상호·연락처·오픈 유형·규모·품목·요청 사항', 'quoteId', 'invalid-argument'],
    ['POST · PUT /mate-requests [목표]', 'targetUserId / requestId, accept', 'requestId, status', 'blocked, not-found'],
    ['주문·결제·포인트 [보류]', 'createOrder · confirmPayment · cancelOrder · attend 등 (r1 설계 유지)', '—', '—'],
], [3.8, 5.0, 4.4, 3.8], size=7.5)
R.h2('5-2. 앱 ↔ 데이터 — [현재] API (2.15.0~2.24.0)')
T(['구분', '[현재] 2.15.0 기준 (2.17.0~2.24.0 추가는 오른쪽)', '[현재] 추가 · [목표]'], [
    ['읽기', 'GET /gear-reports 5분마다·내가 쓴 직후 (watch), GET /catalog(가진 판 번호 비교)·/app-config는 앱 시작 때', '[현재] 기록 동기화(2.17.0), 커뮤니티·PT·알림함은 화면을 열 때·당겨서 새로 고침'],
    ['쓰기 (본인 것만)', 'PUT /gear-reports/{gym}/{gear} (report), DELETE /gear-reports/mine (deleteMine) — 토큰의 본인만', '[현재] + 기록·글·댓글·PT 요청·운영자 신청·푸시 토큰'],
    ['코드 인터페이스', 'GearCloud { uid, watch(), report(gym, gear, present), deleteMine() } — lib/services/gear_cloud.dart (NcpGearCloud, 2.15.0)', '[현재] 기능별 서비스 인터페이스 — AiService · CommunityService · OperatorService · PtService · InboxService · PushChannel (서버 없으면 No… 구현체, 테스트는 Fake…)'],
    ['검사', 'API 서버 토큰·입력 검사 + 허용·차단 자동 테스트 (6-1)', '[현재] 회원(member-only)·승인된 운영자(헬스장별) 검사 추가'],
], [2.6, 7.0, 7.4], size=8.5)
R.h2('5-3. 서버 ↔ 외부 서비스 ([현재] · [진행 중] · [목표])')
T(['외부 서비스', '호출 주체·시점', '인터페이스', '주고받는 데이터', '비용'], [
    ['NCP CLOVA Studio [현재 2.16.0]', '/ai/coach (켜짐) · /ai/gear는 판단 서버 설정이 없을 때만(예전 방식) · 주간 리포트 [목표]', 'CLOVA Studio v3 chat-completions HCX-005 — VPC 함수가 직접 닿지 않아 API Gateway API "clova"(HTTP(S) 엔드포인트)를 거침, 키는 디폴트 파라미터 암호화(D-027)', '질문·숫자 기록 요약·사진 → 답변·후보 (저장 안 함)', 'C-1'],
    ['NCP CLOVA OCR [현재 2.16.0]', '/ai/inbody', 'CLOVA OCR General (호출 주소가 API Gateway)', '결과지 사진 → 글자·위치 → 체중·골격근량·체지방률 (사진 저장 안 함)', 'C-1'],
    ['기구 판단 서버 [진행 중, D-038]', '/ai/gear', '사설망 http://10.10.3.10:8080/classify, X-Gear-Key (api 설정값 GEAR_AI_URL · GEAR_AI_KEY)', '사진 → 종류별 확률 (사진 저장·로그 안 함)', 'C-2 (서버 월 73,620원)'],
    ['NCP CLOVA Speech · Voice [N8]', '음성 질문·코칭 음성', 'CLOVA Speech·Voice API', '음성 ↔ 글자', 'C-1'],
    ['NCP SENS [목표]', '문자 알림 (필요해지면 — 앱 푸시는 SENS에 없어 FCM, D-037)', 'SENS API', '수신 번호·내용 → 발송 결과', 'C-2'],
    ['토스페이먼츠 [보류]', '앱: 결제창 / 서버: 결제 승인·취소', '결제창 SDK + 승인·취소 API(비밀키)', 'orderId·금액 → 승인 결과', 'C-3, C-4'],
    ['국세청 사업자 진위확인 [목표]', '운영자 확인 보조 (지금은 책임자가 서류·전화로 직접 확인, D-035)', '공공데이터포털 API (서비스 키)', '사업자번호·대표자·개업일 → 일치·상태', 'C-12'],
    ['식약처 음식 영양성분 [목표 N8]', '음식 사진 후보의 숫자, 음식 이름 검색', '전국통합식품영양성분정보(음식) 표준데이터 — 이용 제한 없음', '음식명 → 칼로리·탄단지', 'C-12'],
    ['카카오 로그인 [현재 2.17.0]', '/auth/kakao', '서버는 카카오 API를 부르지 않음 — 관리자 웹에 붙여 둔 공개키(JWKS)로 ID 토큰 서명 확인 (VPC 함수는 인터넷 불가)', 'ID 토큰 → 카카오 회원 번호(sub)', 'C-12'],
    ['Google FCM [현재 2.24.0]', 'push 액션 (1분마다)', 'FCM HTTP v1 — 서비스 계정 JWT → OAuth 토큰, API Gateway 통로 gtoken · fcm 경유 (키는 push 설정값 암호화)', '기기 토큰·제목·내용 (전화번호·메모·댓글 내용 없음)', 'C-12'],
    ['택배 조회 · 배달 대행 [보류]', '주문 상태 갱신', '업체별 API (제휴 후)', '운송장·배달 상태', 'C-11'],
], [3.2, 3.6, 4.0, 4.6, 1.6], size=7.5)
R.h2('5-4. 앱 ↔ 기기 · 외부 앱')
T(['대상', '용도', '방식'], [
    ['카메라·앨범', '기구·음식·인증 사진', 'image_picker [현재 — 기구], 음식·인증 [목표]'],
    ['위치(GPS)', '헬스장 거리', 'geolocator, 거부·15초 무응답 시 강남역 기준 [현재]'],
    ['ML Kit', '로고·결과지 글자 인식, 자세·포즈 감지', '휴대폰 안 실행, 서버 전송 없음 [목표 3단계]'],
    ['Health Connect', '걸음·심박·활동 칼로리·운동 읽기', '사용자 허용 후 읽기 전용, 저장·전송 안 함 [현재 2.13.0] · 체중·체지방 읽기 [목표]'],
    ['기기 알림', '운동·물 알림', 'flutter_local_notifications — 기기 안 예약 [현재 2.12.0]'],
    ['네이버 지도 앱', '길찾기', 'nmap://route/walk URL Scheme (키 없음), 앱이 없으면 스토어 [2.0.1] — 2.0.0은 카카오맵 공개 링크'],
    ['지도 화면', '지도 그림', 'Android: 네이버 지도 NCP Maps [현재, 2.2.0] — 인증 실패 시 OpenStreetMap · 웹: OpenStreetMap'],
], [3.2, 5.4, 8.4], size=8.5)
R.h2('5-5. [현재] 웹 주소 (딥링크)')
B(['웹은 해시 주소(#/…) — GitHub Pages에서 바로 열기 가능 · 주소 ↔ 화면 변환은 lib/state/routes.dart, 왕복 일치는 test/routes_test.dart'], size=9)
T(['주소', '화면', '주소', '화면'], [
    ['#/', '홈', '#/b2b', '운영자 전용관'],
    ['#/gear', '헬스장 찾기', '#/b2b/gear', '보유 기구 등록'],
    ['#/coach · #/coach/live', 'AI 코치 · 실시간 코칭', '#/b2b/quote(/done)', '견적 요청 (완료)'],
    ['#/inbody', '인바디 리포트', '#/b2b/used · #/b2b/dashboard', '중고 · 대시보드'],
    ['#/comm', '커뮤니티', '#/cal', '칼로리'],
    ['#/my', '마이', '그 밖의 주소', '홈으로 (예전 #/market · #/delivery · #/my/points 포함)'],
], [4.2, 4.3, 4.6, 3.9], size=8)
R.h2('5-6. 데이터 파일 형식')
B(['CSV 4종: UTF-8(BOM 포함 — 엑셀에서 바로 열림), 첫 줄 한글 머리글(이름 변경 금지, 순서 변경 가능) — 열 정의는 4-3, 상세 안내는 data/README.md',
   '[목표 N3] 같은 CSV를 관리자 웹에서 Cloud DB로 가져오기 — 형식 유지'], size=9)

# =====================================================================
R.page_break()
R.h1('6. 보안 · 개인정보')
R.h2('6-1. [현재] API 권한 검사 (2.15.0~2.24.0 — Firebase 보안 규칙 대체)')
B(['익명 토큰: POST /auth/anonymous — 기기 ID(무작위 16~128자)는 해시만 저장, HS256 토큰 30일 (JWT_SECRET은 디폴트 파라미터 + KMS 암호화)',
   '읽기: 토큰이 있으면 모든 제보 — 다른 회원의 사용자 ID는 내보내지 않고 mine(내 것인지)만',
   '쓰기·삭제: 토큰의 본인 제보만 — 헬스장·기구는 기준 데이터에 있는 고정 ID만, present는 true/false',
   '회원 전용(member-only): 기록 동기화·글·댓글·좋아요·신고·PT 요청·운영자 신청·알림함 — 카카오 회원 토큰만, 글·댓글은 닉네임·이용 제한(banned_until)도 확인 (2.17.0~)',
   '운영자: 토큰 역할이 아니라 요청마다 operators에서 그 헬스장의 승인 상태 확인 — 보유 기구·트레이너·PT 요청은 자기 헬스장만, PT 전화번호는 그 헬스장 운영자에게만 (D-035, D-036)',
   '판단 서버: 공인 IP 없이 사설망 + ACG(함수 서브넷에서 8080만) + X-Gear-Key 비밀 키 — api 함수만 부를 수 있음 (D-038)',
   '오류는 code + 한국어 message만 — DB 주소·오류 원문·다른 사용자 ID 없음 · 허용·차단 사례는 server/test 자동 테스트',
   '1.0.3~2.14.0의 firestore.rules는 Firebase 종료(2026-12-11)와 함께 폐기'], size=9)
R.h2('6-2. 권한 모델 ([현재] 2.24.0)')
T(['역할', '부여', '할 수 있는 일'], [
    ['익명 회원', '앱 첫 실행 — [현재] API 익명 토큰 (2.15.0)', '제보, 기기 저장 기능'],
    ['회원 (member)', '카카오 로그인 [현재 2.17.0] (이메일은 도메인 후, D-032)', '기록 동기화(동의 시), 글·댓글·좋아요·신고(닉네임), PT 예약 요청, 알림함·푸시, 운영자 신청 · [목표] 메이트'],
    ['운영자 (operator)', '앱 운영자 전용관에서 신청 → 책임자가 서류·전화로 확인 → 관리자 웹 승인 [현재 2.22.0, D-035]', '자기 헬스장 보유 기구(바로 반영, 기록·되돌리기)·트레이너·PT 요청 수락·거절 — 회원 건강 기록 열람 불가 (D-022) · [목표] 웹 운영자 포털'],
    ['관리자 (admin)', '관리자 웹 계정 + OTP 2차 인증 [현재 N3]', '권한 단계(full·ops·view) — 헬스장·기구·제보·공지·앱 설정·AI 사용량·회원(개수만)·커뮤니티(숨김·삭제·이용 제한)·운영자 승인·PT(트레이너 숨김) · 모든 변경 감사 기록 · 건강 기록은 열람 화면 없음 (D-022)'],
], [3.0, 4.6, 9.4], size=8.5)
R.h2('6-3. 보안 대책 [목표]')
B(['**인증:** 모든 API는 토큰(JWT, 짧은 유효기간 + 갱신) 필수, 관리자 API는 admin + 2차 인증',
   '**앱 확인:** Google Play Integrity 결과를 API 서버가 확인 — Play 출시 후 (F-SYS-6, C-6) · Firebase App Check는 쓰지 않음',
   '**네트워크:** DB는 VPC 사설 서브넷 + ACG(함수 서브넷에서 5432만), 인터넷 입구는 API Gateway뿐 [N2]',
   '**콘솔·키:** 메인 계정 2차 인증, 작업별 서브 계정(gymvia-admin 콘솔, gymvia-deploy 배포 전용) [현재 N1], 배포 키는 GitHub Secrets',
   '**비밀키:** 액션 디폴트 파라미터 + 암호화(D-027) 보관, 앱·저장소에 키 없음, 응답에 DB 주소·오류 원문 없음 ([현재] health 코드·서명 키도 저장소 밖)',
   '**악용 방지:** API Gateway 호출 제한, 회원별 한도, 제보 2명 이상 규칙(D-006), 신고·자동 숨김',
   '**결제 위변조 방지 [보류]:** 금액은 서버 계산, 승인 전 금액 대조, 결과는 서버 승인으로만 확정',
   '**테스트:** CI의 PostgreSQL로 API 권한 허용·차단 사례 자동 테스트'], size=9)
R.h2('6-4. 개인정보')
T(['항목', '[현재]', '[목표]'], [
    ['수집 항목', '익명 사용자(기기 ID 해시·마지막 접속), 기구 제보 · 카카오 회원 번호·닉네임, 동의한 회원의 운동·체성분·물·식단 기록, 글·댓글·신고, 운영자 신청(사업자번호·연락처), PT 요청(전화번호), 알림·푸시 토큰 — NAVER Cloud (2.15.0~2.24.0)', '+ 기구 사진(판단만, 저장 안 함 — 출시 때 처리방침 추가) · 주문·배송 정보는 결제 재개 시'],
    ['위치', '기기 안에서 거리 계산, 서버 전송 없음', '같음'],
    ['건강 정보', '서버 전송 없음 (워치 데이터도 읽기만, 2.13.0)', '기기 안 보관 원칙, 서버 보관은 별도 동의 (D-031), 관리자는 집계 기본·개인 제한 열람 (D-022)'],
    ['AI 전송', 'NAVER Cloud(국내) CLOVA — 자유 질문 + 켜 두면 숫자 기록 요약, 결과지 사진은 처리 후 저장 안 함 (2.16.0)', '기구 사진 → 우리 판단 서버(NCP 국내, 저장 안 함, D-038) · 음식 사진(N8) · 음성은 처리 후 저장 안 함 (D-024)'],
    ['공개 범위', '제보는 누구 것인지 내보내지 않음(mine만) · 글·댓글은 닉네임 (2.21.0) · 관리자 웹도 닉네임만, 사용자 ID 없음', '메이트 프로필은 본인 공개 설정 시'],
    ['삭제 권리', '마이 → 내 기구 제보 지우기, 기록 백업 파일(2.11.0), 기록 보관 동의 철회(서버 기록 삭제)·회원 탈퇴(DELETE /me, 2.17.0), 로그아웃·푸시 끄기 시 푸시 토큰 삭제(2.24.0)', '데이터 내려받기(서버 기록)'],
    ['처리방침', 'web/privacy.html + 마이 메뉴 — 문의처 짐파인드 운영팀 · gymvia.cs@gmail.com (D-009), 위탁 NAVER Cloud(국내), AI 처리, 푸시 Google LLC(FCM) 국외 이전 명시 (개정 2026-12-24) · 커뮤니티 운영 정책 web/community.html', '기구 사진 판단(저장 안 함) 추가 — 기구 사진 AI 출시 때 · 앱 이름 변경 시 표기 변경'],
    ['계정 삭제', 'web/account-delete.html (처리방침 6항 링크)', '앱 마이 → 회원 탈퇴 / 앱이 없으면 이메일(닉네임 + 대략의 가입·마지막 사용 시기) → 관리자 웹 회원에서 닉네임으로 찾아 7일 안에 삭제(full 권한, 사유) — Google Play 계정 삭제 정책 (2026-12-29)'],
    ['만 14세 미만', '—', '결제·커뮤니티 제한 또는 법정대리인 동의'],
], [2.6, 6.4, 8.0], size=8.5)

# =====================================================================
R.page_break()
R.h1('7. 운영 · 배포')
R.h2('7-1. 저장소 구성')
T(['폴더', '내용'], [
    ['lib/ · test/', 'Flutter 앱과 테스트 [현재]'],
    ['data/ · tool/data/', '헬스장·기구 CSV와 검사·생성 도구 [현재] → Cloud DB 가져오기 [N3]'],
    ['web/', '웹 앱 껍데기, privacy.html · community.html(운영 정책) · account-delete.html(계정 삭제 요청) [현재]'],
    ['android/ · ios/ · …', '플랫폼 폴더 (flutter create 생성), Android 서명 설정'],
    ['.github/workflows/', 'ci.yml(앱 + server 작업) · release.yml [현재] + NCP 배포(수동 실행) [목표 N2]'],
    ['server/', 'NCP 서버 코드(TypeScript) [현재: health] → API · db/migrations [N3]'],
    ['admin/', '관리자 웹 · 운영자 포털 [목표 N3 · N7]'],
    ['docs/ · tool/docs/', '문서 5종과 생성 스크립트 [현재] (이전 판은 docs/_보관/)'],
], [4.4, 12.6], first_col_bold=True, size=8.5)
R.h2('7-2. 환경')
T(['환경', '[현재]', '[목표]'], [
    ['개발', '개발자 PC (flutter run -d chrome 등, server npm test)', '+ 노트북 PostgreSQL로 API 시험 (D-025)'],
    ['자동 테스트', 'GitHub Actions (앱 analyze·test·build web, server check·test·build)', '+ CI PostgreSQL로 API·권한 테스트'],
    ['클라우드 (한 벌)', '[진행 중] NCP N2 — VPC·서브넷, Cloud DB 생성 중', '출시 전 시험용 → N4부터 운영용 (D-025)'],
    ['운영', 'NCP(서버·관리자 웹), GitHub Pages, GitHub Releases APK', 'NCP + Play 스토어 (5단계)'],
], [2.4, 7.2, 7.4], size=8.5)
R.h2('7-3. 자동화 (GitHub Actions)')
T(['시점', '[현재]', '[목표]'], [
    ['PR · master 푸시', 'flutter analyze · flutter test · flutter build web · server: npm ci·check·test·build → 함수 파일(gymvia-function-health) 보관', '+ CI PostgreSQL로 API 권한 테스트'],
    ['master 합치기', '웹 배포 (GitHub Pages, base-href /fit_link/) — master 최신 커밋만', '+ NCP 함수·관리 화면 배포는 수동 실행(gymvia-deploy 키, GitHub Secrets)'],
    ['태그 vX.Y.Z', '테스트 → 서명 APK gymvia-X.Y.Z.apk(버전 코드 X*10000+Y*100+Z) → 서명 확인(키 이름 CN=FIT LINK 그대로) → GitHub Release', '+ Play 스토어 업로드'],
], [2.6, 7.6, 6.8], size=8.5)
R.h2('7-4. 릴리스 절차 [현재]')
R.numbered(['기능 브랜치 → PR → CI 통과 → master 합치기 (웹 자동 배포)',
            'vX.Y.Z 태그 푸시 → release.yml이 서명 APK 빌드·검증·게시',
            '2번 버전 보고서 새 판, 5번 추적표 상태 갱신 (문서 체계 규칙)',
            '서명 키·비밀번호는 저장소에 넣지 않음 (android/key.properties는 git 제외, CI는 Secrets)'], size=9)
R.h2('7-5. 데이터 갱신 절차 [현재]')
R.numbered(['data/*.csv를 엑셀로 수정 → "CSV UTF-8"로 저장',
            'dart run tool/data/import_gym_data.dart → 오류 시 파일·행 번호 확인 후 수정',
            'CSV와 lib/data/gym_data.dart를 함께 커밋 → PR (test/gym_data_test.dart가 일치 검사)'], size=9)
R.h2('7-6. 감시 · 장애 대응 [목표]')
B(['**오류:** 서버 — Cloud Log Analytics·Cloud Insight 알림 · 앱 — API로 오류 보고 → 관리자 웹 대시보드 집계 (Firebase Crashlytics는 쓰지 않음)',
   '**비용:** NCP 크레딧 잔액·상품별 사용액 월 점검 (파트너 회원 — Cost Explorer·예산 알림은 파트너사 설정 후, 그 전엔 콘솔 이용 내역) (4번 4-9, Q-10)',
   '**백업:** Cloud DB 자동 백업, 분기마다 복구 시험, 중요한 변경 전 내보내기(Object Storage)',
   '**긴급 조치:** app_config로 공지·기능 끄기·최소 버전 강제',
   '**관리:** NCP 콘솔(책임자, 2차 인증) + 관리자 웹 — 헬스장·기구·제보·공지·신고'], size=9)

# =====================================================================
R.page_break()
R.h1('8. 주요 처리 흐름')
B(['[현재] = 2.24.0 동작 그대로 · [진행 중] = NCP에 만드는 중 · [목표] = 해당 단계(N번호) 완료 후 흐름 · [보류] = 재개 시 흐름'], size=9)
flow('8-1. [현재] 회원 기구 제보 공유', 'F-SIG-6.3, F-SIG-6.4 · D-005, D-006', [
    '앱 시작 → 화면 표시 후 기기 ID로 익명 토큰 → 기준 데이터·공지 받기 → 제보 목록 조회 시작 (오프라인이면 기기 저장만)',
    '확정 화면에서 "있어요/없어요" → 내 기기에 즉시 반영 → gear_reports/{uid__gym__gear} 저장 (포인트 없음)',
    '연결 전에 한 제보는 연결 시 1회 업로드 — 모두 성공해야 완료 표시(uploadedLocal)',
    '매칭: 내 "없어요"는 나에게 즉시 제외, 다른 회원은 "없어요" 2명 이상 + "있어요"보다 많을 때 모두에게 제외, 운영자 등록 헬스장은 운영자 목록 우선',
    '[N4 이후] 같은 흐름을 API로 — 익명 토큰 발급 → PUT /gear-reports, 실시간 구독 대신 앱을 열 때 GET (매칭 규칙은 그대로)',
])
flow('8-1-1. [완료] N2 서버 기반 시험 (2026-12-09)', '4번 4-13 · D-023, D-025, D-026', [
    '책임자: 콘솔에서 VPC·서브넷(KR-2)·Cloud DB·ACG 생성, 함수 기본 파라미터(DB 접속 정보) 입력 — 비밀번호는 개발 측과 주고받지 않음',
    'CI: server/ 테스트·빌드 → 함수 파일(dist/index.js) → Cloud Functions(health, gymvia-fn 서브넷 연결)',
    '휴대폰·PC → API Gateway GET /health → health 함수 → Cloud DB에 SELECT 1 → {"db":"ok"}',
    '결과: {"db":"ok","ms":44} 성공 → API 서버는 Cloud Functions로 확정(D-026), 실제 사용액(Cloud DB 하루 9,750원)은 4번 4-13 마',
])
flow('8-1-2. [완료] 기구 제보 이전 (N4, 2026-12-11)', 'F-SIG-6.4 · D-023', [
    'NCP 구현체·서버 기준 데이터·공지·업데이트 안내를 넣은 2.15.0 준비 — 제보 5건(사용자 4명, 모두 "있어요")은 옮기지 않기로(A안)',
    '2.15.0 출시 → 업데이트한 기기가 처음 연결할 때 기기에 남은 내 제보를 새 서버에 다시 올림 (저장 키 uploadedLocal → uploadedNcp)',
    '실기기 확인 후 Firebase 프로젝트 삭제 · 처리방침 위탁처 NAVER Cloud(국내)로 개정',
    '이전 버전 앱: 업데이트 전까지 제보 공유만 멈추고 기기 안 기능은 그대로',
])
flow('8-2. [현재] 첫 실행 · 로그인 (N3 · N5, 2.17.0)', 'F-APP-3, F-SYS-7 · D-030, D-031, D-023', [
    '앱 실행 → POST /auth/anonymous → 익명 토큰 → 온보딩(목표·빈도·관심)은 기기에 저장',
    '마이 → 카카오로 로그인 → 카카오 SDK(카카오톡 → 카카오계정, 무작위 nonce) → ID 토큰(OpenID Connect)을 POST /auth/kakao에 전달',
    '서버: 관리자 웹에 붙여 둔 카카오 공개키로 서명·iss·aud(네이티브 앱 키)·만료·nonce 확인 → 지금 익명 사용자에 연결 (이미 회원이면 그 회원으로, 이 기기 익명 제보는 합침)',
    '기록 서버 보관 동의(PUT /me/consent) → GET·PUT /me/records로 날짜별 기록 동기화 (이 기기에서 바꾼 날이 우선) · 다른 기기에서 같은 카카오로 로그인하면 받아 옴',
])
flow('8-3. [진행 중] 시그니처: 기구 사진 → 헬스장 (판단 서버 연결 2026-12-26, 앱은 다음 판)', 'F-SIG-1 ~ F-SIG-6 · D-008, D-038', [
    '사진 선택 → 앱이 긴 변 1024px로 줄임 → app-config ai.gear.on이 켜져 있고 AI 준비가 되면 POST /ai/gear (아니면 "데모 후보")',
    'api: 기능 켜짐·사람별 하루 횟수·전체 상한 확인 → 판단 서버 POST /classify(사설망, X-Gear-Key) → 종류별 확률 → 1순위 종류 기구 3개 + 2순위 종류(15% 이상) 2개 후보 · "기타"면 직접 찾기 · 실패하면 횟수를 돌려줌',
    '후보 화면에서 사용자가 기구 확정 (사람 확인 유지) — 틀리면 "직접 고르기"',
    '헬스장 매칭: 승인된 운영자 목록 > 기본 데이터 + 회원 제보 규칙(8-1)으로 점수 계산',
    '지도 → 확정 → 네이버 지도 길찾기 / 제보 → gear_reports (N4부터 API)',
])
flow('8-4. [현재] 운영자 확인 · 보유 기구 등록 (N7-2, 2.22.0)', 'F-B2B-2, F-B2B-2.1 · D-035, D-022, Q-03', [
    '카카오 회원이 운영자 전용관 → 보유 기구에서 헬스장·사업자번호(검사 숫자)·연락처·메모 → POST /operator/apply (최대 5곳)',
    '책임자: 서류·전화로 직접 확인 → 관리자 웹 운영자에서 승인(거절·해제는 사유) → 신청자에게 알림(2.24.0)',
    '승인된 운영자가 보유 기구 체크 → PUT /operator/gyms/{gym}/gear → operator_gyms에 바로 반영·operator_gear_log 기록 → GET /catalog 판 올림',
    '모든 회원의 매칭에 "운영자 등록" 표시 · 운영자 목록에 회원 "없어요" 2명 이상이면 관리자 웹 "확인 필요" · 관리자는 기록에서 되돌리기',
])
flow('8-5. [현재] 오늘 할 운동으로 찾기 · 내 이용권', 'F-SIG-7, F-SIG-8 · D-018', [
    '내 이용권: 체인 선택 → AppState.myChains 저장 → gymsForMe(선택 체인 지점, 비면 전체)를 모든 찾기의 대상으로',
    '운동 고르기 → 운동마다 필요한 기구 종류 중 하나라도 있는 헬스장 → routineGyms가 되는 운동 수 순으로 정렬',
    '보유 기구는 gymGearNow(운영자 등록·회원 제보 반영) 기준 → 같은 수면 거리순 → 길찾기',
])
flow('8-6. [보류] 마켓 · 배달 결제 (재개 시)', 'F-MKT-7.1, F-DLV-5.3 · C-3, C-4', [
    '장바구니 → "주문하기" → createOrder(상품 ID·수량·포인트 사용)',
    '서버: 현재 가격·재고·할인·포인트 한도로 금액 계산 → orders(status=CREATED)',
    '앱: 토스페이먼츠 결제창 → paymentKey 수신',
    '앱 → confirmPayment → 서버: 금액 대조 → 토스 승인 API → status=PAID',
    'onOrderPaid: 포인트 차감·적립, 미션, 판매자·매장 알림, 푸시',
    '이후: 준비 → 배송·배달 → 완료 / 취소 시 cancelOrder → 환불·포인트 복구',
])
flow('8-7. [현재] AI 코치 질문 · 결과지 읽기 (N6, 2.16.0)', 'F-COACH-1, F-COACH-2, F-INB-1 · D-033, D-024', [
    '추천 질문: 앱이 회원 기록으로 템플릿 답변 (서버 호출 없음)',
    '자유 질문: POST /ai/coach (질문 + 켜 두면 숫자 기록 요약, coach_context) → 기능 켜짐·사람별 하루 횟수·전체 상한 확인(ai_usage·ai_daily) → API Gateway "clova" → HyperCLOVA X → 마크다운 걷어 낸 답 + 남은 횟수',
    '결과지: 휴대폰에서 줄인 사진 → POST /ai/inbody → CLOVA OCR → 글자 위치로 같은 줄 값 찾기(parseInbody) → 입력칸만 채움, 회원이 저장',
    'AI가 안 될 때(횟수 소진·오류·오프라인): 핵심 단어 규칙 답변(coach_match) · 실패한 호출은 횟수를 돌려줌',
])
flow('8-8. [현재] 커뮤니티 글 (N7-1, 2.21.0)', 'F-COMM-1.1, F-COMM-1.2, F-COMM-1.6 · D-034', [
    '읽기: 모든 앱 토큰 → GET /community/posts (숨긴 글·내가 신고한 글 제외, 내 숨긴 글은 나에게 "숨김"으로)',
    '쓰기: 카카오 회원 → 닉네임(PUT /me/nickname) → POST /community/posts · 댓글 · 좋아요(화면에 먼저 반영) — 하루 글 20·댓글 100',
    '신고: 서로 다른 3명이면 자동 숨김 → 관리자 웹 커뮤니티에서 숨김·복구·삭제(사유)·이용 제한(0~365일), 모두 감사 기록 · 내 글에 남의 댓글 → 알림(2.24.0)',
    '차단 [진행 중, 앱 2.25.0]: 글·댓글 메뉴 → PUT /community/blocks → 이후 조회에서 그 회원 글·댓글 제외(NOT EXISTS user_blocks), 그 회원이 내 글에 댓글을 달아도 알림 없음 · 상대에게 알리지 않음',
    '[목표] 글 사진: API가 업로드 주소 발급 → Object Storage',
])
flow('8-10. [현재] PT 예약 요청 (N7-3, 2.23.0)', 'F-HOME-16, F-HOME-16.1, F-HOME-16.2 · D-036, D-017', [
    '승인된 운영자가 트레이너 올림(이름·전문 분야 3개·가격 또는 상담·소개) → GET /pt/trainers로 홈에 표시',
    '카카오 회원: 희망 시간 1~3개(정각, 오늘~13일 뒤) + 전화번호 + 목표·메모 → POST /pt/requests → 그 헬스장 운영자에게 알림',
    '운영자: GET /operator/gyms/{gym}/pt(전화번호는 이 운영자에게만) → 시간 하나로 수락 또는 사유로 거절 → 회원에게 알림 · 회원은 취소 가능',
    '결제는 현장 · 관리자 웹은 개수와 트레이너 숨기기(사유)만',
])
flow('8-11. [현재] 알림함 · 푸시 (2.24.0)', 'F-SYS-9 · D-037', [
    '사건(PT 요청·결과, 운영자 승인, 댓글, 관리자 조치) → 같은 처리 안에서 notifications에 한 줄(전화번호·메모·댓글 내용 없음)',
    'push 액션(1분마다): 보낼 줄을 잠가 가져옴(FOR UPDATE SKIP LOCKED) → 통로 gtoken으로 OAuth 토큰 → 통로 fcm으로 기기마다 발송 → 없는 토큰 삭제·재시도·만료',
    '앱: 로그인 때 알림 권한 → PUT /push/token · 종 아이콘·마이 → 알림함(GET /notifications, 읽음 표시) · 푸시를 누르면 해당 화면 · 로그아웃·푸시 끄기 때 토큰 삭제',
])
flow('8-9. [목표] 예약 작업 (Cloud Functions 트리거)', 'F-COMM-4, F-HOME-9, F-COACH-3', [
    '매주 월 00:00(한국 시간): 지난주 랭킹 확정',
    '매시: 운동 시간이 된 회원에게 리마인더 푸시(FCM) — [현재] 기기 안 알림',
    '매주 일: 주간 리포트',
    '매일: 랭킹 집계 · Cloud DB 자동 백업(NCP)',
])

R.h1('부록. 용어')
B(['용어집: 1번 서비스·기능 정의서 부록 B (단일 원천 — 이 문서에는 두지 않음)'], size=9.5)

R.save(OUT)
print('saved')
