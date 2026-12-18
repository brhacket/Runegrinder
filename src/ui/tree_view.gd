extends Control
## Passive tree overlay: pan/zoom canvas with all 38 keystones, notables,
## small passives and jewel sockets. Tap a node adjacent to your tree to
## allocate; tap an allocated leaf to refund.

var game: Control
var camera_zoom := 0.55
var camera_pos := Vector2.ZERO
var _pan_touch := -1
var _pan_last := Vector2.ZERO
var _hover_id := -1
var _tooltip: Control
var _info: Label
var _points_lbl: Label
var _search: LineEdit
var _search_hits: Dictionary = {}
var _drag_moved := false
var _mouse_down := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Center on the player's class start.
	var start_id: int = DB.start_nodes.get(GameState.class_id, 0)
	if DB.tree_index.has(start_id):
		camera_pos = DB.tree_index[start_id]["pos"]

	# Panel chrome.
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_stylebox_override("panel", _panel_style())
	add_child(top)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	top.add_child(row)

	var title := Label.new()
	title.text = "PASSIVE SKILL TREE"
	title.theme_type_variation = "title"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	row.add_child(title)

	_points_lbl = Label.new()
	_points_lbl.add_theme_font_size_override("font_size", 22)
	_points_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	row.add_child(_points_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_search = LineEdit.new()
	_search.placeholder_text = "search nodes..."
	_search.custom_minimum_size = Vector2(220, 40)
	_search.text_changed.connect(_on_search)
	row.add_child(_search)

	var close := Button.new()
	close.text = "Close (T)"
	close.pressed.connect(_close)
	row.add_child(close)

	# Bottom info line.
	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.add_theme_stylebox_override("panel", _panel_style())
	add_child(bottom)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(1100, 0)
	_info.add_theme_color_override("font_color", Color(0.8, 0.77, 0.7))
	bottom.add_child(_info)

	# Tooltip near top.
	_tooltip = Control.new()
	_tooltip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tooltip.position.y = 70
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tooltip)

	GameState.points_changed.connect(func(): queue_redraw())
	_center_on_start()


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.04, 0.06, 0.92)
	s.border_color = Color(0.45, 0.38, 0.26, 0.8)
	s.set_border_width_all(1)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _center_on_start() -> void:
	var start_id: int = DB.start_nodes.get(GameState.class_id, 0)
	if DB.tree_index.has(start_id):
		camera_pos = DB.tree_index[start_id]["pos"]
	# Transform world->screen: screen = (world - camera_pos) * zoom + viewport/2.
	queue_redraw()


func _w2s(p: Vector2) -> Vector2:
	return (p - camera_pos) * camera_zoom + size / 2.0


func _s2w(p: Vector2) -> Vector2:
	return (p - size / 2.0) / camera_zoom + camera_pos


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var ev: InputEventMouseButton = event
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_mouse_down = true
				_drag_moved = false
				_pan_last = ev.position
			else:
				if _mouse_down and not _drag_moved:
					_click(ev.position)
				_mouse_down = false
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			camera_zoom = clampf(camera_zoom * 1.15, 0.22, 2.4)
			queue_redraw()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			camera_zoom = clampf(camera_zoom / 1.15, 0.22, 2.4)
			queue_redraw()
	elif event is InputEventMouseMotion and _mouse_down:
		var ev: InputEventMouseMotion = event
		if (ev.button_mask & MOUSE_BUTTON_LEFT):
			camera_pos -= ev.relative / camera_zoom
			if ev.relative.length() > 3.0:
				_drag_moved = true
			queue_redraw()
	elif event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed and _pan_touch == -1:
			_pan_touch = ev.index
			_pan_last = ev.position
			_drag_moved = false
		elif not ev.pressed and ev.index == _pan_touch:
			if not _drag_moved:
				_click(ev.position)
			_pan_touch = -1
	elif event is InputEventScreenDrag:
		var ev: InputEventScreenDrag = event
		if ev.index == _pan_touch:
			var delta: Vector2 = ev.position - _pan_last
			_pan_last = ev.position
			camera_pos -= delta / camera_zoom
			if delta.length() > 4.0:
				_drag_moved = true
			queue_redraw()


func _click(screen_pos: Vector2) -> void:
	var world_pos := _s2w(screen_pos)
	var id := _node_at(world_pos, 30.0 / camera_zoom)
	if id < 0:
		return
	var node: Dictionary = DB.tree_index[id]
	if GameState.allocated.has(id):
		if node["kind"] == "start":
			return
		if GameState.deallocate(id):
			Sfx.play("click", -10.0, 0.15)
	elif GameState.can_allocate(id):
		if GameState.allocate(id):
			Sfx.play("tick", -8.0)
			GameState.save()
	else:
		Sfx.play("whiff", -16.0)
	_show_info(node)
	queue_redraw()


func _node_at(world_pos: Vector2, radius: float) -> int:
	var best := -1
	var best_d := radius
	for n in DB.tree:
		var d: float = world_pos.distance_to(n["pos"])
		if d < best_d:
			best_d = d
			best = n["id"]
	return best


func _show_info(node: Dictionary) -> void:
	var lines := []
	lines.append(node["name"])
	lines.append(node["desc"])
	var mods: Dictionary = node["mods"]
	if mods.size() > 0:
		var parts: Array = []
		for k in mods:
			parts.append("%s: %s" % [k, str(mods[k])])
		lines.append("  ".join(parts))
	_info.text = "   |   ".join(lines)


func _process(_delta: float) -> void:
	_points_lbl.text = "%d point%s available" % [
		GameState.passive_points, "" if GameState.passive_points == 1 else "s"]


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close()


func _close() -> void:
	Sfx.play("click")
	GameState.save()
	queue_free()


func _on_search(text: String) -> void:
	_search_hits.clear()
	if text.strip_edges().is_empty():
		queue_redraw()
		return
	var needle := text.strip_edges().to_lower()
	for n in DB.tree:
		if n["name"].to_lower().contains(needle) or n["desc"].to_lower().contains(needle):
			_search_hits[n["id"]] = true
	queue_redraw()


func _draw() -> void:
	# Background dim.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.018, 0.028, 0.94), true)

	# Links.
	for l in DB.tree_links:
		var a: Dictionary = DB.tree_index[l[0]]
		var b: Dictionary = DB.tree_index[l[1]]
		var both: bool = GameState.allocated.has(l[0]) and GameState.allocated.has(l[1])
		var col := Color(0.32, 0.3, 0.28, 0.9) if both else Color(0.17, 0.16, 0.17, 0.8)
		var w := 3.0 if both else 2.0
		draw_line(_w2s(a["pos"]), _w2s(b["pos"]), col, w)

	# Nodes.
	for n in DB.tree:
		var sp := _w2s(n["pos"])
		if sp.x < -40 or sp.y < -40 or sp.x > size.x + 40 or sp.y > size.y + 40:
			continue
		var allocated: bool = GameState.allocated.has(n["id"])
		var can := GameState.can_allocate(n["id"])
		var searched: bool = _search_hits.has(n["id"])
		var r := 7.0
		var col := Color(0.5, 0.48, 0.46)
		match n["kind"]:
			"start":
				r = 13.0
				col = Color(0.95, 0.85, 0.5)
			"attr":
				r = 8.0
				col = Color(0.45, 0.55, 0.8)
			"small":
				r = 7.0
				col = Color(0.5, 0.48, 0.46)
			"notable":
				r = 11.0
				col = Color(0.9, 0.75, 0.35)
			"keystone":
				r = 14.0
				col = Color(0.85, 0.25, 0.22)
			"jewel":
				r = 10.0
				col = Color(0.5, 0.35, 0.7)
		var draw_col := col
		if allocated:
			draw_col = col.lightened(0.25)
		elif can:
			draw_col = col
		else:
			draw_col = Color(col.r * 0.45, col.g * 0.45, col.b * 0.45, col.a)
		# Glow for allocatable.
		if can and not allocated:
			draw_circle(sp, r + 5.0, Color(col.r, col.g, col.b, 0.22))
		if searched:
			draw_circle(sp, r + 8.0, Color(1, 1, 1, 0.3))
		draw_circle(sp, r, draw_col)
		draw_circle(sp, r, Color(0, 0, 0, 0.55), false, 1.5)
		# Keystone names always visible when zoomed in enough.
		if n["kind"] == "keystone" and camera_zoom > 0.34:
			_draw_label(n["name"], sp + Vector2(0, r + 14), Color(1, 0.85, 0.8), 15)
		elif n["kind"] == "notable" and camera_zoom > 0.5:
			_draw_label(n["name"], sp + Vector2(0, r + 13), Color(0.95, 0.88, 0.6), 13)
		elif n["kind"] == "start" and camera_zoom > 0.3:
			_draw_label(_start_label(n), sp + Vector2(0, r + 14), Color(1, 0.92, 0.6), 15)

	# Legend.
	var ly := size.y - 150.0
	var legend := [
		[Color(0.85, 0.25, 0.22), "Keystone"],
		[Color(0.9, 0.75, 0.35), "Notable"],
		[Color(0.5, 0.48, 0.46), "Small"],
		[Color(0.45, 0.55, 0.8), "Attribute"],
		[Color(0.5, 0.35, 0.7), "Jewel"],
	]
	var lx := 30.0
	for entry in legend:
		draw_circle(Vector2(lx, ly), 8.0, entry[0])
		_draw_label(entry[1], Vector2(lx + 14, ly + 5), Color(0.7, 0.67, 0.6), 14)
		lx += 130.0
	_draw_label("Drag to pan - scroll/pinch to zoom - tap nodes to allocate",
		Vector2(30, ly + 30), Color(0.5, 0.48, 0.44), 14)


func _start_label(n: Dictionary) -> String:
	var names: Array = []
	for cls in n["classes"]:
		names.append(DB.CLASSES[cls]["name"])
	return " / ".join(names) + " Start"


func _draw_label(text: String, pos: Vector2, col: Color, font_size: int) -> void:
	var font := ThemeDB.fallback_font
	var ascent := font.get_ascent(font_size)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, col)
	# shadow
	draw_string(font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_CENTER, -1,
		font_size, Color(0, 0, 0, 0.75))
	# (ascent unused but keeps API parity for future baseline tweaks)
	@warning_ignore("unused_variable")
	var _a := ascent
