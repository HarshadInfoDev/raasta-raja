#!/usr/bin/env python3
"""Draws game/assets/ui/hud_sheet.png: steering wheel, handlebars and pedals. All shapes are our own (SVG drawn by headless Chrome).
Cells (pixels) stand in UiKit.HUD_CELLS. pip: playwright; uses the installed google-chrome."""
import math, os, sys
from playwright.sync_api import sync_playwright
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../game/assets/ui/hud_sheet.png"))

DEFS = """<defs>
<linearGradient id="leather" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4a4f63"/><stop offset=".35" stop-color="#262a3a"/><stop offset="1" stop-color="#12141f"/></linearGradient>
<linearGradient id="metal" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#eef1f8"/><stop offset=".42" stop-color="#a9b0c2"/><stop offset=".55" stop-color="#767e94"/><stop offset="1" stop-color="#c7cddb"/></linearGradient>
<linearGradient id="metalV" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8f97ab"/><stop offset=".25" stop-color="#eef1f8"/><stop offset=".6" stop-color="#9aa2b6"/><stop offset="1" stop-color="#5e667c"/></linearGradient>
<linearGradient id="dark" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3a3f54"/><stop offset="1" stop-color="#171a27"/></linearGradient>
<linearGradient id="rubber" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#343848"/><stop offset=".5" stop-color="#1b1e2a"/><stop offset="1" stop-color="#0e1018"/></linearGradient>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffd479"/><stop offset=".5" stop-color="#f2a71b"/><stop offset="1" stop-color="#b97a08"/></linearGradient>
<radialGradient id="hub" cx=".5" cy=".35" r=".75"><stop offset="0" stop-color="#454b62"/><stop offset=".7" stop-color="#1d2030"/><stop offset="1" stop-color="#0d0f18"/></radialGradient>
<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="5" stdDeviation="7" flood-color="#000" flood-opacity=".55"/></filter>
<filter id="soft"><feGaussianBlur stdDeviation="3"/></filter></defs>"""


def arc(r, a, b):
    p = lambda t: (r * math.cos(math.radians(t)), r * math.sin(math.radians(t)))
    (x, y), (u, v) = p(a), p(b); return f"M{x:.1f} {y:.1f}A{r} {r} 0 {int(b - a > 180)} 1 {u:.1f} {v:.1f}"


KITE = '<path d="M0-22L17-3L0 24L-17-3z" fill="url(#gold)"/><path d="M0-22V24M-17-3H17" stroke="#7a4f04" stroke-width="2" opacity=".55"/>'


def wheel():
    s = '<g filter="url(#sh)">'
    s += '<path d="M-196-16C-150-34-110-30-70-34H70C110-30 150-34 196-16V26C150 24 120 34 92 58L34 78H-34L-92 58C-120 34-150 24-196 26z" fill="url(#dark)"/>'
    s += '<path d="M-26 60L-34 196A200 200 0 0 0 34 196L26 60z" fill="url(#dark)"/>'
    s += '<path d="M-190-8C-150-22-112-18-80-20L-86 24C-118 14-150 10-190 14z" fill="url(#metal)"/><path d="M190-8C150-22 112-18 80-20L86 24C118 14 150 10 190 14z" fill="url(#metal)"/><path d="M-13 74L-18 190H18L13 74z" fill="url(#metalV)"/>'
    s += '<circle r="204" fill="none" stroke="url(#leather)" stroke-width="38"/>'
    s += '<circle r="221" fill="none" stroke="#fff" stroke-opacity=".20" stroke-width="2.5"/><circle r="186" fill="none" stroke="#000" stroke-opacity=".55" stroke-width="3"/></g>'
    for a, b in ((150, 210), (-30, 30)):                       # perforated grips
        s += f'<path d="{arc(204, a, b)}" fill="none" stroke="#0c0e16" stroke-width="36"/><path d="{arc(204, a, b)}" fill="none" stroke="#5a617a" stroke-width="24" stroke-dasharray="2.4 6.4" opacity=".75"/>'
        for q in (a, b): s += f'<path d="{arc(204, q - .7, q + .7)}" fill="none" stroke="url(#gold)" stroke-width="38"/>'
    s += f'<path d="{arc(211, 208, 332)}" fill="none" stroke="#fff" stroke-opacity=".30" stroke-width="7" stroke-linecap="round" filter="url(#soft)"/>'
    s += f'<path d="{arc(204, 266, 274)}" fill="none" stroke="url(#gold)" stroke-width="38"/>'
    s += '<circle cy="16" r="66" fill="url(#hub)" stroke="#000" stroke-opacity=".5" stroke-width="2"/><circle cy="16" r="63" fill="none" stroke="#fff" stroke-opacity=".16" stroke-width="2"/><g transform="translate(0 16) scale(1.25)">' + KITE + '</g>'
    return s


def grip(sx, dy, tilt=0):
    g = f'<g transform="translate({sx} {dy}) rotate({tilt})">'
    g += '<rect x="-52" y="-23" width="104" height="46" rx="17" fill="url(#rubber)"/>'
    for i in range(9): g += f'<rect x="{-42 + i * 9.6:.1f}" y="-20" width="4" height="40" rx="2" fill="#4b5167" opacity=".55"/>'
    g += '<rect x="-46" y="-19" width="92" height="7" rx="3.5" fill="#fff" opacity=".18"/></g>'; return g


def ring():                                      # the quiet track that says: turn me
    return '<circle r="214" fill="#0c0f1e" fill-opacity=".34"/><circle r="214" fill="none" stroke="#fff" stroke-opacity=".30" stroke-width="4"/><circle r="206" fill="none" stroke="#000" stroke-opacity=".22" stroke-width="10"/>'


def bar_auto():                                  # scooter handlebar of the rickshaws
    s = '<g filter="url(#sh)"><path d="M-150 22C-112 20-92-6-58-18H58C92-6 112 20 150 22" fill="none" stroke="url(#metal)" stroke-width="22" stroke-linecap="round"/>'
    s += '<path d="M-74-44Q0-64 74-44L90 6Q80 42 46 52H-46Q-80 42-90 6z" fill="url(#dark)"/><path d="M-70-39Q0-57 70-39" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="4" stroke-linecap="round"/>'
    s += '<circle cy="0" r="35" fill="#0b0d16" stroke="url(#metal)" stroke-width="5"/><g transform="scale(.82)">' + KITE + '</g></g>'
    s += '<g filter="url(#sh)">' + grip(-178, 22, 3) + grip(178, 22, -3) + '</g>'
    for x in (-1, 1): s += f'<path d="M{x * 126} 2C{x * 150}-26 {x * 180}-34 {x * 214}-26" fill="none" stroke="url(#metal)" stroke-width="9" stroke-linecap="round"/><circle cx="{x * 122}" cy="8" r="10" fill="url(#gold)"/>'
    return s


def bar_bike():
    s = '<g filter="url(#sh)"><path d="M-158 40C-124 34-104-14-56-24H56C104-14 124 34 158 40" fill="none" stroke="url(#dark)" stroke-width="20" stroke-linecap="round"/><path d="M-154 35C-122 29-102-19-56-29H56C102-19 122 29 154 35" fill="none" stroke="#fff" stroke-opacity=".25" stroke-width="4" stroke-linecap="round"/>'
    for x in (-1, 1): s += f'<path d="M{x * 104} 8L{x * 142}-72" stroke="url(#metal)" stroke-width="8" stroke-linecap="round"/><rect x="{x * 160 - 40}" y="-112" width="80" height="46" rx="20" fill="url(#dark)"/><rect x="{x * 160 - 33}" y="-106" width="66" height="34" rx="15" fill="#8fa3c4"/><path d="M{x * 160 - 26}-84L{x * 160 + 8}-104" stroke="#fff" stroke-width="7" opacity=".5" stroke-linecap="round"/>'
    s += '<path d="M-58-52H58L70-8Q60 34 0 58Q-60 34-70-8z" fill="url(#dark)"/><path d="M-54-47H54" stroke="#fff" stroke-opacity=".28" stroke-width="4" stroke-linecap="round"/><circle cy="-6" r="30" fill="#0b0d16" stroke="url(#metal)" stroke-width="5"/><g transform="translate(0 -6) scale(.7)">' + KITE + '</g></g>'
    s += '<g filter="url(#sh)">' + grip(-184, 46, 8) + grip(184, 46, -8) + '</g>'
    for x in (-1, 1): s += f'<path d="M{x * 128} 14C{x * 156}-10 {x * 188}-12 {x * 222} 4" fill="none" stroke="url(#metal)" stroke-width="9" stroke-linecap="round"/>'
    return s


def pedal(w, h, ribs, wide):
    s = f'<g filter="url(#sh)"><rect x="{-w / 2}" y="{-h / 2}" width="{w}" height="{h}" rx="{34 if wide else 38}" fill="url(#metalV)"/><rect x="{-w / 2 + 7}" y="{-h / 2 + 7}" width="{w - 14}" height="{h - 14}" rx="{28 if wide else 32}" fill="url(#dark)"/></g>'
    s += f'<rect x="{-w / 2 + 8.5}" y="{-h / 2 + 8.5}" width="{w - 17}" height="{h - 17}" rx="{27 if wide else 31}" fill="none" stroke="#fff" stroke-opacity=".14" stroke-width="2"/>'
    room = h - 116; step = room / ribs
    for i in range(ribs):
        y = -h / 2 + 34 + i * step
        s += f'<rect x="{-w / 2 + 28}" y="{y:.1f}" width="{w - 56}" height="{step * .52:.1f}" rx="{step * .26:.1f}" fill="url(#metal)"/><rect x="{-w / 2 + 28}" y="{y + step * .52:.1f}" width="{w - 56}" height="4" rx="2" fill="#000" opacity=".4"/>'
    return s


CELLS = [(0, 0, 480, 480, wheel()), (480, 0, 480, 480, ring() + bar_auto()), (0, 480, 480, 480, ring() + bar_bike()), (480, 480, 216, 336, pedal(186, 306, 6, False)), (704, 480, 256, 256, pedal(226, 226, 3, True)), (480, 820, 204, 204, '')]
html = "<body style='margin:0;background:transparent'><svg xmlns='http://www.w3.org/2000/svg' width='1024' height='1024'>" + DEFS + "".join(f"<g transform='translate({x + w / 2} {y + h / 2})'>{s}</g>" for x, y, w, h, s in CELLS) + "</svg></body>"
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"]); pg = b.new_page(viewport={"width": 1024, "height": 1024}); pg.set_content(html); pg.screenshot(path=OUT, omit_background=True); b.close()
print(OUT, os.path.getsize(OUT) // 1000, "KB")
