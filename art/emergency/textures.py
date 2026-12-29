#!/usr/bin/env python3
"""One 1024 atlas for both emergency vehicles: lettering, our own star, made-up plates, lamps, grille, cabinet and plain swatches.
White paper = body white, because every texel is multiplied by the vertex colour. Fonts are the game's own (Mukta, OFL). Needs Pillow with raqm."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
H=os.path.dirname(os.path.abspath(__file__)); FD=H+'/../../game/assets/fonts/'
N=1024; A=Image.new('RGB',(N,N),(255,255,255)); d=ImageDraw.Draw(A); R=np.full((N,N),.30); M=np.zeros((N,N))
LAT,GU,HI='mukta-vaani-latin-700.ttf','mukta-vaani-gujarati-700.ttf','mukta-devanagari-700.ttf'
def text(x,y,w,h,s,f,fill,mirror=False,fillbox=.92):
    im=Image.new('L',(3200,500),0); q=ImageDraw.Draw(im); q.text((60,60),s,font=ImageFont.truetype(FD+f,260,layout_engine=ImageFont.Layout.RAQM),fill=255); im=im.crop(im.getbbox())
    k=min(w*fillbox/im.width,h*.80/im.height); im=im.resize((int(im.width*k),int(im.height*k)),Image.LANCZOS)
    if mirror: im=im.transpose(Image.FLIP_LEFT_RIGHT)
    A.paste(Image.new('RGB',im.size,fill),(int(x+(w-im.width)/2),int(y+(h-im.height)/2)),im)
BLUE,RED,INK=(22,44,120),(186,24,26),(20,20,24)
text(0,0,400,110,'POLICE',LAT,BLUE); text(400,0,300,110,'પોલીસ',GU,BLUE); text(700,0,300,110,'पुलिस',HI,BLUE)
text(0,110,620,110,'AMBULANCE',LAT,RED); text(0,220,620,110,'AMBULANCE',LAT,RED,True); text(620,110,400,110,'એમ્બ્યુલન્સ',GU,RED); text(620,220,400,110,'एम्बुलेंस',HI,RED)
def star(cx,cy,r,fill):      # six rounded arms, no staff, no snake: not the registered sign
    for i in range(3):
        a=np.pi/2+i*np.pi/3; c,s=np.cos(a)*r*.80,np.sin(a)*r*.80; d.line((cx-c,cy-s,cx+c,cy+s),fill=fill,width=int(r*.34))
        for q in (-1,1): d.ellipse((cx+q*c-r*.19,cy+q*s-r*.19,cx+q*c+r*.19,cy+q*s+r*.19),fill=fill)
    d.ellipse((cx-r*.17,cy-r*.17,cx+r*.17,cy+r*.17),fill=(255,255,255))
star(90,420,86,RED)
for y,s in ((334,'RR 00 PP 0100'),(424,'RR 00 AA 0200')):
    d.rounded_rectangle((192,y,548,y+80),10,fill=(244,244,240),outline=INK,width=4); text(196,y+2,348,76,s,LAT,INK)
yy,xx=np.mgrid[0:128,0:128]; p=.62+.38*np.abs(np.sin(xx*np.pi/16)); r=np.hypot(xx-64,yy-64); p=np.where(r<40,1.0,p*.8); p=np.where(np.abs(r-42)<3,.35,p)
A.paste(Image.fromarray((np.dstack([p]*3)*255).astype('uint8')),(560,334)); R[334:462,560:688]=.10
d.rectangle((700,334,999,453),fill=(14,15,17))      # grille
for y in range(344,450,18): d.rectangle((706,y,993,y+7),fill=(74,76,80))
R[334:454,700:1000]=.4
d.rectangle((560,470,1019,769),fill=(226,230,230))      # cabinet wall of the ambulance
for i in range(3):
    x=572+i*150; d.rounded_rectangle((x,482,x+138,600),8,fill=(150,178,188),outline=(120,126,130),width=4); d.rectangle((x+58,588,x+80,594),fill=(70,74,80))
    for k in range(4): d.rounded_rectangle((x+12+k*30,540-6*(k%2),x+34+k*30,580),3,fill=[(206,70,60),(240,240,236),(70,120,170),(232,190,80)][(k+i)%4])
    d.rounded_rectangle((x,614,x+138,684),6,fill=(206,212,212),outline=(120,126,130),width=3); d.rounded_rectangle((x,692,x+138,762),6,fill=(206,212,212),outline=(120,126,130),width=3)
    for y in (646,724): d.rectangle((x+46,y,x+92,y+7),fill=(70,74,80))
R[470:770,560:1020]=.45
for i,v in enumerate((.30,.55,.85,.05,.22)): R[896:1024,i*128:(i+1)*128]=v      # swatches: paint satin rough glass metal
M[896:1024,512:640]=1
os.makedirs(H+'/tex',exist_ok=True); A.save(H+'/tex/atlas_base.png',optimize=True)
Image.fromarray((np.dstack([np.ones((N,N)),R,M])*255+.5).astype('uint8')).resize((256,256),Image.BOX).save(H+'/tex/atlas_orm.png',optimize=True)
