extends Control
## Title screen: dark fantasy menu with the Runegrinder wordmark.

var main: Control


func _ready() -> void:
	main = get_parent()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := TextureRect.new()
	bg.texture = load("res://assets/sprites/ui/vignette.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.modulate = Color(1, 1, 1, 0.6)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "RUNEGRINDER"
	title.theme_type_variation = "title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78))
	title.add_theme_color_override("font_shadow_color", Color(0.4, 0.05, 0.05))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "a path of exile 2 inspired action rpg"
	sub.theme_type_variation = "italic"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.6, 0.55, 0.5))
	vbox.add_child(sub)

	vbox.add_child(Control.new())
	vbox.add_child(Control.new())

	if GameState.has_save():
		vbox.add_child(_btn("Continue", _on_continue))
	vbox.add_child(_btn("New Character", _on_new))
	vbox.add_child(_btn("Quit", _on_quit))

	var version := Label.new()
	version.text = "v0.1 - mobile build"
	version.add_theme_color_override("font_color", Color(0.35, 0.32, 0.3))
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	version.position = Vector2(16, -36)
	add_child(version)

	Sfx.play("portal", -10.0)


func _btn(text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 56)
	b.theme_type_variation = "title"
	b.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.85))
	b.add_theme_color_override("font_pressed_color", Color(0.9, 0.6, 0.5))
	b.pressed.connect(handler)
	return b


func _on_continue() -> void:
	if GameState.load_game():
		Sfx.play("click")
		main.show_game()
	else:
		Sfx.play("whiff")


func _on_new() -> void:
	Sfx.play("click")
	GameState.wipe()
	main.show_char_create()


func _on_quit() -> void:
	get_tree().quit()
