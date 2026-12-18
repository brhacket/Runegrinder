extends Control
## Mobile HUD: left virtual joystick, right skill cluster (basic + 4 skills +
## dodge), life/mana globes, XP bar, flask, floor banner, pause menu.
## Multi-touch: each control tracks its own touch index.

const JOY_RADIUS := 90.0

var game: Control

# Joystick.
var joy_base: TextureRect
var joy_knob: TextureRect
var joy_center := Vector2.ZERO
var joy_touch := -1

# Skill buttons.
var skill_btns: Array = []
var basic_btn: Button
var dodge_btn: Button
var flask_btn: Button
var tree_btn: Button
var pause_btn: Button

# Globes / bars.
var life_fill: ColorRect
var mana_fill: ColorRect
var life_lbl: Label
var mana_lbl: Label
var xp_fill: ColorRect
var xp_lbl: Label
var flask_charges := 5
var flask_max := 5

# Overlays.
var banner: Label
var toast_lbl: Label
var damage_flash: ColorRect
var pause_panel: Control
var _banner_t := 0.0
var _toast_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_globes()
	_build_xp()
	_build_joystick()
	_build_skills()
	_build_top_bar()

	damage_flash = ColorRect.new()
	damage_flash.color = Color(0.7, 0.0, 0.0, 0.0)
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(damage_flash)

	banner = Label.new()
	banner.theme_type_variation = "title"
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner.position.y = 180
	banner.add_theme_font_size_override("font_size", 52)
	banner.add_theme_color_override("font_color", Color(0.92, 0.85, 0.7))
	banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	banner.add_theme_constant_override("shadow_offset_x", 3)
	banner.add_theme_constant_override("shadow_offset_y", 3)
	banner.modulate.a = 0.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)

	toast_lbl = Label.new()
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_lbl.position.y = 260
	toast_lbl.add_theme_font_size_override("font_size", 26)
	toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	toast_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	toast_lbl.add_theme_constant_override("shadow_offset_x", 2)
	toast_lbl.add_theme_constant_override("shadow_offset_y", 2)
	toast_lbl.modulate.a = 0.0
	toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_lbl)


func _build_globes() -> void:
	# Life globe (left), mana globe (right) — PoE2 staple, scaled for mobile.
	var frame_tex: Texture2D = load("res://assets/sprites/ui/globe_frame.png")
	var size := Vector2(150, 150)

	life_fill = _make_globe(Color(0.72, 0.08, 0.08), size)
	life_fill.position = Vector2(20, get_viewport_rect().size.y - size.y - 96)
	add_child(life_fill)

	var life_frame := TextureRect.new()
	life_frame.texture = frame_tex
	life_frame.position = life_fill.position
	life_frame.size = size
	life_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	life_frame.stretch_mode = TextureRect.STRETCH_SCALE
	life_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	life_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(life_frame)

	life_lbl = _globe_label(life_fill.position + Vector2(0, size.y - 26))
	add_child(life_lbl)

	mana_fill = _make_globe(Color(0.12, 0.28, 0.75), size)
	mana_fill.position = Vector2(get_viewport_rect().size.x - size.x - 20,
		get_viewport_rect().size.y - size.y - 96)
	add_child(mana_fill)

	var mana_frame := TextureRect.new()
	mana_frame.texture = frame_tex
	mana_frame.position = mana_fill.position
	mana_frame.size = size
	mana_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mana_frame.stretch_mode = TextureRect.STRETCH_SCALE
	mana_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mana_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mana_frame)

	mana_lbl = _globe_label(mana_fill.position + Vector2(0, size.y - 26))
	add_child(mana_lbl)


func _make_globe(color: Color, size: Vector2) -> ColorRect:
	# Circular fill via shader-free trick: use a TextureRect with radial
	# gradient mask drawn by a custom control below.
	var g := GlobeFill.new()
	g.fill_color = color
	g.size = size
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _globe_label(pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(150, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_xp() -> void:
	var y := get_viewport_rect().size.y - 18
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.05, 0.07, 0.9)
	bg.position = Vector2(190, y)
	bg.size = Vector2(get_viewport_rect().size.x - 380, 14)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	xp_fill = ColorRect.new()
	xp_fill.color = Color(0.55, 0.4, 0.12)
	xp_fill.position = bg.position
	xp_fill.size = Vector2(0, 14)
	xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(xp_fill)
	xp_lbl = Label.new()
	xp_lbl.position = bg.position + Vector2(0, -24)
	xp_lbl.size = bg.size
	xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_lbl.add_theme_font_size_override("font_size", 15)
	xp_lbl.add_theme_color_override("font_color", Color(0.7, 0.65, 0.55))
	xp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(xp_lbl)


func _build_joystick() -> void:
	joy_center = Vector2(170, get_viewport_rect().size.y - 210)
	joy_base = TextureRect.new()
	joy_base.texture = load("res://assets/sprites/ui/joy_base.png")
	joy_base.position = joy_center - Vector2(96, 96)
	joy_base.size = Vector2(192, 192)
	joy_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_base.stretch_mode = TextureRect.STRETCH_SCALE
	joy_base.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	joy_base.modulate.a = 0.85
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(joy_base)

	joy_knob = TextureRect.new()
	joy_knob.texture = load("res://assets/sprites/ui/joy_knob.png")
	joy_knob.size = Vector2(84, 84)
	joy_knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_knob.stretch_mode = TextureRect.STRETCH_SCALE
	joy_knob.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(joy_knob)
	_reset_knob()


func _reset_knob() -> void:
	joy_knob.position = joy_center - Vector2(42, 42)


func _build_skills() -> void:
	var base_pos := Vector2(get_viewport_rect().size.x - 96, get_viewport_rect().size.y - 120)
	var cls: Dictionary = DB.CLASSES[GameState.class_id]

	# Basic attack: biggest button.
	basic_btn = _skill_button(DB.skill_icon_path("basic"), base_pos, 108)
	basic_btn.pressed.connect(func(): game.player.cast_basic())

	# 4 class skills arc up-left from basic.
	var offsets := [Vector2(-118, 18), Vector2(-96, -92), Vector2(-208, -66), Vector2(-30, -186)]
	for i in 4:
		var sk: Dictionary = DB.SKILLS[cls["skills"][i]]
		var b := _skill_button(DB.skill_icon_path(sk["icon"]), base_pos + offsets[i], 84)
		var idx := i
		b.pressed.connect(func(): game.player.cast_skill(idx))
		skill_btns.append(b)
		# Cooldown overlay label.
		var cd := Label.new()
		cd.position = b.position
		cd.size = b.size
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd.add_theme_font_size_override("font_size", 26)
		cd.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		cd.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd.visible = false
		add_child(cd)
		b.set_meta("cd_label", cd)

	# Dodge roll (left of basic).
	dodge_btn = _skill_button(DB.skill_icon_path("dodge"),
		base_pos + Vector2(-216, 64), 72)
	dodge_btn.pressed.connect(func(): game.player.try_dodge())

	# Flask.
	flask_btn = _skill_button(DB.skill_icon_path("flask"),
		Vector2(get_viewport_rect().size.x - 186, get_viewport_rect().size.y - 116), 64)
	flask_btn.pressed.connect(_use_flask)

	# Tree button (top right).
	tree_btn = _skill_button(DB.skill_icon_path("icon_tree".replace("icon_", "")),
		Vector2(get_viewport_rect().size.x - 76, 70), 60)
	tree_btn.pressed.connect(_open_tree)


func _skill_button(icon_path: String, pos: Vector2, size: float) -> Button:
	var b := Button.new()
	b.position = pos - Vector2(size / 2, size / 2)
	b.size = Vector2(size, size)
	b.icon = load(icon_path)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Tinted round background.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.1, 0.82)
	style.border_color = Color(0.55, 0.45, 0.3, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(size / 2))
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color(0.16, 0.13, 0.14, 0.9)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate()
	pressed.bg_color = Color(0.28, 0.2, 0.14, 0.95)
	b.add_theme_stylebox_override("pressed", pressed)
	b.pressed.connect(func(): Sfx.play("click", -12.0))
	add_child(b)
	return b


func _build_top_bar() -> void:
	var portrait := TextureRect.new()
	portrait.texture = load(DB.portrait_path(GameState.class_id))
	portrait.position = Vector2(16, 12)
	portrait.size = Vector2(72, 72)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait)

	var lvl := Label.new()
	lvl.position = Vector2(94, 14)
	lvl.add_theme_font_size_override("font_size", 22)
	lvl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7))
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lvl)
	lvl.set_meta("role", "level")

	var cls_lbl := Label.new()
	cls_lbl.position = Vector2(94, 42)
	cls_lbl.add_theme_font_size_override("font_size", 16)
	cls_lbl.add_theme_color_override("font_color", Color(0.6, 0.56, 0.5))
	cls_lbl.text = "%s - %s" % [DB.CLASSES[GameState.class_id]["name"], GameState.ascendancy]
	cls_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cls_lbl)

	var pts := Label.new()
	pts.position = Vector2(94, 66)
	pts.add_theme_font_size_override("font_size", 16)
	pts.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	pts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pts)
	pts.set_meta("role", "points")

	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.position = Vector2(get_viewport_rect().size.x - 60, 14)
	pause_btn.size = Vector2(44, 44)
	pause_btn.pressed.connect(toggle_pause)
	add_child(pause_btn)


func _process(_delta: float) -> void:
	# Refresh bars/labels.
	if game == null or game.player == null:
		return
	var p: Node2D = game.player
	var hp_pct := clampf(p.hp / maxf(1.0, p.max_hp), 0.0, 1.0)
	var mp_pct := clampf(GameState.mana / maxf(1.0, GameState.max_mana), 0.0, 1.0) \
		if GameState.max_mana > 0 else 0.0
	life_fill.set_meta("pct", hp_pct)
	life_fill.queue_redraw()
	mana_fill.set_meta("pct", mp_pct)
	mana_fill.queue_redraw()
	life_lbl.text = "%d / %d" % [int(p.hp), int(p.max_hp)]
	mana_lbl.text = "%d / %d" % [int(GameState.mana), int(GameState.max_mana)]

	var need := GameState.xp_needed(GameState.level)
	xp_fill.size.x = (xp_fill.get_parent().size.x) * clampf(float(GameState.xp) / need, 0, 1)
	xp_lbl.text = "Level %d    %d / %d XP    %d passive point%s" % [
		GameState.level, GameState.xp, need, GameState.passive_points,
		"" if GameState.passive_points == 1 else "s"]

	# Cooldown overlays.
	for i in skill_btns.size():
		var b: Button = skill_btns[i]
		var cd: Label = b.get_meta("cd_label")
		var remain: float = p.skill_cds[i]
		if remain > 0.0:
			cd.visible = true
			cd.text = "%.1f" % remain if remain >= 1.0 else str(remain).substr(0, 3)
		else:
			cd.visible = false
	basic_btn.modulate.a = 0.55 if p.basic_cd > 0.0 else 1.0
	dodge_btn.modulate.a = 0.55 if p.dodge_cd > 0.0 else 1.0
	flask_btn.modulate.a = 0.55 if flask_charges <= 0 else 1.0

	# Top bar.
	for c in get_children():
		if c is Label and c.has_meta("role"):
			if c.get_meta("role") == "level":
				c.text = "Level %d" % GameState.level
			elif c.get_meta("role") == "points" and GameState.passive_points > 0:
				c.text = "%d passive point%s - open the tree!" % [
					GameState.passive_points, "" if GameState.passive_points == 1 else "s"]
			elif c.get_meta("role") == "points":
				c.text = ""

	# Timers.
	if _banner_t > 0.0:
		_banner_t -= _delta
		banner.modulate.a = clampf(_banner_t / 1.5, 0.0, 1.0)
	if _toast_t > 0.0:
		_toast_t -= _delta
		toast_lbl.modulate.a = clampf(_toast_t / 1.5, 0.0, 1.0)
	if damage_flash.color.a > 0.0:
		damage_flash.color.a = maxf(0.0, damage_flash.color.a - _delta * 2.4)


# ---------------------------------------------------------------- input
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed:
			_touch_down(ev.index, ev.position)
		else:
			_touch_up(ev.index, ev.position)
	elif event is InputEventScreenDrag:
		var ev: InputEventScreenDrag = event
		_touch_drag(ev.index, ev.position)
	elif event is InputEventMouseButton and event.pressed:
		# Desktop testing: left drag emulates joystick in the left zone.
		var ev: InputEventMouseButton = event
		if ev.button_index == MOUSE_BUTTON_LEFT:
			_touch_down(0, ev.position)
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_touch_up(0, event.position)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_LEFT):
		_touch_drag(0, event.position)

	# Keyboard fallback for desktop testing.
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				game.player.try_dodge()
			KEY_1:
				game.player.cast_skill(0)
			KEY_2:
				game.player.cast_skill(1)
			KEY_3:
				game.player.cast_skill(2)
			KEY_4:
				game.player.cast_skill(3)
			KEY_F:
				_use_flask()
			KEY_T:
				_open_tree()
			KEY_E:
				game.try_exit()


func _touch_down(index: int, pos: Vector2) -> void:
	# Joystick zone: left third of the screen, below the top bar.
	if index == 0 and pos.x < get_viewport_rect().size.x * 0.42 \
			and pos.y > 140 and joy_touch == -1:
		joy_touch = index
		joy_center = pos
		joy_base.position = pos - Vector2(96, 96)
		joy_base.modulate.a = 0.55
		_update_knob(pos)


func _touch_up(index: int, _pos: Vector2) -> void:
	if index == joy_touch:
		joy_touch = -1
		joy_center = Vector2(170, get_viewport_rect().size.y - 210)
		joy_base.position = joy_center - Vector2(96, 96)
		joy_base.modulate.a = 0.85
		_reset_knob()
		if game and game.player:
			game.player.move_dir = Vector2.ZERO


func _touch_drag(index: int, pos: Vector2) -> void:
	if index == joy_touch:
		_update_knob(pos)


func _update_knob(pos: Vector2) -> void:
	var delta := pos - joy_center
	if delta.length() > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	joy_knob.position = joy_center + delta - Vector2(42, 42)
	if game and game.player:
		game.player.move_dir = delta / JOY_RADIUS


# ---------------------------------------------------------------- actions
func _use_flask() -> void:
	if flask_charges <= 0 or game == null or game.player == null:
		Sfx.play("whiff", -14.0)
		return
	flask_charges -= 1
	var heal: float = game.player.max_hp * 0.45 * (1.0 + GameState.flask_effect / 100.0)
	game.player.heal(heal)
	game.fx.damage_number(game.player.position, heal, false, true)
	Sfx.play("flask", -6.0)
	toast("Life Flask  (%d charges)" % flask_charges)


func add_kill(_pos: Vector2) -> void:
	# Kills refill a flask charge (PoE2 flavour).
	if flask_charges < flask_max and randf() < 0.35:
		flask_charges += 1


func flash_damage() -> void:
	damage_flash.color.a = 0.34


func show_floor_banner(num: int) -> void:
	banner.text = "THE CATACOMBS - FLOOR %d" % num
	_banner_t = 2.6
	banner.modulate.a = 1.0


func toast(msg: String) -> void:
	toast_lbl.text = msg
	_toast_t = 2.4
	toast_lbl.modulate.a = 1.0


func _open_tree() -> void:
	Sfx.play("click")
	var tree_script: Script = load("res://src/ui/tree_view.gd")
	var tv: Control = tree_script.new()
	tv.game = game
	add_child(tv)


func toggle_pause() -> void:
	if pause_panel:
		pause_panel.queue_free()
		pause_panel = null
		game.running = true
		Sfx.play("click")
		return
	game.running = false
	Sfx.play("click")
	pause_panel = Control.new()
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.add_child(dim)
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = get_viewport_rect().size / 2 - Vector2(170, 150)
	vbox.size = Vector2(340, 300)
	vbox.add_theme_constant_override("separation", 14)
	pause_panel.add_child(vbox)

	var t := Label.new()
	t.text = "PAUSED"
	t.theme_type_variation = "title"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(0.9, 0.85, 0.72))
	vbox.add_child(t)

	vbox.add_child(_menu_btn("Resume", func():
		toggle_pause()))
	vbox.add_child(_menu_btn("Open Skill Tree", func():
		toggle_pause()
		_open_tree()))
	vbox.add_child(_menu_btn("Save & Quit", func():
		GameState.save()
		game.main.show_menu()))
	add_child(pause_panel)


func _menu_btn(text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 54)
	b.pressed.connect(handler)
	return b


## Custom circular globe fill control.
class GlobeFill:
	extends ColorRect
	var fill_color := Color.RED

	func _draw() -> void:
		var pct: float = get_meta("pct", 1.0)
		var r := minf(size.x, size.y) / 2.0 - 4.0
		var c := Vector2(size.x / 2, size.y / 2)
		# Dark background disc.
		draw_circle(c, r, Color(0.04, 0.03, 0.04, 0.95))
		# Fill: bottom-up by percentage — draw horizontal chords.
		var fill_h := r * 2.0 * pct
		if fill_h <= 0.0:
			return
		var top := c.y + r - fill_h
		var steps := int(r * 2.0)
		for i in range(steps + 1):
			var y := top + (fill_h * i / float(steps))
			var dy := y - c.y
			if absf(dy) > r:
				continue
			var dx := sqrt(maxf(0.0, r * r - dy * dy))
			var shade := 0.75 + 0.25 * (1.0 - (y - top) / maxf(1.0, fill_h))
			draw_line(Vector2(c.x - dx, y), Vector2(c.x + dx, y),
				fill_color * Color(shade, shade, shade, 1.0), 1.6)
		# Gloss.
		draw_circle(c + Vector2(-r * 0.3, -r * 0.35), r * 0.28,
			Color(1, 1, 1, 0.10))
