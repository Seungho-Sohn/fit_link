# 짐파인드 앱 아이콘 (2026-12-08 확정 틀, 2026-12-29 글자 GYMFIND): 블랙 + 금박, 위치 핀(덤벨) + GYMFIND, 금빛 테두리
# 글꼴: Cinzel Black (OFL, Google Fonts) — rsvg-convert가 찾을 수 있게 시스템에 설치돼 있어야 함
import math
D = '''<defs><radialGradient id="bg" cx="50%" cy="38%" r="75%"><stop offset="0" stop-color="#211C13"/><stop offset=".7" stop-color="#0E0C08"/><stop offset="1" stop-color="#060504"/></radialGradient>
<linearGradient id="foil" gradientUnits="userSpaceOnUse" x1="250" y1="180" x2="700" y2="860"><stop offset="0" stop-color="#FBEBB8"/><stop offset=".3" stop-color="#E0BE72"/><stop offset=".55" stop-color="#A9823A"/><stop offset=".72" stop-color="#E6C77F"/><stop offset="1" stop-color="#8A6526"/></linearGradient></defs>'''


def dumbbell(cx, cy, w, k, fill):
    r = lambda x, y, ww, hh, rx: f'<rect x="{cx+x*k:.1f}" y="{cy+y*k:.1f}" width="{ww*k:.1f}" height="{hh*k:.1f}" rx="{rx*k:.1f}" fill="{fill}"/>'
    h = w / 2
    return r(-h, -14, w, 28, 6) + r(-h-6, -78, 44, 156, 12) + r(h-38, -78, 44, 156, 12) + r(-h-50, -54, 34, 108, 10) + r(h+16, -54, 34, 108, 10)


def pin(cx, cy, r_, h, fill):
    a = math.acos(r_ / h)
    L = (cx - r_ * math.sin(a), cy + r_ * math.cos(a)); R = (cx + r_ * math.sin(a), cy + r_ * math.cos(a))
    return f'<path d="M{cx},{cy+h} L{L[0]:.1f},{L[1]:.1f} A{r_},{r_} 0 1 1 {R[0]:.1f},{R[1]:.1f} Z" fill="{fill}"/>'


def mark(fill='url(#foil)', hole='#0E0C08', text=True, cx=512, top=320):
    """핀(덤벨 뚫림) + GYMFIND (2026-12-29 이름 변경). hole=None 이면 마스크로 진짜 구멍"""
    p = pin(cx, top, 150, 245, fill)
    db = dumbbell(cx, top, 118, 0.62, hole or 'black')
    t = f'<text x="{cx+2}" y="{top+483}" text-anchor="middle" font-family="Cinzel" font-weight="900" font-size="134" letter-spacing="-4" fill="{fill}">GYMFIND</text>' if text else ''
    if hole is None:
        return f'<mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><rect width="1024" height="1024" fill="white"/>{db}</mask><g mask="url(#m)">{p}</g>{t}'
    return p + db + t


def svg(body, bg=True, w=1024, h=1024):
    b = f'<rect width="{w}" height="{h}" fill="url(#bg)"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{D}{b}{body}</svg>'


FRAME = '<rect x="92" y="92" width="840" height="840" rx="150" fill="none" stroke="url(#foil)" stroke-width="6"/>'
