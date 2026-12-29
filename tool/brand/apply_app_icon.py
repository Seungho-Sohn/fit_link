# 짐비아 앱 아이콘 최종 (2026-12-08 확정) — 블랙 + 금박 '위치 핀(덤벨) + GYMVIA' 아이콘을 모든 플랫폼에 적용한다.
#   python tool/brand/apply_app_icon.py
# 원본: assets/brand/app_icon/ (SVG 원본 + 1024 PNG; SVG는 tool/brand/app_icon_svg.py 로 다시 만들 수 있음)
#   icon.png            — 정사각 전체 아이콘 (iOS·macOS·웹·Play 스토어 512)
#   icon_foreground.png — Android 적응형 전경 (투명 배경, 런처가 16% 안쪽 여백을 줌)
#   icon_monochrome.png — Android 13+ 테마 아이콘 / 알림 아이콘 (흰색 단색)
# 홈 화면 아이콘 아래에는 OS가 앱 이름 '짐비아'를 표시하므로 아이콘 안에 글자를 넣지 않는다
# (이전 아이콘은 60px에서 GYMVIA·짐비아 글자가 읽히지 않았음).
# PIL만 쓰므로 flutter_launcher_icons를 다시 돌릴 필요 없음 (돌리면 pubspec 설정대로 덮어씀 — 같은 결과).
import os
from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets', 'brand', 'app_icon')
BG = (0x0E, 0x0C, 0x08)


def p(*a):
    return os.path.join(ROOT, *a)


def rgb(im, size):
    """투명 부분을 배경색으로 채운 RGB (iOS는 알파 금지)"""
    im = im.resize((size, size), Image.LANCZOS)
    out = Image.new('RGB', (size, size), BG)
    out.paste(im, (0, 0), im if im.mode == 'RGBA' else None)
    return out


def main():
    icon = Image.open(os.path.join(SRC, 'icon.png')).convert('RGBA')
    fg = Image.open(os.path.join(SRC, 'icon_foreground.png')).convert('RGBA')
    mono = Image.open(os.path.join(SRC, 'icon_monochrome.png')).convert('RGBA')

    icon.convert('RGB').save(p('assets', 'icon', 'icon.png'))
    fg.save(p('assets', 'icon', 'icon_foreground.png'))
    mono.save(p('assets', 'icon', 'icon_monochrome.png'))

    # 알림 아이콘용: 핀만 있는 단색 원본을 여백 조금 남기고 꽉 차게
    note = Image.open(os.path.join(SRC, 'icon_notification.png')).convert('RGBA')
    l, t, r, b = note.getchannel('A').getbbox()
    side = int(max(r - l, b - t) * 1.08)
    cx, cy = (l + r) // 2, (t + b) // 2
    star_only = note.crop((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2))

    # Android
    res = p('android', 'app', 'src', 'main', 'res')
    for d, launcher, fore in (('mdpi', 48, 108), ('hdpi', 72, 162), ('xhdpi', 96, 216), ('xxhdpi', 144, 324), ('xxxhdpi', 192, 432)):
        rgb(icon, launcher).save(os.path.join(res, 'mipmap-' + d, 'ic_launcher.png'))
        fg.resize((fore, fore), Image.LANCZOS).save(os.path.join(res, 'drawable-' + d, 'ic_launcher_foreground.png'))
        mono.resize((fore, fore), Image.LANCZOS).save(os.path.join(res, 'drawable-' + d, 'ic_launcher_monochrome.png'))
        # 알림 작은 아이콘 (흰색 + 투명)
        star = star_only
        px = 24 * {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}[d]
        star.resize((int(px), int(px)), Image.LANCZOS).save(os.path.join(res, 'drawable-' + d, 'ic_stat_gymvia.png'))
    rgb(icon, 288).save(os.path.join(res, 'drawable', 'splash_icon.png'))
    with open(os.path.join(res, 'mipmap-anydpi-v26', 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as f:
        f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/ic_launcher_background"/>
  <foreground>
      <inset
          android:drawable="@drawable/ic_launcher_foreground"
          android:inset="16%" />
  </foreground>
  <monochrome>
      <inset
          android:drawable="@drawable/ic_launcher_monochrome"
          android:inset="16%" />
  </monochrome>
</adaptive-icon>
''')

    # iOS / macOS — 기존 파일 이름·크기 그대로 덮어씀
    for folder in (p('ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset'), p('macos', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')):
        for name in os.listdir(folder):
            if name.endswith('.png'):
                size = Image.open(os.path.join(folder, name)).size[0]
                rgb(icon, size).save(os.path.join(folder, name))

    # 웹
    for name, size in (('Icon-192.png', 192), ('Icon-512.png', 512), ('Icon-maskable-192.png', 192), ('Icon-maskable-512.png', 512), ('favicon-48.png', 48)):
        rgb(icon, size).save(p('web', 'icons', name))
    rgb(icon, 16).save(p('web', 'favicon.png'))

    # Windows
    rgb(icon, 256).save(p('windows', 'runner', 'resources', 'app_icon.ico'), sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    # 스토어 등록용
    out = p('assets', 'brand', 'app_icon', 'store')
    os.makedirs(out, exist_ok=True)
    rgb(icon, 512).convert('RGBA').save(os.path.join(out, 'play_store_512.png'))   # Google Play 고해상도 아이콘 512×512 (32비트 PNG 요구)
    rgb(icon, 1024).save(os.path.join(out, 'app_store_1024.png'))  # App Store 1024×1024 (알파 없음)
    print('앱 아이콘 적용 완료')


if __name__ == '__main__':
    main()
