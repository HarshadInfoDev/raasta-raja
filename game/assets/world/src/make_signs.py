#!/usr/bin/env python3
"""Bakes the sign sheet of a city pack: 4 slices of 1024 px stacked. All names are invented.
Slices 0-1: 32 shop signs of 512x128. Slice 2: 8 hoardings of 512x256. Slice 3: 16 small boards of 256x256."""
import os, io, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, features
from fontTools.ttLib import TTFont
assert features.check('raqm'), 'needs raqm for Gujarati and Hindi shaping'
HERE = os.path.dirname(os.path.abspath(__file__)); F = os.path.join(HERE, '..', 'fonts')
_c = {}
def font(lang, size, w=700):
    n = {'gu': 'noto-sans-gujarati-gujarati', 'hi': 'noto-sans-devanagari-devanagari', 'en': 'noto-sans-latin'}[lang]
    if (n, w) not in _c:
        t = TTFont(os.path.join(F, f'{n}-{w}-normal.woff2')); t.flavor = None; b = io.BytesIO(); t.save(b); _c[n, w] = b.getvalue()
    return ImageFont.truetype(io.BytesIO(_c[n, w]), size, layout_engine=ImageFont.Layout.RAQM)
def text(d, box, s, lang, fill, w=700, stroke=None, align='c'):
    x0, y0, x1, y1 = box; size = int((y1 - y0) * 1.25)
    while size > 6:
        f = font(lang, size, w); b = d.textbbox((0, 0), s, font=f)
        if b[2]-b[0] <= x1-x0 and b[3]-b[1] <= y1-y0: break
        size -= 2
    x = x0 + (x1-x0-(b[2]-b[0]))/2 if align == 'c' else x0
    d.text((x - b[0], y0 + (y1-y0-(b[3]-b[1]))/2 - b[1]), s, font=f, fill=fill, stroke_width=3 if stroke else 0, stroke_fill=stroke)
SHOPS = [  # main text, language, english line, trade, background, main colour, second colour
 ('ઝુમઝુમ કિરાણા સ્ટોર','gu','ZUMZUM KIRANA STORE','grocery','#b3261e','#ffe14d','#ffffff'),
 ('ફુદીનો ચા ઘર','gu','FUDINO CHA GHAR','grocery','#1d5c3a','#fff3c9','#ffd23f'),
 ('ફરફર ફરસાણ','gu','FARFAR FARSAN & SWEETS','grocery','#f0b429','#8a1414','#2b1a10'),
 ('रंगझरी साड़ी सेंटर','hi','RANGJHARI SAREES','cloth','#6b1245','#ffd98a','#ffffff'),
 ('મલકાટ મેડિકલ','gu','MALKAT MEDICAL STORE','medical','#f3f5f2','#0f7a3d','#c22a2a'),
 ('चकमक मोबाइल','hi','CHAKMAK MOBILE POINT','medical','#11316b','#ffffff','#ffcf33'),
 ('લાડવા લોજ','gu','LADVA LODGE - PURE VEG','grocery','#e8e0cc','#b01e1e','#1d5c3a'),
 ('ટકાટક ટેલર્સ','gu','TAKATAK TAILORS','cloth','#20242c','#f4f0e0','#e8a13a'),
 ('पंखेरू पंक्चर','hi','PANKHERU TYRE WORKS','medical','#d9c21f','#1a1a1a','#a31616'),
 ('ઘૂઘરી વાસણ ભંડાર','gu','GHUGHRI VASAN BHANDAR','grocery','#234f8f','#ffffff','#ffe27a'),
 ('પાટિયું હાર્ડવેર','gu','PATIYU HARDWARE & PAINTS','medical','#e36a1c','#ffffff','#2a1606'),
 ('झिलमिल ज्वेलर्स','hi','JHILMIL JEWELLERS','cloth','#3a0d18','#f5cf6b','#f5e6c0'),
 ('શીતલહેર આઇસક્રીમ','gu','SHEETLEHER ICE CREAM','medical','#e9f3f6','#c2185b','#1565a0'),
 ('કાગળિયો કોપી સેન્ટર','gu','KAGALIYO COPY CENTRE','medical','#f7e04a','#1b2c7a','#b3261e'),
 ('ખીચડી ખજાનો','gu','KHICHDI KHAJANO','grocery','#7a2a12','#ffe9b0','#ffffff'),
 ('પતંગિયું પુસ્તક ભંડાર','gu','PATANGIYU BOOKS','medical','#efeadb','#23407a','#a33a1a'),
 ('गुनगुन हेयर सैलून','hi','GUNGUN HAIR SALON','medical','#8f1d6a','#ffffff','#ffe14d'),
 ('ઉજાસિયું ઇલેક્ટ્રિક','gu','UJASIYU ELECTRICALS','medical','#fbfbf5','#d02c1f','#243a8a'),
 ('ભૂંગળી નાસ્તા હાઉસ','gu','BHUNGLI NASTA HOUSE','grocery','#c43a1a','#fff6d5','#ffd23f'),
 ('ડગલી રેડીમેડ','gu','DAGLI READYMADE','cloth','#0f5f63','#ffffff','#ffd98a'),
 ('मिर्चीलाल मसाला','hi','MIRCHILAL MASALA','grocery','#e9c22b','#a31616','#1d5c3a'),
 ('ચપ્પલિયો ફૂટવેર','gu','CHAPPALIYO FOOTWEAR','cloth','#2d2f6e','#ffd23f','#ffffff'),
 ('ઝગમગ ક્લાસીસ','gu','ZAGMAG CLASSES - STD 8 TO 12','medical','#ffffff','#1d2f7a','#d02c1f'),
 ('ટોપલી શાકભાજી','gu','TOPLI VEGETABLES','grocery','#2f7a35','#ffffff','#ffe14d'),
 ('CHAKLI CORNER','en','ચકલી કોર્નર','grocery','#a81c1c','#ffffff','#ffe14d'),
 ('DORI & BUTTON','en','દોરી બટન હાઉસ','cloth','#33454f','#f7efe0','#ffc04d'),
 ('PANKHO COOLERS','en','पंखो कूलर','medical','#0e4d92','#ffffff','#9fe0ff'),
 ('KHATLA MART','en','ખાટલા માર્ટ','cloth','#5a3216','#ffe9b0','#ffffff'),
 ('BATUK TOYS','en','બટુક ટોય્ઝ','grocery','#f6c21c','#b3261e','#1d3f8f'),
 ('OTLO CAFE','en','ઓટલો કાફે','grocery','#1d1d1f','#f2a71b','#f6f0e4'),
 ('SUIDHAGA BOUTIQUE','en','सुईधागा बुटीक','cloth','#e6d3d8','#7a1245','#4a3a3a'),
 ('TAPAL TRAVELS','en','ટપાલ ટ્રાવેલ્સ','medical','#f4f4ee','#0f5f63','#d9541e')]
HOARD = [
 ('રીમઝીમ ચા','gu','દરેક ઘૂંટડે વરસાદ','gu','RIMZIM TEA','#8f1d14','#ffe7a0','#1f6b3a'),
 ('ફરરર પંખા','gu','ઉનાળાની શાંતિ','gu','FARRR FANS','#0d4f8c','#ffffff','#7fc7e8'),
 ('ધમાલ નવરાત્રી','gu','નવ રાત એક તાલ','gu','DHAMAL GARBA NIGHTS','#5b1a6e','#ffd23f','#e0447a'),
 ('ઓટલો હાઇટ્સ','gu','2 & 3 BHK   READY SOON','en','OTLO HEIGHTS','#e9efe6','#1d4f3a','#7fb3d9'),
 ('सूरजमणि तेल','hi','हर घर का स्वाद','hi','SURAJMANI GROUNDNUT OIL','#f2b21d','#8a1414','#ffe98a'),
 ('टिकटिक बिस्कुट','hi','चाय का पक्का दोस्त','hi','TIKTIK BISCUITS','#c8401c','#fff3c9','#e8c78a'),
 ('કેસરિયો સાબુ','gu','ઘસો ને ચમકો','gu','KESARIYO SOAP','#f4e9d8','#c2570f','#f0a040'),
 ('SAPTARANG PAINTS','en','દીવાલ બોલશે','gu','SAPTARANG','#f7f4ee','#2b2f77','#d9417a')]
rs = np.random.default_rng(5)
def weather(im, amt):
    a = np.asarray(im, float) / 255; h, w = a.shape[:2]
    n = np.asarray(Image.fromarray((rs.random((h//32+2, w//16+2)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255
    g = rs.random((h, w)); n = np.clip((n - .45) * 2, 0, 1)
    d = np.array([.50, .43, .34]); y = np.linspace(0, 1, h)[:, None]
    t = np.clip(n * amt + (y ** 6) * .35 + (g - .5) * .05, 0, .8)[..., None]
    return Image.fromarray(((a * .93 + .02) * (1 - t) + d * t).clip(0, 1).__mul__(255).astype(np.uint8))
sheet = Image.new('RGB', (1024, 5120))
for i, (m, lg, en, trade, bg, c1, c2) in enumerate(SHOPS):
    im = Image.new('RGB', (512, 128), bg); d = ImageDraw.Draw(im); b = np.array(Image.new('RGB', (1, 1), bg).getpixel((0, 0)))
    for y in range(128): d.line([0, y, 512, y], fill=tuple((b * (1.06 - .22 * y / 128)).clip(0, 255).astype(int)))
    st = i % 4; l2 = 'en' if en.isascii() else ('hi' if any('\u0900' <= ch <= '\u097f' for ch in en) else 'gu')
    if st == 0: d.rectangle([0, 92, 512, 128], fill=c2); text(d, (20, 8, 492, 86), m, lg, c1, 900); text(d, (24, 97, 488, 122), en, l2, bg)
    elif st == 1: d.rectangle([4, 4, 507, 123], outline=c2, width=4); text(d, (22, 12, 490, 82), m, lg, c1, 900); text(d, (24, 90, 488, 115), en, l2, c2)
    elif st == 2:
        d.ellipse([12, 18, 104, 110], fill=c2); d.ellipse([22, 28, 94, 100], fill=bg); text(d, (32, 40, 84, 88), m.split()[0][:1] if lg == 'en' else 'ૐ' if False else en[:1] if en.isascii() else m[:1], 'en', c1, 900)
        text(d, (118, 10, 500, 84), m, lg, c1, 900); text(d, (118, 90, 500, 116), en, l2, c2)
    else: text(d, (14, 8, 498, 88), m, lg, c1, 900, stroke=None); d.line([14, 92, 498, 92], fill=c2, width=3); text(d, (14, 98, 498, 121), en, l2, c2)
    d.rectangle([0, 0, 511, 127], outline='#4a443c', width=2)
    sheet.paste(weather(im, .17), ((i % 2) * 512, i // 2 * 128))
def art(d, k, w, h, c):
    cx, cy = w * .80, h * .52
    if k == 0: d.polygon([(cx-55, cy-10), (cx+45, cy-10), (cx+30, cy+70), (cx-40, cy+70)], fill='#f6efe0'); d.arc([cx+20, cy, cx+75, cy+50], -90, 100, fill='#f6efe0', width=10); d.ellipse([cx-55, cy-24, cx+45, cy+6], fill='#7a3a12'); [d.arc([cx-45+q*28, cy-85, cx-15+q*28, cy-28], 90, 270, fill='#ffe7a0', width=5) for q in range(3)]
    elif k == 1:
        for q in range(4): d.pieslice([cx-85, cy-85, cx+85, cy+85], q*90+10, q*90+58, fill='#e8f3f8')
        d.ellipse([cx-20, cy-20, cx+20, cy+20], fill='#f2a71b')
    elif k == 2:
        for q in range(9): a = q*np.pi*2/9; d.line([cx, cy, cx+np.cos(a)*88, cy+np.sin(a)*88], fill='#f2a71b', width=7); d.ellipse([cx+np.cos(a)*88-13, cy+np.sin(a)*88-13, cx+np.cos(a)*88+13, cy+np.sin(a)*88+13], fill=['#ffd23f','#ff6f91','#7fe0c8'][q % 3])
        d.ellipse([cx-34, cy-34, cx+34, cy+34], fill='#fff3c9')
    elif k == 3:
        for q, hh in enumerate((130, 175, 150)):
            x = cx-90+q*62; d.rectangle([x, h-20-hh, x+54, h-20], fill=['#d9b98a','#c98f5f','#e8dcc4'][q])
            for r_ in range(int(hh/22)): [d.rectangle([x+6+s*16, h-14-hh+r_*22, x+16+s*16, h-2-hh+r_*22], fill='#3f5b6b') for s in range(3)]
        d.rectangle([0, h-20, w, h], fill='#5f8a4a')
    elif k == 4: d.rounded_rectangle([cx-42, cy-50, cx+42, cy+95], 12, fill='#ffe98a'); d.rectangle([cx-16, cy-82, cx+16, cy-50], fill='#8a1414'); d.ellipse([cx-32, cy-15, cx+32, cy+49], fill='#d9541e'); d.ellipse([cx-15, cy+2, cx+15, cy+32], fill='#f7d046')
    elif k == 5: [ (d.ellipse([cx-70+q*28, cy-40+q*14, cx+10+q*28, cy+40+q*14], fill='#d59a4a', outline='#8a5520', width=5), [d.ellipse([cx-46+q*28+x*17, cy-14+q*14+y*17, cx-40+q*28+x*17, cy-8+q*14+y*17], fill='#8a5520') for x in range(3) for y in range(3)]) for q in range(3)]
    elif k == 6: d.rounded_rectangle([cx-80, cy-40, cx+70, cy+50], 40, fill='#e8842a'); d.rounded_rectangle([cx-60, cy-24, cx+50, cy+34], 28, outline='#ffd9a0', width=6); [d.ellipse([cx-95+q*33, cy-80+(q%3)*14, cx-70+q*33, cy-55+(q%3)*14], outline='#ffffff', width=4) for q in range(6)]
    else: [d.pieslice([cx-110, cy-85, cx+90, cy+115], 180+q*25.7, 180+(q+1)*25.7, fill=['#7b2f8f','#3448a8','#2b86c8','#2f9a50','#f0d02c','#ee8a22','#d4322a'][q]) for q in range(7)]; d.ellipse([cx-60, cy-35, cx+40, cy+65], fill='#f7f4ee')
for i, (m, lg, s, l2, en, bg, c1, c3) in enumerate(HOARD):
    im = Image.new('RGB', (512, 256), bg); d = ImageDraw.Draw(im); d.polygon([(512, 0), (512, 256), (270, 256), (350, 0)], fill=c3); art(d, i, 512, 256, c1)
    text(d, (18, 30, 320, 120), m, lg, c1, 900); text(d, (18, 136, 300, 178), s, l2, c1); d.rectangle([18, 194, 262, 238], fill=c1); text(d, (28, 200, 252, 232), en, 'en', bg, 900)
    d.rectangle([0, 0, 511, 255], outline='#3a342c', width=3); sheet.paste(weather(im, .15), ((i % 2) * 512, 2048 + i // 2 * 256))
def small(i, fn):
    im = Image.new('RGB', (256, 256), '#d8d2c4'); fn(ImageDraw.Draw(im)); sheet.paste(weather(im, .15), (i % 4 * 256, 3072 + i // 4 * 256))
def stop(d): d.rectangle([0, 0, 256, 256], fill='#1c4e8c'); text(d, (14, 20, 242, 100), 'બસ સ્ટોપ', 'gu', '#ffffff', 900); text(d, (14, 116, 242, 160), 'BUS STOP', 'en', '#ffd23f'); text(d, (14, 184, 242, 236), '7  12  21  34', 'en', '#ffffff')
def nopark(d): d.rectangle([0, 0, 256, 256], fill='#ebe8e0'); d.ellipse([18, 18, 238, 238], fill='#c8201c'); d.ellipse([48, 48, 208, 208], fill='#1f4fa0'); d.line([62, 62, 194, 194], fill='#c8201c', width=26)
def plate(t, bg='#f3f1ea', fg='#151515'):
    def f(d): d.rectangle([0, 0, 256, 256], fill=bg); text(d, (14, 14, 242, 118), t.split('|')[0], 'en', fg, 900); text(d, (14, 134, 242, 240), t.split('|')[1], 'en', fg, 900)
    return f
def tea(d): d.rectangle([0, 0, 256, 256], fill='#e2b01f'); text(d, (12, 16, 244, 116), 'ગરમ ચા', 'gu', '#8a1414', 900); text(d, (12, 128, 244, 180), 'भजिया पोहा', 'hi', '#1d3f2a'); text(d, (12, 196, 244, 240), 'કિટલી', 'gu', '#8a1414')
def dest(t):
    def f(d): d.rectangle([0, 0, 256, 256], fill='#14130f'); text(d, (8, 10, 248, 120), t, 'gu', '#ffb52e', 900); text(d, (8, 136, 248, 246), '21', 'en', '#ffb52e', 900)
    return f
def flex(t, l, bg, fg):
    def f(d): d.rectangle([0, 0, 256, 256], fill=bg); d.ellipse([70, 14, 186, 130], fill=fg); text(d, (10, 140, 246, 200), t, l, fg, 900); text(d, (20, 212, 236, 244), 'WELCOME', 'en', fg)
    return f
def arrowsign(d): d.rectangle([0, 0, 256, 256], fill='#14633a'); d.rectangle([6, 6, 249, 249], outline='#ffffff', width=5); text(d, (16, 18, 240, 88), 'નદી કિનારો', 'gu', '#ffffff'); text(d, (16, 100, 240, 142), 'RIVERSIDE', 'en', '#ffffff'); d.polygon([(40, 196), (90, 160), (90, 182), (214, 182), (214, 210), (90, 210), (90, 232)], fill='#ffffff')
def arrowsign2(d): d.rectangle([0, 0, 256, 256], fill='#14633a'); d.rectangle([6, 6, 249, 249], outline='#ffffff', width=5); text(d, (16, 18, 240, 88), 'જૂનું બજાર', 'gu', '#ffffff'); text(d, (16, 100, 240, 142), 'OLD MARKET', 'en', '#ffffff'); d.polygon([(216, 196), (166, 160), (166, 182), (42, 182), (42, 210), (166, 210), (166, 232)], fill='#ffffff')
def uturn(d): d.rectangle([0, 0, 256, 256], fill='#1f4fa0'); d.arc([70, 50, 186, 166], 180, 360, fill='#ffffff', width=22); d.rectangle([164, 106, 186, 220], fill='#ffffff'); d.rectangle([70, 106, 92, 170], fill='#ffffff'); d.polygon([(46, 164), (116, 164), (81, 214)], fill='#ffffff')
def back(d): d.rectangle([0, 0, 256, 256], fill='#1d5c3a'); text(d, (10, 20, 246, 110), 'માનો આશીર્વાદ', 'gu', '#ffe14d', 900); text(d, (10, 140, 246, 220), 'HORN OK', 'en', '#ffffff', 900)
def cement(d): d.rectangle([0, 0, 256, 256], fill='#e9e3d2'); text(d, (8, 30, 248, 130), 'ખડકાળ સિમેન્ટ', 'gu', '#b3261e', 900); text(d, (8, 150, 248, 215), 'KHADKAL', 'en', '#1d3f8f', 900)
for i, f in enumerate([stop, nopark, plate('RR 00|1407'), plate('RR 00|7261', '#f2c21a'), tea, dest('લાલ ચકલો'), dest('નદી પાર'), flex('સ્વાગત', 'gu', '#e2571e', '#fff3c9'),
                       arrowsign, arrowsign2, uturn, back, cement, flex('शुभ लाभ', 'hi', '#8f1d6a', '#ffd23f'), plate('RR 00|3388'), plate('RR 00|0952', '#f2c21a')]): small(i, f)
# slice 4: tube-light signs on dark boards, 2 x 8 of 512x128
NEON = [('ખાઉ ગલી','gu','#ff5a3c','#ffd23f'),('ઝગારો','gu','#38e0ff','#ff4fa3'),('चटपटा','hi','#ffd23f','#ff5a3c'),('OPEN LATE','en','#ff3f6e','#38e0ff'),('ફાલૂદા','gu','#ff6fd0','#7dffb0'),('चाय-शाय'.replace('-',' '),'hi','#ff9a2e','#ffe27a'),
 ('GOLA ZONE','en','#5affc8','#ff4fa3'),('રાત રાણી','gu','#b98cff','#ffd23f'),('PAAN CORNER'.replace('AA','A'),'en','#54ff7a','#ff5a3c'),('મોજ પડી','gu','#ffcf4a','#ff3f6e'),('ठंडा ठंडा','hi','#4fb8ff','#ffffff'),('DHOSA ADDA','en','#ff8a3c','#7dffb0'),
 ('સોડા શોપ','gu','#5ad1ff','#ffd23f'),('जलेबी','hi','#ffb02e','#ff5a8a'),('MUSIC KOTHI','en','#d07bff','#5affc8'),('ગરમા ગરમ','gu','#ff4a34','#ffe27a')]
for i, (m, lg, c1, c2) in enumerate(NEON):
    im = Image.new('RGB', (512, 128), '#08070a'); d = ImageDraw.Draw(im)
    d.rounded_rectangle([12, 12, 499, 115], 26, outline=c2, width=5); text(d, (44, 26, 468, 102), m, lg, c1, 700)
    core = np.asarray(im, float); soft = np.asarray(im.filter(ImageFilter.GaussianBlur(9)), float); soft2 = np.asarray(im.filter(ImageFilter.GaussianBlur(3)), float)
    hot = np.asarray(im.filter(ImageFilter.MinFilter(5)), float).max(2, keepdims=True) * .30
    sheet.paste(Image.fromarray((core * .8 + soft * .55 + soft2 * .35 + hot).clip(0, 255).astype(np.uint8)), (i % 2 * 512, 4096 + i // 2 * 128))
sheet.save(os.path.join(HERE, '..', 'tex', 'signs_sabarpur.png'), optimize=True)
