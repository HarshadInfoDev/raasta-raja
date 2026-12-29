class_name PackScreen
extends CanvasLayer
## The player's own sounds: add files, listen, say when they are played, switch the pack on or off, delete.
## Works in pages with arrows, because every row is a button and nobody should have to scroll with a fingertip.

const SIZE := Vector2(1090, 680)
const ROWS := 3
const EVENTS_A_PAGE := 6
const FILTERS: PackedStringArray = ["*.mp3,*.wav,*.ogg;Audio;audio/mpeg,audio/wav,audio/x-wav,audio/ogg,application/ogg"]
const EVENTS: Dictionary = {
	"crash_small": "ui_ev_crash_small", "crash_big": "ui_ev_crash_big", "near_miss": "ui_ev_near_miss", "speeding": "ui_ev_speeding",
	"harsh_brake": "ui_ev_harsh_brake", "harsh_turn": "ui_ev_harsh_turn", "drift": "ui_ev_drift", "stunt_jump": "ui_ev_stunt_jump",
	"overtake": "ui_ev_overtake", "overtaken": "ui_ev_overtaken", "pothole": "ui_ev_pothole", "breaker": "ui_ev_breaker",
	"long_jam": "ui_ev_long_jam", "red_light_wait": "ui_ev_red_light_wait", "horn_spam": "ui_ev_horn_spam", "wrong_turn": "ui_ev_wrong_turn",
	"uturn_wrong": "ui_ev_uturn_wrong", "cow_ahead": "ui_ev_cow_ahead", "memo_signal": "ui_ev_memo_signal", "memo_speeding": "ui_ev_memo_speeding",
	"memo_wrong_side": "ui_ev_memo_wrong_side", "police_near": "ui_ev_police_near", "police_chase": "ui_ev_police_chase", "police_escape": "ui_ev_police_escape",
	"offer_accept": "ui_ev_offer_accept", "refuse_offer": "ui_ev_refuse_offer", "greet_passenger": "ui_ev_greet_passenger", "arrive": "ui_ev_arrive",
	"tip": "ui_ev_tip", "high_rating": "ui_ev_high_rating", "low_rating": "ui_ev_low_rating", "cancel": "ui_ev_cancel",
	"mission_done": "ui_ev_mission_done", "mission_failed": "ui_ev_mission_failed", "day_record": "ui_ev_day_record"}

## Why a file was refused, as MemePacks says it.
const REASONS: Dictionary = {"many": "ui_pack_many", "unreadable": "ui_pack_unreadable", "big": "ui_pack_big", "kind": "ui_pack_kind",
	"broken": "ui_pack_broken", "long": "ui_pack_long", "unwritten": "ui_pack_unwritten"}

var packs := MemePacks.new()
var selected: MemePacks.Clip
var message: Label
var add_button: KitButton
var on_button: KitButton
var only_button: KitButton
var play_button: KitButton
var delete_button: KitButton
var close_button: KitButton
var rows: Array[KitButton] = []
var choices: Array[KitButton] = []
## Opens the picker and calls back with the chosen paths. Tests put their own here.
var pick_files: Callable = _pick_native
var _page := 0
var _event_page := 0
var _sure := false
var _changed := false
var _wants := ""                     ## path that shall be heard as soon as it is loaded
var _root := Control.new()
var _panel := Panel.new()
var _detail := VBoxContainer.new()
var _name: Label
var _when: Label
var _list_arrows: Array[KitButton] = []
var _event_arrows: Array[KitButton] = []
var _player := AudioStreamPlayer.new()


func _init() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UiKit.theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.INDIGO_DEEP, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_panel.add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.INDIGO_DEEP, 8, 26))
	_root.add_child(_panel)
	var band := KiteBand.new()
	band.title = "ui_my_sounds"
	band.position = Vector2(8, 8)
	band.size = Vector2(SIZE.x - 16, 88)
	_panel.add_child(band)
	close_button = KitButton.make("", "HudButton", "close")
	UiKit.bare(close_button)
	close_button.position = Vector2(SIZE.x - 8 - 96, 0)
	close_button.size = Vector2(96, 96)
	close_button.pressed.connect(shut)
	_panel.add_child(close_button)
	_build_list()
	_build_detail()
	SoundBank.bus(SoundBank.BUS_COMIC)
	_player.bus = SoundBank.BUS_COMIC
	add_child(_player)
	packs.scanned.connect(_on_scanned)
	add_child(packs)
	_root.resized.connect(_layout)
	_layout()
	refresh()


func _layout() -> void:
	_panel.size = SIZE
	_panel.position = ((_root.size - SIZE) * 0.5).floor()


func _build_list() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = Vector2(26, 108)
	v.size = Vector2(510, 0)
	_panel.add_child(v)
	var top := PhoneScreen.row(8)
	add_button = _button("ui_pack_add", _on_add, "GoButton")
	on_button = _button("ui_pack_on", _on_toggle)
	only_button = _button("ui_pack_replace", _on_only)
	for b: KitButton in [add_button, on_button, only_button]: top.add_child(b)
	v.add_child(top)
	for i in ROWS:
		var b := _button("", _on_row.bind(i))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		rows.append(b)
		v.add_child(b)
	v.add_child(_arrows(_list_arrows, func(by: int) -> void: _page += by))


func _build_detail() -> void:
	message = UiKit.label("", "")
	message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.position = Vector2(566, 118)
	message.size = Vector2(490, 480)
	message.clip_text = true
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(message)
	_detail.add_theme_constant_override("separation", 8)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.position = Vector2(556, 108)
	_detail.size = Vector2(510, 0)
	_panel.add_child(_detail)
	var act := PhoneScreen.row(8)
	play_button = _button("ui_pack_play", _on_play, "QuietButton", "play")
	delete_button = _button("ui_pack_delete", _on_delete)
	act.add_child(play_button)
	act.add_child(delete_button)
	_detail.add_child(act)
	_name = PhoneScreen.one_line(UiKit.label("", "StrongLabel"))
	_when = PhoneScreen.one_line(UiKit.label("", "CaptionLabel"))
	for l: Label in [_name, _when]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var said := VBoxContainer.new()
	said.add_theme_constant_override("separation", -6)
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	said.add_child(_name)
	said.add_child(_when)
	_detail.add_child(said)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in EVENTS_A_PAGE:
		var b := _button("", _on_choice.bind(i))
		b.custom_minimum_size.y = 80.0
		choices.append(b)
		grid.add_child(b)
	_detail.add_child(grid)
	_detail.add_child(_arrows(_event_arrows, func(by: int) -> void: _event_page += by))


func _button(text: String, on_press: Callable, look: String = "QuietButton", icon: String = "") -> KitButton:
	var b := KitButton.make(text, look, icon)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 23)
	b.add_theme_constant_override("icon_max_width", 30)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text != "" else TextServer.AUTOWRAP_OFF
	UiKit.tight(b, 8.0)
	b.pressed.connect(on_press)
	return b


func _arrows(into: Array[KitButton], turn: Callable) -> HBoxContainer:
	var h := PhoneScreen.row(8)
	for by: int in [-1, 1]:
		var b := _button("", func() -> void:
			turn.call(by)
			refresh(), "QuietButton", "left" if by < 0 else "right")
		b.custom_minimum_size.y = 80.0
		into.append(b)
		h.add_child(b)
	return h


func _look(b: KitButton, look: String) -> void:
	b.theme_type_variation = look
	UiKit.tight(b, 8.0)


func clips() -> Array[MemePacks.Clip]:
	var out: Array[MemePacks.Clip] = []
	for p in packs.packs: out.append_array(p.clips)
	return out


## The pack the two switches belong to: that of the chosen sound, or the first one.
func pack() -> MemePacks.Pack:
	if selected != null: return packs.pack(selected.pack)
	return packs.packs[0] if not packs.packs.is_empty() else null


static func event_text(event: String) -> String:
	if event == "": return UiText.t("ui_pack_never")
	return UiText.t(EVENTS[event]) if EVENTS.has(event) else event


func refresh() -> void:
	var all := clips()
	var pages := maxi(ceili(all.size() / float(ROWS)), 1)
	_page = clampi(_page, 0, pages - 1)
	for i in ROWS:
		var n := _page * ROWS + i
		rows[i].visible = n < all.size()
		if n >= all.size(): continue
		rows[i].text = "%s\n%s · %.1f s" % [all[n].file, event_text(all[n].event), all[n].seconds]
		_look(rows[i], "PickedButton" if all[n] == selected else "QuietButton")
	_list_arrows[0].disabled = _page == 0
	_list_arrows[1].disabled = _page >= pages - 1
	for b in _list_arrows: b.visible = pages > 1
	var p := pack()
	for b: KitButton in [on_button, only_button]: b.visible = p != null and not all.is_empty()
	if p != null:
		_look(on_button, "PickedButton" if p.on else "QuietButton")
		_look(only_button, "PickedButton" if p.replace else "QuietButton")
	_detail.visible = selected != null
	message.visible = selected == null
	if selected == null: return
	_name.text = selected.file
	_when.text = UiText.t("ui_pack_when") + ": " + event_text(selected.event)
	delete_button.text = "ui_pack_sure" if _sure else "ui_pack_delete"
	_look(delete_button, "StopButton" if _sure else "QuietButton")
	var names := EVENTS.keys()
	var last := ceili(names.size() / float(EVENTS_A_PAGE)) - 1
	_event_page = clampi(_event_page, 0, last)
	for i in EVENTS_A_PAGE:
		var n := _event_page * EVENTS_A_PAGE + i
		choices[i].visible = n < names.size()
		if n >= names.size(): continue
		choices[i].text = EVENTS[names[n]]
		_look(choices[i], "PickedButton" if names[n] == selected.event else "QuietButton")
	_event_arrows[0].disabled = _event_page == 0
	_event_arrows[1].disabled = _event_page == last


func tell(refused: Array) -> void:
	var lines: PackedStringArray = []
	for r in refused.slice(0, 8): lines.append("%s: %s" % [str(r.file).left(28), UiText.t(REASONS[r.reason])])
	if lines.is_empty() and clips().is_empty(): lines.append(UiText.t("ui_pack_empty"))
	message.text = "\n".join(lines)


func _on_scanned() -> void:
	if selected != null:
		var same: Array = clips().filter(func(c: MemePacks.Clip) -> bool: return c.pack == selected.pack and c.file == selected.file)
		selected = same[0] if not same.is_empty() else null
	tell(packs.problems)
	refresh()


# --- Buttons ---

func _on_add() -> void:
	pick_files.call(_on_picked)


## The system's own file picker. On Android it hands out single files without any storage permission.
func _pick_native(then: Callable) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		selected = null
		message.text = UiText.t("ui_pack_no_picker")
		refresh()
		return
	var back := func(ok: bool, paths: PackedStringArray, _filter: int) -> void: if ok: then.call_deferred(paths)
	var err := DisplayServer.file_dialog_show(tr("ui_pack_add"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, FILTERS, back)
	if err != OK:
		selected = null
		message.text = UiText.t("ui_pack_no_picker")
		refresh()


func _on_picked(paths: PackedStringArray) -> void:
	if paths.is_empty() or not is_inside_tree(): return
	_changed = true
	add_button.disabled = true
	packs.import_files(paths, func(refused: Array[Dictionary]) -> void:
		add_button.disabled = false
		selected = null
		_page = 1000                 # the last page, where new files usually are
		tell(refused + packs.problems)
		refresh())


func _on_row(i: int) -> void:
	var n := _page * ROWS + i
	if n >= clips().size(): return
	selected = clips()[n] if clips()[n] != selected else null
	_sure = false
	_player.stop()
	if selected != null: _event_page = maxi(EVENTS.keys().find(selected.event), 0) / EVENTS_A_PAGE
	refresh()


func _on_play() -> void:
	if selected == null: return
	if _player.playing:
		_player.stop()
		return
	_wants = selected.path(packs.root)
	packs.request(_wants)


func _process(_dt: float) -> void:
	if _wants == "": return
	var s := packs.state(_wants)
	if s == MemePacks.LOADING: return
	if s == MemePacks.READY:
		_player.stream = packs.stream(_wants)
		_player.play()
	_wants = ""


func _on_choice(i: int) -> void:
	if selected == null: return
	var event: String = EVENTS.keys()[_event_page * EVENTS_A_PAGE + i]
	packs.bind_clip(selected, "" if selected.event == event else event)
	_changed = true
	refresh()


## The first press asks, the second one deletes.
func _on_delete() -> void:
	if selected == null: return
	if not _sure:
		_sure = true
		refresh()
		return
	_sure = false
	_player.stop()
	packs.delete_clip(selected)
	selected = null
	_changed = true
	tell([])
	refresh()


func _on_toggle() -> void:
	packs.set_on(pack(), not pack().on)
	_changed = true
	refresh()


func _on_only() -> void:
	packs.set_replace(pack(), not pack().replace)
	_changed = true
	refresh()


func shut() -> void:
	var others := get_tree()
	packs.remove_from_group(MemePacks.GROUP)
	if _changed: others.call_group(MemePacks.GROUP, &"scan")
	queue_free()
