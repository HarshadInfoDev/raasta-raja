class_name VoicePerson
extends RefCounted
## Somebody who can talk: which voice, and where the head is right now.

var role := ""
var name := ""                     ## shown above the subtitle when it is known
var body := ""                     ## HumanBody id, or "" for people who are only heard
var salt := 0                      ## chooses one of the fitting voices; keeps it for good
var sex := "any"
var age := "any"
## Where: the first of these that is there.
var avatar: HumanAvatar
var walker: CrowdField.Walker
var agent: TrafficField.Agent
var point := Vector3.INF
var via: Node3D                    ## heard through a phone or loudspeaker here instead
var _voice := {}                   ## language -> voice id

const WALKER_HEAD := Vector3(0, 1.5, 0)
const AGENT_HEAD := Vector3(0, 1.2, 0)


static func of_avatar(p_role: String, a: HumanAvatar, p_salt: int, p_name := "") -> VoicePerson:
	var p := VoicePerson.new()
	p.role = p_role
	p.name = p_name
	p.salt = p_salt
	p.avatar = a
	p._set_body(a.body_id)
	return p


static func of_walker(k: CrowdField.Walker) -> VoicePerson:
	var p := VoicePerson.new()
	p.role = "pedestrian"
	p.salt = k.id
	p.walker = k
	var ids := HumanBody.ids()
	if CrowdLook.wanted == CrowdLook.HUMAN and k.kind < ids.size(): p._set_body(ids[k.kind])
	return p


static func of_agent(a: TrafficField.Agent) -> VoicePerson:
	var p := VoicePerson.new()
	p.role = "traffic"
	p.salt = hash(a.kind) + a.slot * 7 + int(a.tint.r * 100.0)
	p.agent = a
	return p


static func at(p_role: String, where: Vector3, p_salt: int) -> VoicePerson:
	var p := VoicePerson.new()
	p.role = p_role
	p.salt = p_salt
	p.point = where
	return p


## Heard from something that moves: a police car's loudspeaker.
static func through(p_role: String, from: Node3D) -> VoicePerson:
	var p := VoicePerson.new()
	p.role = p_role
	p.via = from
	return p


func _set_body(id: String) -> void:
	body = id
	var f := HumanBody.facts(id)
	if f.is_empty(): return
	sex = f.sex
	age = age_group(float(f.age))


static func age_group(years: float) -> String:
	return "young" if years < 28.0 else ("elder" if years >= 60.0 else "adult")


func voice(bank: VoiceBank, lang: String) -> String:
	if not _voice.has(lang): _voice[lang] = bank.voice_for(body, role, lang, salt)
	return _voice[lang]


## For VoiceBank.pick().
func filter(bank: VoiceBank, lang: String) -> Dictionary:
	var v := voice(bank, lang)
	if body != "" or v == "": return {"voice": v, "sex": sex, "age": age}
	return {"voice": v, "sex": bank.voices[v].get("sex", "any"), "age": bank.voices[v].get("age", "any")}


## The close-up person that is drawn, or null.
func face() -> HumanAvatar:
	if via != null: return null
	if walker != null: return walker.twin as HumanAvatar if is_instance_valid(walker.twin) else null
	return avatar if is_instance_valid(avatar) and not avatar.is_queued_for_deletion() else null


## Follows the person. Stays at the last place when the person is gone.
func head() -> Vector3:
	if is_instance_valid(via): point = via.global_position + AGENT_HEAD
	if via != null: return point
	var f := face()
	if f != null and f.is_inside_tree(): point = f.head_point()
	elif walker != null: point = walker.pos + WALKER_HEAD
	elif agent != null: point = agent.xf.origin + AGENT_HEAD
	return point


func same_as(o: VoicePerson) -> bool:
	return o != null and (o == self or walker != null and o.walker == walker or agent != null and o.agent == agent or avatar != null and o.avatar == avatar)
