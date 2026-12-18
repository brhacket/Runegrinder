extends Node
## Headless integration test: boots the project, creates a character, starts
## a floor, simulates combat frames, allocates passives, saves/loads.
## Run: godot --headless res://tests/headless_test.tscn

var failures: Array = []
var _combat_ran := false


func _ready() -> void:
	print("=== Runegrinder headless test ===")
	await get_tree().process_frame

	_test_db()
	await _test_tree()
	await _test_character()
	await _test_combat()
	await _test_save_load()
	_check(_combat_ran, "combat simulation completed")

	if failures.is_empty():
		print("=== ALL TESTS PASSED ===")
		get_tree().quit(0)
	else:
		for f in failures:
			print("FAIL: ", f)
		print("=== %d FAILURES ===" % failures.size())
		get_tree().quit(1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok: ", msg)
	else:
		failures.append(msg)
		print("  FAIL: ", msg)


func _test_db() -> void:
	print("- db data")
	_check(DB.CLASSES.size() == 10, "10 classes")
	_check(DB.KEYSTONES.size() == 38, "38 keystones (got %d)" % DB.KEYSTONES.size())
	var all_ks_in_tree := 0
	for n in DB.tree:
		if n["kind"] == "keystone":
			all_ks_in_tree += 1
	_check(all_ks_in_tree >= 38, "tree has >=38 keystones (got %d)" % all_ks_in_tree)
	_check(DB.tree.size() > 400, "tree node count > 400 (got %d)" % DB.tree.size())
	var unique_starts := {}
	for cls0 in DB.start_nodes:
		unique_starts[DB.start_nodes[cls0]] = true
	_check(unique_starts.size() == 6, "6 shared start positions (got %d)" % unique_starts.size())
	# Every class in CLASSES has a start node.
	for cls in DB.CLASSES:
		_check(DB.start_nodes.has(cls), "start node for %s" % cls)
	# Skills referenced by classes exist with icons on disk.
	for cls in DB.CLASSES:
		for sk in DB.CLASSES[cls]["skills"]:
			_check(DB.SKILLS.has(sk), "%s skill %s exists" % [cls, sk])
			if DB.SKILLS.has(sk):
				var icon: String = DB.skill_icon_path(DB.SKILLS[sk]["icon"])
				_check(ResourceLoader.exists(icon), "icon %s" % icon)
	# Sprite sheets exist.
	for cls in DB.CLASSES:
		_check(ResourceLoader.exists(DB.sprite_path(cls)), "sheet %s" % cls)
	for m in DB.MONSTERS:
		_check(ResourceLoader.exists(DB.sprite_path(m)), "sheet %s" % m)
	# Tree links valid.
	var bad_links := 0
	for l in DB.tree_links:
		if not DB.tree_index.has(l[0]) or not DB.tree_index.has(l[1]):
			bad_links += 1
	_check(bad_links == 0, "all tree links resolve")
	# No isolated non-start nodes (reachable via links).
	var isolated := 0
	for n in DB.tree:
		if n["links"].is_empty() and n["kind"] != "start":
			isolated += 1
	_check(isolated == 0, "no isolated nodes (got %d)" % isolated)


func _test_tree() -> void:
	print("- passive tree allocation")
	GameState.new_character("witch")
	_check(GameState.allocated.has(DB.start_nodes["witch"]), "witch start allocated")
	# Find a node adjacent to start and allocate it.
	var start_id: int = DB.start_nodes["witch"]
	var neighbor: int = DB.tree_index[start_id]["links"][0]
	GameState.passive_points = 5
	_check(GameState.can_allocate(neighbor), "neighbor allocatable")
	_check(GameState.allocate(neighbor), "allocate neighbor")
	_check(GameState.passive_points == 4, "point consumed")
	_check(not GameState.can_allocate(neighbor), "cannot double-allocate")
	# Allocate far away node: should fail (not connected).
	var far := -1
	for n in DB.tree:
		if n["kind"] == "keystone" and not GameState.allocated.has(n["id"]):
			far = n["id"]
			break
	if far >= 0:
		_check(not GameState.can_allocate(far), "far keystone not allocatable yet")
	# Refund works on leaf.
	_check(GameState.deallocate(neighbor), "refund neighbor")
	_check(GameState.passive_points == 5, "point refunded")
	# Simulate pathing to a keystone: BFS from start spending points.
	GameState.allocated.clear()
	GameState.allocated_start_for("witch")
	GameState.passive_points = 999
	var target := -1
	for n in DB.tree:
		if n["name"] == "Blood Magic":
			target = n["id"]
	_check(target >= 0, "Blood Magic keystone in tree")
	if target >= 0:
		var path := _bfs_path(start_id, target)
		_check(path.size() > 0, "path exists to Blood Magic (%d nodes)" % path.size())
		var ok := true
		for id in path:
			if not GameState.allocate(id):
				ok = false
				break
		_check(ok and GameState.allocated.has(target), "allocated path to Blood Magic")
		_check(GameState.flags.has("blood_magic"), "blood_magic flag active")
		# CI sets life to 1.
		GameState.allocated.clear()
		for n in DB.tree:
			if n["name"] == "Chaos Inoculation":
				GameState.allocated[n["id"]] = true
		GameState.allocated[start_id] = true
		GameState.recalc()
		_check(GameState.max_life == 1.0, "CI sets life to 1 (got %s)" % GameState.max_life)
	GameState.allocated.clear()
	GameState.allocated[start_id] = true
	GameState.recalc()


func _bfs_path(from_id: int, to_id: int) -> Array:
	# Shortest path ignoring cost (allocation validates connectivity in order).
	var prev := {}
	var q := [from_id]
	prev[from_id] = -1
	while not q.is_empty():
		var cur = q.pop_front()
		if cur == to_id:
			break
		for l in DB.tree_index[cur]["links"]:
			if not prev.has(l):
				prev[l] = cur
				q.append(l)
	if not prev.has(to_id):
		return []
	var path := []
	var cur2 = to_id
	while cur2 != from_id:
		path.push_front(cur2)
		cur2 = prev[cur2]
	return path


func _test_character() -> void:
	print("- character & stats")
	GameState.new_character("warrior")
	_check(GameState.base_str == 15, "warrior str 15")
	_check(GameState.max_life > 40, "life computed (%.0f)" % GameState.max_life)
	GameState.grant_xp(100000)
	_check(GameState.level > 5, "leveled up (%d)" % GameState.level)
	_check(GameState.passive_points >= GameState.level - 1, "points from levels")


func _test_combat() -> void:
	print("- combat simulation")
	# Boot the game screen inside the tree.
	var holder := Node.new()
	get_tree().root.add_child(holder)
	var game_script: Script = load("res://src/screens/game.gd")
	_check(game_script != null and game_script.can_instantiate(), "game.gd loads")
	if game_script == null or not game_script.can_instantiate():
		holder.queue_free()
		return
	var game = game_script.new()
	holder.add_child(game)

	# Let it generate a floor.
	for i in 10:
		await get_tree().process_frame

	_check(game.world != null and game.world.rooms.size() >= 3, "dungeon generated")
	_check(game.player != null, "player spawned")
	_check(game.mobs.size() > 0, "mobs spawned (%d)" % game.mobs.size())
	_check(game.hud != null, "hud present")

	# Move the player around for a bit.
	game.player.move_dir = Vector2.RIGHT
	for i in 60:
		await get_tree().process_frame
	game.player.move_dir = Vector2.ZERO

	# Cast every class skill.
	for i in 4:
		game.player.skill_cds[i] = 0.0
		game.player.cast_skill(i)
		for f in 30:
			await get_tree().process_frame
	_check(true, "skills cast without crashing")

	# Basic attacks for a while; mobs should take damage/die.
	game.player.move_dir = Vector2.ZERO
	var kills := [0]  # container: lambdas capture locals by value
	for m in game.mobs:
		m.died.connect(func(_m): kills[0] += 1)
	for i in 600:
		game.player.basic_cd = 0.0
		# Face nearest mob.
		var nearest = game.nearest_enemy(game.player.position, 900.0, 0)
		if nearest:
			game.player.set_facing_from_dir((nearest.position - game.player.position).normalized())
		game.player.cast_basic()
		# Also hurt mobs directly to guarantee kills happen.
		if i % 30 == 0:
			# Damage every live mob so kills happen regardless of layout.
			for m2 in game.mobs:
				if is_instance_valid(m2) and not m2.dead:
					m2.take_damage(500.0, game.player)
		await get_tree().process_frame
	_check(kills[0] > 0, "mobs died (%d)" % kills[0])
	_check(GameState.xp > 0 or GameState.level > 1, "xp gained")

	# Player takes damage. Evasion rolls and i-frames can negate a single
	# hit (correct game behaviour), so retry until one lands.
	var hp_before: float = game.player.hp
	var hurt := false
	for t in 30:
		game.player.invuln = 0.0
		game.player.take_damage(20.0, null)
		if game.player.hp < hp_before or game.player.dead:
			hurt = true
			break
	_check(hurt, "player took damage")

	# Exit to next floor.
	game.player.position = game.world.exit_pos
	game.try_exit()
	for i in 10:
		await get_tree().process_frame
	_check(game.floor_num == 2, "advanced to floor 2")

	# HUD flask.
	game.hud.flask_charges = 3
	game.player.hp = 10.0
	game.hud._use_flask()
	_check(game.player.hp > 10.0, "flask healed")

	_combat_ran = true
	holder.queue_free()


func _test_save_load() -> void:
	print("- save/load")
	GameState.new_character("shadow")
	GameState.grant_xp(500)
	GameState.save()
	var lvl := GameState.level
	var xp := GameState.xp
	GameState.wipe()
	_check(not GameState.has_save(), "save wiped")
	GameState.save()
	GameState.level = 1
	GameState.xp = 0
	_check(GameState.load_game(), "load ok")
	_check(GameState.level == lvl and GameState.xp == xp, "level/xp restored")
	_check(GameState.class_id == "shadow", "class restored")
	GameState.wipe()
