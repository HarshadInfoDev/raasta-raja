class_name PhoneGarage
extends PhoneScreen
## Fuel and service, upgrades, and paint for the vehicle that stands beside the phone.

const PAGES: PackedStringArray = ["ui_garage_care", "ui_garage_upgrades", "ui_garage_paint"]
const NAMES: Dictionary = {"engine": "ui_up_engine", "brakes": "ui_up_brakes", "tyres": "ui_up_tyres", "seats": "ui_up_seats"}

var garage: Garage
var page := 0
var page_buttons: Array[KitButton] = []
var fuel_button: KitButton
var service_button: KitButton
var fuel_bar: ProgressBar
var fuel_label: Label
var health_bar: ProgressBar
var upgrade_buttons: Dictionary = {}
var paint_buttons: Dictionary = {}
var note: Label
var _pages: Array[Control] = []


func build() -> void:
	title_key = "ui_garage"
	add_theme_constant_override("separation", 3)
	var top := row(6)
	for i in PAGES.size():
		var b := KitButton.make(PAGES[i], "QuietButton")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 25)
		b.pressed.connect(show_part.bind(i))
		page_buttons.append(b)
		top.add_child(b)
	add_child(top)
	_pages = [_care(), _upgrades(), _paints()]
	for p in _pages: add_child(p)
	add_child(UiKit.spacer())
	note = UiKit.label("", "CaptionLabel")
	note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(one_line(note))


func show_garage(p_garage: Garage) -> void:
	garage = p_garage
	garage.changed.connect(func() -> void: if is_visible_in_tree(): refresh())
	show_part(0)


func show_part(i: int) -> void:
	page = i
	refresh()


func _care() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fuel_bar = _bar(UiKit.MARIGOLD)
	health_bar = _bar(UiKit.LEAF)
	fuel_button = KitButton.make("", "GoButton")
	fuel_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	fuel_button.pressed.connect(func() -> void: _did(garage.fill()))
	service_button = KitButton.make("", "Button")
	service_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	service_button.pressed.connect(func() -> void: _did(garage.service()))
	for r: Array in [["ui_fuel", fuel_bar, fuel_button], ["ui_condition", health_bar, service_button]]:
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 0)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var line := row(14)
		var name_ := UiKit.label(r[0], "CaptionLabel")
		if r[0] == "ui_fuel": fuel_label = name_
		line.add_child(name_)
		line.add_child(r[1])
		inner.add_child(line)
		inner.add_child(r[2])
		v.add_child(tile(UiKit.IVORY_SHADE, inner, Vector2(12, 3)))
	return v


func _upgrades() -> Control:
	var g := _grid(2)
	for what in Garage.UPGRADES:
		var b := _card(Vector2(0, 134), 27)
		b.pressed.connect(func() -> void: _did(garage.upgrade(what)))
		upgrade_buttons[what] = b
		g.add_child(b)
	return g


func _paints() -> Control:
	var g := _grid(4)
	for id: String in Garage.PAINTS:
		var b := _card(Vector2(0, 134), 25)
		b.pressed.connect(func() -> void: _did(garage.paint(id)))
		paint_buttons[id] = b
		g.add_child(b)
	return g


func refresh() -> void:
	if garage == null: return
	for i in PAGES.size():
		_pages[i].visible = i == page
		page_buttons[i].theme_type_variation = "PickedButton" if i == page else "QuietButton"
		UiKit.tight(page_buttons[i], 6.0)
	var money := rides.wallet.balance_paise
	var free := garage.is_free()
	note.text = UiText.t("ui_garage_later") if not free and page > 0 else UiText.t("ui_garage_money", {"sum": UiText.money(money, false)})
	match page:
		0:
			var battery := garage.is_electric()
			fuel_label.text = "ui_charge" if battery else "ui_fuel"
			fuel_bar.value = garage.mine.fuel
			health_bar.value = 1.0 - garage.mine.wear
			_offer(fuel_button, "ui_charge_fill" if battery else "ui_fuel_fill", garage.fuel_price(), "ui_charge_full" if battery else "ui_fuel_full", money >= 100)
			_offer(service_button, "ui_service", garage.service_price(), "ui_service_good", free and money >= garage.service_price())
		1:
			for what: String in upgrade_buttons:
				var b := upgrade_buttons[what] as KitButton
				var price := garage.upgrade_price(what)
				var level: int = garage.mine.levels[what]
				b.text = "%s  %s\n%s" % [UiText.t("ui_up_motor" if what == "engine" and garage.is_electric() else NAMES[what]), "%d / %d" % [level, Garage.MAX_LEVEL],
					UiText.money(price, false) if price > 0 else UiText.t("ui_up_best")]
				b.disabled = price <= 0 or not free or money < price
		2:
			for id: String in paint_buttons:
				var b := paint_buttons[id] as KitButton
				var price := garage.paint_price(id)
				var on := garage.mine.paint == id
				var c: Color = garage.factory_color() if id == Garage.FACTORY else Garage.PAINTS[id]
				var ink := UiKit.IVORY if UiKit.contrast(c, UiKit.IVORY) > UiKit.contrast(c, UiKit.INK) else UiKit.INK
				var can := not on and free and money >= price
				b.disabled = not can
				b.icon = UiKit.icon("check") if on else null
				b.text = UiText.money(price, false) if price > 0 else ""
				b.add_theme_color_override("icon_disabled_color", ink)
				for n in ["normal", "hover", "pressed", "disabled"]:
					b.add_theme_stylebox_override(n, UiKit.framed(c, UiKit.INDIGO_DEEP if on else c.darkened(0.3), 7 if on else 3, 14, Vector2(4, 4)))
				for n in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
					b.add_theme_color_override(n, ink)


func _offer(b: KitButton, key: String, price: int, done_key: String, can: bool) -> void:
	b.text = "%s  %s" % [UiText.t(key), UiText.money(price, false)] if price > 0 else UiText.t(done_key)
	b.disabled = price <= 0 or not can


func _did(ok: bool) -> void:
	Haptics.play("accepted" if ok else "wrong")
	refresh()


static func _bar(tint: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1.0
	b.step = 0.0
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 20)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", UiKit.plate(UiKit.IVORY_LINE, 6, 0, Color.BLACK, Vector2.ZERO))
	b.add_theme_stylebox_override("fill", UiKit.plate(tint, 6, 0, Color.BLACK, Vector2.ZERO))
	return b


static func _grid(columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## A big button whose words are put together here, so nobody else may translate them.
static func _card(least: Vector2, font: int) -> KitButton:
	var b := KitButton.make("", "QuietButton")
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(UiKit.TOUCH_MIN, maxf(least.y, UiKit.TOUCH_MIN))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", font)
	UiKit.tight(b, 6.0)
	return b
