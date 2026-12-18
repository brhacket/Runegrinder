extends Control
## Character creation: pick one of the ten PoE2 classes, see ascendancies
## and starting skills, then enter the dungeon.

var main: Control
var selected := "warrior"
var detail: VBoxContainer
var name_edit: LineEdit


func _ready() -> void:
	main = get_parent()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.035)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := Label.new()
	title.text = "CHOOSE YOUR CLASS"
	title.theme_type_variation = "title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.position.y = 14
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))
	add_child(title)

	var back := Button.new()
	back.text = "< Menu"
	back.position = Vector2(16, 16)
	back.pressed.connect(func(): Sfx.play("click"); main.show_menu())
	add_child(back)

	var scroll := ScrollContainer.new()
	# Plain top-left anchors so explicit position/size stick.
	scroll.position = Vector2(24, 86)
	scroll.custom_minimum_size = Vector2(700, 610)
	scroll.size = Vector2(700, 610)
	add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)

	for cls in DB.CLASSES:
		grid.add_child(_class_button(cls))

	detail = VBoxContainer.new()
	detail.position = Vector2(760, 90)
	detail.size = Vector2(500, 560)
	detail.add_theme_constant_override("separation", 8)
	add_child(detail)

	_select("warrior")


func _class_button(cls: String) -> Control:
	var c: Dictionary = DB.CLASSES[cls]
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(120, 168)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(120, 120)
	btn.icon = load(DB.portrait_path(cls))
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.expand_icon = true
	btn.pressed.connect(func():
		Sfx.play("click")
		_select(cls))
	vbox.add_child(btn)

	var lbl := Label.new()
	lbl.text = c["name"]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color(0.8, 0.75, 0.65))
	vbox.add_child(lbl)

	vbox.set_meta("cls", cls)
	vbox.set_meta("btn", btn)
	return vbox


func _select(cls: String) -> void:
	selected = cls
	var c: Dictionary = DB.CLASSES[cls]
	for child in get_children():
		if child is ScrollContainer:
			_recolor(child)
	for old_child in detail.get_children():
		detail.remove_child(old_child)
		old_child.queue_free()

	var h := Label.new()
	h.text = c["name"].to_upper()
	h.theme_type_variation = "title"
	h.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
	h.add_theme_font_size_override("font_size", 34)
	detail.add_child(h)

	var stats := Label.new()
	stats.text = "Strength %d    Dexterity %d    Intelligence %d" % [c["str"], c["dex"], c["int"]]
	stats.add_theme_color_override("font_color", Color(0.75, 0.7, 0.62))
	detail.add_child(stats)

	var desc := Label.new()
	desc.text = c["desc"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(460, 0)
	desc.add_theme_color_override("font_color", Color(0.65, 0.62, 0.56))
	detail.add_child(desc)

	var asc_title := Label.new()
	asc_title.text = "Ascendancies"
	asc_title.theme_type_variation = "title"
	asc_title.add_theme_font_size_override("font_size", 24)
	asc_title.add_theme_color_override("font_color", Color(0.85, 0.7, 0.5))
	detail.add_child(asc_title)

	for a in c["ascendancies"]:
		var al := Label.new()
		al.text = "  - " + a
		al.add_theme_color_override("font_color", Color(0.8, 0.76, 0.68))
		detail.add_child(al)

	var sk_title := Label.new()
	sk_title.text = "Starting Skills"
	sk_title.theme_type_variation = "title"
	sk_title.add_theme_font_size_override("font_size", 24)
	sk_title.add_theme_color_override("font_color", Color(0.85, 0.7, 0.5))
	detail.add_child(sk_title)

	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 8)
	for sk in c["skills"]:
		var s: Dictionary = DB.SKILLS[sk]
		var slot := TextureRect.new()
		slot.texture = load(DB.skill_icon_path(s["icon"]))
		slot.custom_minimum_size = Vector2(56, 56)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var tip := Label.new()
		tip.text = s["name"]
		tip.add_theme_font_size_override("font_size", 14)
		tip.add_theme_color_override("font_color", Color(0.6, 0.58, 0.52))
		icons.add_child(slot)
		icons.add_child(tip)
	detail.add_child(icons)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	var nl := Label.new()
	nl.text = "Name:"
	name_edit = LineEdit.new()
	name_edit.text = GameState.char_name
	name_edit.custom_minimum_size = Vector2(220, 44)
	name_row.add_child(nl)
	name_row.add_child(name_edit)
	detail.add_child(name_row)

	var start := Button.new()
	start.text = "ENTER THE DUNGEON"
	start.theme_type_variation = "title"
	start.custom_minimum_size = Vector2(340, 60)
	start.add_theme_color_override("font_color", Color(0.9, 0.8, 0.65))
	start.pressed.connect(_on_start)
	detail.add_child(start)


func _recolor(root: Node) -> void:
	for child in root.get_children():
		if child is VBoxContainer and child.has_meta("cls"):
			var btn: Button = child.get_meta("btn")
			var active: bool = child.get_meta("cls") == selected
			btn.modulate = Color(1.15, 1.1, 1.0) if active else Color(0.7, 0.68, 0.65)
		elif child is Container:
			_recolor(child)


func _on_start() -> void:
	Sfx.play("portal")
	GameState.new_character(selected)
	GameState.char_name = name_edit.text.strip_edges()
	if GameState.char_name.is_empty():
		GameState.char_name = "Exile"
	GameState.allocated_start_for(selected)
	GameState.recalc()
	GameState.save()
	main.show_game()
