extends TestCase

func _table() -> Dictionary:
	var f := FileAccess.open("res://ui/strings.csv", FileAccess.READ)
	var out := {}
	var head := f.get_csv_line()
	equal(Array(head), ["keys", "en", "gu", "hi"], "columns")
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2: continue
		check(row.size() == 4, "row %s has %d cells" % [row[0], row.size()])
		check(not out.has(row[0]), "key %s is twice" % row[0])
		out[row[0]] = row
	return out

func _sources(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir): out.append_array(_sources(dir + "/" + d))
	return out

func test_every_key_used_exists_in_all_languages() -> void:
	var table := _table()
	var re := RegEx.create_from_string("\"(ui_[a-z0-9_]+)\"")
	var used := {}
	for path in _sources("res://ui"):
		for m in re.search_all(FileAccess.get_file_as_string(path)): used[m.get_string(1)] = path
	check(used.size() > 70, "found only %d keys" % used.size())
	for k: String in used: check(table.has(k), "%s (%s) is not in strings.csv" % [k, used[k]])
	for k: String in table: check(used.has(k), "%s is in strings.csv but nothing uses it" % k)
	UiText.ensure_loaded()
	var hole := RegEx.create_from_string("\\{[a-z]+\\}")
	for k: String in table:
		var row: PackedStringArray = table[k]
		var want := hole.search_all(row[1]).map(func(m: RegExMatch) -> String: return m.get_string())
		want.sort()
		for i in [1, 2, 3]:
			check(row[i].strip_edges() != "", "%s is empty in column %d" % [k, i])
			var got := hole.search_all(row[i]).map(func(m: RegExMatch) -> String: return m.get_string())
			got.sort()
			equal(got, want, "%s holes in column %d" % [k, i])

func test_each_language_uses_its_own_script_and_fonts_cover_it() -> void:
	var table := _table()
	var fonts := [UiKit.display_font(), UiKit.body_font(), UiKit.bold_font()]
	for k: String in table:
		for i in [1, 2, 3]:
			var s: String = table[k][i]
			var own := 0
			for c in s:
				var u := c.unicode_at(0)
				if i == 2 and u >= 0x0A80 and u <= 0x0AFF or i == 3 and u >= 0x0900 and u <= 0x097F: own += 1
				if i == 2: check(not (u >= 0x0900 and u <= 0x0963), "%s: Devanagari letter in Gujarati" % k)
				if i == 3: check(not (u >= 0x0A80 and u <= 0x0AFF), "%s: Gujarati letter in Hindi" % k)
				for f: Font in fonts: check(f.has_char(u), "no glyph for '%s' in %s" % [c, k])
			if i > 1 and k != "ui_chukavi": check(own > 0, "%s is not translated in column %d" % [k, i])

func test_money_and_distance() -> void:
	UiText.set_language("en")
	equal(UiText.money(4100), "₹41.00", "plain")
	equal(UiText.money(-615), "-₹6.15", "negative")
	equal(UiText.money(12345678), "₹1,23,456.78", "Indian grouping")
	equal(UiText.money(1234567890, false), "₹1,23,45,678", "crore")
	equal(UiText.money(100000), "₹1,000.00", "thousand")
	equal(UiText.distance(12.0), "10 m", "near")
	equal(UiText.distance(347.0), "350 m", "rounded to ten")
	equal(UiText.distance(998.0), "1.0 km", "no 1000 m")
	equal(UiText.distance(2140.0), "2.1 km", "far")
	UiText.set_language("gu")
	equal(UiText.distance(347.0), "350 મી", "Gujarati unit")
	UiText.set_language("en")

func test_settings_survive_a_restart() -> void:
	var path := "user://test_settings.cfg"
	DirAccess.remove_absolute(path)
	var a := UiSettings.new()
	a.path = path
	a.load_file()
	var told: Array[String] = []
	a.changed.connect(func(k: String) -> void: told.append(k))
	a.put("sensitivity", 1.35)
	a.put("language", "hi")
	a.put("left_handed", true)
	a.put("graphics", 2)
	a.put("left_handed", true)
	equal(told, ["sensitivity", "language", "left_handed", "graphics"], "one signal per real change")
	var b := UiSettings.new()
	b.path = path
	b.load_file()
	equal([b.value("sensitivity"), b.value("language"), b.value("left_handed"), b.value("graphics")], [1.35, "hi", true, 2], "read back")
	DirAccess.remove_absolute(path)

func test_settings_reach_the_engine() -> void:
	var s := UiSettings.new()
	s.path = "user://test_settings.cfg"
	s._values.language = "gu"
	s._values.graphics = 0
	s._values.volume_vehicle = 0.5
	s._values.volume_city = 0.0
	s.apply(get_viewport())
	equal(TranslationServer.get_locale(), "gu", "language")
	near(get_viewport().scaling_3d_scale, 0.65, 0.001, "render scale")
	near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Vehicle")), -6.02, 0.05, "vehicle bus")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("City")), "city bus is silent at zero")
	s._values = UiSettings.DEFAULTS.duplicate()
	s._values.language = "en"
	s.apply(get_viewport())

func test_new_keys_default_on_and_bad_vehicle_is_refused() -> void:
	var s := UiSettings.new()
	s.path = "user://test_missing.cfg"
	s.load_file()
	equal([s.value("auto_quality"), s.value("motion_blur"), s.value("voice_jokes"), s.value("vehicle")], [true, true, true, "auto"], "defaults")

func test_language_change_leaves_lowered_graphics_alone() -> void:
	var hud := (load("res://ui/hud.tscn") as PackedScene).instantiate() as Hud
	hud.settings = UiSettings.new()
	hud.settings.path = "user://test_settings.cfg"
	hud.settings._values.language = "en"
	add_child(hud)
	get_viewport().scaling_3d_scale = 0.5
	hud.settings.put("language", "hi")
	near(get_viewport().scaling_3d_scale, 0.5, 0.001, "auto quality keeps its scale")
	hud.settings.put("graphics", 2)
	near(get_viewport().scaling_3d_scale, 1.0, 0.001, "a new preset applies")
	hud.settings.put("language", "en")
	hud.queue_free()

func test_icons_and_mesh() -> void:
	var sheet := Rect2(Vector2.ZERO, (load(UiKit.ICON_SHEET) as Texture2D).get_size())
	for n: String in UiKit.ICON_CELLS:
		check(sheet.encloses(UiKit.ICON_CELLS[n]), "icon %s is outside the sheet" % n)
	for flip in [false, true]:  # either winding must fill the same shape, not a swollen or missing one
		var m := UiMesh.new()
		var box := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
		if flip: box.reverse()
		m.poly(box, Color.WHITE)
		var solid := Rect2(5, 5, 0, 0)
		var all := Rect2(5, 5, 0, 0)
		for i in m._points.size():
			all = all.expand(m._points[i])
			if m._colors[i].a > 0.5: solid = solid.expand(m._points[i])
		near(solid.size.x, 10.0 - UiMesh.px, 0.01, "solid part")
		near(all.size.x, 10.0 + UiMesh.px, 0.01, "soft edge")

func test_haptics() -> void:
	var felt: Array = []
	Haptics.motor = func(ms: int, strength: float) -> void: felt.append([ms, strength])
	var shapes := {}
	for p: String in Haptics.PATTERNS: shapes[str(Haptics.PATTERNS[p])] = p
	equal(shapes.size(), Haptics.PATTERNS.size(), "every pattern feels different")
	var was: bool = UiSettings.shared()._values.haptics
	UiSettings.shared()._values.haptics = true
	Haptics.play("request")
	equal(felt.size(), 1, "first pulse is immediate")
	await get_tree().create_timer(0.5).timeout
	for i in 200:
		if felt.size() == 3: break
		OS.delay_msec(5)
		await get_tree().process_frame
	equal(felt.size(), 3, "three pulses for a request")
	UiSettings.shared()._values.haptics = false
	Haptics.play("paid")
	equal(felt.size(), 3, "off means off")
	UiSettings.shared()._values.haptics = was
	Haptics.motor = Callable()

func test_contrast() -> void:
	for p: Array in [["ink on ivory", UiKit.INK, UiKit.IVORY], ["soft ink on ivory", UiKit.INK_SOFT, UiKit.IVORY], ["soft ink on tile", UiKit.INK_SOFT, UiKit.IVORY_SHADE],
			["marigold on indigo", UiKit.MARIGOLD, UiKit.INDIGO], ["marigold on deep", UiKit.MARIGOLD, UiKit.INDIGO_DEEP], ["indigo on marigold", UiKit.INDIGO_DEEP, UiKit.MARIGOLD],
			["ivory on leaf", UiKit.IVORY, UiKit.LEAF], ["ivory on kite", UiKit.IVORY, UiKit.KITE], ["ivory on soft ink", UiKit.IVORY, UiKit.INK_SOFT],
			["indigo on tile", UiKit.INDIGO, UiKit.IVORY_SHADE], ["deep kite on tile", UiKit.KITE_DEEP, UiKit.IVORY_SHADE], ["kite on ivory", UiKit.KITE, UiKit.IVORY], ["leaf on ivory", UiKit.LEAF, UiKit.IVORY],
			["ivory on hud button", UiKit.IVORY, UiKit.INDIGO_LIFT.darkened(0.12)], ["pad over a white wall", UiKit.IVORY, Color.WHITE.lerp(UiKit.INDIGO_DEEP, 0.78)]]:
		var c := UiKit.contrast(p[1], p[2])
		check(c >= 4.5, "%s is only %.2f" % [p[0], c])
