# 짐파인드 앱 아이콘 최종 원본(SVG·1024 PNG)과 상표 출원용 결합 로고를 만든다 (rsvg-convert + Cinzel 글꼴 필요)
#   python tool/brand/make_app_icon.py && python tool/brand/apply_app_icon.py
import os, subprocess
from app_icon_svg import svg, mark, FRAME, D
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'brand', 'app_icon') + '/'
files = {
    'icon': svg(FRAME + mark()),
    # Android 적응형 전경: 테두리 없이 (런처가 원·둥근 사각형으로 자르므로), 투명 배경
    'icon_foreground': svg(mark(hole=None), bg=False),
    # Android 13 테마 아이콘: 흰색 단색
    'icon_monochrome': svg(mark(fill='#FFFFFF', hole=None), bg=False),
    # 알림 아이콘: 핀만 (글자는 24px에서 안 보임)
    'icon_notification': svg(mark(fill='#FFFFFF', hole=None, text=False, top=380), bg=False),
}
for n, s in files.items():
    open(out + n + '.svg', 'w', encoding='utf-8').write(s)
    subprocess.run(['rsvg-convert', '-w', '1024', out + n + '.svg', '-o', out + n + '.png'], check=True)

KR = '<text x="800" y="{y}" text-anchor="middle" font-family="Noto Serif KR" font-weight="600" font-size="80" letter-spacing="40" fill="{f}">짐파인드</text>'
for n, dark in (('짐파인드_로고_컬러', True), ('짐파인드_로고_흑백', False)):
    fill = 'url(#foil)' if dark else '#111111'
    hole = '#0E0C08' if dark else '#FFFFFF'
    body = (f'<rect width="1600" height="1600" fill="{"#0E0C08" if dark else "#FFFFFF"}"/>'
            f'<g transform="translate(288,150)">{mark(fill=fill, hole=hole)}</g>' + KR.format(y=1110, f=fill))
    s = f'<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="1600" viewBox="0 0 1600 1600">{D.replace("x1=\"250\" y1=\"180\" x2=\"700\" y2=\"860\"", "x1=\"540\" y1=\"330\" x2=\"1000\" y2=\"1130\"")}{body}</svg>'
    open(out + 'store/' + n + '.svg', 'w', encoding='utf-8').write(s)
    subprocess.run(['rsvg-convert', out + 'store/' + n + '.svg', '-o', out + 'store/' + n + '.png'], check=True)
