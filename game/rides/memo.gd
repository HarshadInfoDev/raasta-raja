class_name Memo
extends RefCounted
## One traffic fine, as shown on the slip.

const KINDS: PackedStringArray = ["signal", "wrong_side", "speeding"]
const JOKES_PER_KIND: int = 3

var kind: String = "signal"
var fine_paise: int = 0
## Part of the fine that the wallet could not pay and that went to the dues.
var unpaid_paise: int = 0
var number: int = 0
var title_key: String = ""
var joke_key: String = ""


static func make(p_kind: String, p_fine_paise: int, p_number: int) -> Memo:
	var m := Memo.new()
	m.kind = p_kind
	m.fine_paise = p_fine_paise
	m.number = p_number
	m.title_key = "MEMO_TITLE_" + p_kind.to_upper()
	m.joke_key = "MEMO_JOKE_%s_%d" % [p_kind.to_upper(), 1 + p_number % JOKES_PER_KIND]
	return m


## Ledger reference.
func ref() -> String:
	return "memo-%d" % number
