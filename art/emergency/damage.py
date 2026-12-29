#!/usr/bin/env python3
"""Mask for DamageLook: r scratches and scuffs (cover), g their brightness (dark rubber .. bare metal), b cracked glass."""
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
K=2; N=512; n=N*K; rg=np.random.default_rng(4); L=lambda: Image.new('L',(n,n),0)
yy,xx=(np.mgrid[0:n,0:n]+.5)/n-.5; rad=np.hypot(xx,yy); fade=np.clip((.49-rad)/.17,0,1)**.8
cov,bri=L(),L(); a,b=ImageDraw.Draw(cov),ImageDraw.Draw(bri)
for i in range(120):      # the strokes run mostly one way, as when something slides along
    c=rg.normal(0,.13,2); l=.05+.34*rg.random()**2; t=rg.normal(0,.16); w=max(1,int((.5+3.2*rg.random()**4)*K)); d=np.array([np.cos(t),np.sin(t)])*l/2; m=c+np.array([-d[1],d[0]])*rg.normal(0,.25)
    P=[tuple((p+.5)*n) for p in (c-d,m,c+d)]; g=int(255*(rg.random()<.62)*(.55+.45*rg.random())); a.line(P,fill=int(130+125*rg.random()),width=w,joint='curve'); b.line(P,fill=g,width=w+2*K,joint='curve')
cov,bri=np.asarray(cov)/255.,np.asarray(bri)/255.
f=lambda s: (lambda q: q/q.std())(gaussian_filter(rg.normal(size=(n,n)),s*K,mode='wrap'))
chip=np.clip((f(2.2)*.8+f(12)*.7-1.55-rad*5.0)*2.2,0,1)*(rad<.26); scuff=np.clip(f(9)*.5+gaussian_filter(rg.normal(size=(n,n)),(1.2*K,16*K))*9+.4-rad*3.2,0,1)*.42
r=np.maximum(np.maximum(cov,chip*.95),scuff); g=np.where(chip>.25,.80,np.where(cov>.05,bri,.12)); r=r*fade
ck=L(); d=ImageDraw.Draw(ck); m=17; ang=np.sort(np.linspace(0,2*np.pi,m,endpoint=False)+rg.normal(0,.10,m)); ln=.22+.25*rg.random(m); pts=[]
for t,l in zip(ang,ln):
    q=[(0,0)]; s=0
    while s<l: s+=.03; t+=rg.normal(0,.07); q.append((q[-1][0]+.03*np.cos(t),q[-1][1]+.03*np.sin(t)))
    pts.append(q); 
    for i,(u,v) in enumerate(zip(q,q[1:])): d.line([((u[0]+.5)*n,(u[1]+.5)*n),((v[0]+.5)*n,(v[1]+.5)*n)],fill=int(255*(1-.55*i/len(q))),width=max(K,int((2.4-1.5*i/len(q))*K)))
for k in (1,2,3,4,6,8):
    for i in range(m):
        u,v=pts[i],pts[(i+1)%m]
        if k<len(u) and k<len(v) and rg.random()<.86-.06*k: d.line([((p[0]+.5)*n,(p[1]+.5)*n) for p in (u[k],v[k])],fill=int(235-14*k),width=K)
c=np.asarray(ck)/255.; c=np.maximum(c,.35*np.clip(1-rad/.07,0,1)); c=np.maximum(c,.10*np.clip(1-rad/.36,0,1))
im=(np.dstack([r,g,c*np.clip((.495-rad)/.05,0,1)]).clip(0,1)*255).astype('uint8'); o=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','game','assets','props'); os.makedirs(o,exist_ok=True)
Image.fromarray(im).resize((N,N),Image.LANCZOS).save(o+'/damage_mask.png',optimize=True)
