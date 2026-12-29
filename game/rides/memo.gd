class_name Memo
extends RefCounted
## One traffic memo. Plain data: TrafficRules makes it, the HUD shows it. The texts live in dialogue.csv.

const SIGNAL_JUMP := "signal"
const WRONG_SIDE := "wrong_side"
const SPEEDING := "speeding"
const ACCIDENT := "accident"        ## written by the police at the scene
const LEFT_SCENE := "left_scene"    ## drove away from a crash
const CHASE := "chase"              ## stopped for the police after a pursuit, or the pursuit was called off
const ESCAPED := "escaped"          ## got away from it; the fine arrives all the same
const KINDS: PackedStringArray = [SIGNAL_JUMP, WRONG_SIDE, SPEEDING, ACCIDENT, LEFT_SCENE, CHASE, ESCAPED]
const JOKES: int = 3  ## per kind

var kind: String
var fine_paise: int
var number: int            ## 1 for the driver's first memo ever, kept in the save
var title_key: String
var joke_key: String
var args: Dictionary = {}  ## fills the title, for example {"speed": 62, "limit": 45}
var unpaid_paise: int = 0  ## the part the wallet could not pay, taken from the next earnings


## The jokes of a kind take turns with the memo number, so two in a row are never the same.
static func make(p_kind: String, p_number: int, p_fine: int, p_unpaid: int, p_args: Dictionary = {}) -> Memo:
	var m := Memo.new()
	m.kind = p_kind
	m.number = p_number
	m.fine_paise = p_fine
	m.unpaid_paise = p_unpaid
	m.args = p_args
	m.title_key = "MEMO_%s_TITLE" % p_kind.to_upper()
	m.joke_key = "MEMO_%s_JOKE_%d" % [p_kind.to_upper(), 1 + p_number % JOKES]
	return m
