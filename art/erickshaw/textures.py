#!/usr/bin/env python3
"""The e-rickshaw shares the auto-rickshaw's textures, except for the lettering: green plate of an electric taxi, a
truck-style line on the back and a battery sticker. Run with system python3 (Pillow with raqm). Fonts are OFL."""
import os, sys
from PIL import Image, ImageDraw, ImageFont
H=os.path.dirname(os.path.abspath(__file__)); G=os.path.join(H,'..','..','game','assets','fonts')
A=Image.open(os.path.join(H,'..','auto','tex','trim_base.png')).convert('RGB'); d=ImageDraw.Draw(A)
def lat(s): return ImageFont.truetype(os.path.join(G,'mukta-vaani-latin-700.ttf'),s)
def guj(s): return ImageFont.truetype(os.path.join(G,'mukta-vaani-gujarati-700.ttf'),s,layout_engine=ImageFont.Layout.RAQM)
def put(box,s,f,fill):
    x0,y0,x1,y1=box; b=d.textbbox((0,0),s,font=f); d.text(((x0+x1-b[0]-b[2])/2,(y0+y1-b[1]-b[3])/2),s,font=f,fill=fill)
GREEN=(10,104,58); YEL=(244,196,48); INK=(24,26,33); CREAM=(246,238,220); RED=(168,34,38)
d.rectangle((0,0,511,119),fill=GREEN); d.rounded_rectangle((6,6,505,113),12,outline=YEL,width=4); put((10,0,502,116),'RR 00 ER 0007',lat(72),YEL)
for x in (18,494): d.ellipse((x-5,55,x+5,65),fill=(150,150,150))
# the line on the back, 512 x 118 at 512,392: "drive slowly, save the battery"
d.rectangle((512,392,1023,509),fill=RED); d.rectangle((518,398,1017,503),outline=YEL,width=4)
put((520,398,1016,450),'ધીમે ચલાવો',guj(40),CREAM); put((520,450,1016,502),'બેટરી બચાવો',guj(40),YEL)
# battery sticker 256 x 128 at 512,264
d.rounded_rectangle((512,264,767,391),4,fill=CREAM); d.rectangle((512,264,767,304),fill=GREEN); put((512,262,768,302),'BATTERY',lat(30),CREAM)
for i in range(5): d.rectangle((548+i*32,322,572+i*32,366),fill=GREEN if i<4 else (206,200,184))
d.rectangle((540,314,712,374),outline=INK,width=4); d.rectangle((712,332,722,356),fill=INK)
A.save(os.path.join(H,'tex','trim_base.png'),optimize=True)
