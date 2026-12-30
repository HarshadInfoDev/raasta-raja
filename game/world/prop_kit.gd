class_name PropKit
extends RefCounted
## Street furniture, trees, stalls and vehicles, all original low-poly shapes. Forward is -Z for vehicles.
## Kerb props face the road with +Z.

class Prop:
	var solid := MeshBuf.new()
	var leaf := MeshBuf.new()
	var mid := MeshBuf.new()         ## small parts, not drawn in the far haze
	var mid_leaf := MeshBuf.new()

const STEEL := Color(0.42, 0.43, 0.42)
const TYRE := Color(0.07, 0.07, 0.07)
var rng: RandomNumberGenerator
var pack: CityPack
var leaf_rng := RandomNumberGenerator.new()

func _init(pk: CityPack, r: RandomNumberGenerator) -> void: pack = pk; rng = r; leaf_rng.seed = 77

func card(b: MeshBuf, c: Vector3, right: Vector3, up: Vector3, cell: int, col: Color, sway: float) -> void:
	var u := Vector2(cell % 4, cell / 4) * 0.25 + Vector2(0.002, 0.002); var s := 0.246
	var k := Color(col.r, col.g, col.b, sway)
	b.quad(c - right - up, c + right - up, c + right + up, c - right + up, u + Vector2(0, s), u + Vector2(s, s), u + Vector2(s, 0), u, MeshBuf.shade(k, 0.72), k)

func board(b: MeshBuf, name: String, a: Vector3, bb: Vector3, h: float) -> void:
	if not pack.boards.has(name): push_error("Pack has no board " + name); return
	var d: Dictionary = pack.boards[name]
	b.pic(a, bb, bb + Vector3(0, h, 0), a + Vector3(0, h, 0), MeshBuf.lay(Color.WHITE, MeshBuf.SIGNS + d.slice), (d.rect as Rect2).grow(-0.002))

# ---- trees ----

func tree(kind: String) -> Prop:
	var o := Prop.new()
	var h: float; var r: float; var cell := 0; var n := 0; var trunk := 0.2
	match kind:
		"neem": h = rng.randf_range(5.5, 7.5); r = rng.randf_range(2.6, 3.4); cell = 0; n = 62; trunk = 0.24
		"peepal": h = rng.randf_range(6.5, 8.5); r = rng.randf_range(3.2, 4.2); cell = 2; n = 74; trunk = 0.42
		"ashoka": h = rng.randf_range(6.0, 8.5); r = 0.75; cell = 3; n = 22; trunk = 0.12
		"palm":
			h = rng.randf_range(5.5, 7.5)
			o.solid.tube(Vector3.ZERO, Vector3(0.2, h, 0.1), 0.17, 0.11, 7, Color(0.95, 0.9, 0.85), MeshBuf.BARK)
			for i in 12:
				var a := TAU * i / 12.0; var d := Vector3(cos(a), rng.randf_range(-0.35, 0.45), sin(a)).normalized()
				card(o.leaf, Vector3(0.2, h, 0.1) + d * 1.2, d * 1.35, Vector3(0, 0.75, 0).lerp(d.cross(Vector3(-d.z, 0, d.x)).normalized() * 0.6, 0.4), 7, Color(0.95, 0.95, 0.85), 0.9)
			return o
	var fork := h * 0.42 if kind != "ashoka" else h
	o.solid.tube(Vector3.ZERO, Vector3(rng.randf_range(-0.2, 0.2), fork, rng.randf_range(-0.2, 0.2)), trunk, trunk * 0.7, 7, Color(1, 0.95, 0.9), MeshBuf.BARK)
	## Lower trunk painted red-brown and white, as the municipality does.
	if kind != "ashoka":
		o.mid.tube(Vector3(0, 0, 0), Vector3(0, 0.55, 0), trunk * 1.04, trunk * 1.02, 7, Color(0.55, 0.22, 0.14), MeshBuf.PLASTER)
		o.mid.tube(Vector3(0, 0.55, 0), Vector3(0, 0.75, 0), trunk * 1.02, trunk * 1.01, 7, Color(0.95, 0.93, 0.88), MeshBuf.PLASTER)
		for i in 4:
			var a := TAU * i / 4.0 + rng.randf()
			o.mid.tube(Vector3(0, fork - 0.2, 0), Vector3(cos(a) * r * 0.55, h * rng.randf_range(0.7, 0.95), sin(a) * r * 0.55), trunk * 0.55, 0.04, 4, Color(1, 0.95, 0.9), MeshBuf.BARK)
	for i in n:
		var c: Vector3; var s: float
		if kind == "ashoka":
			var t := float(i) / n; c = Vector3(rng.randf_range(-0.2, 0.2), 1.0 + t * (h - 0.6), rng.randf_range(-0.2, 0.2)); s = lerpf(r, 0.35, t * t)
		else:
			var d := Vector3(rng.randfn(), rng.randfn() * 0.75 + 0.15, rng.randfn()).normalized() * rng.randf_range(0.55, 1.0)
			c = Vector3(0, h * 0.78, 0) + Vector3(d.x * r, d.y * r * 0.62, d.z * r); s = rng.randf_range(0.62, 1.05)
		var a := rng.randf() * TAU; var rt := Vector3(cos(a), rng.randf_range(-0.25, 0.25), sin(a))
		var up := Vector3(-sin(a) * rng.randf_range(-0.6, 0.6), 1, cos(a) * rng.randf_range(-0.6, 0.6)).normalized()
		var lum := lerpf(0.62, 1.12, clampf((c.y - h * 0.5) / (h * 0.6), 0, 1)) * rng.randf_range(0.88, 1.08)
		var from := o.leaf.n.size(); var from2 := o.mid_leaf.n.size()
		## Two small clusters per spot. The extra scatter has its own random source: the main one also places the
		## buildings, and nothing may move.
		for q in 2:
			var j := Vector3(leaf_rng.randf_range(-1, 1), leaf_rng.randf_range(-0.8, 0.8), leaf_rng.randf_range(-1, 1)) * s * (0.55 if kind != "ashoka" else 0.15)
			var a2 := leaf_rng.randf() * TAU; var r2 := Vector3(cos(a2), leaf_rng.randf_range(-0.35, 0.35), sin(a2)); var s2 := s * leaf_rng.randf_range(0.54, 0.76) * (1.35 if kind == "ashoka" else 1.0)
			var warm := leaf_rng.randf(); var l2 := lum * leaf_rng.randf_range(0.80, 1.12)
			card(o.leaf if q == 0 else o.mid_leaf, c + j, r2 * s2, up * s2, cell if kind != "neem" or (i + q) % 3 else 1, Color(l2 * lerpf(0.78, 1.12, warm * warm), l2 * lerpf(0.86, 0.96, warm), l2 * lerpf(0.80, 0.55, warm)), 0.8)
		## Bent normals: light the crown as one round volume, not as single cards.
		var nn := (c - Vector3(0, h * 0.62, 0)).normalized().lerp(Vector3.UP, 0.35).normalized()
		for q in range(from, o.leaf.n.size()): o.leaf.n[q] = nn
		for q in range(from2, o.mid_leaf.n.size()): o.mid_leaf.n[q] = nn
	return o

func shrub(flower: bool) -> MeshBuf:
	var b := MeshBuf.new()
	for i in 3:
		var a := PI * i / 3.0 + 0.3; var s := rng.randf_range(0.45, 0.65)
		card(b, Vector3(0, s * 0.8, 0), Vector3(cos(a), 0, sin(a)) * s, Vector3(0, s, 0), 4 if flower and i < 2 else 5, Color.WHITE, 0.3)
	for i in b.n.size(): b.n[i] = Vector3(0, 0.9, 0.2).normalized()
	return b

func tuft() -> MeshBuf:
	var b := MeshBuf.new()
	for i in 2: var a := PI * i / 2.0 + 0.4; card(b, Vector3(0, 0.22, 0), Vector3(cos(a), 0, sin(a)) * 0.35, Vector3(0, 0.25, 0), 6, Color.WHITE, 0.3)
	for i in b.n.size(): b.n[i] = Vector3.UP
	return b

# ---- poles, lamps, signs ----

func pole(lamp: bool) -> Prop:
	var o := Prop.new(); var b := o.solid
	b.tube(Vector3.ZERO, Vector3(0, 7.6, 0), 0.15, 0.10, 6, Color(1.05, 1.0, 0.95), MeshBuf.CONCRETE)
	for y: float in [7.3, 6.7]:
		b.box(Vector3(-0.75, y, -0.05), Vector3(0.75, y + 0.09, 0.05), STEEL, MeshBuf.PLAIN)
		for x: float in [-0.68, -0.25, 0.25, 0.68]: o.mid.tube(Vector3(x, y + 0.09, 0), Vector3(x, y + 0.24, 0), 0.045, 0.03, 5, Color(0.75, 0.72, 0.66), MeshBuf.PLAIN)
	if lamp:
		b.tube(Vector3(0, 6.2, 0), Vector3(0, 6.7, 1.5), 0.03, 0.03, 4, STEEL, MeshBuf.PLAIN)
		b.box(Vector3(-0.12, 6.62, 1.35), Vector3(0.12, 6.74, 2.0), Color(0.5, 0.5, 0.48), MeshBuf.PLAIN, "d")
		b.quad(Vector3(-0.1, 6.615, 1.4), Vector3(0.1, 6.615, 1.4), Vector3(0.1, 6.615, 1.95), Vector3(-0.1, 6.615, 1.95), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, MeshBuf.lay(Color(1.0, 0.80, 0.50), MeshBuf.LAMP), MeshBuf.lay(Color(1.0, 0.80, 0.50), MeshBuf.LAMP))
	o.mid.box(Vector3(-0.16, 1.5, 0.12), Vector3(0.16, 2.0, 0.28), Color(0.55, 0.56, 0.52), MeshBuf.PLAIN)
	card(o.leaf, Vector3(0.0, 6.35, 0.06), Vector3(0.55, 0, 0), Vector3(0, 0.45, 0), 14, Color.WHITE, 0.0)
	return o

func twin_lamp() -> MeshBuf:
	var b := MeshBuf.new()
	b.tube(Vector3.ZERO, Vector3(0, 0.5, 0), 0.13, 0.11, 7, STEEL, MeshBuf.PLAIN)
	b.tube(Vector3(0, 0.5, 0), Vector3(0, 8.6, 0), 0.085, 0.055, 6, Color(0.55, 0.57, 0.56), MeshBuf.PLAIN)
	for s: float in [-1.0, 1.0]:
		b.tube(Vector3(0, 8.3, 0), Vector3(s * 1.9, 8.9, 0), 0.035, 0.03, 4, Color(0.55, 0.57, 0.56), MeshBuf.PLAIN)
		b.box(Vector3(s * 2.15 - 0.4, 8.84, -0.14), Vector3(s * 2.15 + 0.4, 8.96, 0.14), Color(0.5, 0.5, 0.48), MeshBuf.PLAIN, "d")
		var k := MeshBuf.lay(Color(1.0, 0.80, 0.50), MeshBuf.LAMP)
		b.quad(Vector3(s * 2.15 - 0.34, 8.835, -0.11), Vector3(s * 2.15 + 0.34, 8.835, -0.11), Vector3(s * 2.15 + 0.34, 8.835, 0.11), Vector3(s * 2.15 - 0.34, 8.835, 0.11), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, k, k)
	return b

## Decorative river-side lamp with two globes.
func river_lamp() -> MeshBuf:
	var b := MeshBuf.new(); var c := Color(0.20, 0.25, 0.24)
	b.tube(Vector3.ZERO, Vector3(0, 0.5, 0), 0.16, 0.10, 8, c, MeshBuf.PLAIN); b.tube(Vector3(0, 0.5, 0), Vector3(0, 4.0, 0), 0.06, 0.045, 6, c, MeshBuf.PLAIN)
	b.box(Vector3(-0.55, 3.75, -0.03), Vector3(0.55, 3.81, 0.03), c, MeshBuf.PLAIN)
	for s: float in [-0.5, 0.5]:
		b.tube(Vector3(s, 3.8, 0), Vector3(s, 4.0, 0), 0.10, 0.17, 7, Color(1.0, 0.86, 0.62), MeshBuf.LAMP); b.tube(Vector3(s, 4.0, 0), Vector3(s, 4.18, 0), 0.17, 0.06, 7, Color(1.0, 0.86, 0.62), MeshBuf.LAMP, true)
	return b

func signal_post() -> MeshBuf:
	var b := MeshBuf.new()
	b.tube(Vector3.ZERO, Vector3(0, 5.2, 0), 0.09, 0.07, 7, Color(0.82, 0.70, 0.20), MeshBuf.PLAIN)
	for i in 5: b.tube(Vector3(0, 0.1 + i * 0.5, 0), Vector3(0, 0.35 + i * 0.5, 0), 0.093, 0.092, 7, Color(0.12, 0.12, 0.12), MeshBuf.PLAIN)
	b.tube(Vector3(0, 5.1, 0), Vector3(2.6, 5.5, 0), 0.05, 0.04, 5, Color(0.82, 0.70, 0.20), MeshBuf.PLAIN)
	for a: Vector3 in [Vector3(0, 2.6, 0.1), Vector3(2.5, 4.6, 0.1)]: _signal_box(b, a)
	return b
## One head alone, at the height of the lower one: it hangs on the post across the junction, for those who wait here.
func signal_head() -> MeshBuf:
	var b := MeshBuf.new(); _signal_box(b, Vector3(0, 2.6, 0.1)); return b
func _signal_box(b: MeshBuf, a: Vector3) -> void:
		b.box(a + Vector3(-0.19, 0, 0), a + Vector3(0.19, 1.05, 0.16), Color(0.09, 0.09, 0.09), MeshBuf.PLAIN)
		for i in 3: b.box(a + Vector3(-0.14, 0.33 * i + 0.30, 0.16), a + Vector3(0.14, 0.33 * i + 0.33, 0.32), Color(0.07, 0.07, 0.07), MeshBuf.PLAIN)
## Lamp centres on signal_post, bottom (green) to top (red), for both heads.
const SIGNAL_LAMPS: Array[Vector3] = [Vector3(0, 2.78, 0.27), Vector3(0, 3.11, 0.27), Vector3(0, 3.44, 0.27), Vector3(2.5, 4.78, 0.27), Vector3(2.5, 5.11, 0.27), Vector3(2.5, 5.44, 0.27)]

func hoarding(i: int) -> MeshBuf:
	var b := MeshBuf.new(); var w := 7.0; var h := 3.5; var y := 4.2
	for x: float in [-2.6, 2.6]: b.tube(Vector3(x, 0, -0.25), Vector3(x, y + h, -0.25), 0.11, 0.10, 6, Color(0.38, 0.36, 0.33), MeshBuf.PLAIN); b.tube(Vector3(x, 0, -1.7), Vector3(x, y + h * 0.6, -0.3), 0.06, 0.06, 4, Color(0.38, 0.36, 0.33), MeshBuf.PLAIN)
	b.box(Vector3(-w * 0.5, y, -0.12), Vector3(w * 0.5, y + h, 0.0), Color(0.32, 0.30, 0.28), MeshBuf.PLAIN)
	if pack.hoardings.size() > 0:
		var d: Dictionary = pack.hoardings[i % pack.hoardings.size()]
		b.pic(Vector3(-w * 0.5 + 0.08, y + 0.08, 0.02), Vector3(w * 0.5 - 0.08, y + 0.08, 0.02), Vector3(w * 0.5 - 0.08, y + h - 0.08, 0.02), Vector3(-w * 0.5 + 0.08, y + h - 0.08, 0.02), MeshBuf.lay(Color.WHITE, MeshBuf.SIGNS + d.slice), (d.rect as Rect2).grow(-0.002))
	b.box(Vector3(-w * 0.5, y - 0.25, 0.1), Vector3(w * 0.5, y - 0.19, 0.7), Color(0.35, 0.33, 0.30), MeshBuf.PLAIN)
	return b

func direction(name: String) -> MeshBuf:
	var b := MeshBuf.new(); var s := 1.5
	for x: float in ([-0.6, 0.6] if name != "uturn" else [0.0]): b.tube(Vector3(x, 0, -0.05), Vector3(x, 3.9, -0.05), 0.04, 0.04, 5, STEEL, MeshBuf.PLAIN)
	if name == "uturn": s = 0.8
	b.box(Vector3(-s * 0.5, 3.9 - s, -0.03), Vector3(s * 0.5, 3.9, 0.0), STEEL, MeshBuf.PLAIN)
	board(b, name, Vector3(-s * 0.5, 3.9 - s, 0.012), Vector3(s * 0.5, 3.9 - s, 0.012), s)
	return b

func transformer() -> Prop:
	var o := Prop.new(); var b := o.solid
	for x: float in [-1.0, 1.0]: b.tube(Vector3(x, 0, 0), Vector3(x, 7.0, 0), 0.13, 0.10, 6, Color(1, 0.96, 0.9), MeshBuf.CONCRETE)
	b.box(Vector3(-1.2, 2.9, -0.4), Vector3(1.2, 3.02, 0.4), STEEL, MeshBuf.PLAIN)
	b.box(Vector3(-0.55, 3.02, -0.35), Vector3(0.55, 4.1, 0.35), Color(0.38, 0.42, 0.40), MeshBuf.PLAIN)
	for i in 7: b.box(Vector3(-0.5 + i * 0.15, 3.1, 0.35), Vector3(-0.46 + i * 0.15, 3.95, 0.52), Color(0.34, 0.38, 0.36), MeshBuf.PLAIN)
	for i in 3: b.tube(Vector3(-0.35 + i * 0.35, 4.1, 0), Vector3(-0.35 + i * 0.35, 4.5, 0), 0.06, 0.03, 5, Color(0.45, 0.22, 0.14), MeshBuf.PLAIN)
	b.box(Vector3(-1.3, 6.6, -0.05), Vector3(1.3, 6.7, 0.05), STEEL, MeshBuf.PLAIN)
	for f: Array in [[Vector3(-1.4, 0, 0.7), Vector3(1.4, 0, 0.7)], [Vector3(-1.4, 0, -0.6), Vector3(-1.4, 0, 0.7)], [Vector3(1.4, 0, 0.7), Vector3(1.4, 0, -0.6)]]:
		var a: Vector3 = f[0]; var c: Vector3 = f[1]; var k := Color(0.8, 0.8, 0.8, 0)
		o.leaf.quad(a, c, c + Vector3(0, 1.5, 0), a + Vector3(0, 1.5, 0), Vector2(0.752, 0.748), Vector2(0.998, 0.748), Vector2(0.998, 0.502), Vector2(0.752, 0.502), k, k)
	return o

# ---- places ----

func tea_stall() -> Prop:
	var o := Prop.new(); var b := o.solid
	var tin := Color(0.36, 0.52, 0.58)
	b.box(Vector3(-1.2, 0.0, -0.6), Vector3(1.2, 0.9, 0.35), tin, MeshBuf.TIN, "d"); b.box(Vector3(-1.3, 0.9, -0.7), Vector3(1.3, 0.96, 0.5), Color(0.75, 0.75, 0.72), MeshBuf.PLAIN)
	for x: float in [-1.2, 1.2]:
		for z: float in [-0.6, 0.4]: b.tube(Vector3(x, 0, z), Vector3(x, 2.35, z), 0.03, 0.03, 4, Color(0.30, 0.28, 0.25), MeshBuf.PLAIN)
	var k := MeshBuf.lay(Color(0.24, 0.36, 0.55), MeshBuf.CLOTH)
	b.quad(Vector3(-1.6, 2.15, 1.3), Vector3(1.6, 2.15, 1.3), Vector3(1.6, 2.6, -0.9), Vector3(-1.6, 2.6, -0.9), Vector2(0, 1.4), Vector2(2, 1.4), Vector2(2, 0), Vector2.ZERO, k, k)
	b.quad(Vector3(1.6, 2.14, 1.3), Vector3(-1.6, 2.14, 1.3), Vector3(-1.6, 2.59, -0.9), Vector3(1.6, 2.59, -0.9), Vector2(0, 1.4), Vector2(2, 1.4), Vector2(2, 0), Vector2.ZERO, MeshBuf.shade(k, 0.5), MeshBuf.shade(k, 0.5))
	## Stove, kettle, glass jars, glasses.
	b.tube(Vector3(-0.6, 0.96, 0), Vector3(-0.6, 1.1, 0), 0.2, 0.2, 8, Color(0.2, 0.19, 0.18), MeshBuf.PLAIN, true); b.tube(Vector3(-0.6, 1.1, 0), Vector3(-0.6, 1.36, 0), 0.19, 0.12, 8, Color(0.70, 0.68, 0.62), MeshBuf.PLAIN, true); b.tube(Vector3(-0.42, 1.18, 0), Vector3(-0.25, 1.34, 0), 0.03, 0.02, 4, Color(0.70, 0.68, 0.62), MeshBuf.PLAIN)
	for i in 5: b.tube(Vector3(0.0 + i * 0.24, 0.96, -0.2), Vector3(0.0 + i * 0.24, 1.22, -0.2), 0.09, 0.09, 6, [Color(0.75, 0.55, 0.28), Color(0.60, 0.32, 0.16), Color(0.82, 0.72, 0.50)][i % 3], MeshBuf.PLAIN, true)
	board(b, "tea", Vector3(-0.55, 0.06, 0.37), Vector3(0.35, 0.06, 0.37), 0.8)
	board(b, "cement", Vector3(0.4, 0.06, 0.37), Vector3(1.15, 0.06, 0.37), 0.75)
	for x: float in [-1.9, 1.95]: b.box(Vector3(x - 0.2, 0.38, -0.4), Vector3(x + 0.2, 0.44, 1.1), Color(0.9, 0.8, 0.7), MeshBuf.WOOD); b.box(Vector3(x - 0.15, 0, -0.3), Vector3(x + 0.15, 0.38, -0.2), STEEL, MeshBuf.PLAIN); b.box(Vector3(x - 0.15, 0, 0.9), Vector3(x + 0.15, 0.38, 1.0), STEEL, MeshBuf.PLAIN)
	b.quad(Vector3(-0.35, 2.2, 0.2), Vector3(0.35, 2.2, 0.2), Vector3(0.35, 2.2, 0.1), Vector3(-0.35, 2.2, 0.1), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, MeshBuf.lay(Color(1, 0.95, 0.85), MeshBuf.LAMP), MeshBuf.lay(Color(1, 0.95, 0.85), MeshBuf.LAMP))
	return o

## Four-wheeled hand cart (lari) heaped with fruit or vegetables under a cloth umbrella.
func cart() -> Prop:
	var o := Prop.new(); var b := o.solid
	b.box(Vector3(-0.95, 0.72, -0.55), Vector3(0.95, 0.80, 0.55), Color(0.95, 0.85, 0.75), MeshBuf.WOOD)
	var paint := Color.from_hsv(rng.randf(), 0.5, 0.55)
	for s: float in [-0.55, 0.52]: b.box(Vector3(-0.95, 0.80, s), Vector3(0.95, 0.92, s + 0.03), paint, MeshBuf.PLAIN)
	for x: float in [-0.65, 0.65]:
		b.box(Vector3(x - 0.03, 0.3, -0.5), Vector3(x + 0.03, 0.72, 0.5), Color(0.8, 0.7, 0.6), MeshBuf.WOOD)
		for z: float in [-0.52, 0.52]: wheel(b, Vector3(x, 0.32, z), 0.32, 0.03, true)
	var goods := [Color(0.85, 0.38, 0.10), Color(0.75, 0.10, 0.10), Color(0.45, 0.58, 0.14), Color(0.86, 0.70, 0.16), Color(0.42, 0.16, 0.30), Color(0.30, 0.45, 0.16)]
	for i in 3:
		var c: Color = goods[rng.randi() % goods.size()]; var x := -0.62 + i * 0.62
		for q in 9: 
			var at := Vector3(x + rng.randf_range(-0.2, 0.2), 0.84 + rng.randf_range(0.0, 0.06) + (0.10 if q > 5 else 0.0), rng.randf_range(-0.36, 0.36) * (0.5 if q > 5 else 1.0))
			b.tube(at, at + Vector3(0, 0.11, 0), 0.085, 0.045, 5, c * rng.randf_range(0.8, 1.1), MeshBuf.PLAIN, true)
	b.tube(Vector3(0.75, 0.8, -0.4), Vector3(0.6, 2.35, -0.2), 0.02, 0.02, 4, STEEL, MeshBuf.PLAIN)
	for i in 8:
		var a0 := TAU * i / 8; var a1 := TAU * (i + 1) / 8; var t := Vector3(0.5, 2.45, 0.0)
		var k := MeshBuf.lay([Color(0.72, 0.20, 0.16), Color(0.85, 0.80, 0.68)][i % 2], MeshBuf.CLOTH)
		var e0 := t + Vector3(cos(a0) * 1.25, -0.38, sin(a0) * 1.25); var e1 := t + Vector3(cos(a1) * 1.25, -0.38, sin(a1) * 1.25)
		b.quad(e1, e0, t, t, Vector2(0, 1), Vector2(0.6, 1), Vector2(0.3, 0), Vector2(0.3, 0), k, k); b.quad(e0, e1, t, t, Vector2(0, 1), Vector2(0.6, 1), Vector2(0.3, 0), Vector2(0.3, 0), MeshBuf.shade(k, 0.5), MeshBuf.shade(k, 0.5))
	return o

## Small street shrine with a stepped tower and saffron flag.
func temple() -> Prop:
	var o := Prop.new(); var b := o.solid; var c := Color(0.93, 0.82, 0.66)
	b.box(Vector3(-1.7, 0, -3.2), Vector3(1.7, 0.45, 0.4), Color.WHITE, MeshBuf.STONE, "d"); b.box(Vector3(-1.0, 0, 0.4), Vector3(1.0, 0.22, 0.8), Color.WHITE, MeshBuf.STONE, "d")
	b.box(Vector3(-1.35, 0.45, -3.0), Vector3(1.35, 2.7, -0.9), c, MeshBuf.PLASTER, "df"); b.wall(-1.35, -0.6, 0.45, 2.7, -0.9, c, MeshBuf.PLASTER); b.wall(0.6, 1.35, 0.45, 2.7, -0.9, c, MeshBuf.PLASTER); b.wall(-0.6, 0.6, 2.1, 2.7, -0.9, c, MeshBuf.PLASTER)
	b.box(Vector3(-0.6, 0.45, -1.8), Vector3(0.6, 2.1, -1.75), Color(0.85, 0.40, 0.14), MeshBuf.PLASTER); b.tube(Vector3(0, 0.5, -1.55), Vector3(0, 1.3, -1.55), 0.24, 0.10, 8, Color(0.80, 0.36, 0.10), MeshBuf.PLAIN, true); b.tube(Vector3(0, 1.28, -1.55), Vector3(0, 1.55, -1.55), 0.13, 0.12, 8, Color(0.80, 0.36, 0.10), MeshBuf.PLAIN, true)
	b.quad(Vector3(-0.3, 2.05, -1.1), Vector3(0.3, 2.05, -1.1), Vector3(0.3, 2.05, -1.0), Vector3(-0.3, 2.05, -1.0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, MeshBuf.lay(Color(1, 0.7, 0.4), MeshBuf.LIGHT), MeshBuf.lay(Color(1, 0.7, 0.4), MeshBuf.LIGHT))
	for x: float in [-1.2, 1.2]: b.tube(Vector3(x, 0.45, 0.1), Vector3(x, 2.5, 0.1), 0.10, 0.09, 8, Color(0.85, 0.45, 0.25), MeshBuf.PLASTER)
	b.box(Vector3(-1.5, 2.5, -3.1), Vector3(1.5, 2.72, 0.3), Color(0.90, 0.55, 0.28), MeshBuf.PLASTER)
	var y := 2.72; var r := 1.15
	for i in 6: b.box(Vector3(-r, y, -1.95 - r), Vector3(r, y + 0.42, -1.95 + r), c.lerp(Color(0.90, 0.5, 0.25), 0.35 * (i % 2)), MeshBuf.PLASTER, "d"); y += 0.42; r *= 0.78
	b.tube(Vector3(0, y, -1.95), Vector3(0, y + 0.3, -1.95), 0.18, 0.05, 7, Color(0.85, 0.65, 0.2), MeshBuf.PLAIN, true); b.tube(Vector3(0.25, y - 0.4, -1.95), Vector3(0.25, y + 1.5, -1.95), 0.02, 0.02, 4, STEEL, MeshBuf.PLAIN)
	var k := MeshBuf.lay(Color(0.92, 0.42, 0.08), MeshBuf.CLOTH)
	b.quad(Vector3(0.27, y + 0.8, -1.95), Vector3(1.0, y + 1.05, -1.9), Vector3(1.0, y + 1.1, -1.9), Vector3(0.27, y + 1.45, -1.95), Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.2), Vector2(0, 0.4), k, k); b.quad(Vector3(1.0, y + 1.05, -1.9), Vector3(0.27, y + 0.8, -1.95), Vector3(0.27, y + 1.45, -1.95), Vector3(1.0, y + 1.1, -1.9), Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.2), Vector2(0, 0.4), k, k)
	for i in 2: card(o.leaf, Vector3(-0.6 + i * 1.2, 2.2, 0.32), Vector3(0.6, 0, 0), Vector3(0, 0.42, 0), 12, Color.WHITE, 0.15)
	return o

func bus_stop() -> Prop:
	var o := Prop.new(); var b := o.solid
	for x: float in [-1.7, 1.7]: b.box(Vector3(x - 0.05, 0, -1.0), Vector3(x + 0.05, 2.5, -0.9), STEEL, MeshBuf.PLAIN); b.box(Vector3(x - 0.05, 0, 0.1), Vector3(x + 0.05, 2.4, 0.2), STEEL, MeshBuf.PLAIN)
	b.box(Vector3(-2.0, 2.45, -1.2), Vector3(2.0, 2.56, 0.5), Color(0.50, 0.60, 0.66), MeshBuf.TIN)
	b.box(Vector3(-1.7, 0.6, -0.98), Vector3(0.4, 2.1, -0.94), Color(0.6, 0.62, 0.62), MeshBuf.PLAIN)
	if pack.hoardings.size() > 1:
		var d: Dictionary = pack.hoardings[1]; b.pic(Vector3(-1.65, 0.8, -0.93), Vector3(0.35, 0.8, -0.93), Vector3(0.35, 1.8, -0.93), Vector3(-1.65, 1.8, -0.93), MeshBuf.lay(Color.WHITE, MeshBuf.SIGNS + d.slice), (d.rect as Rect2).grow(-0.002))
	b.box(Vector3(-1.5, 0.42, -0.8), Vector3(1.5, 0.47, -0.4), Color(0.75, 0.75, 0.72), MeshBuf.PLAIN)
	for x: float in [-1.2, 1.2]: b.box(Vector3(x, 0, -0.65), Vector3(x + 0.06, 0.42, -0.55), STEEL, MeshBuf.PLAIN)
	b.tube(Vector3(2.3, 0, 0.2), Vector3(2.3, 3.0, 0.2), 0.035, 0.035, 5, STEEL, MeshBuf.PLAIN); board(b, "bus_stop", Vector3(1.95, 2.2, 0.25), Vector3(2.65, 2.2, 0.25), 0.7)
	return o

func bin() -> MeshBuf:
	var b := MeshBuf.new()
	for x: float in [-0.3, 0.3]: b.tube(Vector3(x, 0.15, 0), Vector3(x, 0.75, 0), 0.19, 0.23, 8, Color(0.16, 0.40, 0.24) if x < 0 else Color(0.16, 0.30, 0.55), MeshBuf.PLAIN); b.tube(Vector3(x, 0, 0), Vector3(x, 0.16, 0), 0.03, 0.03, 4, STEEL, MeshBuf.PLAIN)
	return b

func rubble() -> MeshBuf:
	var b := MeshBuf.new()
	for i in 9: 
		var a := Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.5, 0.5)); var s := rng.randf_range(0.08, 0.2)
		b.box(a, a + Vector3(s * 1.6, s, s), Color.WHITE, MeshBuf.BRICK, "d")
	b.tube(Vector3(0, -0.05, 0), Vector3(0, 0.35, 0), 0.9, 0.1, 8, Color(0.95, 0.9, 0.85), MeshBuf.DIRT)
	return b

# ---- vehicles ----

func wheel(b: MeshBuf, at: Vector3, r: float, hw: float, spoked: bool = false, side: bool = false) -> void:
	## Axle along Z when side is false (carts), along X when true (vehicles).
	var ax := Vector3(hw, 0, 0) if side else Vector3(0, 0, hw)
	b.tube(at - ax, at + ax, r, r, 10, TYRE, MeshBuf.PLAIN, true)
	b.tube(at, at - ax, r, r * 0.97, 10, TYRE, MeshBuf.PLAIN, true)
	var hub := MeshBuf.lay(Color(0.45, 0.45, 0.44) if not spoked else Color(0.4, 0.3, 0.2), MeshBuf.PLAIN)
	for s: float in [-1.0, 1.0]:
		var c := at + ax * s * 1.03; var q := r * 0.60; var x := Vector3(0, 0, q) if side else Vector3(q, 0, 0); var y := Vector3(0, q, 0); var k := 0.7071
		var p := [c + x, c + (x + y) * k, c + y, c + (y - x) * k, c - x, c - (x + y) * k, c - y, c + (x - y) * k]
		for h: Array in [[0, 1, 2, 3], [0, 3, 4, 7], [7, 4, 5, 6]]: b.quad_to(ax * s, p[h[0]], p[h[1]], p[h[2]], p[h[3]], Vector2.ZERO, Vector2(0.1, 0), Vector2(0.1, 0.1), Vector2(0, 0.1), hub, hub)

static func ring(z: float, hw: float, y0: float, y1: float, bulge: float = 0.0, tuck: float = 0.86) -> PackedVector3Array:
	## Rounded box section, clockwise seen from the front (-Z looking back).
	var m := (y0 + y1) * 0.5
	return PackedVector3Array([Vector3(hw * tuck, y0, z), Vector3(hw, y0 + (y1 - y0) * 0.22, z), Vector3(hw + bulge, m, z), Vector3(hw * 0.985, y1 - (y1 - y0) * 0.18, z), Vector3(hw * 0.88, y1, z), Vector3(0, y1 + 0.02, z),
		Vector3(-hw * 0.88, y1, z), Vector3(-hw * 0.985, y1 - (y1 - y0) * 0.18, z), Vector3(-hw - bulge, m, z), Vector3(-hw, y0 + (y1 - y0) * 0.22, z), Vector3(-hw * tuck, y0, z), Vector3(0, y0 - 0.01, z)])

func _lamps(b: MeshBuf, z: float, x: float, y: float, w: float, h: float, front: bool, round_: bool = false) -> void:
	var col := Color(1.0, 0.95, 0.80) if front else Color(0.95, 0.10, 0.06)
	for s: float in [-1.0, 1.0]:
		if x == 0.0 and s > 0: continue
		var c := Vector3(s * x, y, z); var d := -0.03 if front else 0.03
		if round_: b.tube(c, c + Vector3(0, 0, d), w, w * 0.85, 7, col, MeshBuf.LIGHT, true)
		else: b.box(c - Vector3(w, h, absf(d)), c + Vector3(w, h, absf(d)), col, MeshBuf.LIGHT)

func _plate(b: MeshBuf, name: String, y: float, zf: float, zr: float, w: float = 0.36) -> void:
	board(b, name, Vector3(-w * 0.5, y, zr), Vector3(w * 0.5, y, zr), w * 0.42)
	board(b, name, Vector3(w * 0.5, y, zf), Vector3(-w * 0.5, y, zf), w * 0.42)

func car(tall: bool) -> MeshBuf:
	var b := MeshBuf.new(); var W := 0.80; var h := 0.10 if tall else 0.0; var white := Color.WHITE
	b.loft([ring(-1.86, 0.52, 0.34, 0.56), ring(-1.84, 0.66, 0.28, 0.64), ring(-1.70, 0.75, 0.24, 0.74), ring(-1.25, W, 0.22, 0.86 + h, 0.02), ring(-0.80, W + 0.01, 0.22, 0.93 + h, 0.02), ring(0.4, W + 0.01, 0.22, 0.97 + h, 0.02), ring(1.35, W, 0.22, 0.98 + h, 0.02), ring(1.72, 0.76, 0.28, 0.94 + h), ring(1.84, 0.68, 0.34, 0.86 + h), ring(1.86, 0.5, 0.42, 0.7 + h)], white, MeshBuf.PAINT)
	var y := 0.92 + h
	var cabin: Array[PackedVector3Array] = [ring(-0.92, 0.66, y - 0.02, y + 0.02), ring(-0.30, 0.64, y - 0.02, 1.40 + h, 0.02, 1.08), ring(0.0, 0.64, y - 0.02, 1.47 + h, 0.02, 1.08), ring(0.9, 0.63, y - 0.02, 1.46 + h, 0.02, 1.08), ring(1.40, 0.62, y - 0.02, 1.32 + h, 0.02, 1.06), ring(1.72, 0.64, y - 0.02, y + 0.03)]
	var gl := MeshBuf.lay(Color(0.55, 0.6, 0.62), MeshBuf.GLASS); var pt := MeshBuf.lay(white, MeshBuf.PAINT)
	b.loft(cabin, white, MeshBuf.PAINT, true, func(n: Vector3, i: int, j: int) -> Color:
		return pt if n.y > 0.80 or (i >= 1 and i <= 3 and (j == 3 or j == 6)) else gl)
	for x: float in [-0.665, 0.645]:           # pillars
		b.box(Vector3(x, y, 0.33), Vector3(x + 0.02, 1.36 + h, 0.42), Color(0.1, 0.1, 0.1), MeshBuf.PLAIN)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.17, 1.18]:
			b.tube(Vector3(x * 0.60, 0.30, z), Vector3(x * 0.822, 0.30, z), 0.345, 0.345, 12, Color(0.03, 0.03, 0.03), MeshBuf.PLAIN, true); wheel(b, Vector3(x * 0.74, 0.28, z), 0.28, 0.09, false, true)
		b.box(Vector3(x * 0.90 - 0.09, y + 0.02, -0.62), Vector3(x * 0.90 + 0.09, y + 0.15, -0.54), white, MeshBuf.PAINT)
	b.box(Vector3(-0.42, 0.44, -1.875), Vector3(0.42, 0.58, -1.80), Color(0.07, 0.07, 0.07), MeshBuf.PLAIN); b.box(Vector3(-0.70, 0.27, -1.87), Vector3(0.70, 0.36, -1.72), Color(0.10, 0.10, 0.10), MeshBuf.PLAIN); b.box(Vector3(-0.72, 0.32, 1.76), Vector3(0.72, 0.42, 1.88), Color(0.10, 0.10, 0.10), MeshBuf.PLAIN)
	_lamps(b, -1.76, 0.58, 0.64, 0.13, 0.055, true); _lamps(b, 1.79, 0.62, 0.78 + h, 0.07, 0.12, false); _plate(b, "plate_a" if tall else "plate_b", 0.42, -1.89, 1.89)
	return b

func auto() -> MeshBuf:
	var b := MeshBuf.new(); var g := Color(0.14, 0.36, 0.20); var yel := Color(0.86, 0.66, 0.12)
	## Tub, nose, canvas hood. Three wheels.
	b.loft([ring(-1.30, 0.16, 0.40, 0.72), ring(-1.24, 0.27, 0.34, 0.92), ring(-1.05, 0.42, 0.30, 1.0), ring(-0.80, 0.55, 0.27, 0.96), ring(-0.55, 0.62, 0.26, 0.52)], g, MeshBuf.PLAIN)
	b.loft([ring(-0.60, 0.61, 0.25, 0.42), ring(0.15, 0.64, 0.25, 0.44)], g, MeshBuf.PLAIN)
	b.loft([ring(0.12, 0.65, 0.25, 0.80), ring(0.9, 0.66, 0.26, 0.86), ring(1.22, 0.63, 0.30, 0.86), ring(1.33, 0.55, 0.36, 0.80)], g, MeshBuf.PLAIN); b.quad(Vector3(0.5, 0.36, 1.33), Vector3(-0.5, 0.36, 1.33), Vector3(-0.5, 0.80, 1.33), Vector3(0.5, 0.80, 1.33), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, MeshBuf.lay(g, 0), MeshBuf.lay(g, 0)); b.quad(Vector3(-0.5, 0.36, 1.331), Vector3(0.5, 0.36, 1.331), Vector3(0.5, 0.80, 1.331), Vector3(-0.5, 0.80, 1.331), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, MeshBuf.lay(g, 0), MeshBuf.lay(g, 0))
	var black := Color(0.09, 0.09, 0.09)
	b.loft([ring(-0.98, 0.50, 1.52, 1.60), ring(-0.80, 0.60, 1.52, 1.69), ring(0.2, 0.64, 1.52, 1.75), ring(1.0, 0.64, 1.50, 1.73), ring(1.26, 0.58, 1.46, 1.62)], yel, MeshBuf.CLOTH)
	b.box(Vector3(-0.62, 0.82, 1.18), Vector3(0.62, 1.55, 1.24), yel * 0.9, MeshBuf.CLOTH); b.pic(Vector3(-0.28, 1.12, 1.25), Vector3(0.28, 1.12, 1.25), Vector3(0.28, 1.40, 1.25), Vector3(-0.28, 1.40, 1.25), MeshBuf.lay(Color(0.4, 0.4, 0.4), MeshBuf.GLASS))
	for x: float in [-0.64, 0.61]: b.box(Vector3(x, 0.8, 0.72), Vector3(x + 0.03, 1.54, 1.2), black, MeshBuf.CLOTH); b.tube(Vector3(x, 0.42, 0.1), Vector3(x * 0.98, 1.55, 0.05), 0.02, 0.02, 4, black, MeshBuf.PLAIN); b.tube(Vector3(x * 0.85, 0.94, -0.92), Vector3(x * 0.88, 1.55, -0.82), 0.02, 0.02, 4, black, MeshBuf.PLAIN)
	b.quad(Vector3(0.50, 0.96, -1.0), Vector3(-0.50, 0.96, -1.0), Vector3(-0.50, 1.53, -0.84), Vector3(0.50, 1.53, -0.84), Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), MeshBuf.lay(Color(0.5, 0.55, 0.58), MeshBuf.GLASS), MeshBuf.lay(Color(0.8, 0.85, 0.9), MeshBuf.GLASS))
	b.box(Vector3(-0.56, 0.42, 0.55), Vector3(0.56, 0.72, 1.05), Color(0.28, 0.10, 0.08), MeshBuf.PLAIN); b.box(Vector3(-0.56, 0.72, 0.98), Vector3(0.56, 1.20, 1.12), Color(0.28, 0.10, 0.08), MeshBuf.PLAIN); b.box(Vector3(-0.35, 0.42, -0.25), Vector3(0.35, 0.68, 0.05), Color(0.12, 0.12, 0.12), MeshBuf.PLAIN)
	person(b, Vector3(0, 0.68, -0.12), Color(0.46, 0.40, 0.28), Color(0.40, 0.34, 0.24), true, false)
	wheel(b, Vector3(0, 0.23, -1.02), 0.23, 0.05, false, true); wheel(b, Vector3(-0.55, 0.23, 0.98), 0.23, 0.055, false, true); wheel(b, Vector3(0.55, 0.23, 0.98), 0.23, 0.055, false, true)
	_lamps(b, -1.28, 0.0, 0.78, 0.10, 0.10, true, true); _lamps(b, 1.34, 0.50, 0.66, 0.06, 0.05, false); _plate(b, "plate_taxi_a", 0.42, -1.33, 1.35, 0.32); board(b, "vehicle_back", Vector3(-0.22, 0.86, 1.252), Vector3(0.22, 0.86, 1.252), 0.24)
	return b

func person(b: MeshBuf, hip: Vector3, shirt: Color, legs: Color, seated: bool, scarf: bool) -> void:
	var skin_ := Color(0.42, 0.27, 0.18)
	var sh := hip + Vector3(0, 0.50, -0.06 if seated else -0.12)
	b.loft([PackedVector3Array(_oval(hip, 0.17, 0.12)), PackedVector3Array(_oval(hip.lerp(sh, 0.55), 0.17, 0.12)), PackedVector3Array(_oval(sh, 0.20, 0.10)), PackedVector3Array(_oval(sh + Vector3(0, 0.07, 0), 0.07, 0.06))], shirt, MeshBuf.CLOTH)
	var head := sh + Vector3(0, 0.23, -0.02)
	b.loft([PackedVector3Array(_oval(head - Vector3(0, 0.13, 0), 0.055, 0.06)), PackedVector3Array(_oval(head - Vector3(0, 0.05, 0), 0.085, 0.10)), PackedVector3Array(_oval(head + Vector3(0, 0.03, 0), 0.088, 0.105))], skin_ if not scarf else shirt.lightened(0.3), MeshBuf.PLAIN)
	b.loft([PackedVector3Array(_oval(head + Vector3(0, 0.0, 0.01), 0.096, 0.115)), PackedVector3Array(_oval(head + Vector3(0, 0.08, 0.01), 0.085, 0.10)), PackedVector3Array(_oval(head + Vector3(0, 0.125, 0.01), 0.02, 0.02))], Color(0.05, 0.04, 0.04) if not scarf else shirt.lightened(0.3), MeshBuf.PLAIN)
	for s: float in [-1.0, 1.0]:
		var hand := hip + Vector3(s * 0.26, 0.26, -0.46); var el := sh + Vector3(s * 0.26, -0.24, -0.10)
		b.tube(sh + Vector3(s * 0.18, 0, 0), el, 0.055, 0.045, 5, shirt, MeshBuf.CLOTH); b.tube(el, hand, 0.04, 0.03, 5, skin_, MeshBuf.PLAIN)
		var knee := hip + Vector3(s * 0.15, -0.02, -0.42); var foot := hip + Vector3(s * 0.17, -0.44, -0.30)
		b.tube(hip + Vector3(s * 0.08, 0.0, 0), knee, 0.085, 0.065, 5, legs, MeshBuf.CLOTH); b.tube(knee, foot, 0.06, 0.045, 5, legs, MeshBuf.CLOTH); b.box(foot + Vector3(-0.045, -0.05, -0.16), foot + Vector3(0.045, 0.02, 0.07), Color(0.12, 0.09, 0.07), MeshBuf.PLAIN)

func _oval(c: Vector3, rx: float, rz: float) -> Array:
	## Clockwise order that loft() expects for rings stacked upwards.
	var o := []
	for i in 8: var a := -TAU * i / 8.0; o.append(c + Vector3(cos(a) * rx, 0, sin(a) * rz))
	return o

func bike(rider: bool) -> MeshBuf:
	var b := MeshBuf.new(); var dk := Color(0.10, 0.10, 0.10)
	wheel(b, Vector3(0, 0.30, -0.64), 0.30, 0.045, false, true); wheel(b, Vector3(0, 0.30, 0.64), 0.30, 0.05, false, true)
	b.box(Vector3(-0.13, 0.26, -0.22), Vector3(0.13, 0.58, 0.22), Color(0.35, 0.35, 0.35), MeshBuf.PLAIN); b.tube(Vector3(0.14, 0.32, 0.0), Vector3(0.17, 0.36, 0.85), 0.045, 0.055, 6, Color(0.62, 0.62, 0.60), MeshBuf.PLAIN, true)
	b.loft([ring(-0.42, 0.06, 0.66, 0.80), ring(-0.30, 0.13, 0.60, 0.90), ring(-0.02, 0.13, 0.62, 0.88), ring(0.10, 0.08, 0.64, 0.80)], Color.WHITE, MeshBuf.PAINT); b.loft([ring(0.05, 0.10, 0.70, 0.78), ring(0.30, 0.13, 0.70, 0.79), ring(0.72, 0.12, 0.74, 0.83), ring(0.82, 0.06, 0.76, 0.82)], dk, MeshBuf.PLAIN); b.loft([ring(0.15, 0.07, 0.56, 0.72), ring(0.55, 0.10, 0.58, 0.74), ring(0.88, 0.05, 0.68, 0.76)], Color.WHITE, MeshBuf.PAINT)
	for x: float in [-0.07, 0.07]: b.tube(Vector3(x, 0.30, -0.64), Vector3(x, 0.92, -0.42), 0.022, 0.026, 5, Color(0.6, 0.6, 0.6), MeshBuf.PLAIN); b.tube(Vector3(x * 1.3, 0.30, 0.64), Vector3(x * 1.3, 0.66, 0.42), 0.02, 0.02, 4, dk, MeshBuf.PLAIN)
	b.tube(Vector3(-0.34, 1.0, -0.34), Vector3(0.34, 1.0, -0.34), 0.018, 0.018, 5, dk, MeshBuf.PLAIN); b.box(Vector3(-0.055, 0.60, -0.80), Vector3(0.055, 0.63, -0.45), Color.WHITE, MeshBuf.PAINT)
	b.loft([ring(-0.60, 0.07, 0.80, 0.94), ring(-0.50, 0.10, 0.78, 0.98), ring(-0.38, 0.08, 0.80, 1.02)], dk, MeshBuf.PLAIN); _lamps(b, -0.60, 0.0, 0.87, 0.065, 0.06, true, true); _lamps(b, 0.90, 0.0, 0.72, 0.05, 0.035, false); _plate(b, "plate_b", 0.50, -0.83, 0.93, 0.20)
	if rider: person(b, Vector3(0, 0.80, 0.22), Color(0.75, 0.74, 0.68), Color(0.16, 0.18, 0.26), false, false)
	return b

func scooter(rider: bool) -> MeshBuf:
	var b := MeshBuf.new(); var dk := Color(0.10, 0.10, 0.10)
	wheel(b, Vector3(0, 0.22, -0.62), 0.22, 0.05, false, true); wheel(b, Vector3(0, 0.22, 0.62), 0.22, 0.055, false, true)
	b.loft([ring(-0.74, 0.05, 0.40, 0.46), ring(-0.62, 0.09, 0.40, 0.50), ring(-0.44, 0.06, 0.34, 0.52)], Color.WHITE, MeshBuf.PAINT)
	b.loft([ring(-0.52, 0.12, 0.38, 0.92), ring(-0.42, 0.21, 0.28, 0.90), ring(-0.34, 0.19, 0.26, 0.80)], Color.WHITE, MeshBuf.PAINT); b.box(Vector3(-0.17, 0.25, -0.40), Vector3(0.17, 0.31, 0.12), dk, MeshBuf.PLAIN)
	b.loft([ring(0.08, 0.14, 0.28, 0.66), ring(0.30, 0.19, 0.30, 0.70), ring(0.68, 0.17, 0.42, 0.74), ring(0.90, 0.07, 0.58, 0.72)], Color.WHITE, MeshBuf.PAINT); b.loft([ring(0.04, 0.12, 0.68, 0.74), ring(0.28, 0.15, 0.69, 0.78), ring(0.78, 0.13, 0.73, 0.82), ring(0.88, 0.06, 0.74, 0.80)], dk, MeshBuf.PLAIN)
	b.loft([ring(-0.52, 0.08, 0.90, 1.0), ring(-0.42, 0.15, 0.88, 1.06), ring(-0.32, 0.10, 0.90, 1.04)], Color.WHITE, MeshBuf.PAINT); b.tube(Vector3(-0.34, 0.99, -0.34), Vector3(0.34, 0.99, -0.34), 0.018, 0.018, 5, dk, MeshBuf.PLAIN)
	_lamps(b, -0.52, 0.0, 0.95, 0.06, 0.04, true, true); _lamps(b, 0.90, 0.0, 0.65, 0.07, 0.035, false); _plate(b, "plate_a", 0.44, -0.78, 0.93, 0.20)
	if rider: person(b, Vector3(0, 0.78, 0.30), Color(0.70, 0.28, 0.42), Color(0.86, 0.82, 0.74), true, true)
	return b

func bus() -> MeshBuf:
	var b := MeshBuf.new(); var W := 1.18; var z0 := -4.5; var z1 := 4.4; var red := Color(0.68, 0.13, 0.10); var cream := Color(0.84, 0.78, 0.64)
	b.box(Vector3(-W, 0.36, z0), Vector3(W, 1.25, z1), red, MeshBuf.PLAIN); b.box(Vector3(-W, 1.25, z0), Vector3(W, 1.33, z1), cream, MeshBuf.PLAIN, "ud"); b.box(Vector3(-W + 0.03, 1.33, z0 + 0.05), Vector3(W - 0.03, 2.25, z1 - 0.03), Color(0.7, 0.75, 0.78), MeshBuf.GLASS, "ud")
	b.box(Vector3(-W, 2.25, z0), Vector3(W, 2.78, z1), cream, MeshBuf.PLAIN); b.box(Vector3(-W + 0.12, 2.78, z0 + 0.15), Vector3(W - 0.12, 2.88, z1 - 0.15), cream * 0.9, MeshBuf.PLAIN)
	for i in 9:
		for x: float in [-W, W - 0.04]: b.box(Vector3(x, 1.33, z0 + 0.9 + i * 0.95), Vector3(x + 0.04, 2.25, z0 + 1.0 + i * 0.95), red, MeshBuf.PLAIN)
	for x: float in [-W, W - 0.08]: b.box(Vector3(x, 1.3, z0), Vector3(x + 0.08, 2.3, z0 + 0.08), cream, MeshBuf.PLAIN)
	b.box(Vector3(-0.03, 1.3, z0), Vector3(0.03, 2.3, z0 + 0.06), Color(0.1, 0.1, 0.1), MeshBuf.PLAIN)
	for x: float in [-1.0, 1.0]:
		for z: float in [-2.9, 2.5]: b.tube(Vector3(x * 0.8, 0.48, z), Vector3(x * (W + 0.012), 0.48, z), 0.58, 0.58, 12, Color(0.03, 0.03, 0.03), MeshBuf.PLAIN, true); wheel(b, Vector3(x * 1.06, 0.46, z), 0.46, 0.13, false, true)
	board(b, "dest_a", Vector3(0.55, 2.28, z0 - 0.02), Vector3(-0.55, 2.28, z0 - 0.02), 0.46); board(b, "dest_b", Vector3(-0.3, 1.5, z1 + 0.02), Vector3(0.3, 1.5, z1 + 0.02), 0.5)
	b.box(Vector3(-W - 0.01, 0.38, z0 - 0.08), Vector3(W + 0.01, 0.62, z0 + 0.1), Color(0.14, 0.14, 0.14), MeshBuf.PLAIN); b.box(Vector3(-W, 0.38, z1 - 0.1), Vector3(W, 0.60, z1 + 0.06), Color(0.14, 0.14, 0.14), MeshBuf.PLAIN)
	_lamps(b, z0 - 0.03, 0.90, 0.86, 0.13, 0.10, true); _lamps(b, z1 + 0.01, 0.98, 0.95, 0.09, 0.14, false); _plate(b, "plate_taxi_b", 0.66, z0 - 0.1, z1 + 0.08, 0.5)
	return b

func tempo() -> MeshBuf:
	## Small goods carrier with a load under tarpaulin.
	var b := MeshBuf.new()
	b.loft([ring(-1.86, 0.55, 0.40, 0.95), ring(-1.80, 0.68, 0.32, 1.02), ring(-1.55, 0.72, 0.30, 1.10), ring(-0.62, 0.72, 0.30, 1.12), ring(-0.58, 0.70, 0.34, 1.08)], Color.WHITE, MeshBuf.PAINT)
	var gl := MeshBuf.lay(Color(0.55, 0.6, 0.62), MeshBuf.GLASS); var pt := MeshBuf.lay(Color.WHITE, MeshBuf.PAINT)
	b.loft([ring(-1.62, 0.62, 1.06, 1.12), ring(-1.30, 0.64, 1.06, 1.72, 0, 1.06), ring(-0.66, 0.64, 1.06, 1.76, 0, 1.06), ring(-0.60, 0.62, 1.08, 1.70)], Color.WHITE, MeshBuf.PAINT, true, func(n: Vector3, i: int, _j: int) -> Color: return pt if n.y > 0.8 or i == 2 else gl)
	b.box(Vector3(-0.76, 0.55, -0.55), Vector3(0.76, 0.66, 1.75), Color(0.35, 0.35, 0.35), MeshBuf.PLAIN)
	for f: Array in [[Vector3(-0.76, 0.66, -0.55), Vector3(-0.72, 1.02, 1.75)], [Vector3(0.72, 0.66, -0.55), Vector3(0.76, 1.02, 1.75)], [Vector3(-0.72, 0.66, 1.71), Vector3(0.72, 1.02, 1.75)]]: b.box(f[0], f[1], Color.WHITE, MeshBuf.PAINT)
	b.loft([ring(-0.50, 0.55, 0.7, 1.25), ring(-0.3, 0.68, 0.7, 1.5), ring(0.7, 0.70, 0.7, 1.62), ring(1.5, 0.66, 0.7, 1.42), ring(1.66, 0.5, 0.7, 1.1)], Color(0.25, 0.38, 0.52), MeshBuf.CLOTH)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.25, 1.1]: wheel(b, Vector3(x * 0.66, 0.29, z), 0.29, 0.08, false, true)
	_lamps(b, -1.80, 0.52, 0.72, 0.09, 0.07, true); _lamps(b, 1.77, 0.66, 0.60, 0.06, 0.05, false); _plate(b, "plate_taxi_b", 0.40, -1.89, 1.78, 0.36); b.box(Vector3(-0.70, 0.36, -1.90), Vector3(0.70, 0.48, -1.76), Color(0.12, 0.12, 0.12), MeshBuf.PLAIN)
	return b

func cow() -> MeshBuf:
	var b := MeshBuf.new(); var L := MeshBuf.COW; var w := Color(0.80, 0.74, 0.64); var g := Color(0.42, 0.37, 0.32)
	var o := func(z: float, y: float, rx: float, ry: float) -> PackedVector3Array:
		var r: PackedVector3Array = []
		for i in 9: var a := -PI * 0.5 + TAU * i / 9.0; r.append(Vector3(cos(a) * rx, y + sin(a) * ry, z))
		return r
	b.loft([o.call(-0.70, 1.12, 0.13, 0.20), o.call(-0.52, 1.08, 0.24, 0.32), o.call(-0.30, 1.14, 0.27, 0.42), o.call(0.10, 1.03, 0.31, 0.36), o.call(0.50, 1.04, 0.28, 0.32), o.call(0.78, 1.12, 0.20, 0.22), o.call(0.88, 1.14, 0.06, 0.08)], w, L)
	b.loft([o.call(-1.18, 1.38, 0.10, 0.10), o.call(-1.02, 1.36, 0.12, 0.14), o.call(-0.62, 1.14, 0.15, 0.24)], w, L); b.loft([o.call(-1.52, 1.16, 0.06, 0.06), o.call(-1.46, 1.18, 0.085, 0.085), o.call(-1.25, 1.34, 0.115, 0.13), o.call(-1.08, 1.42, 0.10, 0.10), o.call(-1.04, 1.42, 0.02, 0.02)], w * 0.95, L); b.box(Vector3(-0.06, 1.10, -1.55), Vector3(0.06, 1.20, -1.49), Color(0.18, 0.14, 0.12), MeshBuf.PLAIN)
	for s: float in [-1.0, 1.0]:
		b.tube(Vector3(s * 0.07, 1.50, -1.12), Vector3(s * 0.20, 1.66, -1.10), 0.03, 0.022, 5, g, L); b.tube(Vector3(s * 0.20, 1.66, -1.10), Vector3(s * 0.17, 1.86, -1.06), 0.022, 0.006, 5, g, L); b.box(Vector3(s * 0.19 - 0.09, 1.36, -1.12), Vector3(s * 0.19 + 0.09, 1.43, -1.05), g, L)
		for z: float in [-0.48, 0.66]: b.tube(Vector3(s * 0.15, 0.92, z), Vector3(s * 0.15, 0.45, z), 0.09, 0.05, 6, w * 0.95, L); b.tube(Vector3(s * 0.15, 0.45, z), Vector3(s * 0.15, 0.0, z), 0.048, 0.055, 6, w * 0.8, L)
	b.tube(Vector3(0, 1.22, 0.86), Vector3(0, 0.62, 0.98), 0.025, 0.018, 4, w, L); b.tube(Vector3(0, 0.62, 0.98), Vector3(0, 0.42, 0.99), 0.045, 0.02, 4, g, L)
	return b

## Far-away person: 0 shirt and trousers, 1 sari, 2 kurta, 3 salwar with scarf. About 170 quads. Legs swing in the shader.
func walker(kind: int) -> MeshBuf:
	var b := MeshBuf.new(); var sk := Color(0.42, 0.27, 0.18); var hip := 0.88; var sh := 1.36
	var oval := func(y: float, rx: float, rz: float, z: float = 0.0) -> PackedVector3Array: return PackedVector3Array(_oval(Vector3(0, y, z), rx, rz))
	var legs: Color = [Color(0.16, 0.17, 0.22), Color.WHITE, Color(0.80, 0.77, 0.70), Color(0.75, 0.70, 0.62)][kind]
	if kind == 1:
		b.loft([oval.call(0.06, 0.24, 0.22), oval.call(0.45, 0.20, 0.18), oval.call(hip, 0.18, 0.14)], Color.WHITE, MeshBuf.PAINT)
		b.loft([oval.call(hip - 0.02, 0.18, 0.14), oval.call(1.05, 0.15, 0.11), oval.call(sh, 0.18, 0.10), oval.call(sh + 0.07, 0.07, 0.06)], Color(0.8, 0.7, 0.75), MeshBuf.PAINT)
		b.quad(Vector3(0.12, 0.5, 0.16), Vector3(-0.06, 0.5, 0.17), Vector3(-0.14, sh + 0.04, 0.11), Vector3(0.05, sh + 0.05, 0.11), Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.6), Vector2(0, 0.6), MeshBuf.lay(Color.WHITE, MeshBuf.PAINT), MeshBuf.lay(Color.WHITE, MeshBuf.PAINT))
	else:
		for s: float in [-0.085, 0.085]: b.tube(Vector3(s, 0.06, 0.02), Vector3(s, 0.46, 0.0), 0.055, 0.07, 6, legs, MeshBuf.COW); b.tube(Vector3(s, 0.46, 0.0), Vector3(s, hip, 0.0), 0.07, 0.09, 6, legs, MeshBuf.COW); b.box(Vector3(s - 0.045, 0.0, -0.17), Vector3(s + 0.045, 0.07, 0.07), Color(0.12, 0.09, 0.07), MeshBuf.COW)
		var hem := hip - 0.04 if kind == 0 else 0.55
		b.loft([oval.call(hem, 0.18 if kind == 0 else 0.23, 0.13 if kind == 0 else 0.17), oval.call(1.05, 0.165, 0.12), oval.call(sh, 0.20, 0.105), oval.call(sh + 0.07, 0.07, 0.06)], Color.WHITE, MeshBuf.PAINT)
	for s: float in [-1.0, 1.0]: b.tube(Vector3(s * 0.18, sh, 0), Vector3(s * 0.24, 1.10, 0.02), 0.055, 0.045, 5, Color.WHITE, MeshBuf.PAINT); b.tube(Vector3(s * 0.24, 1.10, 0.02), Vector3(s * 0.23, 0.84, -0.07), 0.038, 0.03, 5, sk, MeshBuf.PLAIN)
	b.loft([oval.call(sh + 0.05, 0.05, 0.055), oval.call(sh + 0.13, 0.075, 0.09, -0.01), oval.call(sh + 0.24, 0.085, 0.10, -0.01), oval.call(sh + 0.30, 0.04, 0.05, -0.01)], sk, MeshBuf.PLAIN)
	var hair := Color(0.05, 0.04, 0.04)
	b.loft([oval.call(sh + 0.14, 0.085, 0.09, 0.025), oval.call(sh + 0.24, 0.095, 0.105, 0.012), oval.call(sh + 0.32, 0.03, 0.035, 0.0)], hair, MeshBuf.PLAIN)
	if kind == 1 or kind == 3: b.tube(Vector3(0, sh + 0.16, 0.11), Vector3(0, sh - (0.02 if kind == 1 else 0.3), 0.13), 0.05, 0.03, 5, hair, MeshBuf.PLAIN)
	return b
