extends Node2D
## Visual effects layer: gore decals (persistent), one-shot animated effects,
## floating damage numbers, sparks. Everything is pooled-lite: decals are
## capped, one-shots free themselves.

const MAX_DECALS := 120

var _decals: Array = []
var _slash_tex: Array = []
var _impact_tex: Array = []
var _explosion_tex: Array = []
var _nova_tex: Array = []
var _shock_tex: Array = []
var _spray_tex: Array = []
var _splat_tex: Array = []
var _gib_tex: Array = []
var _font: Font


func _ready() -> void:
	for i in 4:
		_slash_tex.append(load("res://assets/sprites/effects/slash_%d.png" % i))
	for i in 3:
		_impact_tex.append(load("res://assets/sprites/effects/impact_%d.png" % i))
	for i in 6:
		_explosion_tex.append(load("res://assets/sprites/effects/explosion_%d.png" % i))
	for i in 4:
		_nova_tex.append(load("res://assets/sprites/effects/nova_%d.png" % i))
	for i in 4:
		_shock_tex.append(load("res://assets/sprites/effects/shock_%d.png" % i))
	for i in 5:
		_spray_tex.append(load("res://assets/sprites/effects/spray_%d.png" % i))
	for i in 6:
		_splat_tex.append(load("res://assets/sprites/gore/splat_%d.png" % i))
	_gib_tex.append(load("res://assets/sprites/gore/gib_arm.png"))
	_gib_tex.append(load("res://assets/sprites/gore/gib_chunk.png"))
	_gib_tex.append(load("res://assets/sprites/gore/gib_head.png"))
	_gib_tex.append(load("res://assets/sprites/gore/gib_leg.png"))
	_font = ThemeDB.fallback_font


func play_sheet(texs: Array, pos: Vector2, fps := 14.0, scale := 1.0, rot := 0.0, mod := Color.WHITE) -> void:
	var spr := Sprite2D.new()
	spr.texture = texs[0]
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = pos
	spr.rotation = rot
	spr.scale = Vector2(scale, scale)
	spr.modulate = mod
	add_child(spr)
	var anim := spr.create_tween()
	anim.tween_method(_set_frame.bind(spr, texs), 0.0, float(texs.size() - 1),
		float(texs.size()) / fps)
	anim.tween_callback(spr.queue_free)


func _set_frame(v: float, spr: Sprite2D, texs: Array) -> void:
	if is_instance_valid(spr):
		spr.texture = texs[int(round(v))]


func blood_spray(pos: Vector2, dir: Vector2, amount_scale := 1.0) -> void:
	play_sheet(_spray_tex, pos + dir * 14.0, 18.0, 1.1 * amount_scale,
		dir.angle(), Color(0.75, 0.06, 0.06))


func blood_splat(pos: Vector2) -> void:
	var spr := Sprite2D.new()
	spr.texture = _splat_tex[randi() % _splat_tex.size()]
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = pos + Vector2(randf_range(-8, 8), randf_range(-8, 8))
	spr.rotation = randf_range(0, TAU)
	spr.scale = Vector2(randf_range(0.8, 1.3), randf_range(0.8, 1.3))
	spr.modulate = Color(0.7, 0.05, 0.05, 0.9)
	spr.z_index = -5
	add_child(spr)
	_decals.append(spr)
	while _decals.size() > MAX_DECALS:
		var old: Node = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func gore_burst(pos: Vector2, dir: Vector2) -> void:
	blood_splat(pos)
	blood_spray(pos, dir, 1.4)
	# Flying gibs.
	for i in 4:
		var gib := Sprite2D.new()
		gib.texture = _gib_tex[i % _gib_tex.size()]
		gib.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		gib.position = pos
		gib.rotation = randf_range(0, TAU)
		add_child(gib)
		var launch := dir.rotated(randf_range(-1.2, 1.2)) * randf_range(60, 170)
		var tween := gib.create_tween()
		tween.set_parallel(true)
		tween.tween_property(gib, "position", pos + launch * 0.55 + Vector2(0, 20), 0.35)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(gib, "rotation", gib.rotation + randf_range(-6, 6), 0.35)
		tween.chain().tween_property(gib, "modulate:a", 0.0, 0.9).set_delay(0.6)
		tween.chain().tween_callback(gib.queue_free)
	# Pool of blood under the corpse.
	blood_splat(pos + Vector2(randf_range(-6, 6), randf_range(4, 12)))


func damage_number(pos: Vector2, amount: float, crit := false, heal := false) -> void:
	var lbl := Label.new()
	lbl.text = str(int(round(amount)))
	lbl.z_index = 50
	lbl.position = pos + Vector2(randf_range(-14, 14), -34)
	lbl.size = Vector2(80, 24)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", _font)
	lbl.add_theme_font_size_override("font_size", 22 if crit else 16)
	if heal:
		lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.35))
	elif crit:
		lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		lbl.add_theme_constant_override("shadow_offset_x", 2)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
	else:
		lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.88))
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		lbl.add_theme_constant_override("shadow_offset_x", 2)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
	add_child(lbl)
	var tween := lbl.create_tween()
	tween.set_parallel(true)
	tween.tween_property(lbl, "position:y", lbl.position.y - 42, 0.7)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "modulate:a", 0.0, 0.35).set_delay(0.4)
	tween.chain().tween_callback(lbl.queue_free)


func slash(pos: Vector2, dir: Vector2, scale := 1.0, mod := Color.WHITE) -> void:
	play_sheet(_slash_tex, pos, 18.0, scale, dir.angle() + PI * 0.5, mod)


func impact(pos: Vector2, elem: String) -> void:
	var mod := Color.WHITE
	match elem:
		"fire": mod = Color(1.0, 0.6, 0.3)
		"ice": mod = Color(0.5, 0.8, 1.0)
		"lit": mod = Color(0.7, 0.9, 1.0)
		"chaos": mod = Color(0.7, 0.4, 0.9)
	play_sheet(_impact_tex, pos, 16.0, 1.0, 0.0, mod)


func explosion(pos: Vector2, radius: float) -> void:
	var s := clampf(radius / 60.0, 0.8, 2.6)
	play_sheet(_explosion_tex, pos, 16.0, s, 0.0, Color(1.0, 0.75, 0.4))


func nova(pos: Vector2, elem: String) -> void:
	var mod := Color.WHITE
	match elem:
		"fire": mod = Color(1.0, 0.55, 0.25)
		"ice": mod = Color(0.55, 0.85, 1.0)
		"lit": mod = Color(0.75, 0.95, 1.0)
		"chaos": mod = Color(0.7, 0.4, 0.95)
	play_sheet(_nova_tex, pos, 14.0, 1.5, 0.0, mod)


func shock(pos: Vector2) -> void:
	play_sheet(_shock_tex, pos, 16.0, 1.0)


func spark(pos: Vector2, elem: String) -> void:
	var spr := Sprite2D.new()
	spr.texture = _spray_tex[randi() % 3]
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = pos
	spr.modulate = Color(1.0, 0.9, 0.4) if elem == "fire" else Color(0.6, 0.85, 1.0)
	spr.scale = Vector2(0.4, 0.4)
	add_child(spr)
	var tween := spr.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spr, "modulate:a", 0.0, 0.3)
	tween.tween_property(spr, "scale", Vector2(0.1, 0.1), 0.3)
	tween.chain().tween_callback(spr.queue_free)
