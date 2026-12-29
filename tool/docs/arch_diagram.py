# 짐비아(GYMVIA) 목표 아키텍처 구성도 (PNG)
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DOCS = os.path.join(ROOT, 'docs')
FIG = os.path.join(DOCS, '_그림')
sys.path.insert(0, HERE)
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
from matplotlib import font_manager

font_manager.fontManager.addfont(r'C:\Windows\Fonts\malgun.ttf')
font_manager.fontManager.addfont(r'C:\Windows\Fonts\malgunbd.ttf')
plt.rcParams['font.family'] = 'Malgun Gothic'

INK, GOLD = '#2B2620', '#8A6A1F'
C_APP, C_FB, C_EXT, C_OPS = '#EEF4FB', '#FFF5E0', '#EEF7EE', '#F1EEF8'

fig, ax = plt.subplots(figsize=(16, 10.4), dpi=150)
ax.set_xlim(0, 160)
ax.set_ylim(0, 107)
ax.axis('off')


def group(x, y, w, h, title, color, sub=None):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.4,rounding_size=1.6', fc=color, ec=GOLD, lw=1.6))
    ax.text(x + 1.5, y + h - 2.6, title, fontsize=13, weight='bold', color=INK, va='top')
    if sub:
        ax.text(x + 1.5, y + h - 6.2, sub, fontsize=8.6, color='#555555', va='top')


def box(x, y, w, h, title, lines=(), fc='white', bold=True):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.25,rounding_size=0.8', fc=fc, ec='#9C8F74', lw=1))
    ax.text(x + w / 2, y + h - 1.6, title, fontsize=9.6, weight='bold' if bold else 'normal', color=INK, ha='center', va='top')
    for i, ln in enumerate(lines):
        ax.text(x + w / 2, y + h - 4.6 - i * 2.6, ln, fontsize=7.8, color='#444444', ha='center', va='top')


def arrow(x1, y1, x2, y2, label=None, both=False, dy=0.9, color='#6B5A33', ls='-'):
    a = FancyArrowPatch((x1, y1), (x2, y2), arrowstyle='<|-|>' if both else '-|>', mutation_scale=11, color=color, lw=1.3, linestyle=ls)
    ax.add_patch(a)
    if label:
        ax.text((x1 + x2) / 2, (y1 + y2) / 2 + dy, label, fontsize=7.6, color=color, ha='center', va='bottom',
                bbox=dict(fc='white', ec='none', pad=0.6, alpha=0.9))


ax.text(80, 106.2, '짐파인드(GYMFIND) 아키텍처 (네이버클라우드 · D-020~D-039, 2026-12-29)', fontsize=16, weight='bold', ha='center', va='top', color=INK)

# 1) 사용자 기기
group(2, 44, 46, 55, '사용자 기기 · Flutter 앱', C_APP, 'Android(현재) · 웹(현재) · iOS(예정)')
box(4.5, 78.5, 41, 10, '화면 (5개 탭 + 하위 화면)', ['홈 · 헬스장 찾기 · 커뮤니티 · 칼로리 · 마이', 'AI 코치 · 인바디 · 운영자 전용관 · 알림함'])
box(4.5, 66, 41, 9.5, '앱 상태 · 화면 이동', ['AppState(상태) · go_router(웹 주소)', '저장소 계층: 기기 저장 + API 동기화(동의 시)'])
box(4.5, 55.7, 19.5, 8.8, '기기 저장', ['기록·설정·토큰', '체성분·사진(기기 안)'])
box(26, 55.7, 19.5, 8.8, '휴대폰 안 AI', ['ML Kit 글자·포즈', '음식 분류 (기기 안)'])
box(4.5, 45.6, 19.5, 8.6, '기기 기능', ['카메라·앨범 · GPS · 알림', 'Health Connect(읽기)'])
box(26, 45.6, 19.5, 8.6, '외부 앱 연결', ['네이버 지도 앱 길찾기', '지도(네이버 · 웹 OSM)'])

# 1-2) PC 브라우저
group(2, 25.5, 46, 16, 'PC 브라우저', C_APP)
box(4.5, 26.5, 41, 9.5, '관리자 웹 (D-021)', ['운영팀: 대시보드·헬스장·제보·공지·AI', '운영자 승인 · 커뮤니티 · PT 관리'])

# 2) NCP
group(56, 30, 54, 69, '네이버클라우드 (NCP · 한국 리전)', C_FB, '클라우드는 한 벌 (D-025) — 개발·테스트는 노트북·CI의 PostgreSQL')
box(58.5, 80, 24, 8.5, 'API Gateway', ['HTTPS 입구 (앱·관리 화면)', '호출 제한'])
box(84.5, 80, 23, 8.5, 'API 서버', ['Cloud Functions · Node.js 22', 'api · admin · push(1분마다)'])
box(58.5, 60.5, 24, 15, 'Cloud DB for PostgreSQL', ['회원 · 기록(동의 시) · 알림', '헬스장 · 기구 · 운동 · 제보', '글 · 운영자 · PT 요청', 'VPC 사설 서브넷(KR-2)'])
box(84.5, 60.5, 23, 15, 'NCP AI (CLOVA)', ['Studio: 코치 대화', 'OCR: 인바디 결과지', 'Speech · Voice: 음성 (N8)', 'API 서버만 호출 (D-024)'])
box(58.5, 50, 24, 9.3, 'Object Storage · Edge', ['관리 화면 파일 (HTTPS, Global Edge)', '사진 · DB 내보내기'])
box(84.5, 50, 23, 9.3, '기구 판단 서버 (D-038)', ['API 서버가 사설망 8080으로 호출', 'SigLIP 2 · 사진 저장 안 함'], fc='#FFF0D0')
box(58.5, 33, 49, 13.5, '보안 · 운영', ['Sub Account(최소 권한) · 디폴트 파라미터 암호화(D-027) · ACG', 'Cloud Log Analytics · Cloud Insight · Cloud DB 자동 백업', '크레딧 잔액 월 점검 (그린하우스 500만 원)'], fc='#FFFBF2')

# 3) 외부 서비스
group(117, 30, 41, 69, '외부 서비스', C_EXT, 'API 서버를 거쳐서만 호출 — 키는 서버에만')
ext = [('Google FCM', ['Android 앱 푸시 (push 액션, 전달만)']),
       ('네이버 지도 (NCP Maps)', ['지도 화면 (Client ID, 앱에서 직접)']),
       ('국세청 사업자 진위확인', ['운영자 확인 보조 [목표]']),
       ('식약처 음식 영양성분', ['음식 칼로리·탄단지 [N8]']),
       ('카카오 로그인', ['ID 토큰을 공개키로 확인 → JWT']),
       ('결제 · 택배 · 배달 [보류]', ['마켓·배달 재개 시 (D-010)'])]
for i, (t, l) in enumerate(ext):
    box(119.5, 82 - i * 8.6, 36, 7.2, t, l)

# 4) 운영·배포
group(2, 2, 156, 22, '개발 · 배포 · 운영', C_OPS)
ops = [('GitHub 저장소', ['앱 · server/ · 데이터(CSV)']),
       ('GitHub Actions', ['앱·서버 테스트 (CI PostgreSQL)', '웹 배포 · APK 릴리스 · NCP 배포']),
       ('GitHub Pages', ['웹 데모 (도메인 정하면 NCP로)']),
       ('GitHub Releases → Play 스토어', ['서명된 APK (현재)', 'Play 출시 (예정)']),
       ('콘솔', ['NCP 콘솔 (책임자 · 2차 인증)', '배포 키는 GitHub Secrets'])]
for i, (t, l) in enumerate(ops):
    box(4.5 + i * 31, 4, 28.5, 12.5, t, l)


def tag(x, y, s):
    ax.text(x, y, s, fontsize=7.8, color='#6B5A33', ha='center', va='bottom', bbox=dict(fc='white', ec='none', pad=0.5, alpha=0.95))


# 화살표 (라벨은 두 그룹 사이 빈칸에)
arrow(48, 84, 58.5, 84, both=True); tag(52.2, 84.4, 'HTTPS API')
arrow(82.5, 84, 84.5, 84)
arrow(90, 80, 76, 75.5, both=True); tag(79.5, 77.0, '사설망 5432')
arrow(96, 80, 96, 75.5)
arrow(48, 34, 58.5, 52); tag(52.4, 41.5, '화면·API')
arrow(107.5, 86, 119.5, 85.6); tag(113.5, 87.2, 'API 호출')
arrow(107.5, 82, 119.5, 42.6)
arrow(42, 16.5, 72, 33); tag(64, 27.4, '자동 배포')
plt.savefig(os.path.join(FIG, 'arch.png'), bbox_inches='tight', facecolor='white')
print('ok')
