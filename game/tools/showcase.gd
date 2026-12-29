extends Node3D
## Visual check of the vehicles outside the city.
func _ready() -> void:
	var e := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_horizon_color = Color(0.85,0.80,0.72); sm.ground_horizon_color = sm.sky_horizon_color; sky.sky_material = sm; env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; e.environment = env; add_child(e)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-42, 145, 0); l.light_energy = 1.4; l.light_color = Color(1,0.94,0.84); l.shadow_enabled = true; add_child(l)
	var g := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); g.add_child(cs); add_child(g)
	var m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60,60); m.mesh = pm; var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.32,0.31,0.30); mt.roughness = 0.95; m.material_override = mt; add_child(m)
	var a: Node3D = (load("res://vehicles/auto_rickshaw.tscn") as PackedScene).instantiate(); a.position = Vector3(-1.0,0.02,0); add_child(a)
	var b: Node3D = (load("res://vehicles/bike.tscn") as PackedScene).instantiate(); b.position = Vector3(1.0,0.02,0.2); add_child(b)
	var c := Camera3D.new(); c.fov = 38; add_child(c); c.look_at_from_position(Vector3(3.2,1.7,-5.4), Vector3(0,0.75,0)); c.make_current()
