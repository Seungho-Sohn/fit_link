# 짐파인드(GYMFIND) 웹 공유 이미지 · README 로고 (2026-12-29, 책임자 로고 "짐파인드 이미지/짐파인드 로고2·3.png")
#   python tool/brand/rename_gymfind_brand.py
#   web/og-image.jpg (1200×630, 링크 미리보기) · assets/brand/logo_dark.png · logo_light.png (README, 520×616)
#   로고2 = 검은 배경 세로형(핀 + GYMFIND + 짐파인드), 로고3 = 흰 배경 같은 배치. 로고 폴더는 저장소에 넣지 않음.
import os
import sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, '짐파인드 이미지')


def content(im, dark):
    """배경과 다른 부분(핀·글자)만 잘라 냄"""
    a = np.array(im.convert('L')).astype(int)
    bg = int(np.median(a[:20, :20]))
    m = np.abs(a - bg) > 40
    ys, xs = np.where(m)
    return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)), tuple(np.array(im.convert('RGB'))[5, 5])


def place(src, size, frac):
    """src 내용을 size 캔버스 가운데에 (높이 frac 비율로) 놓음 — 배경은 원본 배경색"""
    c, bg = content(src, True)
    w, h = size
    s = min(w * .9 / c.width, h * frac / c.height)
    c = c.resize((round(c.width * s), round(c.height * s)), Image.LANCZOS)
    out = Image.new('RGB', size, bg)
    out.paste(c, ((w - c.width) // 2, (h - c.height) // 2))
    return out


def main():
    dark = os.path.join(SRC, '짐파인드 로고2.png')
    light = os.path.join(SRC, '짐파인드 로고3.png')
    if not (os.path.exists(dark) and os.path.exists(light)):
        sys.exit('로고2·로고3이 없음: ' + SRC)
    d, l = Image.open(dark).convert('RGB'), Image.open(light).convert('RGB')
    place(d, (1200, 630), .78).save(os.path.join(ROOT, 'web', 'og-image.jpg'), quality=90, optimize=True, progressive=True)
    place(d, (520, 616), .8).save(os.path.join(ROOT, 'assets', 'brand', 'logo_dark.png'), optimize=True)
    place(l, (520, 616), .8).save(os.path.join(ROOT, 'assets', 'brand', 'logo_light.png'), optimize=True)
    print('saved og-image · logo_dark · logo_light')


if __name__ == '__main__':
    main()
