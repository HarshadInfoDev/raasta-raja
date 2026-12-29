class_name Wallet
extends RefCounted
## The only place money changes. The balance is always the sum of the ledger, in integer paise.

signal changed(balance_paise: int, delta_paise: int, reason: String)
signal dues_changed(dues_paise: int)

## Older entries are folded into one "carried" entry, so the save file stays small.
const MAX_ENTRIES: int = 120
const KEEP_ENTRIES: int = 80

var balance_paise: int:
	get: return _balance

## Fines that could not be paid yet. Taken from the next earnings, never from below zero.
var dues_paise: int:
	get: return _dues

## Memos so far; the next one gets the next number.
var memos_issued: int = 0

var _balance: int = 0
var _dues: int = 0
var _ledger: Array[Dictionary] = []
var _next_seq: int = 1


## Adds (positive) or spends (negative). Refuses zero and anything that would go below zero.
func post(amount_paise: int, reason: String, ref: String = "") -> bool:
	if amount_paise == 0 or _balance + amount_paise < 0:
		return false
	_append(amount_paise, reason, ref)
	changed.emit(_balance, amount_paise, reason)
	if amount_paise > 0: _collect_dues()
	return true


## Books one ride as fare, commission and tip lines. A ride can only ever be booked once.
func post_ride(b: FareBreakdown, payment_mode: String, ref: String) -> bool:
	if ref.is_empty() or has_ref(ref) or b.gross_paise <= 0:
		return false
	_append(b.gross_paise, "fare_" + payment_mode, ref)
	_append(-b.commission_paise, "commission", ref)
	if b.tip_paise > 0:
		_append(b.tip_paise, "tip", ref)
	changed.emit(_balance, b.player_paise, "ride")
	_collect_dues()
	return true


## Books a fine as "memo_<kind>". What the balance cannot cover is added to the dues. Returns what was paid now.
func post_fine(amount_paise: int, kind: String, ref: String) -> int:
	if amount_paise <= 0: return 0
	var now: int = mini(amount_paise, _balance)
	if now > 0:
		_append(-now, "memo_" + kind, ref)
		changed.emit(_balance, -now, "memo_" + kind)
	if amount_paise > now:
		_dues += amount_paise - now
		dues_changed.emit(_dues)
	return now


func _collect_dues() -> void:
	var now: int = mini(_dues, _balance)
	if now <= 0: return
	_dues -= now
	_append(-now, "dues", "")
	changed.emit(_balance, -now, "dues")
	dues_changed.emit(_dues)


func has_ref(ref: String) -> bool:
	for i in range(_ledger.size() - 1, -1, -1):
		if _ledger[i].ref == ref: return true
	return false


## Newest last. Entries: seq, amount, reason, ref, balance, time (unix seconds).
func ledger() -> Array[Dictionary]:
	return _ledger.duplicate(true)


func ledger_sum() -> int:
	var s: int = 0
	for e in _ledger: s += int(e.amount)
	return s


func _append(amount: int, reason: String, ref: String) -> void:
	_balance += amount
	_ledger.append({"seq": _next_seq, "amount": amount, "reason": reason, "ref": ref,
		"balance": _balance, "time": int(Time.get_unix_time_from_system())})
	_next_seq += 1
	if _ledger.size() > MAX_ENTRIES:
		var cut: int = _ledger.size() - KEEP_ENTRIES
		var last: Dictionary = _ledger[cut - 1]
		var carried: Dictionary = {"seq": last.seq, "amount": last.balance, "reason": "carried", "ref": "",
			"balance": last.balance, "time": last.time}
		_ledger = _ledger.slice(cut)
		_ledger.push_front(carried)


func to_dict() -> Dictionary:
	var rows: Array = []
	for e in _ledger:
		rows.append([SaveStore.pack_int(e.seq), SaveStore.pack_int(e.amount), e.reason, e.ref, SaveStore.pack_int(e.time)])
	return {"balance": SaveStore.pack_int(_balance), "ledger": rows,
		"dues": SaveStore.pack_int(_dues), "memos": SaveStore.pack_int(memos_issued)}


## Loads in place, so listeners connected to this wallet stay connected.
func restore(d: Dictionary) -> void:
	_balance = 0
	_ledger.clear()
	_next_seq = 1
	# Saves from version 0.1 have no memos yet.
	_dues = maxi(SaveStore.unpack_int(d.get("dues", "0")), 0)
	memos_issued = SaveStore.unpack_int(d.get("memos", "0"))
	for row: Array in d.get("ledger", []):
		_balance += SaveStore.unpack_int(row[1])
		_ledger.append({"seq": SaveStore.unpack_int(row[0]), "amount": SaveStore.unpack_int(row[1]),
			"reason": str(row[2]), "ref": str(row[3]), "balance": _balance, "time": SaveStore.unpack_int(row[4])})
		_next_seq = SaveStore.unpack_int(row[0]) + 1
	if _balance != SaveStore.unpack_int(d.get("balance", "0")):
		push_error("Wallet: saved balance does not match its ledger; the ledger is used")
