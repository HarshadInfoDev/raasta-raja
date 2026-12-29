class_name CityPiece
extends RefCounted
## One 128 m square of an imported city. make() runs in a worker thread and only touches its own data; the nodes are
## then added by CityStream in small steps on the main thread.

var key: Vector2i
var rect: Rect2
var meshes: Array = []          ## [ArrayMesh, shadow setting, layers, range begin, range end, is near set]
var faces: PackedVector3Array
var blocks: Array
var posts: Array
var lamps: Array
var beams: Array[Vector3]
var wires: Array
var bunting: Array
var lights: Array
var heads: Array                ## signal posts
var head_nodes: Array = []      ## JNode per post
var root: Node3D
var steps: Array[Callable] = []
var nears: Array[GeometryInstance3D] = []
var signal_mm: MultiMesh
var signal_state: PackedInt32Array = []
var beam_node: MultiMeshInstance3D
var ropes: RopeField
var tris := 0
var ready := false
var cancelled := false
const SIZE := RoadNet.CELL
const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _init(k: Vector2i) -> void: key = k; rect = Rect2(Vector2(k) * SIZE, Vector2(SIZE, SIZE))

func make(pack: CityPack, net: RoadNet, lib: CityBuilder, mats: Dictionary, seed: int, gentle: bool) -> void:
	var own := net.edges_in(key); var rng := RandomNumberGenerator.new(); rng.seed = hash([seed, key.x, key.y])
	## Neighbour streets are needed to know whose ground is whose.
	var around := net.edges_near(rect.get_center(), SIZE * 1.35)
	for i in own: if not around.has(i): around.append(i)
	var lay := RoadLayout.new(pack, net, around); var ch := CityChunks.new()
	var edges: Array[RoadLayout.Edge] = []; var nodes: Array[RoadLayout.JNode] = []
	for i in own: edges.append(lay.by_id[i])
	for n: String in lay.nodes: if rect.has_point((lay.nodes[n] as RoadLayout.JNode).pos): nodes.append(lay.nodes[n])
	var roads := RoadMesher.new(lay, ch, rng); roads.piece = true; roads.edges = edges; roads.nodes = nodes
	roads.build(); roads.bridges(); roads.land_piece(rect, net, -3.6)
	var b := CityBuilder.new(pack, lay, ch, rng); b.net = net; b.rect = rect; b.edges = edges; b.nodes = nodes; b.use_library(lib)
	b.make_stops(); b.landmarks(); b.buildings(); b.street(); b.median(roads.median_spots)
	for l: Array in b.garlands: CityWorld.garland(ch, l[0], l[1])
	faces = ch.solid.faces(); blocks = ch.blocks; posts = ch.posts; lamps = b.lamps; beams = b.beams; wires = b.wires; bunting = b.bunting; lights = b.lights; heads = b.signal_heads
	for h: Array in heads: head_nodes.append(lay.nodes[h[1]])
	if cancelled: return
	## Streets can stick out of the square, so buckets are joined: far things in one mesh, near things in four.
	var far := CityChunks.Bucket.new()
	for q: CityChunks.Bucket in ch.far.values():
		for f: String in ["city", "ground", "asphalt", "paint", "leaf", "mid", "mid_leaf", "water", "masses"]: (far.get(f) as MeshBuf).add(q.get(f), Transform3D.IDENTITY)
	var near: Dictionary = {}
	for c: Vector2i in ch.near:
		var m := (Vector2(c) + Vector2(0.5, 0.5)) * CityChunks.NEAR_SIZE - rect.get_center(); var k := Vector2i(int(m.x > 0.0), int(m.y > 0.0))
		if not near.has(k): near[k] = CityChunks.Bucket.new()
		for f: String in ["city", "trim", "leaf"]: (near[k].get(f) as MeshBuf).add(ch.near[c].get(f), Transform3D.IDENTITY)
	var lod := CityWorld.LOD_AT
	_mesh([[far.city, mats.city]], OFF, 1, 0.0, lod, false, gentle)
	_mesh([[far.asphalt, mats.asphalt], [far.ground, mats.city]], OFF, 1, 0.0, 0.0, false, gentle)
	_mesh([[far.paint, mats.paint]], OFF, 1, 0.0, 170.0, false, gentle)
	_mesh([[far.mid, mats.city], [far.mid_leaf, mats.leaf]], ON, 1, 0.0, 112.0, false, gentle)
	_mesh([[far.leaf, mats.leaf]], ON, 1, 0.0, 0.0, false, gentle)
	_mesh([[far.water, mats.water]], OFF, 1, 0.0, 0.0, false, gentle)
	var light := CityWorld.light_city(far)
	_mesh([[light, mats.city]], OFF, CityWorld.MIRROR_LAYER, 0.0, 0.0, false, gentle)
	if meshes.size() > 0 and light.quads() > 0: meshes.append([meshes[-1][0], OFF, 1, lod, 0.0, false])
	_mesh([[CityWorld.shadow_blocks(blocks, posts), mats.city]], ONLY, 1, 0.0, 0.0, false, gentle)
	for k: Vector2i in near:
		_mesh([[near[k].city, mats.city]], ON, 1, 0.0, 60.0, true, gentle); _mesh([[near[k].trim, mats.city], [near[k].leaf, mats.leaf]], OFF, 1, 0.0, 60.0, true, gentle)
	ready = true

func _mesh(parts: Array, shadow: int, layers: int, begin: float, end: float, is_near: bool, gentle: bool) -> void:
	if cancelled: return
	var m := ArrayMesh.new()
	for p: Array in parts: (p[0] as MeshBuf).surface(m, p[1]); tris += (p[0] as MeshBuf).quads() * 2
	if m.get_surface_count() == 0: return
	meshes.append([m, shadow, layers, begin, end, is_near])
	## Uploads queue up for the main thread; one mesh per frame or two keeps them invisible.
	if gentle: OS.delay_msec(24)

## Main thread: fills `steps` with small jobs.
func plan(world: CityWorld) -> void:
	root = Node3D.new(); root.name = "Piece_%d_%d" % [key.x, key.y]; root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	steps.append(func() -> void: world.add_child(root))
	steps.append(_ground); 
	for i in range(0, blocks.size() + posts.size(), 60): steps.append(_solids.bind(i, i + 60))
	for m: Array in meshes: steps.append(_node.bind(m, world))
	if beams.size() > 0: steps.append(func() -> void: beam_node = world.beam_instance(beams); root.add_child(beam_node))
	for k in 3: steps.append(_ropes.bind(k, world))
	if heads.size() > 0: steps.append(func() -> void: signal_mm = world.signal_instance(heads, root); for h in heads: signal_state.append(-1))

func _node(m: Array, world: CityWorld) -> void:
	var n := MeshInstance3D.new(); n.mesh = m[0]; n.cast_shadow = m[1]; n.layers = m[2]; n.visibility_range_begin = m[3]; n.visibility_range_end = m[4]
	if m[5]: n.visibility_range_end = world.near_range(); nears.append(n)
	root.add_child(n)

func _ground() -> void:
	var g := StaticBody3D.new(); g.collision_layer = 1; g.collision_mask = 0
	if faces.size() > 0: var sh := ConcavePolygonShape3D.new(); sh.set_faces(faces); g.shape_owner_add_shape(g.create_shape_owner(g), sh)
	root.add_child(g); faces = []

func _solids(from: int, to: int) -> void:
	var s := StaticBody3D.new(); s.collision_layer = 2; s.collision_mask = 0
	for i in range(from, mini(to, blocks.size() + posts.size())):
		var o := s.create_shape_owner(s)
		if i < blocks.size(): var b := BoxShape3D.new(); b.size = (blocks[i][1] as Vector3).maxf(0.05); s.shape_owner_add_shape(o, b); s.shape_owner_set_transform(o, blocks[i][0])
		else:
			var p: Array = posts[i - blocks.size()]; var c := CylinderShape3D.new(); c.radius = p[1]; c.height = p[2]
			s.shape_owner_add_shape(o, c); s.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, p[0] + Vector3(0, p[2] * 0.5, 0)))
	root.add_child(s)

func _ropes(kind: int, world: CityWorld) -> void:
	if ropes == null: ropes = RopeField.new(); ropes.target = world.ropes.target; root.add_child(ropes); ropes.live = world.ropes.live
	world.add_ropes(ropes, kind, [wires, bunting, lights][kind])

func free_nodes() -> void:
	cancelled = true
	if root != null and is_instance_valid(root): root.queue_free()
	root = null; meshes.clear(); nears.clear(); steps.clear()
