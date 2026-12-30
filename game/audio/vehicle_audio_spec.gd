class_name VehicleAudioSpec
extends Resource
## Sound tuning of one vehicle. All values are start values that nobody has listened to yet.

## Engine speed at which each loop was made; must match ENGINES in tools/make_audio.py.
@export var layer_rpm: PackedFloat32Array = [1100.0, 2300.0, 3800.0, 5400.0]
@export var engine_db: float = -5.0
## Closed throttle is this much quieter than full load.
@export var coast_db: float = -8.0
## Idle is this much quieter than full revs.
@export var idle_db: float = -3.0
## Full load shifts the mix towards the rougher, higher loops by this share.
@export var load_shift: float = 0.18
@export var horn_db: float = -3.0
@export var tyre_db: float = -11.0
@export var tyre_full_mps: float = 14.0
@export var wind_db: float = -12.0
@export var wind_full_mps: float = 24.0
@export var squeal_db: float = -17.0
@export var thud_db: float = -2.0
@export var tick_db: float = -14.0
@export var tick_s: float = 0.36
@export var unit_size_m: float = 9.0


static func for_kind(kind: String) -> VehicleAudioSpec:
	var s := VehicleAudioSpec.new()
	match kind:
		"auto": pass
		"bike":
			s.layer_rpm = [1400.0, 3200.0, 5400.0, 7800.0]
			s.engine_db = -6.0
			s.wind_db = -8.0
			s.tyre_db = -14.0
			s.squeal_db = -20.0
		"car":
			# A small three-cylinder behind a bonnet and glass: softer engine, more tyre, less wind.
			s.layer_rpm = [850.0, 2000.0, 3500.0, 5200.0]
			s.engine_db = -8.0
			s.tyre_db = -9.0
			s.wind_db = -15.0
			s.squeal_db = -24.0
		"erick":
			# An electric motor: nothing at rest, a rising whine under way, and the street all round.
			s.layer_rpm = [300.0, 1000.0, 2000.0, 3000.0]
			s.engine_db = -12.0
			s.coast_db = -6.0
			s.idle_db = -36.0
			s.load_shift = 0.05
			s.tyre_db = -8.0
			s.horn_db = -2.0
			s.wind_db = -11.0
		_:
			push_error("VehicleAudioSpec: unknown vehicle kind '%s'" % kind)
			return null
	return s
