# 짐파인드(GYMFIND) 앱 아이콘 (2026-12-29, 책임자 로고 "짐파인드 이미지/짐파인드 로고.png")
#   python tool/brand/rename_gymfind_icon.py → assets/brand/app_icon/ 의 icon · icon_foreground · icon_monochrome 을 GYMFIND로 바꾼다
#   그 뒤 python tool/brand/apply_app_icon.py 로 모든 플랫폼에 적용.
# 책임자 로고는 기존 GYMVIA 아이콘과 같은 틀(배경·테두리·핀 위치 동일)에 글자만 GYMFIND(Cinzel Black, 글자 높이 약 95px)라서:
#   icon.png            = 책임자 로고 그대로 (1024, RGB)
#   icon_foreground.png = 기존 전경에서 글자를 지우고 같은 금박 그라데이션으로 GYMFIND (투명 배경)
#   icon_monochrome.png = 같은 자리에 흰색 GYMFIND
#   icon_notification.png(핀만)은 그대로
# 로고 원본 폴더는 저장소에 넣지 않으므로(책임자 개인 폴더), 처음 한 번 돌린 결과(assets/brand/app_icon/)가 원본이 된다.
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets', 'brand', 'app_icon')
LOGO = os.path.join(ROOT, '짐파인드 이미지', '짐파인드 로고.png')
FONT = r'C:\Windows\Fonts\Cinzel-Black.ttf'
TOP, CAP, CX, WORD, SPACING = 708, 95, 514, 'GYMFIND', -4  # 책임자 로고에서 잰 글자 위치 (위 708 · 높이 95 · 가운데 514)
STOPS = [(0, '#FBEBB8'), (.3, '#E0BE72'), (.55, '#A9823A'), (.72, '#E6C77F'), (1, '#8A6526')]  # app_icon_svg.py 의 foil


def foil(size=1024):
    """app_icon_svg.py 와 같은 선형 금박 그라데이션 (250,180) → (700,860)"""
    x0, y0, x1, y1 = 250, 180, 700, 860
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    dx, dy = x1 - x0, y1 - y0
    t = np.clip(((xx - x0) * dx + (yy - y0) * dy) / (dx * dx + dy * dy), 0, 1)
    pos = [s[0] for s in STOPS]
    out = np.zeros((size, size, 3))
    for c in range(3):
        vals = [int(s[1][1 + 2 * c:3 + 2 * c], 16) for s in STOPS]
        out[:, :, c] = np.interp(t, pos, vals)
    return Image.fromarray(out.astype('uint8'), 'RGB')


def text_mask(size=1024, scale=4):
    """GYMFIND 글자 모양(알파) — 4배로 그려 줄여서 가장자리를 부드럽게"""
    S = size * scale
    lo, hi = 50, 400
    while hi - lo > 1:  # 대문자 높이가 CAP이 되는 글자 크기
        mid = (lo + hi) // 2
        f = ImageFont.truetype(FONT, mid * scale)
        b = f.getbbox('H')
        lo, hi = (mid, hi) if (b[3] - b[1]) <= CAP * scale else (lo, mid)
    f = ImageFont.truetype(FONT, lo * scale)
    widths = [f.getlength(ch) for ch in WORD]
    total = sum(widths) + SPACING * scale * (len(WORD) - 1)
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    x = CX * scale - total / 2
    btop = f.getbbox('H')[1]
    for ch, w in zip(WORD, widths):
        d.text((x, TOP * scale - btop), ch, font=f, fill=255)
        x += w + SPACING * scale
    return m.resize((size, size), Image.LANCZOS)


def clear_text(im):
    a = np.array(im.convert('RGBA'))
    a[600:, :, 3] = 0  # 핀은 y 563에서 끝남 — 그 아래(옛 GYMVIA 글자)를 지움
    return Image.fromarray(a, 'RGBA')


def main():
    if not os.path.exists(LOGO):
        sys.exit(f'로고가 없음: {LOGO}')
    logo = Image.open(LOGO).convert('RGB')
    assert logo.size == (1024, 1024), logo.size
    mask = text_mask()
    fg = clear_text(Image.open(os.path.join(SRC, 'icon_foreground.png')))
    gold = foil().convert('RGBA'); gold.putalpha(mask)
    fg = Image.alpha_composite(fg, gold)
    mono = clear_text(Image.open(os.path.join(SRC, 'icon_monochrome.png')))
    white = Image.new('RGBA', (1024, 1024), (255, 255, 255, 0)); white.putalpha(mask)
    mono = Image.alpha_composite(mono, white)
    out = sys.argv[1] if len(sys.argv) > 1 else SRC
    logo.save(os.path.join(out, 'icon.png'))
    fg.save(os.path.join(out, 'icon_foreground.png'))
    mono.save(os.path.join(out, 'icon_monochrome.png'))
    print('saved', out)


if __name__ == '__main__':
    main()
