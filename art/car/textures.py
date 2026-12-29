#!/usr/bin/env python3
"""Trim atlas of the hatchback (plates, dials, phone, heater panel, plastics). Run with system python3 (Pillow + numpy).
Paint, cloth, metal and lamp textures are the auto-rickshaw's own, reused by build.py. Fonts are only rasterised (all OFL)."""
import numpy as np, os
from PIL import Image, ImageDraw, ImageFont
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'tex'); os.makedirs(D,exist_ok=True)
F='/usr/share/fonts/truetype/google-fonts/ofl/roboto/Roboto[wdth,wght].ttf'
def font(size):
    f=ImageFont.truetype(F,size); f.set_variation_by_axes([700 if b'eight' in a['name'] else 75 for a in f.get_variation_axes()]); return f
def noise(n,lo,hi,seed):
    r=np.random.default_rng(seed).normal(size=(n,n)); f=np.fft.fft2(r); k=np.hypot(*np.meshgrid(np.fft.fftfreq(n)*n,np.fft.fftfreq(n)*n))
    f*=((k>=lo)&(k<=hi))/np.maximum(k,1)**.8; a=np.real(np.fft.ifft2(f)); a=(a-a.mean())/a.std(); return np.clip(.5+a/5,0,1)
N=1024; A=Image.new('RGB',(N,N),(255,255,255)); R=np.full((N,N),.6); d=ImageDraw.Draw(A)
def rough(x,y,w,h,v): R[y:y+h,x:x+w]=v
def text(box,s,size,fill):
    f=font(size); x0,y0,x1,y1=box; b=d.textbbox((0,0),s,font=f); d.text(((x0+x1-b[0]-b[2])/2,(y0+y1-b[1]-b[3])/2),s,font=f,fill=fill)
YEL=(240,184,30); INK=(24,24,30); PALE=(240,236,222); GOLD=(242,167,27); INDIGO=(43,47,119)
# number plate 512x120: made-up state code, taxi yellow
d.rectangle((0,0,511,119),fill=YEL); d.rounded_rectangle((6,6,505,113),12,outline=INK,width=4); text((10,4,502,114),'RR 00 RR 0002',78,INK); rough(0,0,512,120,.42)
for x in (18,494): d.ellipse((x-5,55,x+5,65),fill=(120,120,120))
# speed dial 256 at 512,0
def dial(x,y,s,top,step,label,red,needle,big):
    cx,cy=x+s/2,y+s/2; r=s/2; d.rectangle((x,y,x+s-1,y+s-1),fill=(12,12,14)); d.ellipse((x+3,y+3,x+s-4,y+s-4),fill=(18,19,23),outline=(200,200,196),width=3)
    n=top/step
    for i in range(int(n*2)+1):
        a=np.radians(225-270*i/(n*2)); m=i%2==0; r1,r0=r*.88,r*(.73 if m else .80); v=i*step/2
        d.line([(cx+r0*np.cos(a),cy-r0*np.sin(a)),(cx+r1*np.cos(a),cy-r1*np.sin(a))],fill=(238,92,60) if v>=red else PALE,width=5 if m else 3)
        if m and i%4==0: text((cx+r*.54*np.cos(a)-20,cy-r*.54*np.sin(a)-14,cx+r*.54*np.cos(a)+20,cy-r*.54*np.sin(a)+14),str(int(v)),big,PALE)
    text((cx-50,cy+r*.24,cx+50,cy+r*.44),label,int(big*.66),(190,188,180))
    a=np.radians(225-270*needle); d.line([(cx-r*.1*np.cos(a),cy+r*.1*np.sin(a)),(cx+r*.70*np.cos(a),cy-r*.70*np.sin(a))],fill=(240,80,40),width=max(4,int(s*.024))); d.ellipse((cx-r*.1,cy-r*.1,cx+r*.1,cy+r*.1),fill=(50,50,54)); rough(x,y,s,s,.18)
dial(512,0,256,140,10,'km/h',110,0,32); dial(768,0,192,8,1,'x1000',6.5,.10,30)
# phone with a route on it, 128x232 at 0,128
d.rectangle((0,128,127,359),fill=(10,10,12)); d.rounded_rectangle((6,134,121,353),8,fill=(236,230,214))
for y in (170,214,262,304): d.line((6,y,121,y-12),fill=(255,255,255),width=7)
for x in (34,78): d.line((x,140,x+10,350),fill=(255,255,255),width=7)
d.line([(82,340),(76,262),(40,268),(34,210),(70,204),(66,160)],fill=INDIGO,width=9,joint='curve'); d.ellipse((56,146,78,168),fill=GOLD,outline=INK,width=3)
d.rectangle((6,134,121,150),fill=INDIGO); rough(0,128,128,232,.12)
# radio and heater panel 320x120 at 136,128
d.rectangle((136,128,455,247),fill=(26,27,31)); d.rounded_rectangle((176,140,415,188),5,fill=(10,30,38),outline=(74,76,80),width=2); text((176,140,415,188),'93.5   10:42',34,(120,214,220))
for i,s in enumerate('123456'): d.rounded_rectangle((180+i*39,202,214+i*39,232),4,fill=(50,52,58),outline=(14,14,16),width=2); text((180+i*39,202,214+i*39,232),s,20,PALE)
rough(136,128,320,120,.35)
# temperature and fuel strip 192x64 at 768,328 ... kept beside the lens pattern
d.rectangle((768,332,959,395),fill=(14,15,18)); text((772,336,806,392),'E',30,(238,92,60)); text((922,336,956,392),'F',30,PALE)
for i in range(7): d.rectangle((812+i*16,352,822+i*16,378),fill=GOLD if i<5 else (50,50,52))
rough(768,332,192,64,.2)
# reflector 256x32 at 136,260
yy,xx=np.mgrid[0:32,0:256]; p=.75+.25*np.abs(np.sin(xx*np.pi/8))*np.abs(np.sin(yy*np.pi/8)); A.paste(Image.fromarray((np.dstack([p*214,p*30,p*24])).astype('uint8')),(136,260)); rough(136,260,256,32,.2)
# lens pattern 128 at 768,200
yy,xx=np.mgrid[0:128,0:128]; p=.80+.20*np.abs(np.sin(xx*np.pi/8))*np.abs(np.sin(yy*np.pi/8)); A.paste(Image.fromarray((np.dstack([p]*3)*255).astype('uint8')),(768,200)); rough(768,200,128,128,.12)
# plain swatches at 904,200 and the two plastics below: the same places as in the auto's atlas, because kit.uvmap points there
for i,v in enumerate((.82,.55,.16)): rough(904,200+i*70,110,68,v)
g=noise(512,40,200,21); m=noise(512,2,20,22)
A.paste(Image.fromarray((np.dstack([1-.10*m]*3)*255).astype('uint8')),(512,512)); R[512:,512:]=np.clip(.52+.25*(m-.5)+.18*(g-.5),.2,1)
A.paste(Image.fromarray((np.dstack([1-.18*m-.05*g]*3)*255).astype('uint8')),(0,512)); R[512:,:512]=np.clip(.80+.2*(m-.5),.4,1)
A.save(f'{D}/trim_base.png',optimize=True)
Image.fromarray((np.dstack([np.ones((N,N)),R,np.zeros((N,N))])*255+.5).astype('uint8')).resize((512,512),Image.BOX).save(f'{D}/trim_orm.png',optimize=True)
# cleaner paint than the auto's, a car body shows every speck: soft dust only
n=512; big=noise(n,2,9,41); mid=noise(n,10,50,42); dust=np.clip((big*.7+mid*.3-.46)*2.0,0,1)
c=1-.07*dust; save=lambda a,name: Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8')).save(f'{D}/{name}.png',optimize=True)
save(np.dstack([c,c-.004*dust,c-.03*dust]),'paint_base'); save(np.dstack([np.ones((n,n)),np.clip(.20+.26*dust+.08*(mid-.5),.12,1),np.zeros((n,n))]),'paint_orm')
print(sorted(os.listdir(D)))
