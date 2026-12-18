extends "res://src/game/actor.gd"
## Monster AI: idle -> aggro -> chase -> attack (melee or ranged), with
## separation from other mobs and death XP handling.

var kind := "rotting_dead"
var stats: Dictionary = {}
var aggro := false
var atk_cd := 0.0
var game = null
var xp_value := 10
var is_minion := false   # player-summoned skeletons fight for team 0

var _life_t := 0.0
var _wander_time := 0.0
var _wander_dir := Vector2.ZERO
var _spawn_pos := Vector2.ZERO


func setup(kind_name: String, floor_num: int, minion := false) -> void:
	kind = kind_name
	is_minion = minion
	stats = DB.MONSTERS[kind].duplicate()
	var scale := 1.0 + (floor_num - 1) * 0.28
	stats["hp"] = stats["hp"] * scale
	stats["dmg"] = stats["dmg"] * (1.0 + (floor_num - 1) * 0.18)
	stats["xp"] = int(stats["xp"] * (1.0 + (floor_num - 1) * 0.22))
	max_hp = stats["hp"]
	hp = max_hp
	move_speed = stats["speed"]
	aggro = false
	_spawn_pos = position
	xp_value = stats["xp"]
	team = 1 if not minion else 0
	if minion:
		max_hp = GameState.max_life * 0.35
		hp = max_hp
		move_speed = 130.0
		stats["dmg"] = 8 + GameState.level * 1.5
		stats["reach"] = 90.0
		stats["atk_cd"] = 1.1
		stats["aggro"] = 500.0
		stats["ranged"] = false
	setup_sheet(DB.sprite_path(kind))
	team = 1 if not minion else 0


func _process(delta: float) -> void:
	super._process(delta)
	if dead or game == null:
		return
	atk_cd = maxf(0.0, atk_cd - delta)

	var target: Node2D = game.player if team == 1 else game.nearest_enemy(position, 600.0, 1)
	if target == null or target.dead:
		_idle_wander(delta)
		return

	var to_target: Vector2 = target.position - position
	var dist := to_target.length()

	# Aggro check (player teams always aggro when target is enemy).
	if team == 1 and not aggro:
		if dist > stats["aggro"]:
			_idle_wander(delta)
			return
		aggro = true
	elif team == 0 and dist > stats["aggro"]:
		_idle_wander(delta)
		return

	# Boss roar aggro: always chase if player is close.
	if dist > stats["reach"]:
		var dir := to_target.normalized()
		# Cheap separation so mobs don't stack.
		dir += _separation() * 0.6
		move_world(dir * move_speed * delta)
		set_facing_from_dir(dir)
		play("walk")
	else:
		play("idle")
		set_facing_from_dir(to_target)
		if atk_cd <= 0.0:
			_attack(target)


func _attack(target: Node2D) -> void:
	atk_cd = stats["atk_cd"] * randf_range(0.9, 1.15)
	if stats["ranged"]:
		play_once("attack")
		game.enemy_shoot(self, target)
	else:
		play_once("attack")
		# Melee lands mid-swing via timer in game screen.
		game.enemy_melee(self, target, stats["dmg"])


func _idle_wander(delta: float) -> void:
	_wander_time -= delta
	if _wander_time <= 0.0:
		_wander_time = randf_range(1.0, 2.6)
		if randf() < 0.35:
			_wander_dir = Vector2.ZERO
		else:
			_wander_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
	# Stay near spawn when not aggroed (don't wander the whole map).
	if position.distance_to(_spawn_pos) > 380.0:
		_wander_dir = (_spawn_pos - position).normalized()
	if _wander_dir.length_squared() > 0.01:
		move_world(_wander_dir * move_speed * 0.45 * delta)
		set_facing_from_dir(_wander_dir)
		play("walk")
	else:
		play("idle")


func _separation() -> Vector2:
	var push := Vector2.ZERO
	if game == null:
		return push
	for m in game.mobs:
		if m == self or m.dead:
			continue
		var d: Vector2 = position - m.position
		var l := d.length()
		if l > 0.01 and l < 46.0:
			push += d / l * (1.0 - l / 46.0)
	return push


func on_hurt(_amount: float, _source: Node2D) -> void:
	# Getting hit aggros.
	if team == 1:
		aggro = true
