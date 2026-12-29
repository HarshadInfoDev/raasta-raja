class_name RopeField
extends Node3D
## Overhead wires, paper bunting and strings of bulbs. Every segment is one MultiMesh instance laid on a sagging
## curve. The few ropes nearest the player run a small Verlet simulation in arrays made once; the rest stand still.

const SEG := 8
const LIVE := 8
const RANGE := 30.0
class Rope:
	var a: Vector3
	var b: Vector3
	var sag: float
	var mm: MultiMesh
	var first: int
	var rest: float
	var loose: float                ## how much wind it takes
	var slot: int = -1
var ropes: Array[Rope] = []
var target: Node3D
var live := true: set = set_live
var _slots: Array[Rope] = []
var _p: PackedVector3Array = []
var _q: PackedVector3Array = []
var _t := 0.0
var _scan := 0.0

func add(list: Array, mesh: Mesh, mat: Material, loose: float, layers_: int = 1) -> void:
	if list.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = list.size() * SEG
	var i := 0
	for l: Array in list:
		var r := Rope.new(); r.a = l[0]; r.b = l[1]; r.sag = l[2]; r.mm = mm; r.first = i; r.loose = loose; i += SEG
		for k in SEG: r.rest += _curve(r, k).distance_to(_curve(r, k + 1))
		r.rest /= SEG
		ropes.append(r); _lay(r)
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = mat; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.layers = layers_
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)

func _ready() -> void:
	_p.resize(LIVE * (SEG + 1)); _q.resize(LIVE * (SEG + 1)); _slots.resize(LIVE)

func set_live(on: bool) -> void:
	live = on
	if not on:
		for i in _slots.size(): if _slots[i] != null: _release(i)

func _curve(r: Rope, k: int) -> Vector3:
	var t := float(k) / SEG
	return r.a.lerp(r.b, t) - Vector3(0, r.sag * 4.0 * t * (1.0 - t), 0)

static func _seg(a: Vector3, b: Vector3) -> Transform3D:
	var z := b - a; var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length_squared() > 1e-8 else Vector3.RIGHT
	return Transform3D(Basis(x, Vector3.UP, z), a)

func _lay(r: Rope) -> void:
	for k in SEG: r.mm.set_instance_transform(r.first + k, _seg(_curve(r, k), _curve(r, k + 1)))

func _release(i: int) -> void:
	_lay(_slots[i]); _slots[i].slot = -1; _slots[i] = null

func _process(dt: float) -> void:
	if not live or target == null or ropes.is_empty(): return
	_scan -= dt
	if _scan <= 0.0: _scan = 0.7; _rescan()
	_t += dt
	var h := minf(dt, 0.033)
	var gust := 0.5 + 0.5 * sin(_t * 0.7) * sin(_t * 0.31 + 1.0)
	for i in LIVE:
		var r := _slots[i]
		if r == null: continue
		var o := i * (SEG + 1)
		var wind := Vector3(sin(_t * 1.9 + i) * 0.6 + gust, 0.25 * sin(_t * 3.1 + i * 2.0), cos(_t * 1.3 + i * 1.7) * 0.7) * r.loose
		for k in range(1, SEG):
			var p := _p[o + k]; var v := (p - _q[o + k]) * 0.985
			_q[o + k] = p; _p[o + k] = p + v + (Vector3(0, -9.8, 0) + wind * (1.0 + 0.4 * sin(_t * 5.0 + k))) * h * h
		for it in 6:
			for k in SEG:
				var a := _p[o + k]; var b := _p[o + k + 1]; var d := b - a; var l := d.length()
				var c := d * ((l - r.rest) / maxf(l, 0.001))
				if k == 0: _p[o + 1] = b - c
				elif k == SEG - 1: _p[o + k] = a + c
				else: _p[o + k] = a + c * 0.5; _p[o + k + 1] = b - c * 0.5
		for k in SEG: r.mm.set_instance_transform(r.first + k, _seg(_p[o + k], _p[o + k + 1]))

func _rescan() -> void:
	var at := target.global_position
	for i in LIVE:
		if _slots[i] != null and _dist(_slots[i], at) > RANGE + 4.0: _release(i)
	for i in LIVE:
		if _slots[i] != null: continue
		var best: Rope = null; var bd := RANGE
		for r in ropes:
			if r.slot >= 0: continue
			var d := _dist(r, at) / (0.35 + r.loose * 0.1)
			if d < bd: bd = d; best = r
		if best == null: return
		best.slot = i; _slots[i] = best
		for k in SEG + 1: _p[i * (SEG + 1) + k] = _curve(best, k); _q[i * (SEG + 1) + k] = _curve(best, k)

func _dist(r: Rope, at: Vector3) -> float: return ((r.a + r.b) * 0.5).distance_to(at)
