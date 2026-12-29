class_name PhonePanel
extends Control
## The phone on the dashboard. The HUD decides when it opens; this decides which page it shows.

signal closed
const WIDTH := 560.0
var rides: RideManager
var home := PhoneHome.new()
var trip := PhoneTrip.new()
var otp := PhoneOtp.new()
var payment := PhonePayment.new()
var rating := PhoneRating.new()
var earnings := PhoneEarnings.new()
var garage := PhoneGarage.new()
var settings_page := PhoneScreen.new()
var settings_view := SettingsView.new()
var band := KiteBand.new()
var close: KitButton
var tabs := HBoxContainer.new()
var tab_buttons: Dictionary = {}
var current: PhoneScreen
var modal := false
var _body := MarginContainer.new()
var _frame := Panel.new()
var _tw: Tween
var _home_x := 0.0


func _init() -> void:
	visible = false


func setup(manager: RideManager) -> void:
	rides = manager
	mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.INDIGO_DEEP, 8, 26))
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	add_child(band)
	for side in ["left", "right"]: _body.add_theme_constant_override("margin_" + side, 22)
	_body.add_theme_constant_override("margin_top", 14)
	_body.add_theme_constant_override("margin_bottom", 14)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_body.minimum_size_changed.connect(_fit_body, CONNECT_DEFERRED)
	settings_page.title_key = "ui_settings"
	settings_page.add_child(settings_view)
	for s: PhoneScreen in [home, trip, otp, payment, rating, earnings, garage, settings_page]:
		s.visible = false
		_body.add_child(s)
		s.setup(rides)
	settings_page.title_key = "ui_settings"
	tabs.add_theme_constant_override("separation", 6)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t: Array in [["home", home], ["trip", trip], ["earnings", earnings], ["garage", garage], ["settings", settings_page]]:
		var b := KitButton.make("", "QuietButton", t[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_page.bind(t[1]))
		tab_buttons[t[1]] = b
		tabs.add_child(b)
	add_child(tabs)
	close = KitButton.make("", "HudButton", "close")
	UiKit.bare(close)
	close.pressed.connect(_on_close)
	add_child(close)
	visible = false


func place(at: Vector2, h: float) -> void:
	_home_x = at.x
	position = at
	size = Vector2(WIDTH, h)
	_frame.size = size
	band.position = Vector2(8, 8)
	band.size = Vector2(WIDTH - 16, 88)
	close.position = Vector2(WIDTH - 8 - 96, 0)
	close.size = Vector2(96, 96)
	tabs.position = Vector2(18, h - 114)
	tabs.size = Vector2(WIDTH - 36, 100)
	_fit_body()


func _fit_body() -> void:
	for side in ["top", "bottom"]: _body.add_theme_constant_override("margin_" + side, 8 if modal else 12)
	var bottom := size.y - (114.0 if tabs.visible else 8.0)
	_body.position = Vector2(8, 96)
	_body.size = Vector2(WIDTH - 16, bottom - 96)


## Modal pages belong to a ride step: no tabs, no close button, nothing to get lost in.
func open(page: PhoneScreen, is_modal: bool, from_right: bool = true) -> void:
	modal = is_modal
	var was := visible
	visible = true
	close.visible = not is_modal
	show_page(page)
	if was: return
	if _tw != null: _tw.kill()
	position.x = _home_x + (90.0 if from_right else -90.0)
	modulate.a = 0.0
	_tw = create_tween().set_parallel()
	_tw.tween_property(self, "position:x", _home_x, UiKit.MOTION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate:a", 1.0, UiKit.MOTION * 0.6)


## Settings fills the phone, so there the corner button leads back instead of closing.
func _on_close() -> void:
	if current == settings_page: show_page(trip if rides.ride != null else home)
	else: closed.emit()


func shut() -> void:
	if _tw != null: _tw.kill()
	position.x = _home_x
	modulate.a = 1.0
	visible = false
	modal = false
	if current != null: current.visible = false
	current = null


func show_page(page: PhoneScreen) -> void:
	if current != page:
		if current != null: current.visible = false
		current = page
		page.visible = true
		if page == otp: otp.start()
		elif page == rating: rating.start()
	refresh()


func refresh() -> void:
	if current == null: return
	tabs.visible = not modal and current != settings_page
	close.icon = UiKit.icon("back" if current == settings_page else "close")
	_fit_body()
	(tab_buttons[trip] as Control).visible = rides.ride != null
	(tab_buttons[garage] as Control).visible = garage.garage != null
	for p: PhoneScreen in tab_buttons:
		(tab_buttons[p] as KitButton).theme_type_variation = "PickedButton" if p == current else "QuietButton"
	current.refresh()
	band.title = current.title_key


func _process(_delta: float) -> void:
	# The rating page changes its own title when it moves from the bill to the stars.
	if current != null and band.title != current.title_key: band.title = current.title_key
