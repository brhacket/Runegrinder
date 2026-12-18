extends Control
## Screen router: menu -> character select -> game, plus tree overlay.

var _current: Control = null


func _ready() -> void:
	_setup_theme()
	show_menu()


func _setup_theme() -> void:
	var theme := Theme.new()
	var title_font := FontFile.new()
	title_font.data = FileAccess.get_file_as_bytes("res://assets/fonts/Cinzel.ttf")
	title_font.generate_mipmaps = true
	title_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var body_font := FontFile.new()
	body_font.data = FileAccess.get_file_as_bytes("res://assets/fonts/EBGaramond.ttf")
	body_font.generate_mipmaps = true
	body_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var body_italic := FontFile.new()
	body_italic.data = FileAccess.get_file_as_bytes("res://assets/fonts/EBGaramond-Italic.ttf")
	body_italic.generate_mipmaps = true
	body_italic.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	theme.default_font = body_font
	theme.default_font_size = 20
	theme.set_font("title", "Label", title_font)
	theme.set_font_size("title", "Label", 44)
	theme.set_font("title", "Button", title_font)
	theme.set_font_size("title", "Button", 28)
	theme.set_font("italic", "Label", body_italic)
	self.theme = theme


func _swap(screen: Control) -> void:
	if _current:
		_current.queue_free()
	_current = screen
	add_child(screen)


func show_menu() -> void:
	var script: Script = load("res://src/screens/main_menu.gd")
	var s: Control = script.new()
	s.name = "Menu"
	_swap(s)


func show_char_create() -> void:
	var script: Script = load("res://src/screens/char_create.gd")
	var s: Control = script.new()
	s.name = "CharCreate"
	_swap(s)


func show_game() -> void:
	var script: Script = load("res://src/screens/game.gd")
	var s: Control = script.new()
	s.name = "Game"
	_swap(s)
