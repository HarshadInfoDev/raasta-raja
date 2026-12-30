#!/usr/bin/env python3
"""Builds game/assets/icons/ui_icons.svg, one sheet for every icon of the interface.
Sources (npm pack, unpacked): @phosphor-icons/core 2.1.1 (MIT), @mdi/svg 7.4.47 (Apache 2.0). Usage: make_icons.py <phosphor/package> <mdi/package>
Prints the cells for UiKit.ICON_CELLS."""
import os, re, sys
PH, MDI = sys.argv[1:3]; OUT = os.path.join(os.path.dirname(__file__), "../../game/assets/icons/ui_icons.svg")
P = lambda n: ("p", n); M = lambda n: ("m", n)
WIDE = {"auto": M("rickshaw"), "bike": M("motorbike"), "car": M("car-hatchback"), "erick": M("rickshaw-electric")}
ICONS = {"back": P("caret-left"), "camera": P("video-camera"), "cash": P("money-wavy"), "chat": P("chat-teardrop-text"), "check": P("check-fat"), "close": M("close-thick"),
         "earnings": P("chart-bar"), "erase": P("backspace"), "globe": P("globe-hemisphere-east"), "home": P("house"), "horn": M("bugle"), "leave": P("sign-out"), "left": M("arrow-left-bold"),
         "right": M("arrow-right-bold"), "garage": P("wrench"), "pause": P("pause"), "person": P("user"), "phone": P("device-mobile"), "play": P("play"), "settings": P("gear-six"), "star": P("star"),
         "trip": P("path"), "lights": P("headlights"), "fuel": P("gas-pump"), "battery": P("lightning"), "signal": P("traffic-signal"), "speaker": P("speaker-high"),
         "cam_chase": M("car-back"), "cam_driver": P("user-focus"), "cam_cockpit": P("steering-wheel"), "cam_bonnet": P("car-profile"), "cam_wide": P("arrows-out-line-horizontal"), "cam_cinematic": P("film-slate"), "cam_free": P("arrows-out-cardinal")}


def path(src):
    kind, name = src; f = f"{PH}/assets/fill/{name}-fill.svg" if kind == "p" else f"{MDI}/svg/{name}.svg"
    return re.findall(r'<path d="([^"]+)"', open(f).read()), 256 if kind == "p" else 24


cells, body, x, y, W = {}, [], 4, 4, 1024
for name, src in list(WIDE.items()) + list(ICONS.items()) + [("grabber", None)]:
    w = 144 if name in WIDE else 96
    if x + w + 4 > W: x, y = 4, y + 104
    if src is None: cells[name] = (x, y, 60, 72); body.append(f'<circle cx="{x + 30}" cy="{y + 36}" r="25" fill="#fff"/><circle cx="{x + 30}" cy="{y + 36}" r="12" fill="#F2A71B"/>'); continue
    d, box = path(src); s = (118 if name in WIDE else 92) / box; dx, dy = x + (w - box * s) / 2, y + (96 - box * s) / 2
    body.append(f'<!-- {name} --><g transform="translate({dx:.2f} {dy:.2f}) scale({s:.4f})" fill="#fff">' + "".join(f'<path d="{q}"/>' for q in d) + "</g>")
    cells[name] = (x, y, w, 96); x += w + 8
h = y + 104
open(OUT, "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{h}" viewBox="0 0 {W} {h}">\n' + "\n".join(body) + "\n</svg>\n")
print("\t" + ", ".join(f'"{n}": Rect2({a},{b},{c},{d})' for n, (a, b, c, d) in cells.items()))
