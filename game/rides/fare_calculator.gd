class_name FareCalculator
extends RefCounted
## Fares from the tables in GAME_DESIGN.md section 4. Integer paise, metres and seconds only.

## The hatchback row of the design. The game calls this vehicle "car".
const HATCHBACK: Dictionary = {"base": 5500, "per_km": 1800, "per_min": 200, "commission_pct": 18, "running_per_km": 700}
const RATES: Dictionary = {
	"bike": {"base": 2000, "per_km": 800, "per_min": 100, "commission_pct": 15, "running_per_km": 220},
	"auto": {"base": 3000, "per_km": 1400, "per_min": 150, "commission_pct": 15, "running_per_km": 380},
	"erick": {"base": 2000, "per_km": 1000, "per_min": 120, "commission_pct": 12, "running_per_km": 90},
	"car": HATCHBACK, "hatchback": HATCHBACK,
}


static func has_kind(kind: String) -> bool:
	return RATES.has(kind)


static func compute(kind: String, metres: int, seconds: int, surge_pct: int = 100, tip_paise: int = 0) -> FareBreakdown:
	var b := FareBreakdown.new()
	if not RATES.has(kind) or metres < 0 or seconds < 0 or surge_pct < 100 or tip_paise < 0:
		push_error("FareCalculator: bad input %s %d m %d s %d%% tip %d" % [kind, metres, seconds, surge_pct, tip_paise])
		return b
	var r: Dictionary = RATES[kind]
	b.distance_m = metres
	b.time_s = seconds
	b.surge_pct = surge_pct
	b.base_paise = r.base
	b.distance_paise = _div_round(int(r.per_km) * metres, 1000)
	b.time_paise = _div_round(int(r.per_min) * seconds, 60)
	var subtotal: int = b.base_paise + b.distance_paise + b.time_paise
	b.surge_paise = _div_round(subtotal * (surge_pct - 100), 100)
	b.gross_paise = subtotal + b.surge_paise
	b.commission_paise = _div_round(b.gross_paise * int(r.commission_pct), 100)
	b.running_cost_paise = _div_round(int(r.running_per_km) * metres, 1000)
	set_tip(b, tip_paise)
	return b


static func set_tip(b: FareBreakdown, tip_paise: int) -> void:
	b.tip_paise = tip_paise
	b.player_paise = b.gross_paise - b.commission_paise + tip_paise


## Integer division, half rounds up. Both arguments are non-negative here.
static func _div_round(n: int, d: int) -> int:
	return (n + d / 2) / d
