class_name SceneActor
extends RefCounted
## One person at an accident: a pedestrian lent by CrowdField, or a police officer or paramedic of our own.
## Works through a short list of steps: go somewhere, do something, face something, call something.
## Steps are data, so people can be told new things at any time and nobody is a script that must run to its end.

const WALK := 1.3
const RUN := 2.7

var walker: CrowdField.Walker      ## a pedestrian, or
var body: HumanAvatar              ## a body of our own
var crowd: CrowdField
var role := ""                     ## victim, caller, helper, filmer, curious, scared, officer, medic, driver
var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var steps: Array[Array] = []       ## [kind, ...]
var clip := "idle"
var left := 0.0                    ## seconds of the present step
var attached := false              ## sits or lies on something that carries the figure itself
var ride: Node3D                   ## while set, the person is carried along by this node
## Set on a bridge: moves a point back between the parapets.
var firm := Callable()
var _led := false                 ## the figure is leading just now
var _shown := ""
var _shown_v := -1.0


static func of_walker(k: CrowdField.Walker, c: CrowdField, p_role: String) -> SceneActor:
	var a := SceneActor.new()
	a.walker = k; a.crowd = c; a.role = p_role; a.pos = k.pos; a.yaw = k.yaw
	return a


static func of_body(b: HumanAvatar, p_role: String, at: Vector3, p_yaw: float) -> SceneActor:
	var a := SceneActor.new()
	a.body = b; a.role = p_role; a.pos = at; a.yaw = p_yaw
	return a


func go(to: Vector3, mps: float = WALK) -> SceneActor: steps.append(["go", to, mps]); return self
func act(what: String, seconds: float) -> SceneActor: steps.append(["act", what, seconds]); return self
func face(at: Vector3) -> SceneActor: steps.append(["face", at]); return self
func then(what: Callable) -> SceneActor: steps.append(["then", what]); return self
## A clip that moves the person by itself (fall, stumble, getting up): the figure leads and we follow until it is done.
func own(start: Callable, is_over: Callable, limit: float) -> SceneActor: steps.append(["own", start, is_over, limit]); return self
func fall(push: Vector3) -> SceneActor: return own(func(f: HumanAvatar) -> void: f.fall(f.fall_side(push)), func(f: HumanAvatar) -> bool: return f.current_anim == "lie", 4.0)
func stumble() -> SceneActor: return own(func(f: HumanAvatar) -> void: f.play("stumble"), func(f: HumanAvatar) -> bool: return f.current_anim == "idle", 3.0)
func sit_up() -> SceneActor: return own(func(f: HumanAvatar) -> void: f.play("sit_up"), func(f: HumanAvatar) -> bool: return f.current_anim == "sit_hurt", 4.0)
func get_up() -> SceneActor: return own(func(f: HumanAvatar) -> void: if f.is_down(): f.get_up(), func(f: HumanAvatar) -> bool: return not f.is_down() and f.current_anim == "idle", 8.0)
func busy() -> bool: return not steps.is_empty()
func stop() -> SceneActor: steps.clear(); left = 0.0; _led = false; return self


## The person's own figure close to the camera; pedestrians far away have none.
func figure() -> HumanAvatar:
	return body if body != null else (walker.twin as HumanAvatar if walker != null else null)


func tick(dt: float) -> void:
	speed = 0.0
	var guard := 0
	while not steps.is_empty() and guard < 4:
		guard += 1
		var s: Array = steps[0]
		match s[0]:
			"then": steps.pop_front(); (s[1] as Callable).call()
			"own":
				var f := figure()
				if f == null:      # too far away to be seen in detail
					clip = "idle"; steps.pop_front(); continue
				if left <= 0.0: _place(f); left = s[3]; _led = true; (s[1] as Callable).call(f)
				left -= dt
				if firm.is_valid(): f.global_position = _firm(f.global_position)
				pos = f.global_position; pos.y = _ground(pos.y); yaw = f.global_rotation.y; clip = f.current_anim; _shown = clip
				if left > 0.0 and not (s[2] as Callable).call(f): break
				left = 0.0; _led = false; steps.pop_front()
			"face":
				var d: Vector3 = s[1] - pos
				if Vector2(d.x, d.z).length() < 0.05 or _turn(atan2(-d.x, -d.z), dt): steps.pop_front()
				else: clip = "idle"; break
			"go":
				if _walk(s[1], s[2], dt): steps.pop_front()
				else: break
			"act":
				if left <= 0.0: left = s[2]; clip = s[1]
				left -= dt
				if left > 0.0: break
				left = 0.0; steps.pop_front()
	if steps.is_empty() and speed == 0.0 and clip in ["walk", "run", "limp"]: clip = "idle"
	_show()


var _floor := 0.0
func _ground(y: float) -> float: return _floor if absf(y - _floor) > 0.4 else y
func _place(f: HumanAvatar) -> void: _floor = pos.y; f.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)


func _turn(want: float, dt: float) -> bool:
	yaw = rotate_toward(yaw, want, 4.0 * dt)
	return absf(angle_difference(yaw, want)) < 0.06


func _firm(p: Vector3) -> Vector3: return firm.call(p) if firm.is_valid() else p


func _walk(to: Vector3, mps: float, dt: float) -> bool:
	to = _firm(to)
	var d := Vector3(to.x - pos.x, 0.0, to.z - pos.z); var l := d.length()
	if l < 0.10: return true
	var want := atan2(-d.x, -d.z)
	yaw = rotate_toward(yaw, want, 5.0 * dt)
	var along := clampf(cos(angle_difference(yaw, want)), 0.0, 1.0)
	speed = mps * along * along
	var m := minf(speed * dt, l)
	pos += d / l * m
	pos.y = move_toward(pos.y, to.y, 0.5 * dt)
	clip = "limp" if mps < 0.9 else ("run" if mps > 2.2 else "walk")
	return false


func _show() -> void:
	if _led or attached:
		var g := figure()
		if g != null: pos = g.global_position if not attached else pos
		if walker != null: walker.pos = pos; walker.yaw = yaw; walker.v = 0.0; walker.xf = Transform3D(Basis(Vector3.UP, yaw), pos)
		return
	if ride != null and is_instance_valid(ride):
		pos = ride.global_position; yaw = ride.global_rotation.y
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var changed := clip != _shown or absf(speed - _shown_v) > 0.1
	_shown = clip; _shown_v = speed
	var f := figure()
	if walker != null:
		walker.pos = pos; walker.yaw = yaw; walker.v = speed; walker.xf = xf
		if changed or f != null and f.current_anim == "": crowd.look.pose(walker, clip, speed)
		if walker.twin != null: walker.twin.global_transform = xf
		return
	if changed:
		body.play(clip if HumanAvatar.ANIMS.has(clip) else "idle")
		if speed > 0.1: body.set_ground_speed(speed)
	body.global_transform = xf
