#!/usr/bin/env python3
"""Writes world/packs/sabarpur.tres, the first city pack. The street plan is our own invention in the
spirit of a Gujarat riverside city; it is not traced from any map."""
import os, sys, importlib.util
H = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(H, '..', '..', '..', 'world', 'packs', 'sabarpur.tres')
class V(tuple): pass
def v(x): 
    if isinstance(x, V): return f'Vector2({x[0]}, {x[1]})'
    if isinstance(x, bool): return 'true' if x else 'false'
    if isinstance(x, (int, float)): return repr(x)
    if isinstance(x, str): return x if x.startswith(('Rect2(', 'Color(', 'Packed', 'Vector')) else '"' + x.replace('"', '\\"') + '"'
    if isinstance(x, (list, tuple)): return '[' + ', '.join(v(i) for i in x) + ']'
    if isinstance(x, dict): return '{' + ', '.join(f'{v(k)}: {v(q)}' for k, q in x.items()) + '}'
    raise TypeError(x)
def P(x, z): return V((float(x), float(z)))
def cols(*h): return 'PackedColorArray(' + ', '.join(f'{int(c[i:i+2],16)/255:.3f}' if i < 7 else '1' for c in h for i in (1, 3, 5, 7)) + ')'
C = lambda lanes, w, sh, med, pav, kmh, rank, bus, poles, lamps, trees, parked: dict(lanes=lanes, lane_w=w, shoulder=sh, median=med, pavement=pav, limit_kmh=float(kmh), rank=rank, bus=bus, poles=poles, lamps=lamps, trees=trees, parked=parked)
classes = {
 'main':   C(2, 3.3, 1.9, 2.4, 3.0, 45, 4, True,  False, 'median', .55, .55),
 'cross':  C(2, 3.1, 1.2, 0.0, 2.4, 40, 3, True,  True, 'pole', .45, .30),
 'ring':   C(1, 3.5, 2.0, 0.0, 2.4, 40, 3, True,  True, 'pole', .60, .45),
 'market': C(1, 3.1, 1.0, 0.0, 1.5, 25, 2, False, True, 'wall', .10, .60),
 'lane':   C(1, 2.8, .7, 0.0, 1.0, 22, 1, False, True, 'wall', .15, .45),
 'pol':    C(1, 3.4, .5, 0.0, .8, 18, 1, False, True, 'wall', .06, .40)}
nodes = {'rc': dict(pos=P(-182, 4)), 'rp': dict(pos=P(-185, -100)), 'mn': dict(pos=P(-14, -200)), 'pn': dict(pos=P(96, -200)), 'em': dict(pos=P(206, -104)),
 'ec': dict(pos=P(205, -4)), 'er': dict(pos=P(202, 104)), 'ms': dict(pos=P(10, 200)), 'ps': dict(pos=P(-86, 200)), 'mp': dict(pos=P(-8, -97), median_open=False),
 'mc': dict(pos=P(0, 0), signal=True), 'ut': dict(pos=P(4, 62), uturn=True), 'm5': dict(pos=P(8, 114), median_open=False), 'c4': dict(pos=P(-90, 2)), 'c3': dict(pos=P(100, -4)), 'p3m': dict(pos=P(98, -104))}
roads = [
 dict(id='ring', cls='ring', name_key='PLACE_RING', path=['rc', P(-184,-50), 'rp', P(-184,-150), P(-182,-178), P(-175,-193), P(-160,-200), P(-90,-201), 'mn', P(40,-199), 'pn', P(150,-200), P(180,-200), P(196,-194), P(204,-179), P(206,-150), 'em', P(207,-55), 'ec', P(203,50), 'er', P(202,150), P(200,178), P(194,193), P(179,200), P(100,202), 'ms', P(-40,199), 'ps', P(-130,200), P(-160,200), P(-174,193), P(-181,179), P(-181,150), P(-179,90), P(-180,45), 'rc'], breakers=[60.0, 330.0, 700.0, 1040.0, 1400.0], potholes=[[130.0, -2.2, .5], [470.0, 1.6, .45], [655.0, -1.4, .55], [905.0, 2.0, .5], [1130.0, -1.8, .4], [1330.0, 1.3, .5]]),
 dict(id='main', cls='main', name_key='PLACE_MAIN', path=['mn', P(-13,-150), 'mp', P(-4,-50), 'mc', P(3,32), 'ut', P(6.5,90), 'm5', P(10.5,160), 'ms'], breakers=[150.0, 345.0], potholes=[[68.0, -5.2, .45], [252.0, 6.4, .5]]),
 dict(id='cross', cls='cross', name_key='PLACE_CROSS', path=['rc', P(-135,3), 'c4', P(-45,1), 'mc', P(50,-2), 'c3', P(150,-6), 'ec'], breakers=[60.0, 330.0], potholes=[[118.0, 2.6, .5], [235.0, -4.0, .45]]),
 dict(id='bazaar', cls='market', name_key='PLACE_BAZAAR', path=['mp', P(28,-100), P(62,-107), 'p3m', P(135,-101), P(170,-106), 'em'], breakers=[70.0, 150.0], potholes=[[44.0, 1.6, .5], [122.0, -1.5, .4], [180.0, .6, .45]]),
 dict(id='pol_west', cls='lane', name_key='PLACE_POL', path=['rp', P(-150,-103), P(-115,-96), P(-80,-98), P(-45,-103), 'mp'], breakers=[80.0], potholes=[[50.0, .8, .45], [128.0, -1.0, .4]]),
 dict(id='pol_north', cls='pol', name_key='PLACE_POL_NORTH', path=['c3', P(104,-35), P(101,-70), 'p3m', P(93,-135), P(98,-168), 'pn'], one_way=True, breakers=[50.0], potholes=[[74.0, .5, .4], [140.0, -.5, .45]]),
 dict(id='weavers', cls='lane', name_key='PLACE_WEAVERS', path=['c4', P(-86,45), P(-95,85), P(-93,120), P(-83,155), 'ps'], breakers=[100.0], potholes=[[60.0, -.9, .45], [150.0, .8, .4]]),
 dict(id='garden', cls='market', name_key='PLACE_GARDEN', path=['m5', P(45,110), P(90,114), P(140,109), 'er'], breakers=[95.0], potholes=[[52.0, -1.5, .45], [140.0, 1.4, .4]])]
texts = {'CITY_SABARPUR': ('Gandhinagar', 'ગાંધીનગર', 'गांधीनगर'), 'PLACE_RING': ('Riverside Ring', 'નદી કિનારો રિંગ', 'नदी किनारा रिंग'), 'PLACE_MAIN': ('Swagat Road', 'સ્વાગત રોડ', 'स्वागत रोड'),
 'PLACE_CROSS': ('Nadi Cross Road', 'નદી ક્રોસ રોડ', 'नदी क्रॉस रोड'), 'PLACE_BAZAAR': ('Rangilo Bazaar', 'રંગીલો બજાર', 'रंगीलो बाज़ार'), 'PLACE_POL': ('Chabutara Pol', 'ચબૂતરાની પોળ', 'चबूतरा पोल'),
 'PLACE_POL_NORTH': ('Kothi Pol', 'કોઠીની પોળ', 'कोठी पोल'), 'PLACE_WEAVERS': ('Vankar Street', 'વણકર શેરી', 'वणकर गली'), 'PLACE_GARDEN': ('Bagicha Lane', 'બગીચા લેન', 'बगीचा लेन'),
 'PLACE_TEA': ('Garam Cha Stall', 'ગરમ ચાની કિટલી', 'गरम चाय की टपरी'), 'PLACE_TEMPLE': ('Deri Chowk', 'દેરી ચોક', 'देरी चौक'), 'PLACE_BUS_STOP': ('Lal Chaklo Bus Stop', 'લાલ ચકલો બસ સ્ટોપ', 'लाल चकलो बस स्टॉप'),
 'PLACE_CIRCLE': ('Char Rasta Signal', 'ચાર રસ્તા સિગ્નલ', 'चार रास्ता सिग्नल'), 'PLACE_PROMENADE': ('River Promenade', 'રિવર પ્રોમેનેડ', 'रिवर प्रोमेनेड')}
zones = [dict(rect='Rect2(-235, -245, 60, 490)', kind='river', backdrop=0), dict(rect='Rect2(-178, -170, 166, 145)', kind='pol', backdrop=3), dict(rect='Rect2(22, -178, 170, 150)', kind='market', backdrop=4),
 dict(rect='Rect2(-26, -230, 60, 460)', kind='commercial', backdrop=5), dict(rect='Rect2(-178, -22, 390, 48)', kind='commercial', backdrop=5), dict(rect='Rect2(-130, 26, 100, 155)', kind='pol', backdrop=3), dict(rect='Rect2(-250, 212, 500, 60)', kind='suburb', backdrop=4)]
mix = {'commercial': [['shops_flats', 5], ['office', 2], ['market', 1]], 'market': [['market', 6], ['shops_flats', 2], ['pol', 1]], 'pol': [['pol', 7], ['market', 1], ['house', 1]],
 'residential': [['flats', 4], ['house', 3], ['shops_flats', 2]], 'suburb': [['flats', 5], ['house', 2], ['shops_flats', 1]], 'river': []}
lm = [dict(type='tea_stall', road='cross', at=205.0, side=-1, name_key='PLACE_TEA'), dict(type='tea_stall', road='garden', at=60.0, side=1, name_key='PLACE_TEA'), dict(type='tea_stall', road='ring', at=80.0, side=-1, name_key='PLACE_PROMENADE'),
 dict(type='bus_stop', road='main', at=165.0, side=-1, name_key='PLACE_BUS_STOP'), dict(type='bus_stop', road='main', at=238.0, side=1, name_key='PLACE_BUS_STOP'), dict(type='temple', road='bazaar', at=150.0, side=-1, name_key='PLACE_TEMPLE'), dict(type='temple', road='pol_west', at=100.0, side=1, name_key='PLACE_TEMPLE'),
 dict(type='hoarding', road='main', at=28.0, side=1, sign=0), dict(type='hoarding', road='main', at=228.0, side=-1, sign=2), dict(type='hoarding', road='cross', at=150.0, side=1, sign=5), dict(type='hoarding', road='cross', at=215.0, side=1, sign=7), dict(type='hoarding', road='main', at=330.0, side=1, sign=1), dict(type='hoarding', road='ring', at=560.0, side=1, sign=3), dict(type='hoarding', road='ring', at=905.0, side=-1, sign=4),
 dict(type='cart', road='bazaar', at=36.0, side=-1), dict(type='cart', road='bazaar', at=84.0, side=1), dict(type='cart', road='bazaar', at=176.0, side=1), dict(type='cart', road='cross', at=120.0, side=1), dict(type='cart', road='main', at=132.0, side=1), dict(type='cart', road='main', at=258.0, side=-1), dict(type='cart', road='ring', at=30.0, side=-1), dict(type='cart', road='garden', at=120.0, side=-1), dict(type='cart', road='weavers', at=30.0, side=1), dict(type='cart', road='ring', at=1240.0, side=1),
 dict(type='transformer', road='cross', at=70.0, side=1), dict(type='transformer', road='bazaar', at=112.0, side=-1), dict(type='transformer', road='weavers', at=70.0, side=1), dict(type='transformer', road='ring', at=620.0, side=-1),
 dict(type='direction', road='main', at=160.0, side=-1, board='to_river'), dict(type='direction', road='main', at=70.0, side=-1, board='to_bazaar'), dict(type='direction', road='main', at=250.0, side=1, board='uturn')]
spec = importlib.util.spec_from_file_location('ms', os.path.join(H, 'make_signs.py'))
src = open(spec.origin).read(); ns = {}; exec(src[src.index('SHOPS = ['):src.index('rs = np')], ns)
R = lambda x, y, w, h: f'Rect2({x}, {y}, {w}, {h})'
signs = [dict(slice=i // 16, rect=R(i % 2 * .5, i % 16 // 2 * .125, .5, .125), trade=s[3]) for i, s in enumerate(ns['SHOPS'])]
hoard = [dict(slice=2, rect=R(i % 2 * .5, i // 2 * .25, .5, .25)) for i in range(8)]
neon = [dict(slice=4, rect=R(i % 2 * .5, i // 2 * .125, .5, .125)) for i in range(16)]
names = ['bus_stop', 'no_parking', 'plate_a', 'plate_taxi_a', 'tea', 'dest_a', 'dest_b', 'flex_a', 'to_river', 'to_bazaar', 'uturn', 'vehicle_back', 'cement', 'flex_b', 'plate_b', 'plate_taxi_b']
boards = {n: dict(slice=3, rect=R(i % 4 * .25, i // 4 * .25, .25, .25)) for i, n in enumerate(names)}
f = lambda n, x: f'{n} = {v(x)}'
body = ['[gd_resource type="Resource" script_class="CityPack" format=3]', '', '[ext_resource type="Script" path="res://world/city_pack.gd" id="1"]', '[ext_resource type="CompressedTexture2DArray" path="res://assets/world/tex/signs_sabarpur.png" id="2"]', '', '[resource]', 'script = ExtResource("1")',
 'id = &"sabarpur"', f('display_name_key', 'CITY_SABARPUR'), f('place_texts', {k: dict(zip(('en', 'gu', 'hi'), t)) for k, t in texts.items()}), 'languages = PackedStringArray("gu", "hi", "en")',
 f('road_classes', classes), f('nodes', nodes), 'roads = Array[Dictionary](' + v(roads) + ')', 'signal_times = Vector3(11, 2.5, 2)',
 'river = {"bank": PackedVector2Array(-197, -260, -199, -100, -196, 0, -195, 100, -197, 260), "water_dir": Vector2(-1, 0), "water_y": -3.6, "far": 150.0}',
 'zones = Array[Dictionary](' + v(zones) + ')', 'default_zone = {"kind": "residential", "backdrop": 4}', f('building_mix', mix), 'landmarks = Array[Dictionary](' + v(lm) + ')',
 'wall_tints = ' + cols('#e2d5b4', '#d9c39a', '#e6dfcf', '#c9d0c0', '#dcb89a', '#cfd6d8', '#e3c98c', '#d8a98c', '#bfcdb0', '#e8e2d6', '#d6bfa8', '#b9c7cc'),
 'trim_tints = ' + cols('#8c4a32', '#3f6f73', '#6e7f4a', '#a3692e', '#5a5f7d', '#7c3b46'), 'dust = Color(0.69, 0.59, 0.45, 1)', 'sign_sheet = ExtResource("2")',
 'shop_signs = Array[Dictionary](' + v(signs) + ')', 'hoardings = Array[Dictionary](' + v(hoard) + ')', f('boards', boards), 'neon_signs = Array[Dictionary](' + v(neon) + ')',
 'traffic_by_hour = PackedFloat32Array(0.15, 0.1, 0.08, 0.08, 0.12, 0.25, 0.45, 0.7, 0.95, 1.0, 0.95, 0.85, 0.8, 0.7, 0.65, 0.7, 0.8, 0.95, 1.0, 1.0, 0.9, 0.7, 0.45, 0.25)', 'max_traffic = 22',
 'traffic_mix = {"car": 1.0, "auto": 1.1, "bike": 1.7, "scooter": 1.2, "bus": 0.22, "tempo": 0.35}', 'cows = 2', 'spawn = {"road": "main", "at": 262.0, "dir": -1}', 'start_hour = 9.0', '']
open(OUT, 'w').write('\n'.join(body)); print('wrote', os.path.normpath(OUT))
