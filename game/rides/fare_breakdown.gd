class_name FareBreakdown
extends RefCounted
## One finished fare. Money is integer paise and the lines always add up exactly:
## gross = base + distance + time + surge, player = gross - commission + tip.

const FIELDS: PackedStringArray = ["base_paise", "distance_paise", "time_paise", "surge_paise",
	"gross_paise", "commission_paise", "tip_paise", "player_paise", "running_cost_paise",
	"surge_pct", "distance_m", "time_s"]

var base_paise: int = 0
var distance_paise: int = 0
var time_paise: int = 0
var surge_paise: int = 0
var gross_paise: int = 0
var commission_paise: int = 0
var tip_paise: int = 0
var player_paise: int = 0
## Information only: nothing charges it until fuel exists.
var running_cost_paise: int = 0
var surge_pct: int = 100
var distance_m: int = 0
var time_s: int = 0


## What the passenger hands over.
func total_due_paise() -> int:
	return gross_paise + tip_paise


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for f: String in FIELDS:
		d[f] = SaveStore.pack_int(get(f))
	return d


static func from_dict(d: Dictionary) -> FareBreakdown:
	var b := FareBreakdown.new()
	for f: String in FIELDS:
		b.set(f, SaveStore.unpack_int(d.get(f)))
	return b
