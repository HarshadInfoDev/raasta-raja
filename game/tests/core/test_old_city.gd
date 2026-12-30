extends TestCase
## Across the river and through the old city with real physics, traffic and people.
var main: Node

func _begin() -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 73; main.city = "ahmedabad"
	add_child(main)
	await ticks(2)

func _spot(road: String, at: float, dir: float) -> Dictionary:
	var loc: Array = main.world.layout.locate(road, at); var e: RoadLayout.Edge = loc[0]; var d := e.dir(loc[1]) * dir; var c := e.at(loc[1])
	return main.world.graph.nearest_lane(Vector3(c.x, 0, c.y), Vector3(d.x, 0, d.y))

## Nehru Bridge, round the mosque, Relief Road, back through the gate, the fort, the long way home over Ellis Bridge.
const TOUR := [["cama", 300.0, 1.0], ["ss_south", 30.0, -1.0], ["relief", 480.0, 1.0], ["danapith", 200.0, 1.0], ["gandhi", 60.0, -1.0], ["patwa", 440.0, 1.0], ["sv", 500.0, -1.0], ["ellis", 120.0, -1.0]]
func test_tour_of_the_old_city() -> void:
	for kind in ["auto", "car"]:
		await _begin(); await main.start(kind)
		var l := _spot("nehru", 120.0, 1.0)
		main.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), (l.point as Vector3) + Vector3.UP * 0.1)); await ticks(40)
		var pilot := Autopilot.new(); add_child(pilot); pilot.begin(main)
		var gate: Array = main.world.layout.locate("gandhi", 170.0); var under: Vector2 = (gate[0] as RoadLayout.Edge).at(gate[1]); var through := INF
		var t := 0; var took: Array = []
		for s: Array in TOUR:
			var g: Vector3 = _spot(s[0], s[1], s[2]).point
			pilot.set_goal(g); var t0 := t
			while t - t0 < 60 * 240:
				await get_tree().physics_frame
				t += 1
				var p: Vector3 = main.vehicle.global_position
				through = minf(through, Vector2(p.x, p.z).distance_to(under))
				if Vector2(p.x - g.x, p.z - g.z).length() < 9.0: break
			took.append((t - t0) / 60)
			check(Vector2(main.vehicle.global_position.x - g.x, main.vehicle.global_position.z - g.z).length() < 9.0, "%s did not get to %s, is at %s" % [kind, s[0], main.vehicle.global_position])
		print("      %s: seconds %s, %.1f m from the middle of the gate, hits %d hardest %.1f" % [kind, took, through, pilot.hits, pilot.hardest])
		check(through < 3.0, "drove through the big arch, passed at %.1f m" % through)
		check(pilot.hardest < 6.0 and not main.vehicle.is_overturned(), "no crash")
		pilot.queue_free(); main.queue_free(); await ticks(3)
