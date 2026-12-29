class_name VoiceEvents
extends RefCounted
## What people talk about, and how eagerly. All tuning of the comedy is in this table; VoiceDirector only follows it.

## A higher one may interrupt a lower one.
enum {CHAT, RIDE, MISS, MEMO, CRASH}

## p        priority
## chance   how often somebody says something at all
## again    seconds before the same event is worth a word again
## roles    who may speak, with their weights. Strangers count only when one is close enough to have seen it
## reply    chance that the driver answers the passenger, or the other way round
## react    seconds from the event to the first word, at least and at most
## keep     seconds a line may wait for its turn; 0 = say it now or never
const TABLE: Dictionary = {
	"acc_gasp": {"p": CRASH, "chance": 1.0, "again": 8.0, "roles": {"pedestrian": 1.0}, "react": [0.2, 0.6]},
	"acc_shout": {"p": RIDE, "chance": 0.8, "again": 6.0, "roles": {"pedestrian": 1.0, "traffic": 0.2}, "react": [0.1, 0.5]},
	"acc_help": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"pedestrian": 1.0, "shopkeeper": 0.2}, "react": [0.1, 0.4]},
	"acc_call": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"pedestrian": 1.0}, "react": [0.6, 1.2]},
	"acc_crowd": {"p": CHAT, "chance": 0.8, "again": 6.0, "roles": {"pedestrian": 1.0}, "react": [0.1, 0.6]},
	"acc_blame": {"p": CHAT, "chance": 0.8, "again": 9.0, "roles": {"traffic": 1.0, "pedestrian": 0.5}, "react": [0.1, 0.6]},
	"acc_victim_ok": {"p": CRASH, "chance": 1.0, "again": 5.0, "roles": {"pedestrian": 1.0}, "react": [2.6, 3.4]},
	"acc_victim_hurt": {"p": CRASH, "chance": 1.0, "again": 5.0, "roles": {"pedestrian": 1.0}, "react": [2.6, 3.4]},
	"acc_driver_sorry": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"driver": 1.0}, "react": [0.5, 1.0]},
	"police_arrive": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"police": 1.0}, "react": [0.4, 0.9]},
	"police_ask": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"police": 1.0}, "react": [0.1, 0.4]},
	"police_warn": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"police": 1.0}, "react": [0.1, 0.4]},
	"police_fine": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"police": 1.0}, "react": [0.1, 0.4]},
	"police_move": {"p": RIDE, "chance": 0.8, "again": 9.0, "roles": {"police": 1.0}, "react": [0.1, 0.4]},
	"medic_arrive": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"medic": 1.0}, "react": [0.3, 0.8]},
	"medic_ask": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"medic": 1.0}, "react": [0.6, 1.2]},
	"medic_calm": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"medic": 1.0}, "react": [0.1, 0.4]},
	"medic_go": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"medic": 1.0}, "react": [0.1, 0.4]},
	"acc_over": {"p": RIDE, "chance": 1.0, "again": 9.0, "roles": {"pedestrian": 1.0, "driver": 0.3, "traffic": 0.3}, "react": [0.3, 0.8]},
	"offer_accept": {"p": RIDE, "chance": 0.7, "again": 20.0, "roles": {"driver": 1.0}, "react": [0.4, 0.8]},
	"greet_passenger": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.05, 0.2], "keep": 7.0},
	"otp_wrong": {"p": RIDE, "chance": 0.8, "again": 5.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.5, 0.8]},
	"otp_ok": {"p": RIDE, "chance": 0.5, "again": 10.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.6, 0.9]},
	"ride_start": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.05, 0.2], "reply": 0.6, "keep": 4.0},
	"ride_chat": {"p": CHAT, "chance": 1.0, "again": 25.0, "roles": {"passenger": 3.0, "driver": 1.0}, "react": [0.05, 0.2], "reply": 0.7},
	"ride_slow": {"p": CHAT, "chance": 0.7, "again": 60.0, "roles": {"passenger": 3.0, "driver": 1.0}, "react": [0.1, 0.4], "reply": 0.6},
	"speeding": {"p": RIDE, "chance": 0.8, "again": 25.0, "roles": {"passenger": 3.0, "driver": 1.0}, "react": [0.05, 0.3], "reply": 0.5},
	"harsh_brake": {"p": RIDE, "chance": 0.5, "again": 22.0, "roles": {"passenger": 3.0, "driver": 1.0}, "react": [0.35, 0.6], "reply": 0.4},
	"harsh_turn": {"p": RIDE, "chance": 0.5, "again": 25.0, "roles": {"passenger": 3.0, "driver": 1.0}, "react": [0.3, 0.6], "reply": 0.4},
	"wrong_turn": {"p": RIDE, "chance": 0.8, "again": 30.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.6, 1.2], "reply": 0.6, "keep": 3.0},
	"pothole": {"p": RIDE, "chance": 0.55, "again": 22.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.35, 0.6], "reply": 0.3},
	"breaker": {"p": CHAT, "chance": 0.35, "again": 35.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.35, 0.6]},
	"crash_small": {"p": CRASH, "chance": 1.0, "again": 7.0, "roles": {"driver": 3.0, "passenger": 1.0, "traffic": 0.8, "pedestrian": 0.5}, "react": [0.6, 0.9], "reply": 0.4},
	"crash_big": {"p": CRASH, "chance": 1.0, "again": 7.0, "roles": {"driver": 3.0, "passenger": 1.0, "traffic": 0.8, "pedestrian": 0.5}, "react": [0.9, 1.3], "reply": 0.5},
	"near_miss": {"p": MISS, "chance": 0.7, "again": 35.0, "roles": {"driver": 2.0, "passenger": 1.0, "traffic": 0.6, "pedestrian": 0.4}, "react": [0.2, 0.5], "reply": 0.4},
	"memo_signal": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"driver": 3.0, "passenger": 1.0}, "react": [0.9, 1.3], "reply": 0.4, "keep": 8.0},
	"memo_speeding": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"driver": 3.0, "passenger": 1.0}, "react": [0.9, 1.3], "reply": 0.4, "keep": 8.0},
	"memo_wrong_side": {"p": MEMO, "chance": 1.0, "again": 5.0, "roles": {"driver": 3.0, "passenger": 1.0, "traffic": 0.5}, "react": [0.9, 1.3], "reply": 0.4, "keep": 8.0},
	"long_jam": {"p": CHAT, "chance": 1.0, "again": 60.0, "roles": {"driver": 2.0, "passenger": 1.0}, "react": [0.1, 0.5], "reply": 0.6},
	"red_light_wait": {"p": CHAT, "chance": 0.45, "again": 45.0, "roles": {"driver": 1.0, "passenger": 1.0, "traffic": 0.7}, "react": [0.1, 0.5], "reply": 0.5},
	"arrive": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 1.0, "driver": 1.0}, "react": [0.1, 0.3], "keep": 1.0},
	"pay_cash": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.2, 0.4], "keep": 4.0},
	"pay_upi": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.2, 0.4], "keep": 4.0},
	"tip": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.5, 0.8], "keep": 6.0},
	"low_rating": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 1.0, "driver": 1.0}, "react": [0.5, 0.8], "keep": 6.0},
	"high_rating": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"passenger": 1.0, "driver": 1.0}, "react": [0.5, 0.8], "keep": 6.0},
	"cancel": {"p": RIDE, "chance": 1.0, "again": 10.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.6, 1.0], "keep": 3.0},
	"rain": {"p": CHAT, "chance": 1.0, "again": 200.0, "roles": {"driver": 1.0, "passenger": 1.0, "pedestrian": 0.7}, "react": [0.5, 2.0], "reply": 0.5, "keep": 15.0},
	"night": {"p": CHAT, "chance": 1.0, "again": 200.0, "roles": {"driver": 1.0, "passenger": 1.0}, "react": [0.5, 2.0], "reply": 0.5, "keep": 15.0},
	"horn_spam": {"p": RIDE, "chance": 0.8, "again": 25.0, "roles": {"passenger": 2.0, "driver": 1.0, "pedestrian": 0.8, "traffic": 0.6, "shopkeeper": 0.6}, "react": [0.2, 0.5], "reply": 0.4},
	"ped_dodge": {"p": MISS, "chance": 0.6, "again": 9.0, "roles": {"pedestrian": 1.0}, "react": [0.15, 0.4]},
	"ped_horn": {"p": CHAT, "chance": 0.3, "again": 12.0, "roles": {"pedestrian": 1.0}, "react": [0.4, 0.8]},
	"ped_chat": {"p": CHAT, "chance": 0.5, "again": 14.0, "roles": {"pedestrian": 1.0}, "react": [0.0, 0.5]},
	"ped_greet": {"p": CHAT, "chance": 0.4, "again": 40.0, "roles": {"pedestrian": 1.0}, "react": [0.2, 0.6]},
	"traffic_honked": {"p": CHAT, "chance": 0.4, "again": 14.0, "roles": {"traffic": 1.0}, "react": [0.4, 0.9]},
	"traffic_cut_off": {"p": MISS, "chance": 0.6, "again": 15.0, "roles": {"traffic": 1.0}, "react": [0.2, 0.6]},
	"traffic_jam": {"p": CHAT, "chance": 0.5, "again": 30.0, "roles": {"traffic": 1.0}, "react": [0.0, 1.0]},
	"shop_call": {"p": CHAT, "chance": 0.4, "again": 22.0, "roles": {"shopkeeper": 1.0}, "react": [0.0, 0.5]},
	"drift": {"p": MISS, "chance": 0.8, "again": 20.0, "roles": {"driver": 2.0, "passenger": 2.0, "pedestrian": 0.6, "traffic": 0.4}, "react": [0.2, 0.5], "reply": 0.4},
	"overtake": {"p": CHAT, "chance": 0.35, "again": 30.0, "roles": {"driver": 2.0, "passenger": 1.0, "traffic": 0.6}, "react": [0.2, 0.6], "reply": 0.3},
	"overtaken": {"p": CHAT, "chance": 0.35, "again": 40.0, "roles": {"driver": 2.0, "passenger": 1.0, "traffic": 0.8}, "react": [0.2, 0.6], "reply": 0.3},
	"police_near": {"p": RIDE, "chance": 0.7, "again": 90.0, "roles": {"driver": 2.0, "passenger": 1.0, "traffic": 0.3, "pedestrian": 0.3}, "react": [0.2, 0.6], "reply": 0.4, "keep": 3.0},
	"police_chase": {"p": MEMO, "chance": 1.0, "again": 14.0, "roles": {"driver": 2.0, "passenger": 1.5, "police": 1.0, "pedestrian": 0.3}, "react": [0.4, 0.9], "reply": 0.5, "keep": 4.0},
	"police_escape": {"p": MEMO, "chance": 1.0, "again": 10.0, "roles": {"driver": 2.0, "passenger": 1.0, "police": 0.5}, "react": [0.5, 1.0], "reply": 0.4, "keep": 5.0},
	"mission_done": {"p": RIDE, "chance": 1.0, "again": 3.0, "roles": {"driver": 2.0, "passenger": 0.7}, "react": [0.8, 1.2], "keep": 10.0},
	"mission_failed": {"p": RIDE, "chance": 0.8, "again": 25.0, "roles": {"driver": 2.0, "passenger": 0.5}, "react": [0.8, 1.2], "keep": 6.0},
	"goal_step": {"p": CHAT, "chance": 0.6, "again": 30.0, "roles": {"driver": 1.0, "passenger": 0.4}, "react": [0.6, 1.0], "keep": 5.0},
	"combo_calm": {"p": CHAT, "chance": 1.0, "again": 100.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.1, 0.5], "reply": 0.6, "keep": 12.0},
	"stunt_jump": {"p": MISS, "chance": 1.0, "again": 12.0, "roles": {"driver": 2.0, "passenger": 2.0, "pedestrian": 0.6, "traffic": 0.3}, "react": [0.3, 0.6], "reply": 0.4},
	"cow_ahead": {"p": RIDE, "chance": 0.7, "again": 45.0, "roles": {"driver": 2.0, "passenger": 1.0, "pedestrian": 0.3}, "react": [0.1, 0.4], "reply": 0.4},
	"uturn_wrong": {"p": RIDE, "chance": 0.8, "again": 40.0, "roles": {"passenger": 2.0, "driver": 1.0, "traffic": 0.7, "pedestrian": 0.3}, "react": [0.3, 0.7], "reply": 0.4},
	"pickup_wait": {"p": RIDE, "chance": 1.0, "again": 40.0, "roles": {"passenger": 2.0, "driver": 1.0}, "react": [0.1, 0.4], "reply": 0.6, "keep": 6.0},
	"engine_dead": {"p": MEMO, "chance": 1.0, "again": 15.0, "roles": {"driver": 2.0, "passenger": 1.0, "traffic": 0.3, "pedestrian": 0.3}, "react": [0.6, 1.0], "reply": 0.4},
	"refuse_offer": {"p": RIDE, "chance": 0.6, "again": 15.0, "roles": {"driver": 1.0}, "react": [0.3, 0.7]},
	"day_record": {"p": RIDE, "chance": 1.0, "again": 60.0, "roles": {"driver": 2.0, "passenger": 0.5}, "react": [0.8, 1.2], "keep": 15.0},
}

## Said also when "Meme audio" is off: what a passenger or an officer simply has to say.
const PLAIN: PackedStringArray = ["greet_passenger", "otp_wrong", "otp_ok", "ride_start", "speeding", "wrong_turn", "arrive", "pay_cash", "pay_upi", "cancel", "pickup_wait"]
## Jokes about the police, not part of an accident although they begin like one.
const JOKING_POLICE: PackedStringArray = ["police_near", "police_chase", "police_escape"]


## Belongs to an accident scene: heard while it is serious, never replaced by a joke.
static func is_grave(event: String) -> bool:
	return (event.begins_with("acc_") or event.begins_with("police_") or event.begins_with("medic_")) and not JOKING_POLICE.has(event)


static func is_plain(event: String) -> bool:
	return PLAIN.has(event) or is_grave(event)


## While the player reads a code or a bill nobody else opens their mouth.
const IN_OTP: PackedStringArray = ["otp_wrong"]
const IN_PAYMENT: PackedStringArray = ["pay_cash", "pay_upi"]

## Quiet after a line near the player: at least and at most, by priority. Small talk needs the longest pause.
const GAP_S: Array = [[4.0, 8.0], [2.0, 4.0], [3.0, 5.0], [2.5, 4.5], [2.5, 4.5]]
## And before the next small talk may begin.
const CHAT_GAP_S: Array = [14.0, 30.0]
const FAR_GAP_S: Array = [3.0, 9.0]
const REPLY_S: Array = [0.35, 0.8]
## Silence on board before somebody starts to chat by themselves.
const IDLE_CHAT_S: Array = [28.0, 55.0]


static func fact(event: String, key: String, otherwise: Variant) -> Variant:
	return (TABLE[event] as Dictionary).get(key, otherwise)


static func between(rng: RandomNumberGenerator, range_s: Array) -> float:
	return rng.randf_range(range_s[0], range_s[1])
