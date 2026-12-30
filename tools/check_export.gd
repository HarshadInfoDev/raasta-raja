extends SceneTree
## Writes every stored value of the data files, to compare the project with an unpacked APK. See tools/check_export.sh.
func _init() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	for path in FileAccess.get_file_as_string(OS.get_cmdline_user_args()[1]).split("\n", false):
		var p: Resource = load(path)
		if p == null: f.store_line("%s MISSING" % path); continue
		if p is PackedScene:
			var st := (p as PackedScene).get_state()
			for n in st.get_node_count():
				for k in st.get_node_property_count(n): f.store_line("%s #%d %s = %s" % [path, n, st.get_node_property_name(n, k), var_to_str(st.get_node_property_value(n, k)).replace("\n", " ")])
			continue
		for q in p.get_property_list():
			if q.usage & PROPERTY_USAGE_STORAGE and q.name not in ["script", "resource_path"]: f.store_line("%s %s = %s" % [path, q.name, var_to_str(p.get(q.name)).replace("\n", " ")])
	f.close(); quit()
