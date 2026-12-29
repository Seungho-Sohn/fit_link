# 2.0.0(짐비아) 범위 조정 반영 — feature_rows.py(1.0.3 기준 152행) 위에 덧씌우는 변경
# 근거: docs/_보관/FITLINK 기능추적표_범위 조정안.xlsx (2026-11-21, 넣기/빼기),
#       범위조정 영향보고서 Q-14~Q-23 (2026-11-24 권장안 전부 채택), v2.0.0 코드

NEW_ = '— (원본에 없음)'
HOLD_TARGET = '인지도가 생긴 뒤 다시 추가 — 2.0.0에서 코드 삭제, 태그 archive/store-delivery-points에 보관'

# 보류(빼기)한 기능: 번호 접두어 → 관련 결정. 영역 행(7, 9)도 포함
HOLD = {'7': 'D-010', '9': 'D-010', '11.3': 'D-010', '3.6.2': 'D-010'}
# 아예 뺀 기능 (보류가 아님)
DROP = {'10.3.2': 'D-014'}


def held(num):
    for p, dec in HOLD.items():
        if num == p or num.startswith(p + '.'):
            return dec
    return None


# 2.0.0에서 동작이 바뀐 기능 (기존 값 대신 쓸 필드만)
OVR = {
    '1.1': dict(does='대표이미지 소개 화면(2.0.2) → 3단계 질문, 선택하면 다음 단계', note='소개 화면: 2026-11-30 확인'),
    '1.1.2': dict(st='실동작', does='빈도를 저장하고 홈 맞춤 루틴의 분할에 반영 (2.2.0)', left='', code='lib/screens/onboarding.dart · lib/data/routine.dart',
                  target='현재 유지', iface='AppState.freq', stage='완료', note='2026-12-01 실기기 확인'),
    '1.1.3': dict(st='실동작', does='관심 운동을 저장하고 홈 맞춤 루틴의 운동 종류에 반영 (2.2.0)', left='피드·소식 추천에는 반영 안 됨', code='lib/screens/onboarding.dart · lib/data/routine.dart',
                  target='피드 추천에도 반영', iface='AppState.interest', note='2026-12-01 실기기 확인'),
    '1.2': dict(does='커뮤니티 글·댓글·좋아요, 운영자 등록, 내 기구 제보, 내 이용권, 온보딩 답(목표·빈도·관심), 운동 기록 세트·물 섭취·식단 기록·홈 챌린지 참가 복원',
                left='커뮤니티 챌린지·그룹 참여는 저장 안 됨', target='계정 서버 동기화로 기기 변경 시에도 복원, 커뮤니티 챌린지 저장 추가', note='2026-11-30 실기기 확인'),
    '2.6': dict(st='실동작', does='영업 상태·거리·보유 기구 기준 추천 (2.2.0)', left='헬스장·운영 시간·기구가 목업 데이터', code='lib/data/gym_pick.dart · lib/screens/home_screen.dart',
                target='실제 헬스장 데이터로 교체, 요일별·공휴일 운영 시간', stage='2단계 공유', dec='D-007, D-019', note='2026-12-01 실기기 확인'),
    '2.6.1': dict(name='가까운 곳 / 기구가 많은 곳 선택', how='정렬 버튼 누르기', does='영업 종료가 아닌 곳 먼저 → 거리 또는 등록 기구 수, 1위에 “PICK”과 이유 · 내 이용권 반영 (2.2.0)',
                  code='lib/data/gym_pick.dart', dec='D-019', note='2026-12-01 실기기 확인'),
    '2.6.2': dict(name='영업 상태 · 거리 · 보유 기구 표시', does='운영 시간으로 영업 중·곧 마감(1시간)·영업 종료 계산, 위치를 허용했으면 내 위치 아니면 강남역 기준 (2.2.0)',
                  code='lib/data/gym_pick.dart · lib/services/location.dart', dec='D-019', note='2026-12-01 실기기 확인'),
    '2.6.3': dict(does='표시하지 않음 — 2.2.0에서 데모 값과 CSV 열 제거', code='— (2.2.0에서 삭제)', note=''),
    '2.19': dict(name='스마트워치 연동 (Health Connect)', st='실동작', how='"Health Connect 연결" · 새로고침 · 연결 해제', does='Health Connect에서 오늘 걸음 수·최근 심박·활동 칼로리·워치 운동 시간, 최근 7일 워치 운동을 읽기만 함 (저장·전송 안 함), 설치 필요·쓸 수 없는 기기 안내 (2.13.0)',
                 left='애플워치(HealthKit) 없음, 심박존·실시간 운동 중 심박 없음, Android 8 이하·웹은 미지원', code='lib/services/health_data*.dart · lib/data/watch.dart · lib/screens/home/watch_section.dart',
                 target='운동 기록 화면에 운동 중 심박·존', iface='health 14 (Health Connect) · AppState.healthLinked', note='2026-12-04 실기기 확인'),
    '2.9': dict(name='스마트 리마인더 · 운동·물 알림', st='실동작', how='홈 리마인더 카드 "알림 켜기 ›" · 마이 "알림 설정"', does='운동 알림(요일·시간, 처음엔 온보딩 빈도 요일)·물 알림(매일 10·13·16·19시)을 기기 안에서 예약, 저장 시 알림 권한, 카드에 다음 알림과 그 날 루틴 (2.12.0)',
                left='수 분 늦을 수 있음(정확한 알람 권한 미사용), 웹은 알림 없음, 운동 기록 기반 맞춤 시각 없음', code='lib/data/reminders.dart · lib/services/notifications.dart · lib/screens/home/reminder_card.dart',
                target='현재 유지 (커뮤니티·예약 알림은 서버 푸시 F-SYS-9, 2.24.0)', iface='AppState.reminders · flutter_local_notifications', note='2026-12-04 실기기 확인'),
    '2.11': dict(name='맞춤 루틴 (원본: AI 적응형 루틴)', how='소식 아래 · "설정 바꾸기"', st='실동작',
                 does='목표·빈도·관심으로 만드는 규칙 루틴, 날짜별 차례, 다른 날 보기, 기구 운동이 모두 되는 가까운 헬스장 안내, 설정 변경 (2.2.0)',
                 left='쉬는 날·회복도 조절 없음, 운동 기록·프로그램(F-HOME-18)과 연결 안 됨 · 세트·횟수는 트레이너 검토 전', code='lib/data/routine.dart · lib/screens/home/routine_card.dart',
                 target='운동 기록에 따라 강도·차례 조절', iface='AppState.freq · interest', note='규칙 기반 → AI 비용 없음 · 2026-12-01 실기기 확인'),
    '2.3': dict(does='헬스장 찾기 탭(시그니처)으로 이동'),
    '2.5': dict(name='바로가기 2개', how='음식 기록 · 챌린지', does='칼로리·커뮤니티 탭으로 이동 (마켓 바로가기는 보류, D-010)'),
    '2.2': dict(st='실동작', how='홈 첫 카드 · 누르면 칼로리 탭 오늘의 식단', does='오늘 식단 기록 합계 / 하루 목표 칼로리(링), 남은 칼로리, 단백질 섭취·목표 대비 %, 기록이 없으면 기록 권유 (2.14.0)',
                left='목표 칼로리는 규칙 추정(체성분·목표) — 영양 전문가 검토 전', code='lib/screens/home_screen.dart · lib/data/meals.dart',
                target='서버 동기화 후 기기 간 유지 (N5)', iface='AppState.mealLog · kcalGoal · nutrition', stage='1단계 기반', note='2026-12-08 실기기 확인'),
    '2.8': dict(st='실동작', how='홈 리워드 챌린지 "챌린지 참가하기 (무료)" · 그만두기',
                does='혼자 하는 "2주 · 주 4회" 챌린지 — 참가하면 14일 중 운동한 날 8일이 목표, D-day·진행률·성공 페이스, 진행 중에만 그만두기, 완주하면 완주 배지 (2.14.0, 포인트 대신 배지 D-015)',
                left='다른 회원과의 순위·참가자 수 없음(서버 필요), 챌린지 종류 1개', code='lib/data/challenge.dart · lib/screens/home_screen.dart',
                target='여러 챌린지 · 순위·참가자 수 서버 집계 (N7)', iface='AppState.challenges → (N7) Cloud DB challenges', stage='2단계 공유', note='2026-12-08 실기기 확인'),
    '2.8.1': dict(st='실동작', how='운동 기록에서 세트 완료(○ 체크) · 카드 버튼',
                  does='그날 운동 기록에 완료한 세트가 있으면 자동 인증 — 버튼이 "✓ 오늘 운동 인증 완료", 아직이면 기록 안내 (2.14.0)',
                  left='인증 글(F-COMM-1.1) 공유와 연결 없음', code='lib/data/challenge.dart · lib/screens/home_screen.dart',
                  target='인증 글 공유와 연결 (N7)', iface='AppState.workoutLog (완료 세트)', stage='2단계 공유', note='2026-12-08 실기기 확인'),
    '2.10': dict(st='실동작', how='홈 "오늘의 헬스 소식" 카드 · 지난 3일 기사 누르기',
                 does='짐파인드가 직접 쓴 기사 14개(공개 지침·논문 근거, 책임자 검토 2026-12-08)를 날짜마다 차례로, 지난 3일 기사, 누르면 본문·참고 자료·전문가 상담 안내 (2.14.0)',
                 left='기사 추가·수정은 앱 업데이트 필요(data/news.csv), 제휴 기사 없음', code='data/news.csv · lib/data/news.dart · lib/screens/home/news_section.dart',
                 target='관리자 웹에서 기사 배포 · 관심 운동별 추천', iface='newsItems (data/news.csv → tool/data/import_news.dart)', note='2026-12-08 실기기 확인'),
    '2.12': dict(st='실동작', does='하위 기능 4개 모두 실동작 — 세트 체크 → 90초 휴식 타이머, PR 판정, 세트 추가, 종목·날짜별 기록 저장 (2.3.0~2.8.0)',
                 left='심박·페이스 기록 없음 (워치 연동 전, F-HOME-12.4)', target='현재 유지 (회원 기록 서버 저장은 동의한 회원만, N5)', stage='완료', note='2026-12-08 상태 정리 — 하위 기능이 모두 실동작'),
    '2.12.2': dict(how='본인의 지난 최고보다 무겁게 입력 후 체크', does='"○○ 신기록!" 알림·PR 갱신 표시 — 기준은 종목별 저장된 지난 기록, 맨몸 운동은 횟수(2.3.0), 첫 기록은 신기록 아님',
                   iface='AppState.workoutLog', note='2026-12-01 실기기 확인'),
    '2.1': dict(name='인사 · 연속 기록 배지', st='실동작', does='🔥 N주 연속 — 월~일에 1세트라도 완료한 주가 이어진 수, 이번 주는 끝날 때까지 끊기지 않음 (2.4.1, 사용자 결정 2026-12-03) · 인사 문구는 고정',
                left='시간대별 인사 없음', code='lib/data/workout_stats.dart (streakWeeks) · lib/screens/home_screen.dart',
                target='시간대별 인사', iface='AppState.workoutLog', note='2026-12-03 실기기 확인'),
    '2.17': dict(st='실동작', does='최근 7일 부위별 완료 세트(가슴·등·팔·어깨·하체), 주 10세트 기준 충분·보통·부족, 그림 색, 가장 덜 한 부위와 채울 운동 (2.4.0)',
                 left='복근은 기록 종목이 없어 제외 · 10세트 기준은 트레이너 검토 전', code='lib/data/workout_stats.dart (partSets) · lib/screens/home/muscle_map.dart',
                 target='현재 유지 (목표별 기준 조정)', iface='AppState.workoutLog', stage='완료', note='2026-12-03 실기기 확인'),
    '2.18': dict(st='실동작', how='프로그램 카드의 "적용하기" · "적용 해제"', does='적용하면 홈 맞춤 루틴이 프로그램 분할을 따름, 시작한 날이 1일차·N주차 표시, 해제하면 온보딩 답으로, 저장 (2.5.0)',
                 left='프로그램 진행 기록(완료 주차)과 운동 기록의 연결 없음', code='lib/data/routine.dart (programs) · lib/screens/home/programs_section.dart · lib/state/app_state.dart',
                 target='프로그램 진행률을 운동 기록으로 계산', iface='AppState.program · programStart', note='2026-12-03 실기기 확인'),
    '2.13': dict(st='실동작', does='요일별 완료 세트, 이번 주 볼륨·최근 8주, 지난주 같은 요일까지 대비, 종목별 최고 기록 3개, 누적 일수·세트 (2.3.0)',
                 left='다른 회원과의 순위 없음 (3대 합계·상위 % 제거)', code='lib/data/workout_stats.dart · lib/screens/home/progress_section.dart',
                 target='현재 유지 (서버 동기화 후 기기 간 합산)', iface='AppState.workoutLog', stage='완료', note='2026-12-03 실기기 확인'),
    '2.12.3': dict(does='직전 세트의 무게·횟수로 새 세트 행 추가, 저장'),
    '2.12.4': dict(st='실동작', how='종목 고르기 · 세트 입력·체크', does='웨이트 19종·맨몸 16종·유산소 7종(2.8.0: 분 필수·km 선택, 이번 주 합계) + 직접 만든 종목(2.6.0: 이름·부위·무게 또는 횟수만·유산소, 기록 없는 것만 삭제) 중 선택, 종목·날짜별 세트 저장, 마지막 종목 기억, 처음 하는 종목은 무게 빈칸 (2.3.0)',
                   left='심박·페이스 기록 없음 (워치 연동 전)', code='lib/data/routine.dart (logExercises · customLogExercises) · lib/data/workout.dart · lib/screens/home/workout_log_section.dart',
                   target='워치 심박·페이스, 서버 동기화', iface='AppState.workoutLog · logExercise · customExercises → Firestore workouts', note='2026-12-03 실기기 확인 (직접 만들기·유산소 포함)'),
    '10.3': dict(st='실동작', how='칼로리 탭 첫 화면 · "＋ 식사 기록하기" · 기록 누르기 · "목표 바꾸기"',
                 does='끼니·음식·칼로리(필수)·탄단지(선택) 직접 기록, 자주 먹는 음식 28개(1회 분량 대략값)로 채우기, 눌러서 고치기·지우기, 하루 칼로리 링·탄단지·영양 목표 막대, 하루 목표 직접 정하기(없으면 체성분·목표로 추정), 규칙 안내 (2.14.0)',
                 left='음식 검색(식약처 영양 DB) 없음, 지난 날짜 보기 없음, 사진 인식은 데모라 기록에 더하지 않음(F-CAL-2)', code='lib/data/meals.dart · lib/screens/calorie_screen.dart · lib/state/app_state.dart',
                 target='식약처 영양 DB 검색, 사진 인식(CLOVA) 결과를 확인 후 기록, 서버 동기화 (N5·N8)', iface='AppState.mealLog · kcalGoal → (N5) Cloud DB meals', note='2026-12-08 실기기 확인'),
    '10.3.1': dict(st='실동작', does='날짜별 컵 수 저장, 날짜가 바뀌면 0컵부터 (2.1.0)', left='', code='lib/screens/calorie_screen.dart · lib/state/app_state.dart',
                   target='현재 유지', iface='AppState.waterLog', stage='완료', note='2026-12-01 실기기 확인'),
    '2.16': dict(stage='2단계 공유'),
    '2.16.1': dict(stage='2단계 공유'),
    '2.16.2': dict(target='예약 요청 저장·트레이너 알림 (결제는 현장, D-017)', cost='C-2', stage='2단계 공유', dec='D-017'),
    '3': dict(name='헬스장 찾기 (시그니처: 기구 → 같은 기구가 있는 헬스장)', how='하단 "헬스장 찾기" 탭'),
    '3.5': dict(does='Android 앱: 네이버 지도(야간) · 웹과 네이버 지도를 쓸 수 없을 때: OpenStreetMap — 내 위치·헬스장 핀, 핀을 눌러 선택 변경 (2.2.0)',
                left='웹은 OpenStreetMap 공개 타일(소량 사용만 허용)', code='lib/widgets/gym_map.dart · gym_map_naver.dart · lib/services/naver_map.dart',
                target='웹 지도 제공자 결정', iface='NCP Maps SDK (Client ID)', stage='5단계 출시', dec='D-016', note='2026-12-01 실기기 확인'),
    '4.1': dict(does='준비된 답변 표시 — 헬스장 안내(2.2.0)·오늘 운동·하체 안내(2.4.0)는 저장된 기록·시각·위치로 계산', code='lib/data/mock_data.dart · lib/data/gym_pick.dart · lib/data/workout_stats.dart'),
    '4.2': dict(does='핵심 단어가 추천 질문과 맞으면 같은 답(데모 규칙, 2.2.0), 아니면 "실제 앱에서는 맞춤 답변" 안내', code='lib/data/coach_match.dart'),
    '3.6': dict(does='헬스장·매칭 정도·보유 기구·거리·도보·운영 시간·정보 출처, "운영자이신가요? 보유 기구 등록하기" 링크'),
    '3.6.1': dict(does='네이버 지도 앱 도보 길찾기 (2.0.1) — 앱이 없으면 Play 스토어·App Store, PC 웹은 안내 문구', left='',
                  code='lib/services/directions.dart · lib/screens/gear_flow.dart', target='현재 유지',
                  iface='nmap:// URL Scheme (키 없음)', dec='D-016', note='2026-11-25 실기기(Galaxy A18) 확인'),
    '3.6.3': dict(does='처음 확인하면 "있어요/없어요" 저장, "없어요"면 나에게서 바로 제외 (포인트 보상 없음, D-015)'),
    '3.6.5': dict(st='실동작', does='마이 → 개인정보 처리방침(웹 페이지) · 내 기구 제보 지우기(서버·기기), 문의처 짐파인드 운영팀', left='',
                  code='lib/screens/my_screen.dart · web/privacy.html', target='현재 유지', stage='완료', dec='D-009', note=''),
    '6.1.1': dict(does='글 저장(최근 100개), 태그(운동 인증·식단 인증·꿀팁·질문) 표시 — 인증 보상 포인트는 보류(D-015)'),
    '8': dict(how='마이 → "🏢 헬스장 운영자 전용관" 또는 확정 화면 링크', url='#/b2b'),
    '8.1': dict(does='기구 9종, 카테고리 필터, 도매가·최소 수량 (판매처 표시 없음)'),
    '11': dict(name='마이 탭'),
    '2.14': dict(st='실동작', how='"📷 오늘 눈바디 찍기" · 사진 누르기', does='카메라·앨범 사진을 기기에만 저장(하루 한 장, 다시 찍으면 교체), BEFORE/AFTER = 처음·최근 사진과 그 날 체중, 크게 보기·지우기 (2.10.0) · 체중·체지방률·골격근량 변화는 인바디 기록으로 계산 (2.9.0)',
                 left='각도·조명 자동 정렬 AI 없음, 웹은 사진 저장 안 함', code='lib/screens/home/body_section.dart · lib/services/body_photos.dart', target='포즈 정렬(ML Kit)', iface='AppState.bodyPhotos · bodyPhotoStore(앱 문서 폴더)', note='2026-12-04 실기기 확인'),
    '5.1': dict(name='리포트 표시 · 측정값 직접 입력', st='실동작', how='"＋ 측정값 입력" · 기록 줄 누르기', does='체중(필수)·골격근량·체지방률 입력, 측정한 날 선택·같은 날 덮어쓰기, 지난 기록·처음 기록 대비 변화, 체지방량·기초대사량 추정, 기록 고치기·지우기, 저장 (2.9.0)',
                left='인바디 기기·결과지 글자 인식·Health Connect 연동 없음, 표준 범위·부위별 근육 없음', code='lib/data/body.dart · lib/screens/inbody_screen.dart · lib/state/app_state.dart',
                target='결과지 글자 인식·Health Connect 가져오기, 서버 동기화', iface='AppState.bodyLog', note='2026-12-03 실기기 확인'),
    '5.2': dict(does='기록 변화(첫 기록 대비 체중·골격근·체지방률)로 규칙 답 (2.9.0)', left='실제 AI 연동 없음'),
    '11.1': dict(name='프로필 · 배지', st='실동작', how='마이 → 내 배지 · 전체 보기', does='"N주 연속" + 배지 9개(첫 운동·3주/8주 연속·첫 신기록·100세트·10종목·전신 운동·프로그램 완주·챌린지 완주)를 운동 기록·챌린지로 계산, 얻은 배지 먼저, 전체 보기에 조건·진행 (2.7.0, 챌린지 완주 2.14.0, 등급 없음 D-015)',
                 left='커뮤니티 배지 없음, 서버 보관 없음', code='lib/data/badges.dart · lib/screens/my_screen.dart',
                 target='서버 동기화 후 기기 간 유지', iface='badges(workoutLog) · AppState.programFinished · challengesDone', note='2026-12-03 실기기 확인'),
    '11.2': dict(does='참여 중 챌린지·식단 기록(실제 진행·오늘 합계, 2.14.0), 알림 설정(2.12.0), 찜한 헬스장·인식 이력·웨어러블(고정 표시), 운영자 전용관 바로가기, 개인정보 · 데이터',
                 left='찜한 헬스장·인식 이력·웨어러블은 고정 표시'),
    '1.3': dict(name='서버 연결 (익명 토큰)', does='우리 서버(네이버클라우드)에 기기 ID(무작위, 서버에는 해시만)로 익명 토큰을 받고 → 기준 데이터·공지 받기 → 회원 제보 공유, 오프라인이면 기기 저장만 (2.15.0 — Firebase 제거)',
                code='lib/main.dart (_connectCloud) · lib/services/gear_cloud_ncp.dart · lib/services/server_sync.dart', note='2026-12-11 실기기 확인'),
    '3.3.3': dict(does='기구 12종 — 앱에 넣은 CSV가 기본값, 서버 판(관리자 웹 CSV 가져오기·수정)이 더 새로우면 받아 씀, 앱이 모르는 기구 종류는 건너뜀 (2.15.0)',
                  code='data/gear_catalog.csv → lib/data/gym_data.dart · lib/data/catalog.dart · 서버 GET /catalog', note='2026-12-11 확인'),
    '3.4.5': dict(does='강남 일대 가상 헬스장 7곳 — 앱 CSV가 기본값, 서버 판을 받아 씀(헬스장 이름이 바뀌면 내 제보·운영자 등록도 따라감, 2.15.0)',
                  code='data/gyms.csv · data/gym_gear.csv · lib/data/catalog.dart · 서버 GET /catalog', note='2026-12-11 확인'),
    '3.6.4': dict(does='우리 서버(Cloud DB)로 모든 사용자와 공유(5분마다·내가 쓰거나 지운 직후 갱신), 다른 회원의 익명 ID는 받지 않음, 다른 회원 2명 이상 "없어요"이고 "있어요"보다 많으면 모두에게서 제외 — 2.15.0에서 Firebase 제거, 옛 제보는 옮기지 않고 업데이트한 기기가 다시 올림(A안)',
                  code='lib/services/gear_cloud.dart · lib/services/gear_cloud_ncp.dart · server/src/app-api.ts', note='2026-12-11 실기기 확인'),
    '12.6': dict(name='악용 방지', does='서버 익명 토큰과 "2명 이상" 규칙으로 보호 (2.15.0)', left='API Gateway 호출 제한·기기 확인(Play Integrity 등) 필요'),
    '12.1': dict(does='정식 키 서명, 태그로 자동 빌드·업로드 (gymvia-X.Y.Z.apk · 앱 ID kr.gymvia.app · 2.2.0부터 휴대폰용 ARM만, 약 87MB)'),
    '12.2': dict(does='master에 합치면 자동 배포 (짐비아)'),
}

# 새 기능 (뒤에 붙일 번호, 행) — 행 형식은 feature_rows.R과 같음
NEW_ROWS = [
    ('3.6.5', ('3.7', '오늘 할 운동으로 찾기', '헬스장 찾기 → "오늘 할 운동으로 찾기"', '구현', '신규',
               '운동 고르기(5종) → 고른 운동을 할 수 있는 헬스장, 많이 되는 순·같으면 거리순 → 길찾기', '운동·기구 데이터 목업', '#/gear')),
    ('3.7', ('3.8', '내 이용권 (체인 모드)', '헬스장 찾기 1단계 "내 이용권"', '구현', '신규',
             '이용권이 있는 체인 선택 → 그 체인 지점만 기구 찾기·운동 찾기 결과에 표시, 저장', '체인·지점 데이터 목업(가상 체인)', '#/gear')),
    ('11.3', ('11.4', '내 기록 백업 · 불러오기', '마이 → 개인정보 · 데이터', '구현', '신규',
              '기록을 .json 파일로 공유(드라이브·메일 등) → 다른 기기에서 파일을 골라 요약 확인 후 불러오기, 잘못된 파일은 아무것도 안 바꿈 (2.11.0)', '눈바디 사진·기구 제보는 빠짐, 자동 백업 없음', '#/my')),
    ('12.7', ('12.8', '서버 공지 · 업데이트 안내', '홈 맨 위 (관리자 웹에서 등록)', '구현', '신규',
              '관리자 웹 공지(게시 기간 안)를 홈 맨 위에 표시, ✕로 닫으면 다시 안 보임 · 앱 설정 minAppVersion보다 낮은 앱에 업데이트 안내 + 받기 링크 (2.15.0)', '2.14.0 이하 앱은 안내 기능이 없음', '#/')),
    ('12.8', ('12.9', '알림함 · 푸시 알림', '머리말 종(회원) · 마이 → 알림함 · 푸시 알림', '구현', '신규',
              'PT 요청이 옴·취소(운영자)·수락·거절(회원), 운영자 신청 승인·거절·해제, 내 글에 댓글, 관리자가 내 글 숨김·삭제를 알림함에 쌓고 휴대폰 푸시(FCM, 전달에만)로 알림 — 누르면 알림함 → 해당 화면, 앱을 보고 있으면 화면 아래 안내, 마이에서 푸시 끄기(알림함엔 계속) (2.24.0)',
              'Android 앱의 카카오 회원만(웹 데모는 알림함 없음) · 알림 90일 보관 · 실패한 푸시는 다시 보내지 않음(알림함에는 남음)', '#/my/inbox')),
    ('6.4', ('6.5', '헬스 소개팅', '—', '미구현', '',
             '—', '만 19세 이상 본인인증, 신고·차단, 연락처·위치 비공개 필수 — 법률 검토·운영 인력 확보 후 결정', '')),
]
# 새 기능의 추적 정보 (make_trace.X와 같은 형식)
NEW_X = {
    '3.7': (NEW_, 'lib/screens/gear_flow.dart (routine) · lib/data/equipment.dart (routineGyms) · data/exercises.csv',
            '현재 유지 (실제 운동·기구 데이터로 교체)', '3-2, 3-4', 'exercises · gymGearNow', '—', '완료', 'D-018', ''),
    '3.8': (NEW_, 'lib/state/app_state.dart (myChains · gymsForMe) · data/gyms.csv (체인 열)',
            '현재 유지 (실제 체인·지점 데이터로 교체)', '3-2, 3-4', 'gyms.체인 · AppState.myChains', '—', '완료', 'D-018', ''),
    '11.4': (NEW_, 'lib/services/backup.dart · lib/state/app_state.dart (backupJson · readBackup · importBackup) · lib/screens/my_screen.dart',
             '회원 로그인 후 서버 동기화로 대체·병행 (D-020, NCP)', '3-2', 'AppState.toJson · share_plus · file_selector', '—', '완료', 'D-020', ''),
    '12.8': (NEW_, 'lib/screens/home/notice_card.dart · lib/data/app_config.dart · lib/services/server_sync.dart',
             '현재 유지 (개인 알림은 F-SYS-9 알림함·푸시, 2.24.0)', '3-4', 'API /app-config · 관리자 웹 공지·앱 설정', 'C-2', '완료', 'D-021, D-023', '2026-12-11 실기기 확인'),
    '12.9': (NEW_, 'lib/services/push.dart · lib/services/inbox_service.dart · lib/screens/inbox_screen.dart · lib/state/app_state.dart (attachPush · loadNotices · setPushOn) · server/src/notify.ts · server/src/push-api.ts · server/src/push-action.ts · server/src/fcm.ts',
             '현재 유지 (선택: 문자 알림 SENS, 알림 종류별 켜고 끄기)', '3-3, 3-4', '[현재] API GET /notifications · PUT /notifications/read · PUT /push/token · Cloud DB notifications · push_tokens · 액션 push(Cron 1분) → API Gateway → FCM HTTP v1 (2.24.0)',
             'C-2', '완료', 'D-037', '2026-12-22 실기기 확인 (2.24.0-rc4: 앱 뒤·열림·꺼짐·푸시 끄기)'),
    '6.5': (NEW_, '—', '조건 충족 시 소수 시험 운영 → 처리방침·약관·스토어 등급 갱신 후 공개', '3-3, 3-4, 3-6',
            '본인확인 서비스 · Firestore · 채팅', 'C-2', '미정', 'D-018', 'Q-22'),
}

# 2.0.0에서 바뀐 웹 주소
URLS = {'#/market/b2b': '#/b2b', '#/market/b2b/gear': '#/b2b/gear', '#/market/b2b/quote': '#/b2b/quote',
        '#/market/used': '#/b2b/used', '#/market/dashboard': '#/b2b/dashboard'}
CODE = {'lib/screens/market_b2b.dart': 'lib/screens/b2b_screen.dart'}


def rows(base):
    """feature_rows.R에 새 행을 끼워 넣은 목록"""
    out = list(base)
    for after, row in NEW_ROWS:
        i = next(k for k, r in enumerate(out) if r[0] == after)
        # 같은 상위 번호의 하위 행까지 건너뛰고 넣는다
        j = i + 1
        while j < len(out) and out[j][0].startswith(after + '.'):
            j += 1
        out.insert(j, row)
    return out


def apply(d, num):
    """make_trace의 행(dict)에 2.0.0 변경을 적용"""
    dec = held(num)
    if dec or num in DROP:
        dec = dec or DROP[num]
        if d['lv'] > 1:
            d.update(does=('없음 (2.0.0에서 삭제) — 1.0.3: ' + d['does']) if d['does'] else '없음 (2.0.0에서 삭제)')
            d.update(st='범위 제외', left='보류 — 인지도가 생긴 뒤 추가' if num not in DROP else '빼기 (2.0.0에서 삭제)',
                     code='— (2.0.0에서 삭제)', target=HOLD_TARGET if num not in DROP else '만들지 않음',
                     design='—', iface='—', cost='—', stage='보류' if num not in DROP else '범위 제외', dec=dec, test='—')
        d['url'] = ''
        return d
    for k, v in OVR.get(num, {}).items():
        d[k] = v
    for a, b in CODE.items():
        d['code'] = d['code'].replace(a, b)
    return d
