class_name CityPack
extends Resource
## Everything CityWorld needs to know about one city district. Pure data: no city name or place is
## ever written in code. Ground coordinates are Vector2(x, z) in metres; -z is north, +x is east.

@export var id: StringName = &""
@export var display_name_key: String = ""
## Key -> {"en": .., "gu": .., "hi": ..}. Registered with the TranslationServer when the world is built.
@export var place_texts: Dictionary = {}
@export var languages: PackedStringArray = ["en"]

@export_group("Roads")
## Class name -> {lanes (per direction), lane_w, shoulder, median, pavement, limit_kmh, rank, bus, poles, lamps, trees, parked}
@export var road_classes: Dictionary = {}
## Node name -> {pos: Vector2, signal: bool, median_open: bool, uturn: bool}
@export var nodes: Dictionary = {}
## Each: {id, cls, name_key, path: [node name or Vector2 ...], one_way (optional), breakers: [metres along],
##        potholes: [[metres along, metres right of the centreline, radius] ...]}
@export var roads: Array[Dictionary] = []
## Green, yellow and all-red seconds for each arm in turn.
@export var signal_times: Vector3 = Vector3(11.0, 2.5, 1.5)

## A whole imported city. When set, roads, nodes, zones and landmarks above and below are not used and the world is
## built in pieces around the player.
@export var net: RoadNet
## Land-use code of the net (see tools/import_osm.py) -> zone kind. Code 0 falls back to zone_by_class.
@export var zone_by_land: PackedStringArray = []
@export var zone_by_class: Dictionary = {}

@export_group("Land")
## Where the ground ends: {bank: PackedVector2Array, water_dir: Vector2, water_y: float, far: float} or empty.
@export var river: Dictionary = {}
## First match wins: {rect: Rect2, kind: String, backdrop: int storeys behind the front row}
@export var zones: Array[Dictionary] = []
@export var default_zone: Dictionary = {"kind": "residential", "backdrop": 4}
## Zone kind -> Array of [building type, weight]
@export var building_mix: Dictionary = {}
## Hand-placed things: {type: tea_stall|bus_stop|temple|hoarding|cart|transformer|direction, road, at, side (-1 left, 1 right of path), ..}
@export var landmarks: Array[Dictionary] = []

@export_group("Look")
@export var wall_tints: PackedColorArray = []
@export var trim_tints: PackedColorArray = []
@export var dust: Color = Color(0.79, 0.69, 0.54)
@export var sign_sheet: TextureLayered
## {slice, rect: Rect2 in 0..1, trade: grocery|cloth|medical}
@export var shop_signs: Array[Dictionary] = []
@export var hoardings: Array[Dictionary] = []
## Tube-light signs shown on some shop fronts, same fields as shop_signs without the trade.
@export var neon_signs: Array[Dictionary] = []
## Board name -> {slice, rect}
@export var boards: Dictionary = {}

@export_group("Life")
## 24 values 0..1, one per hour.
@export var traffic_by_hour: PackedFloat32Array = []
@export var max_traffic: int = 22
## Vehicle kind -> weight
@export var traffic_mix: Dictionary = {"car": 1.0, "auto": 1.0, "bike": 2.0, "bus": 0.2}
@export var cows: int = 2
@export var crowd: int = 110                ## people on the pavements at the busiest hour
@export var spawn: Dictionary = {}      ## {road, at, dir: 1 or -1}
@export var start_hour: float = 9.0

func traffic_at(hour: float) -> float:
	if traffic_by_hour.is_empty(): return 1.0
	var n := traffic_by_hour.size()
	var h := fposmod(hour, 24.0) * n / 24.0
	return lerpf(traffic_by_hour[int(h) % n], traffic_by_hour[(int(h) + 1) % n], h - floorf(h))
