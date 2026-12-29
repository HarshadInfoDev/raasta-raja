#!/usr/bin/env python3
"""Generates the small original textures of the hatchback (adapted from art/auto/textures.py). Run with system python3 (needs Pillow + numpy).
Fonts are only rasterised (all OFL)."""
import numpy as np, os, glob
from PIL import Image, ImageDraw, ImageFont
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'tex')
F='/usr/share/fonts/truetype/google-fonts/ofl/'
def font(name,size):
    """bold condensed Roboto (OFL variable font)"""
    f=ImageFont.truetype(F+'roboto/Roboto[wdth,wght].ttf',size); ax=f.get_variation_axes()
    f.set_variation_by_axes([{'W':700 if b'eight' in a['name'] else 75}['W'] for a in ax]); return f
rng=np.random.default_rng(7)
def noise(n,lo,hi,seed):
    """periodic band-limited noise 0..1"""
    r=np.random.default_rng(seed).normal(size=(n,n)); f=np.fft.fft2(r)
    k=np.hypot(*np.meshgrid(np.fft.fftfreq(n)*n,np.fft.fftfreq(n)*n))
    f*=((k>=lo)&(k<=hi))/np.maximum(k,1)**.8
    a=np.real(np.fft.ifft2(f)); a=(a-a.mean())/a.std(); return np.clip(.5+a/5,0,1)
def save(a,name): Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8')).save(f'{D}/{name}.png',optimize=True)
def normal(h,s):
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*s; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*s
    n=np.dstack([-dx,dy,np.ones_like(h)]); n/=np.linalg.norm(n,axis=2,keepdims=True); return n*.5+.5
def orm(rough,metal): return np.dstack([np.ones_like(rough),rough,np.broadcast_to(metal,rough.shape)])
# ---- paint: near-white multiplier + roughness (1 tile = 1.1 m)
n=512
big=noise(n,2,9,1); mid=noise(n,10,50,2); fine=noise(n,60,250,3)
im=Image.new('L',(n*3,n*3),0); d=ImageDraw.Draw(im)
r=np.random.default_rng(5)
for i in range(26):
    x,y=r.uniform(0,n,2); a=r.normal(0,.35)+(np.pi if r.random()<.5 else 0); L=r.uniform(10,60); v=int(r.uniform(40,130))
    for ox in range(3):
        for oy in range(3): d.line([(x+ox*n,y+oy*n),(x+ox*n+np.cos(a)*L,y+oy*n+np.sin(a)*L)],fill=v,width=1)
scr=np.asarray(im)[n:2*n,n:2*n]/255.
chips=np.clip((mid*.6+fine*.4-.875)*26,0,1)*np.clip((big-.5)*4,0,1)
dust=np.clip((big*.65+mid*.35-.44)*2.2,0,1)
c=1-.045*dust-.03*(fine-.5)
col=np.dstack([c+.0*dust,c-.004*dust,c-.022*dust])*(1-.13*scr[...,None])*(1-.40*chips[...,None])
save(col,'paint_base'); save(orm(np.clip(.27+.30*dust+.12*(mid-.5)+.25*scr+.3*chips,.12,1),np.zeros((n,n))),'paint_orm')
# ---- vinyl / canvas (1 tile = 0.16 m)
n=256; yy,xx=np.mgrid[0:n,0:n]
w=64; u=xx/n*w*np.pi; v=yy/n*w*np.pi
weave=np.where((np.sin(u)*np.sin(v))>0,np.abs(np.sin(u)),np.abs(np.sin(v)))
peb=noise(n,14,60,8)
h=weave*.40+peb*.35
save(normal(h,1.1),'vinyl_nrm')
b=1-.03*(noise(n,2,12,9)-.3)-.07*(1-weave); save(np.dstack([b,b,b]),'vinyl_base')
save(orm(.62+.10*(peb-.5)+.10*(1-weave),np.zeros((n,n))),'vinyl_orm')
# ---- trim atlas 1024 (colour + ORM)
N=1024; A=Image.new('RGB',(N,N),(255,255,255)); R=np.full((N,N),.6); d=ImageDraw.Draw(A)
def rough(x,y,w,h,v): R[y:y+h,x:x+w]=v
def ctext(box,s,f,fill):
    x0,y0,x1,y1=box; b=d.textbbox((0,0),s,font=f); d.text(((x0+x1-b[0]-b[2])/2,(y0+y1-b[1]-b[3])/2),s,font=f,fill=fill)
YEL=(240,184,30); INK=(24,24,30)
# number plate, one line 512x120 at 0,0
d.rectangle((0,0,511,119),fill=YEL); d.rounded_rectangle((6,6,505,113),12,outline=INK,width=4)
ctext((10,4,502,114),'RR 00 RR 0003',font('oswald',78),INK); rough(0,0,512,120,.42)
for x in (18,494): d.ellipse((x-5,55,x+5,65),fill=(120,120,120))
# plate two line 320x200 at 0,128
d.rectangle((0,128,319,327),fill=YEL); d.rounded_rectangle((6,134,313,321),14,outline=INK,width=5)
ctext((0,134,320,228),'RR 00 RR',font('oswald',78),INK); ctext((0,222,320,320),'0003',font('oswald',92),INK); rough(0,128,320,200,.42)
# speed dial 256 at 512,0
cx,cy=640,128; d.rectangle((512,0,767,255),fill=(12,12,14)); d.ellipse((516,4,764,252),fill=(18,19,23),outline=(200,200,196),width=4)
for i in range(0,81,2):
    a=np.radians(225-270*i/80); m=i%10==0; r1,r0=112,(94 if m else 104)
    d.line([(cx+r0*np.cos(a),cy-r0*np.sin(a)),(cx+r1*np.cos(a),cy-r1*np.sin(a))],fill=(240,236,222) if i<60 else (238,92,60),width=4 if m else 2)
    if i%20==0: ctext((cx+72*np.cos(a)-20,cy-72*np.sin(a)-14,cx+72*np.cos(a)+20,cy-72*np.sin(a)+14),str(i*2),font('oswald',30),(240,236,222))
ctext((cx-40,cy+34,cx+40,cy+56),'km/h',font('oswald',20),(190,188,180))
d.rectangle((cx-42,cy+68,cx+42,cy+92),fill=(5,5,6),outline=(90,90,90)); ctext((cx-42,cy+66,cx+42,cy+92),'04218',font('oswald',22),(235,235,230))
a=np.radians(225); d.line([(cx-14*np.cos(a),cy+14*np.sin(a)),(cx+88*np.cos(a),cy-88*np.sin(a))],fill=(240,80,40),width=6); d.ellipse((cx-13,cy-13,cx+13,cy+13),fill=(50,50,54)); rough(512,0,256,256,.18)
# fare meter face 256x192 at 768,0
d.rectangle((768,0,1023,191),fill=(30,31,35)); d.rounded_rectangle((782,34,1010,106),8,fill=(30,4,4),outline=(80,80,84),width=3)
def seg(x,y,w,h,ch,on=(255,62,36),off=(58,12,10)):
    S={'0':'abcdef','1':'bc','2':'abged','3':'abgcd','4':'fgbc','5':'afgcd','6':'afgedc','7':'abc','8':'abcdefg','9':'abcdfg'}[ch]; t=5
    P={'a':(x+t,y,x+w-t,y+t),'g':(x+t,y+h/2-t/2,x+w-t,y+h/2+t/2),'d':(x+t,y+h-t,x+w-t,y+h),'f':(x,y+t,x+t,y+h/2-2),'b':(x+w-t,y+t,x+w,y+h/2-2),'e':(x,y+h/2+2,x+t,y+h-t),'c':(x+w-t,y+h/2+2,x+w,y+h-t)}
    for k,bx in P.items(): d.rectangle(bx,fill=on if k in S else off)
for i,ch in enumerate('02500'): seg(800+i*40,46,27,48,ch)
d.ellipse((910,90,917,97),fill=(255,62,36))
ctext((768,4,1023,32),'FARE METER',font('oswald',22),(236,200,90))
for i,(s,cc) in enumerate((('HIRE',(60,150,80)),('STOP',(180,50,40)),('EXTRA',(70,74,84)))):
    x=784+i*76; d.rounded_rectangle((x,126,x+68,166),7,fill=cc,outline=(15,15,16),width=2); ctext((x,126,x+68,166),s,font('oswald',17),(245,242,235))
rough(768,0,256,192,.35); rough(782,34,228,72,.12)
# reflective tape 512x32 at 0,336 yellow/black chevron-free blocks
for i in range(16): d.rectangle((i*32,336,i*32+31,367),fill=(196,28,24) if i%2 else (238,238,232))
rough(0,336,512,32,.25)
# side strip 512x64 at 0,376: yellow on black, no brand
BK=(17,17,19); d.rectangle((0,376,511,439),fill=BK); d.rectangle((0,379,511,382),fill=YEL); d.rectangle((0,433,511,436),fill=YEL)
for i in range(32):
    for j in range(2):
        if (i+j)%2==0 and not 11<=i<=20: d.rectangle((i*16,392+j*16,i*16+15,407+j*16),fill=YEL)
ctext((176,376,336,440),'TAXI',font('x',50),YEL); rough(0,376,512,64,.38)
# centre screen 256x112 at 512,396
d.rectangle((512,396,767,507),fill=(14,18,30)); 
for p,wd,cc in (([(512,470),(590,455),(640,420),(767,404)],9,(60,74,110)),([(560,507),(600,396)],6,(52,64,96)),([(700,507),(676,396)],6,(52,64,96)),([(600,507),(610,462),(645,432),(690,418)],5,(242,167,27))): d.line(p,fill=cc,width=wd)
d.ellipse((684,411,697,424),fill=(242,167,27)); d.rectangle((512,396,560,507),fill=(24,30,50))
for i in range(4): d.rounded_rectangle((524,404+i*26,548,424+i*26),5,fill=((60,150,90),(70,100,190),(210,120,40),(110,110,120))[i])
rough(512,396,256,112,.12)
# sticker 256x128 at 512,264
d.rounded_rectangle((512,264,767,391),4,fill=(246,240,228)); d.rectangle((512,264,767,298),fill=(43,47,119)); ctext((512,262,768,298),'FARE BY METER',font('oswald',26),(246,240,228))
for i,s in enumerate(('PERMIT  RR-0003','CITY ZONE  A','SEATS 4 + 1')): ctext((512,300+i*29,768,328+i*29),s,font('oswald',21),(28,29,43))
rough(512,264,256,128,.45)
# lens pattern 128x128 at 768,200 (amber/red prisms, neutral)
yy,xx=np.mgrid[0:128,0:128]; p=.80+.20*np.abs(np.sin(xx*np.pi/8))*np.abs(np.sin(yy*np.pi/8))
A.paste(Image.fromarray((np.dstack([p]*3)*255).astype('uint8')),(768,200)); rough(768,200,128,128,.12)
# swatches 64: matte, semi, gloss  at 904/ 200
for i,v in enumerate((.82,.55,.16)): rough(904,200+i*70,110,68,v)
# large grained plastic area 512x512 at 512,512 and matte dusty area 0,512
g=noise(512,40,200,21); m=noise(512,2,20,22)
sc=Image.new('L',(512,512),0); ds=ImageDraw.Draw(sc); r=np.random.default_rng(11)
for i in range(70):
    x,y=r.uniform(0,470),r.uniform(5,505); L=r.uniform(8,46); ds.line([(x,y),(x+L,y+r.normal(0,3))],fill=int(r.uniform(40,170)),width=1)
sc=np.asarray(sc)/255.
A.paste(Image.fromarray((np.clip(np.dstack([1-.12*m-.28*sc]*3),0,1)*255).astype('uint8')),(512,512)); R[512:,512:]=np.clip(.46+.25*(m-.5)+.18*(g-.5),.2,1)
A.paste(Image.fromarray((np.dstack([1-.18*m-.05*g]*3)*255).astype('uint8')),(0,512)); R[512:,:512]=np.clip(.80+.2*(m-.5),.4,1)
A.save(f'{D}/trim_base.png',optimize=True); save(orm(R,np.zeros((N,N))),'trim_orm')
# ---- metal/rubber grime 256
n=256; m=noise(n,3,20,31); g=noise(n,30,120,32)
save(np.dstack([1-.10*m,1-.11*m,1-.13*m]),'metal_base'); save(orm(np.clip(.27+.20*(m-.4)+.06*(g-.5),.12,1),np.full((n,n),1.)),'metal_orm')
# ---- headlamp lens 256: reflector depth, prism flutes, bulb
n=256; yy,xx=np.mgrid[0:n,0:n]; X=(xx-127.5)/127.5; Y=(yy-127.5)/127.5; r=np.hypot(X,Y)
refl=.40+.42*np.clip(r,0,1)**1.5+.22*np.exp(-((Y+.35)/.25)**2)*np.clip(1-r,0,1)-.22*np.exp(-((Y-.45)/.28)**2)
fl=.90+.10*np.cos(X*np.pi*13)*(np.abs(Y)<.72); ring=1-.55*np.exp(-((r-.30)/.022)**2)-.45*np.clip((r-.93)/.05,0,1)
bulb=np.exp(-(r/.17)**4); v=refl*fl*ring*(1-bulb)+bulb*(.98-.35*np.exp(-((r-.10)/.03)**2)); v*=1-.25*(np.abs(Y-.72)<.012)-.25*(np.abs(Y+.72)<.012)
save(np.dstack([v,v,v*1.01]),'lamp_base')
print(sorted(os.listdir(D)))
