"""The twelve people: body, face, skin, hair and clothes. Numbers are blend weights for MPFB shape targets.
tone is the wanted sRGB colour of lit facial skin. Everything a person wears is listed in `wear`."""

RACE = dict(african=0.16, asian=0.22, caucasian=0.62)


def p(id, sex, age, h, tone, skin, brow, hair, wear, face=None, build=(0.5, 0.5), race=None, **k):
    return dict(id=id, sex=sex, age=age, height=h, tone=tone, skin=skin, brow=brow, hair=hair, wear=wear,
                face=face or {}, muscle=build[0], weight=build[1], race=race or RACE, **k)


# hair: (style, colour name, options)   wear: list of (garment, options)
PEOPLE = [
    p("m1_driver", "m", 42, 1.70, (150, 103, 72), "middleage_asian_male", "eyebrow001", ("short04", "black", {}),
      [("shirt", dict(fabric="khaki", sleeve=0.50, collar=True, pockets=2, zone="A")), ("trousers", dict(fabric="khaki_dark", zone="B")), ("shoes04", {})],
      {"nose/nose-scale-horiz-incr": .35, "nose/nose-hump-incr": .35, "chin/chin-width-incr": .3, "head/head-square": .35, "mouth/mouth-scale-horiz-incr": .25, "cheek/cheek-volume-incr": .2},
      (0.5, 0.62), moustache="chevron", stubble=.45),
    p("m2_office", "m", 31, 1.76, (176, 126, 90), "toigo_light_skin_male_bronze", "eyebrow010", ("short02", "black", {}),
      [("shirt", dict(fabric="sky_stripe", sleeve=1.0, collar=True, pockets=1, tuck=True, zone="A")), ("trousers", dict(fabric="charcoal", belt=True, zone="B")), ("shoes03", {})],
      {"head/head-oval": .45, "nose/nose-scale-vert-incr": .25, "chin/chin-height-incr": .2, "eyes/eye-scale-incr": .15}, (0.52, 0.47), stubble=.35),
    p("m3_elder", "m", 68, 1.66, (138, 94, 66), "onlytheghosts_old_eurasian_male", "eyebrow007", ("short04", "white", {}),
      [("kurta", dict(fabric="cream_plain", sleeve=1.0, length=.62, zone="A")), ("pyjama", dict(fabric="white", zone="B")), ("sandals", dict(leather="brown"))],
      {"head/head-rectangular": .35, "nose/nose-hump-incr": .5, "nose/nose-scale-vert-incr": .3, "ears/ear-scale-incr": .45, "cheek/cheek-volume-decr": .45, "chin/chin-width-decr": .2},
      (0.4, 0.42), moustache="walrus", grey=True, stubble=.10),
    p("m4_student", "m", 22, 1.74, (128, 84, 57), "toigo_light_skin_male_bronze", "eyebrow009", ("short01", "black", {}),
      [("tee", dict(fabric="teal_tee", sleeve=0.36, zone="A")), ("jeans", dict(fabric="denim", zone="B")), ("shoes05", {})],
      {"head/head-triangular": .3, "nose/nose-scale-horiz-incr": .45, "mouth/mouth-upperlip-volume-incr": .35, "mouth/mouth-lowerlip-volume-incr": .35, "forehead/forehead-scale-vert-incr": .2},
      (0.5, 0.36), race=dict(african=.28, asian=.22, caucasian=.50), stubble=.2),
    p("m5_shopkeeper", "m", 48, 1.68, (186, 136, 100), "middleage_asian_male", "eyebrow004", ("short02", "salt", {}),
      [("shirt", dict(fabric="maroon_check", sleeve=0.50, collar=True, pockets=1, zone="A")), ("trousers", dict(fabric="taupe", zone="B")), ("sandals", dict(leather="black"))],
      {"head/head-round": .55, "head/head-fat-incr": .45, "neck/neck-double-incr": .5, "nose/nose-volume-incr": .3, "eyes/eye-bag-incr": .4}, (0.42, 0.82), stubble=.4),
    p("m6_bearded", "m", 35, 1.79, (112, 74, 50), "middleage_asian_male", "eyebrow002", ("short04", "black", {}),
      [("kurta", dict(fabric="indigo_block", sleeve=0.78, length=.40, zone="A")), ("jeans", dict(fabric="denim_dark", zone="B")), ("shoes01", {})],
      {"head/head-diamond": .3, "nose/nose-curve-convex": .35, "nose/nose-scale-vert-incr": .2, "eyes/eye-push2-in": .2, "cheek/cheek-bones-incr": .4}, (0.62, 0.52),
      race=dict(african=.22, asian=.15, caucasian=.63), beard=True),
    p("w1_saree", "f", 44, 1.56, (152, 104, 73), "onlytheghosts_middle_aged_eurasian_female", "eyebrow005", ("bun", "black", {}),
      [("blouse", dict(fabric="blouse_gold", zone="B")), ("saree", dict(fabric="saree_green", zone="A")), ("sandals", dict(leather="tan"))],
      {"head/head-round": .35, "nose/nose-scale-horiz-incr": .2, "cheek/cheek-volume-incr": .3, "mouth/mouth-lowerlip-volume-incr": .2}, (0.4, 0.62), bindi=(120, 14, 24)),
    p("w2_salwar", "f", 27, 1.61, (168, 117, 82), "cutoff3d_indian_female_skin", "eyebrow006", ("plait", "black", {}),
      [("kameez", dict(fabric="rose_print", sleeve=0.55, length=.66, zone="A")), ("salwar", dict(fabric="white", zone="B")), ("dupatta", dict(fabric="dupatta_teal", zone="B")), ("sandals", dict(leather="tan"))],
      {"head/head-oval": .5, "eyes/eye-scale-incr": .3, "nose/nose-scale-vert-incr": .15, "mouth/mouth-upperlip-volume-incr": .2}, (0.45, 0.45)),
    p("w3_kurti", "f", 23, 1.65, (124, 82, 57), "cutoff3d_indian_female_skin", "eyebrow008", ("ponytail", "black", {}),
      [("kurti", dict(fabric="mustard_block", sleeve=0.80, length=.52, zone="A")), ("leggings", dict(fabric="navy", zone="B")), ("toigo_ballet_flats", {})],
      {"head/head-triangular": .35, "nose/nose-scale-horiz-incr": .35, "mouth/mouth-upperlip-volume-incr": .35, "mouth/mouth-lowerlip-volume-incr": .4, "cheek/cheek-bones-incr": .3},
      (0.48, 0.40), race=dict(african=.28, asian=.24, caucasian=.48)),
    p("w4_office", "f", 34, 1.67, (180, 129, 93), "onlytheghosts_young_eurasian_female", "eyebrow011", ("bob02", "darkbrown", {}),
      [("shirt", dict(fabric="ivory", sleeve=0.80, collar=True, pockets=0, tuck=True, zone="A")), ("trousers", dict(fabric="black", zone="B")), ("toigo_flats", {})],
      {"head/head-rectangular": .25, "nose/nose-scale-depth-incr": .25, "nose/nose-hump-incr": .2, "chin/chin-height-incr": .2}, (0.5, 0.47)),
    p("w5_elder", "f", 66, 1.52, (134, 91, 64), "onlytheghosts_old_eurasian_female", "eyebrow003", ("bun", "grey", {}),
      [("blouse", dict(fabric="white", zone="B")), ("saree", dict(fabric="saree_cream", zone="A")), ("sandals", dict(leather="black"))],
      {"head/head-square": .2, "nose/nose-volume-incr": .3, "nose/nose-hump-incr": .3, "ears/ear-scale-incr": .3, "neck/neck-double-incr": .25}, (0.35, 0.58), grey=True),
    p("w6_tee", "f", 20, 1.59, (158, 110, 78), "onlytheghosts_young_eurasian_female", "eyebrow012", ("long01", "black", {}),
      [("tee", dict(fabric="coral_tee", sleeve=0.36, zone="A")), ("jeans", dict(fabric="denim", zone="B")), ("shoes05", {})],
      {"head/head-round": .3, "eyes/eye-scale-incr": .2, "nose/nose-scale-vert-decr": .2, "nose/nose-scale-horiz-incr": .2, "cheek/cheek-volume-incr": .25}, (0.45, 0.42),
      race=dict(african=.12, asian=.42, caucasian=.46)),
    ## On duty: police and ambulance crew. Kept last, so that everybody else keeps their number. No real badge or sign.
    p("m7_police", "m", 38, 1.77, (146, 99, 69), "middleage_asian_male", "eyebrow001", ("short04", "black", {}),
      [("shirt", dict(fabric="police_khaki", sleeve=0.50, collar=True, pockets=2, tuck=True, zone="A", duty="police")), ("trousers", dict(fabric="police_dark", zone="B")), ("belt", dict(fabric="police_dark")), ("shoes04", {}), ("topi", dict(fabric="police_dark"))],
      {"head/head-rectangular": .3, "nose/nose-scale-horiz-incr": .25, "chin/chin-width-incr": .35, "cheek/cheek-bones-incr": .2, "eyes/eye-push2-in": .15}, (0.6, 0.6), moustache="chevron", stubble=.3, duty="police"),
    p("w7_police", "f", 32, 1.66, (158, 110, 78), "cutoff3d_indian_female_skin", "eyebrow006", ("bun", "black", {}),
      [("shirt", dict(fabric="police_khaki", sleeve=0.50, collar=True, pockets=2, tuck=True, zone="A", duty="police")), ("trousers", dict(fabric="police_dark", zone="B")), ("belt", dict(fabric="police_dark")), ("shoes04", {}), ("topi", dict(fabric="police_dark"))],
      {"head/head-oval": .3, "nose/nose-scale-vert-incr": .2, "chin/chin-height-incr": .15, "eyes/eye-scale-incr": .15}, (0.55, 0.48), duty="police"),
    p("m8_medic", "m", 29, 1.73, (168, 119, 84), "toigo_light_skin_male_bronze", "eyebrow009", ("short02", "black", {}),
      [("shirt", dict(fabric="medic_blue", sleeve=0.50, collar=True, pockets=0, zone="A", duty="medic")), ("trousers", dict(fabric="medic_navy", zone="B")), ("shoes05", {})],
      {"head/head-oval": .3, "nose/nose-scale-horiz-incr": .3, "mouth/mouth-scale-horiz-incr": .15, "cheek/cheek-volume-incr": .1}, (0.52, 0.46), stubble=.3, duty="medic"),
    p("w8_medic", "f", 27, 1.62, (136, 92, 64), "onlytheghosts_young_eurasian_female", "eyebrow008", ("ponytail", "black", {}),
      [("shirt", dict(fabric="medic_blue", sleeve=0.50, collar=True, pockets=0, zone="A", duty="medic")), ("trousers", dict(fabric="medic_navy", zone="B")), ("shoes05", {})],
      {"head/head-round": .2, "nose/nose-scale-horiz-incr": .25, "eyes/eye-scale-incr": .2, "cheek/cheek-volume-incr": .15}, (0.5, 0.46), duty="medic"),
]
BY_ID = {q["id"]: q for q in PEOPLE}


def rgb(*h): return [[int(q[i:i + 2], 16) / 255 for i in (0, 2, 4)] for q in h]


## Colour pairs (upper zone, lower zone) that suit each person; the first is the normal one. Printed and checked cloth ignores tints.
LOOKS = dict(m1_driver=[("ffffff", "ffffff"), ("d8d4cc", "b8b4b0")], m2_office=[("ffffff", "6a6c78"), ("ffffff", "8a7a68")], m3_elder=[("ffffff", "ffffff"), ("c8d4e0", "ffffff"), ("e8c8a0", "ffffff")],
             m4_student=[("2f7f86", "ffffff"), ("b8402e", "ffffff"), ("e8e4da", "ffffff"), ("3a3f58", "ffffff")], m5_shopkeeper=[("ffffff", "b0a08c"), ("ffffff", "6a6460")], m6_bearded=[("ffffff", "ffffff")],
             w1_saree=[("ffffff", "8c1f34"), ("ffffff", "b8862c")], w2_salwar=[("ffffff", "f2e6dc"), ("ffffff", "2f8a90")], w3_kurti=[("ffffff", "8a8eb0"), ("ffffff", "a83a44")],
             w4_office=[("ffffff", "70707c"), ("b8cce0", "70707c"), ("e0b8b4", "565660")], w5_elder=[("ffffff", "a8442f"), ("ffffff", "ffffff")], w6_tee=[("e0604c", "ffffff"), ("f0d060", "ffffff"), ("7a5aa0", "ffffff")])
for q in PEOPLE: q["looks"] = [rgb(*k) for k in LOOKS.get(q["id"], [("ffffff", "ffffff")])]
