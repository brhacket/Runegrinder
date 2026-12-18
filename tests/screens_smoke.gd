extends Node
## Loads every screen script and instantiates it to catch compile/runtime
## errors that only appear when a screen opens.
## Run: godot --headless res://tests/screens_smoke.tscn

var fails := 0


func _ready() -> void:
	await get_tree().process_frame
	# Screens expect a Control parent (Main in the real scene tree).
	var holder := Control.new()
	holder.name = "Holder"
	get_tree().root.add_child(holder)
	for path in ["res://src/screens/main_menu.gd", "res://src/screens/char_create.gd",
			"res://src/screens/game.gd"]:
		var sc: Script = load(path)
		if sc == null or not sc.can_instantiate():
			print("FAIL load: ", path)
			fails += 1
			continue
		var inst = sc.new()
		holder.add_child(inst)
		for i in 5:
			await get_tree().process_frame
		print("ok screen: ", path.get_file())
		inst.queue_free()
		for i in 2:
			await get_tree().process_frame
	# Tree view too (needs a game ref, so boot game first).
	var game = load("res://src/screens/game.gd").new()
	GameState.new_character("ranger")
	holder.add_child(game)
	for i in 8:
		await get_tree().process_frame
	var tv = load("res://src/ui/tree_view.gd").new()
	tv.game = game
	game.hud.add_child(tv)
	for i in 5:
		await get_tree().process_frame
	print("ok screen: tree_view")
	tv.queue_free()
	game.queue_free()
	print("smoke: %d failures" % fails)
	get_tree().quit(1 if fails > 0 else 0)
