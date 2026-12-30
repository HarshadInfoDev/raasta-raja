#!/usr/bin/env python3
"""The RideWala brand: mark, word in three scripts, launcher icon and start picture, all drawn here.
Idea of the mark: the pin of a ride-booking map, and in it the face of the vehicle that every Indian city knows. No city, no real app.
Fonts (OFL 1.1, only used to draw the pictures): Anek Latin, Gujarati, Devanagari from github.com/google/fonts -> FONTS=<folder>.
Colours: night #0D1130, indigo #2C358F, marigold #FFB01F, kite red #D3204A, ivory #F7F8FC. Usage: FONTS=... python make_brand.py (needs playwright, google-chrome)"""
import base64, os
from playwright.sync_api import sync_playwright
HERE = os.path.dirname(os.path.abspath(__file__)); GAME = f"{HERE}/../../game"; FONTS = os.environ.get("FONTS", "/home/claude/run/fonts")
WORDS = {"en": ("Ride", "Wala"), "gu": ("રાઇડ", "વાલા"), "hi": ("राइड", "वाला")}
FACE = "".join(f"@font-face{{font-family:Anek{n};src:url(data:font/ttf;base64,{base64.b64encode(open(f'{FONTS}/Anek{n}.ttf', 'rb').read()).decode()});font-weight:100 800;font-stretch:75% 125%}}" for n in ("Latin", "Gujarati", "Devanagari"))
DEFS = """<defs><linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFCB52"/><stop offset=".55" stop-color="#FFB01F"/><stop offset="1" stop-color="#F08A00"/></linearGradient>
<linearGradient id="night" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#27307F"/><stop offset="1" stop-color="#0D1130"/></linearGradient>
<linearGradient id="glass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9FC4FF"/><stop offset=".5" stop-color="#4A6BD0"/><stop offset="1" stop-color="#24307E"/></linearGradient>
<linearGradient id="ivory" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#DDE3F4"/></linearGradient>
<radialGradient id="bg" cx=".5" cy=".38" r=".8"><stop offset="0" stop-color="#3A46B4"/><stop offset=".55" stop-color="#1F276E"/><stop offset="1" stop-color="#0D1130"/></radialGradient>
<filter id="drop" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="9" stdDeviation="11" flood-color="#050718" flood-opacity=".5"/></filter></defs>"""

## 512 x 512. The rickshaw from the front: hood, two panes, one lamp, one wheel.
RICKSHAW = """<g>
<path d="M170 176Q172 118 214 110H298Q340 118 342 176L346 196H166z" fill="url(#gold)"/>
<path d="M176 158Q180 130 206 122" fill="none" stroke="#FFF3CF" stroke-width="7" stroke-linecap="round" opacity=".9"/>
<path d="M172 190H340L350 262H162z" fill="url(#ivory)"/><path d="M184 200H251V254H175z" fill="url(#glass)"/><path d="M261 200H328L337 254H261z" fill="url(#glass)"/><path d="M190 206H214L196 248H183z" fill="#fff" opacity=".45"/><path d="M267 206H284L270 238H267z" fill="#fff" opacity=".35"/>
<path d="M156 258H356L346 306Q336 326 306 330H206Q176 326 166 306z" fill="url(#gold)"/><path d="M160 262H352" stroke="#FFF3CF" stroke-width="5" opacity=".75"/>
<rect x="136" y="214" width="20" height="34" rx="8" fill="url(#ivory)"/><rect x="356" y="214" width="20" height="34" rx="8" fill="url(#ivory)"/><path d="M156 232H168M344 232H356" stroke="#F7F8FC" stroke-width="6"/>
<circle cx="256" cy="288" r="27" fill="#0D1130"/><circle cx="256" cy="288" r="20" fill="#FFF7DC"/><circle cx="250" cy="281" r="7" fill="#fff"/>
<rect x="178" y="278" width="30" height="13" rx="6.5" fill="#D3204A"/><rect x="304" y="278" width="30" height="13" rx="6.5" fill="#D3204A"/>
<path d="M238 330H274V346Q274 358 256 358Q238 358 238 346z" fill="#F7F8FC" opacity=".92"/></g>"""
PIN = "M256 492C228 440 92 356 92 224A164 164 0 0 1 420 224C420 356 284 440 256 492z"
MARK = f"""<g filter="url(#drop)"><path d="{PIN}" fill="url(#gold)"/></g><path d="M112 196A146 146 0 0 1 232 82" fill="none" stroke="#FFF3CF" stroke-width="9" stroke-linecap="round" opacity=".85"/>
<circle cx="256" cy="226" r="141" fill="url(#night)"/>{RICKSHAW}"""


def svg(w, h, body, view=None): return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{view or f"0 0 {w} {h}"}">{DEFS}{body}</svg>'


def word(lang, fs, shadow=True):
    a, b = WORDS[lang]; fam = {"en": "AnekLatin", "gu": "AnekGujarati", "hi": "AnekDevanagari"}[lang]
    return f'<span style="font-family:{fam};font-weight:800;font-stretch:{112 if lang == "en" else 104}%;font-size:{fs}px;line-height:1.25;letter-spacing:{-.018 if lang == "en" else 0}em;display:inline-block;transform:skewX(-7deg);white-space:nowrap;{"filter:drop-shadow(0 7px 9px rgba(5,7,24,.55));" if shadow else ""}">' \
           f'<span style="background:linear-gradient(#fff 35%,#d5dcf2 82%);-webkit-background-clip:text;color:transparent">{a}</span><span style="background:linear-gradient(#ffd368 28%,#ffb01f 58%,#f08a00 84%);-webkit-background-clip:text;color:transparent">{b}</span></span>'


ROAD = '<g opacity=".5"><path d="M0 {h}L{a} {y}H{b}L{w} {h}z" fill="#0A0D26"/><path d="M{c} {h}L{c} {y}" stroke="#FFB01F" stroke-width="{s}" stroke-dasharray="{d} {d}"/></g>'
with sync_playwright() as p:
    b = p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
    def shot(path, w, h, body, clear=True, scale=1):
        pg = b.new_page(viewport={"width": w, "height": h}, device_scale_factor=scale)
        pg.set_content(f"<style>{FACE}body{{margin:0;width:{w}px;height:{h}px;overflow:hidden;{'background:transparent' if clear else ''}}}</style>{body}"); pg.evaluate("document.fonts.ready"); pg.wait_for_timeout(250)
        pg.screenshot(path=f"{GAME}/{path}", omit_background=clear); pg.close(); print(path, os.path.getsize(f"{GAME}/{path}") // 1000, "KB")
    shot("assets/brand/mark.png", 512, 512, svg(512, 512, MARK))
    for l in WORDS: shot(f"assets/brand/word_{l}.png", 1040, 260, f'<div style="width:1040px;height:260px;display:flex;align-items:center;padding-left:26px;box-sizing:border-box">{word(l, 212 if l == "en" else 186)}</div>')
    back = f'<rect width="432" height="432" fill="url(#bg)"/><path d="M0 432L186 236H246L432 432z" fill="#0A0D26" opacity=".55"/><path d="M216 250V262M216 290V312M216 350V390" stroke="#FFB01F" stroke-width="7" stroke-linecap="round" opacity=".55"/>'
    shot("assets/icons/icon_background.png", 432, 432, svg(432, 432, back), False)
    shot("assets/icons/icon_foreground.png", 432, 432, svg(432, 432, f'<g transform="translate(216 214) scale(.545) translate(-256 -274)">{MARK}</g>'))
    shot("assets/icons/icon.png", 192, 192, svg(192, 192, f'<clipPath id="c"><rect width="432" height="432" rx="96"/></clipPath><g clip-path="url(#c)">{back}</g><g transform="translate(216 214) scale(.72) translate(-256 -274)">{MARK}</g>', "0 0 432 432"))
    shot("assets/brand/store_icon_512.png", 512, 512, svg(512, 512, f'{back}<g transform="translate(216 214) scale(.72) translate(-256 -274)">{MARK}</g>', "0 0 432 432"), False)
    splash = f'<div style="width:1100px;height:720px;display:flex;flex-direction:column;align-items:center;justify-content:center">{svg(330, 330, MARK, "0 0 512 512")}<div style="margin-top:2px">{word("en", 150)}</div><div style="font-family:AnekLatin;font-weight:600;font-size:34px;letter-spacing:.24em;color:#C9D1F0;margin-top:-6px">INDIAN OPEN WORLD SIMULATOR</div><div style="font-family:AnekLatin;font-weight:700;font-size:36px;color:#FFB01F;margin-top:20px">Apna Sheher. Apni Sawari. Apni Kamai.</div></div>'
    shot("assets/brand/splash.png", 1100, 720, splash)
    b.close()
