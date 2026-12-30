class_name CityChunks
extends RefCounted
## Buckets geometry by place so the camera only draws what it can see. The far set is always there, the near
## set (railings, shutters, parked scooters, small props) disappears with distance.

class Bucket:
	var city := MeshBuf.new()
	var ground := MeshBuf.new()   ## pavements, kerbs, medians, embankment, earth
	var masses := MeshBuf.new()   ## one plain block per building for the far haze
	var asphalt := MeshBuf.new()
	var paint := MeshBuf.new()
	var leaf := MeshBuf.new()
	var mid_leaf := MeshBuf.new()
	var mid := MeshBuf.new()      ## far set only: parts that vanish in the haze
	var trim := MeshBuf.new()     ## small building parts, too small to be worth a shadow

const FAR_SIZE := 118.0
const NEAR_SIZE := 59.0
var far: Dictionary = {}
var near: Dictionary = {}
var solid := MeshBuf.new()                      ## drivable and walkable ground for collision
var blocks: Array = []                          ## [Transform3D, size] static boxes
var holes: Array = []                           ## [start, direction, length, half width]: props set down in there vanish
var gone := Callable()                          ## the same as a question: is something later going to stand at p?
var off := false                                ## everything goes to the bin while this is on
var _bin := Bucket.new()
var posts: Array = []                           ## [position, radius, height] static cylinders

static func _bucket(d: Dictionary, p: Vector2, size: float) -> Bucket:
	var k := Vector2i((p / size).floor())
	if not d.has(k): d[k] = Bucket.new()
	return d[k]
func f(p: Vector2) -> Bucket: return _bucket(far, p, FAR_SIZE) if not off else _bin
func nr(p: Vector2) -> Bucket: return _bucket(near, p, NEAR_SIZE) if not off else _bin
func f3(p: Vector3) -> Bucket: return _bucket(far, Vector2(p.x, p.z), FAR_SIZE) if not off and not in_hole(Vector2(p.x, p.z)) else _bin
func nr3(p: Vector3) -> Bucket: return _bucket(near, Vector2(p.x, p.z), NEAR_SIZE) if not off and not in_hole(Vector2(p.x, p.z)) else _bin
## f3 for what belongs there.
func fr3(p: Vector3) -> Bucket: return _bucket(far, Vector2(p.x, p.z), FAR_SIZE)
func in_hole(p: Vector2) -> bool:
	for h in holes:
		var r: Vector2 = p - h[0]; var l := r.dot(h[1])
		if l > 0.0 and l < h[2] and absf(r.cross(h[1])) < h[3]: return true
	return gone.is_valid() and gone.call(p)
