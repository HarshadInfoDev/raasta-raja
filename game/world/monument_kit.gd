class_name MonumentKit
extends RefCounted
## Public buildings and sights of our own design, inspired by the kind of place, never a copy of the real one.
## Every maker returns a Sight whose front looks along +Z and stands on z = 0, x centred.

class Sight:
	var full := MeshBuf.new()        ## near
	var plain := MeshBuf.new()       ## in the haze and for the mirror
	var size := Vector3.ZERO         ## of the lot
	var blocks: Array = []           ## [centre, size]
	var sign_at := Vector3.ZERO      ## middle of the name board, zero for none
	var sign_ink := Color.WHITE
	var sign_px := 0.0095
	var two_lines := false
	var lamps: Array = []            ## [position, colour, strength]

const CREAM := Color(0.93, 0.86, 0.70)
const SAND := Color(1.0, 0.90, 0.74)
const TRIM := Color(1.05, 1.0, 0.92)
const RED_BRICK := Color(1.0, 0.86, 0.80)

func make(kind: String) -> Sight:
	match kind:
		"town_hall": return town_hall()
		"library": return library()
		"station": return station()
		"water_tower": return water_tower()
		"gate": return gate()
	push_error("Unknown monument " + kind); return null

## A wall in the XY plane at depth z with a round-headed opening. Both faces are drawn when back is given, with the
## soffit between them.
static func arch(b: MeshBuf, x0: float, x1: float, y1: float, z: float, cx: float, r: float, spring: float, col: Color, layer: int, back: float = INF) -> void:
	var t := MeshBuf.TILE[layer]; var k := MeshBuf.lay(col, layer); var n := 8
	for face: Array in ([[z, Vector3.BACK]] if back == INF else [[z, Vector3.BACK], [back, Vector3.FORWARD]]):
		var f: float = face[0]; var d: Vector3 = face[1]
		for s: Array in [[x0, cx - r], [cx + r, x1]]:
			if s[1] - s[0] > 0.01: b.quad_to(d, Vector3(s[0], 0, f), Vector3(s[1], 0, f), Vector3(s[1], y1, f), Vector3(s[0], y1, f), Vector2(s[0], 0) / t, Vector2(s[1], 0) / t, Vector2(s[1], -y1) / t, Vector2(s[0], -y1) / t, k, k)
		for i in n:
			var a := PI - PI * i / n; var c := PI - PI * (i + 1) / n
			var p := Vector2(cx + cos(a) * r, spring + sin(a) * r); var q := Vector2(cx + cos(c) * r, spring + sin(c) * r)
			b.quad_to(d, Vector3(p.x, p.y, f), Vector3(q.x, q.y, f), Vector3(q.x, y1, f), Vector3(p.x, y1, f), Vector2(p.x, -p.y) / t, Vector2(q.x, -q.y) / t, Vector2(q.x, -y1) / t, Vector2(p.x, -y1) / t, k, k)
	if back == INF: return
	var dark := MeshBuf.shade(k, 0.72); var m := Vector3(cx, spring * 0.6, 0)
	for x: float in [cx - r, cx + r]: b.quad_to(Vector3(m.x - x, 0, 0), Vector3(x, 0, z), Vector3(x, 0, back), Vector3(x, spring, back), Vector3(x, spring, z), Vector2(0, 0), Vector2(absf(z - back), 0) / t, Vector2(absf(z - back), -spring) / t, Vector2(0, -spring) / t, dark, dark)
	for i in n:
		var a := PI - PI * i / n; var c := PI - PI * (i + 1) / n
		var p := Vector3(cx + cos(a) * r, spring + sin(a) * r, 0); var q := Vector3(cx + cos(c) * r, spring + sin(c) * r, 0); var o := Vector3(0, 0, 1)
		b.quad_to(Vector3(cx, spring, 0) - (p + q) * 0.5, p + o * z, q + o * z, q + o * back, p + o * back, Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.5), Vector2(0, 0.5), dark, dark)

static func dome(b: MeshBuf, at: Vector3, r: float, h: float, sides: int, col: Color, layer: int) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in 6:
		var a := PI * 0.5 * i / 5.0; var row: PackedVector3Array = []
		for j in sides: var c := -TAU * j / sides; row.append(at + Vector3(cos(c) * r * maxf(cos(a), 0.03), sin(a) * h, sin(c) * r * maxf(cos(a), 0.03)))
		rings.append(row)
	b.loft(rings, col, layer)
	b.tube(at + Vector3(0, h, 0), at + Vector3(0, h + r * 0.35, 0), 0.10, 0.02, 6, Color(0.85, 0.65, 0.2), MeshBuf.PLAIN)

static func window(b: MeshBuf, x: float, y: float, w: float, h: float, z: float, layer: int) -> void:
	b.pic(Vector3(x - w * 0.5, y, z), Vector3(x + w * 0.5, y, z), Vector3(x + w * 0.5, y + h, z), Vector3(x - w * 0.5, y + h, z), MeshBuf.lay(Color.WHITE, layer))

static func _merli(b: MeshBuf, x0: float, x1: float, y: float, z0: float, z1: float, col: Color, layer: int) -> void:
	var n := maxi(2, int((x1 - x0) / 1.0)); var w := (x1 - x0) / n
	for i in n: b.box(Vector3(x0 + i * w + 0.12, y, z0), Vector3(x0 + (i + 1) * w - 0.12, y + 0.55, z1), col, layer, "d")

func town_hall() -> Sight:
	var o := Sight.new(); var b := o.full; o.size = Vector3(22, 13, 14)
	b.box(Vector3(-10.6, 0, -13.4), Vector3(10.6, 0.7, -2.0), Color.WHITE, MeshBuf.STONE, "d")
	for i in 4: b.box(Vector3(-3.4, 0, -2.0), Vector3(3.4, 0.7 - i * 0.175, -1.7 + i * 0.32), Color.WHITE, MeshBuf.STONE, "db")
	b.box(Vector3(-10, 0.7, -13), Vector3(10, 8.2, -3.4), RED_BRICK, MeshBuf.BRICK, "d")
	for y: float in [0.7, 4.3, 7.7]: b.box(Vector3(-10.15, y, -13.15), Vector3(10.15, y + 0.28, -3.25), TRIM, MeshBuf.CONCRETE)
	b.box(Vector3(-10.4, 8.2, -13.4), Vector3(10.4, 8.6, -3.0), TRIM, MeshBuf.CONCRETE); b.box(Vector3(-10.1, 8.6, -13.1), Vector3(10.1, 9.3, -3.3), RED_BRICK, MeshBuf.BRICK, "d")
	for x: float in [-8.6, -6.7, -4.8, 4.8, 6.7, 8.6]:
		for y: float in [1.5, 5.0]:
			window(b, x, y, 1.05, 2.1, -3.37, MeshBuf.OLD_WINDOW); b.box(Vector3(x - 0.7, y + 2.12, -3.4), Vector3(x + 0.7, y + 2.36, -3.2), TRIM, MeshBuf.CONCRETE)
	for z: float in [-11.0, -8.2, -5.4]:
		for y: float in [1.5, 5.0]:
			for s: float in [-1.0, 1.0]:
				var p := Vector3(s * 10.03, y, z); var w := Vector3(0, 0, -0.55 * s); var h := Vector3(0, 2.0, 0)
				b.pic(p - w, p + w, p + w + h, p - w + h, MeshBuf.lay(Color.WHITE, MeshBuf.OLD_WINDOW))
	b.box(Vector3(-4.6, 6.45, -3.4), Vector3(4.6, 7.65, -3.2), Color(0.34, 0.12, 0.10), MeshBuf.PLASTER, "b")
	## Porch: three arches on the street, a balcony above and the dome on its drum behind.
	for i in 3: arch2(b, -3.6 + i * 2.4, -1.2 + i * 2.4, 4.6, -1.9, 0.85, 2.6)
	b.box(Vector3(-3.6, 0.7, -3.4), Vector3(-3.3, 5.3, -1.9), CREAM, MeshBuf.PLASTER, "db"); b.box(Vector3(3.3, 0.7, -3.4), Vector3(3.6, 5.3, -1.9), CREAM, MeshBuf.PLASTER, "db")
	b.box(Vector3(-3.9, 5.3, -3.4), Vector3(3.9, 5.6, -1.6), TRIM, MeshBuf.CONCRETE, "b")
	for i in 14: b.box(Vector3(-3.6 + i * 0.54, 5.6, -1.85), Vector3(-3.42 + i * 0.54, 6.3, -1.72), TRIM, MeshBuf.CONCRETE, "db")
	b.box(Vector3(-3.8, 6.3, -1.95), Vector3(3.8, 6.45, -1.65), TRIM, MeshBuf.CONCRETE); window(b, 0, 5.7, 1.5, 2.3, -3.36, MeshBuf.DOOR)
	window(b, 0, 0.72, 1.7, 2.9, -3.36, MeshBuf.DOOR)
	b.tube(Vector3(0, 9.0, -8.2), Vector3(0, 10.7, -8.2), 3.3, 3.2, 14, CREAM, MeshBuf.PLASTER)
	b.tube(Vector3(0, 10.6, -8.2), Vector3(0, 10.9, -8.2), 3.55, 3.55, 14, TRIM, MeshBuf.CONCRETE, true); dome(b, Vector3(0, 10.9, -8.2), 3.1, 2.6, 14, Color(0.80, 0.84, 0.80), MeshBuf.LIME)
	for s: float in [-1.0, 1.0]:
		b.tube(Vector3(s * 9.0, 8.6, -4.4), Vector3(s * 9.0, 10.4, -4.4), 0.9, 0.85, 8, CREAM, MeshBuf.PLASTER); dome(b, Vector3(s * 9.0, 10.4, -4.4), 1.0, 0.95, 8, Color(0.80, 0.84, 0.80), MeshBuf.LIME)
	var p := o.plain; p.box(Vector3(-10.1, 0, -13.1), Vector3(10.1, 9.3, -3.3), Color(0.62, 0.36, 0.27), MeshBuf.PLAIN, "d"); dome(p, Vector3(0, 9.3, -8.2), 3.2, 4.2, 8, Color(0.78, 0.80, 0.74), MeshBuf.PLAIN)
	o.blocks = [[Vector3(0, 4.6, -7.7), Vector3(21.2, 9.2, 11.4)], [Vector3(0, 0.35, -1.4), Vector3(7.0, 0.7, 1.6)]]
	o.sign_at = Vector3(0, 7.05, -3.18); o.sign_ink = Color("FFF1C4"); o.lamps = [[Vector3(-3.6, 3.4, -0.9), Color(1, 0.85, 0.6), 0.8], [Vector3(3.6, 3.4, -0.9), Color(1, 0.85, 0.6), 0.8]]
	return o

func arch2(b: MeshBuf, x0: float, x1: float, h: float, z: float, r: float, spring: float) -> void:
	var m := MeshBuf.new(); arch(m, x0, x1, h, z, (x0 + x1) * 0.5, r, spring, CREAM, MeshBuf.PLASTER, z - 0.3); b.add(m, Transform3D(Basis.IDENTITY, Vector3(0, 0.7, 0)))

func library() -> Sight:
	var o := Sight.new(); var b := o.full; o.size = Vector3(19, 9, 12)
	b.box(Vector3(-9.3, 0, -11.6), Vector3(9.3, 0.55, -0.9), Color.WHITE, MeshBuf.STONE, "d")
	for i in 3: b.box(Vector3(-4.5, 0, -0.9), Vector3(4.5, 0.55 - i * 0.18, -0.6 + i * 0.3), Color.WHITE, MeshBuf.STONE, "db")
	b.box(Vector3(-9, 0.55, -11.3), Vector3(9, 7.6, -3.2), SAND, MeshBuf.PLASTER, "d")
	for i in 8: var x := -8.4 + i * 2.4; b.tube(Vector3(x, 0.55, -1.5), Vector3(x, 6.6, -1.5), 0.33, 0.27, 10, TRIM, MeshBuf.PLASTER); b.box(Vector3(x - 0.45, 6.5, -1.95), Vector3(x + 0.45, 6.75, -1.05), TRIM, MeshBuf.CONCRETE)
	b.box(Vector3(-9.2, 6.75, -3.2), Vector3(9.2, 7.6, -0.95), SAND, MeshBuf.PLASTER, "b"); b.box(Vector3(-9.6, 7.6, -11.6), Vector3(9.6, 7.95, -0.6), TRIM, MeshBuf.CONCRETE)
	b.box(Vector3(-5.2, 7.95, -3.0), Vector3(5.2, 9.1, -1.2), SAND, MeshBuf.PLASTER, "d"); b.box(Vector3(-5.4, 9.1, -3.2), Vector3(5.4, 9.3, -1.0), TRIM, MeshBuf.CONCRETE)
	for i in 7:
		var x := -7.2 + i * 2.4
		if i == 3: window(b, x, 0.57, 1.6, 2.7, -3.17, MeshBuf.DOOR)
		else: window(b, x, 1.2, 1.2, 2.0, -3.17, MeshBuf.WINDOW)
		window(b, x, 4.1, 1.2, 1.9, -3.17, MeshBuf.WINDOW)
	for z: float in [-9.6, -7.2, -4.8]:
		for y: float in [1.3, 4.2]:
			for s: float in [-1.0, 1.0]:
				var p := Vector3(s * 9.03, y, z); var w := Vector3(0, 0, -0.6 * s); var h := Vector3(0, 1.8, 0)
				b.pic(p - w, p + w, p + w + h, p - w + h, MeshBuf.lay(Color.WHITE, MeshBuf.WINDOW))
	o.plain.box(Vector3(-9, 0, -11.3), Vector3(9, 7.9, -1.0), Color(0.80, 0.72, 0.58), MeshBuf.PLAIN, "d")
	o.blocks = [[Vector3(0, 4.0, -6.2), Vector3(18.6, 8.0, 10.6)]]
	o.sign_at = Vector3(0, 8.53, -1.17); o.sign_ink = Color("5A2B22"); o.lamps = [[Vector3(-4.8, 3.6, -0.4), Color(1, 0.88, 0.66), 0.8], [Vector3(4.8, 3.6, -0.4), Color(1, 0.88, 0.66), 0.8]]
	return o

func station() -> Sight:
	var o := Sight.new(); var b := o.full; o.size = Vector3(22, 7, 11)
	b.box(Vector3(-10.6, 0, -10.6), Vector3(10.6, 0.4, -0.6), Color(1.0, 0.95, 0.86), MeshBuf.PAVER, "d")
	b.box(Vector3(-9.5, 0.4, -10), Vector3(9.5, 4.4, -4.2), Color(0.95, 0.80, 0.52), MeshBuf.PLASTER, "d"); b.box(Vector3(-9.8, 4.4, -10.3), Vector3(9.8, 4.7, -3.9), TRIM, MeshBuf.CONCRETE)
	b.box(Vector3(-9.52, 0.4, -10.02), Vector3(9.52, 1.5, -4.18), Color(0.55, 0.22, 0.16), MeshBuf.PLASTER, "du")
	b.box(Vector3(-3.0, 4.7, -9.0), Vector3(3.0, 6.5, -4.3), Color(0.95, 0.80, 0.52), MeshBuf.PLASTER, "d"); b.box(Vector3(-3.3, 6.5, -9.3), Vector3(3.3, 6.75, -4.0), TRIM, MeshBuf.CONCRETE)
	b.tube(Vector3(0, 5.65, -4.3), Vector3(0, 5.65, -4.2), 0.62, 0.62, 14, Color(0.95, 0.95, 0.9), MeshBuf.PLAIN, true)
	b.box(Vector3(-0.03, 5.65, -4.19), Vector3(0.03, 6.1, -4.17), Color.BLACK, MeshBuf.PLAIN); b.box(Vector3(0, 5.62, -4.19), Vector3(0.32, 5.68, -4.17), Color.BLACK, MeshBuf.PLAIN)
	for i in 5: var x := -7.6 + i * 3.8; window(b, x, 0.42 if i == 2 else 1.6, 1.7 if i == 2 else 1.2, 2.5 if i == 2 else 1.6, -4.16, MeshBuf.DOOR if i == 2 else MeshBuf.OLD_WINDOW)
	## Tin roof in front of the doors.
	for i in 6: var x := -9.0 + i * 3.6; b.box(Vector3(x - 0.07, 0.4, -1.4), Vector3(x + 0.07, 3.5, -1.26), Color(0.35, 0.42, 0.45), MeshBuf.PLAIN, "d")
	var tin := MeshBuf.lay(Color(0.75, 0.62, 0.55), MeshBuf.TIN); var under := MeshBuf.shade(tin, 0.6)
	b.quad_to(Vector3.UP, Vector3(-9.8, 3.4, -0.8), Vector3(9.8, 3.4, -0.8), Vector3(9.8, 4.2, -4.2), Vector3(-9.8, 4.2, -4.2), Vector2(0, 0), Vector2(13, 0), Vector2(13, 2.3), Vector2(0, 2.3), tin, tin)
	b.quad_to(Vector3.DOWN, Vector3(-9.8, 3.36, -0.8), Vector3(9.8, 3.36, -0.8), Vector3(9.8, 4.16, -4.2), Vector3(-9.8, 4.16, -4.2), Vector2(0, 0), Vector2(13, 0), Vector2(13, 2.3), Vector2(0, 2.3), under, under)
	## The yellow name board every station has.
	for x: float in [-8.4, -4.4]: b.box(Vector3(x - 0.08, 0.4, -0.9), Vector3(x + 0.08, 3.0, -0.76), Color(0.2, 0.2, 0.2), MeshBuf.PLAIN, "d")
	b.box(Vector3(-9.2, 1.6, -0.86), Vector3(-3.6, 3.15, -0.72), Color(0.95, 0.74, 0.08), MeshBuf.PLAIN)
	o.plain.box(Vector3(-9.6, 0, -10), Vector3(9.6, 4.6, -4), Color(0.80, 0.66, 0.42), MeshBuf.PLAIN, "d"); o.plain.box(Vector3(-3, 4.6, -9), Vector3(3, 6.7, -4.2), Color(0.80, 0.66, 0.42), MeshBuf.PLAIN, "d")
	o.blocks = [[Vector3(0, 2.3, -7.1), Vector3(19.2, 4.6, 6.0)], [Vector3(-6.4, 1.6, -0.8), Vector3(5.6, 3.0, 0.3)]]
	o.sign_at = Vector3(-6.4, 2.38, -0.70); o.sign_ink = Color(0.06, 0.06, 0.06); o.sign_px = 0.0070; o.two_lines = true; o.lamps = [[Vector3(-4, 3.2, -2.4), Color(0.9, 0.95, 1.0), 0.8], [Vector3(4, 3.2, -2.4), Color(0.9, 0.95, 1.0), 0.8]]
	return o

func water_tower() -> Sight:
	var o := Sight.new(); o.size = Vector3(10, 18, 10); var c := Color(0.86, 0.84, 0.80); var mid := Vector3(0, 0, -5)
	for b: MeshBuf in [o.full, o.plain]:
		var far := b == o.plain; var sides := 8 if far else 16; var lay := MeshBuf.PLAIN if far else MeshBuf.CONCRETE
		for i in 8:
			var a := TAU * (i + 0.5) / 8.0; var d := Vector3(cos(a), 0, sin(a)); b.tube(mid + d * 3.6, mid + d * 3.0 + Vector3(0, 11.0, 0), 0.26, 0.24, 4 if far else 6, c, lay)
			if not far:
				for y: float in [3.6, 7.3]:
					var e := TAU * (i + 1.5) / 8.0; var k := lerpf(3.6, 3.0, y / 11.0); b.tube(mid + d * k + Vector3(0, y, 0), mid + Vector3(cos(e), 0, sin(e)) * k + Vector3(0, y, 0), 0.14, 0.14, 4, c, lay)
		b.tube(mid + Vector3(0, 10.6, 0), mid + Vector3(0, 12.2, 0), 2.4, 4.4, sides, c, lay); b.tube(mid + Vector3(0, 12.2, 0), mid + Vector3(0, 15.4, 0), 4.4, 4.4, sides, c, lay)
		b.tube(mid + Vector3(0, 13.2, 0), mid + Vector3(0, 14.2, 0), 4.43, 4.43, sides, Color(0.20, 0.45, 0.62), MeshBuf.PLAIN); b.tube(mid + Vector3(0, 15.4, 0), mid + Vector3(0, 16.9, 0), 4.6, 0.4, sides, c, lay, true)
	o.full.tube(mid, mid + Vector3(0, 10.8, 0), 0.35, 0.35, 8, Color(0.45, 0.5, 0.52), MeshBuf.PLAIN)
	o.blocks = [[mid + Vector3(0, 1.5, 0), Vector3(7.4, 3.0, 7.4)]]
	return o

## A fortified gate as old towns have them: one tall arch between two smaller ones, buttresses, battlements.
func gate() -> Sight:
	var o := Sight.new(); var b := o.full; o.size = Vector3(17, 11, 5); var s := Color(1.0, 0.88, 0.70); var z0 := -4.2; var z1 := -0.8
	var parts := [[-7.6, -2.9, 7.0, -5.25, 1.45, 2.9], [-2.9, 2.9, 8.6, 0.0, 2.1, 3.7], [2.9, 7.6, 7.0, 5.25, 1.45, 2.9]]
	for q: Array in parts:
		arch(b, q[0], q[1], q[2], z1, q[3], q[4], q[5], s, MeshBuf.STONE, z0)
		b.box(Vector3(q[0], q[2], z0), Vector3(q[1], q[2] + 0.25, z1), TRIM, MeshBuf.STONE); _merli(b, q[0], q[1], q[2] + 0.25, z1 - 0.4, z1, s, MeshBuf.STONE); _merli(b, q[0], q[1], q[2] + 0.25, z0, z0 + 0.4, s, MeshBuf.STONE)
	for x: float in [-7.6, -2.9, 2.9, 7.6]:
		for z: float in [z0 - 0.25, z1 + 0.25]:
			var h := 7.6 if absf(x) > 5.0 else 9.4
			b.tube(Vector3(x, 0, z), Vector3(x, h, z), 0.62, 0.48, 8, s, MeshBuf.STONE); dome(b, Vector3(x, h, z), 0.55, 0.7, 8, s, MeshBuf.STONE)
	for x: float in [-7.6, 7.6]: b.box(Vector3(x - 0.05, 0, z0), Vector3(x + 0.05, 7.0, z1), s, MeshBuf.STONE, "fbd")
	## Carved bands and a rosette over each arch.
	for q: Array in parts:
		b.box(Vector3(q[0] + 0.5, q[5] + q[4] + 0.45, z1), Vector3(q[1] - 0.5, q[5] + q[4] + 0.75, z1 + 0.08), TRIM, MeshBuf.CARVED, "bd")
	o.plain.box(Vector3(-7.6, 3.6, z0), Vector3(7.6, 7.6, z1), Color(0.70, 0.58, 0.42), MeshBuf.PLAIN)
	for x: float in [-7.2, -3.1, 3.1, 7.2]: o.plain.box(Vector3(x - 0.6, 0, z0), Vector3(x + 0.6, 3.6, z1), Color(0.70, 0.58, 0.42), MeshBuf.PLAIN, "ud")
	o.blocks = []
	for x: float in [-7.2, -3.35, 3.35, 7.2]: o.blocks.append([Vector3(x, 3.5, -2.5), Vector3(1.6, 7.0, 4.4)])
	o.lamps = [[Vector3(0, 3.0, 0.6), Color(1.0, 0.76, 0.42), 1.0]]
	return o

const SAILS: Array[Color] = [Color(0.86, 0.20, 0.22), Color(0.96, 0.58, 0.10), Color(0.98, 0.82, 0.20), Color(0.12, 0.56, 0.52), Color(0.22, 0.30, 0.66), Color(0.78, 0.28, 0.55)]
## One bay of the footbridge with the coloured sails, length l along +X, high in the middle of the river. rise 0..1.
func kite_bay(l: float, rise: float, i: int) -> MeshBuf:
	var b := MeshBuf.new(); var white := Color(0.92, 0.93, 0.92); var h := lerpf(3.4, 8.6, rise); var w := 3.4
	b.box(Vector3(0, -0.5, -w), Vector3(l, 0, w), Color(0.72, 0.70, 0.66), MeshBuf.CONCRETE, "lr")
	for s: float in [-1.0, 1.0]:
		b.tube(Vector3(0, 0, s * w), Vector3(l * 0.5, h, s * (w + 1.2)), 0.16, 0.13, 5, white, MeshBuf.PLAIN); b.tube(Vector3(l, 0, s * w), Vector3(l * 0.5, h, s * (w + 1.2)), 0.16, 0.13, 5, white, MeshBuf.PLAIN)
		b.box(Vector3(0, 0, s * w - 0.05), Vector3(l, 1.05, s * w + 0.05), Color(0.70, 0.78, 0.80), MeshBuf.GLASS, "lrd")
		## Kite-shaped sail between the struts, seen from both sides.
		var k := SAILS[(i + (0 if s < 0.0 else 3)) % SAILS.size()]; var z := func(y: float) -> float: return s * (w + 1.2 * y / h)
		var p := [Vector3(l * 0.5, h * 0.30, z.call(h * 0.30)), Vector3(l * 0.72, h * 0.62, z.call(h * 0.62)), Vector3(l * 0.5, h * 0.97, z.call(h * 0.97)), Vector3(l * 0.28, h * 0.62, z.call(h * 0.62))]
		for f: float in [1.0, -1.0]:
			var c := MeshBuf.lay(k, MeshBuf.CLOTH); b.quad_to(Vector3(0, 0, f), p[0], p[1], p[2], p[3], Vector2(0, 0), Vector2(0.6, 0.6), Vector2(0, 1.2), Vector2(-0.6, 0.6), c, c)
	b.box(Vector3(l * 0.5 - 0.1, h - 0.1, -w - 1.2), Vector3(l * 0.5 + 0.1, h + 0.1, w + 1.2), white, MeshBuf.PLAIN)
	b.box(Vector3(l * 0.5 - 0.35, h - 0.35, -0.2), Vector3(l * 0.5 + 0.35, h - 0.2, 0.2), Color(1.0, 0.9, 0.7), MeshBuf.LAMP)
	return b
