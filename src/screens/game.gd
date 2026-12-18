extends Control
## In-game screen: world + actors + camera + HUD + skill execution + floor
## progression. Touch controls live in ui/hud.gd.

const PROJ_SCRIPT := preload("res://src/game/projectile.gd")

var main: Node
var world: Node2D
var fx: Node2D
var player: Node2D
var mobs: Array = []
var projectiles: Array = []
var camera: Camera2D
var hud: Control
var floor_num := 1
var running := true
var pending_spawns: Array = []
var _melee_queue: Array = []
var _zone_tickers: Array = []


func _ready() -> void:
	main = get_parent()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	floor_num = GameState.floor

	world = load("res://src/game/world.gd").new()
	world.name = "World"
	add_child(world)

	fx = load("res://src/game/fx.gd").new()
	fx.name = "FX"
	add_child(fx)

	# Player.
	var player_script: Script = load("res://src/game/player.gd")
	player = player_script.new()
	player.name = "Player"
	player.world = world
	player.game = self
	add_child(player)

	camera = Camera2D.new()
	camera.zoom = Vector2(1.35, 1.35)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(world.world_size().x)
	camera.limit_bottom = int(world.world_size().y)
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	# HUD on top.
	var hud_script: Script = load("res://src/ui/hud.gd")
	hud = hud_script.new()
	hud.name = "HUD"
	hud.game = self
	add_child(hud)

	_start_floor(floor_num)
	GameState.stats_changed.connect(_on_stats_changed)
	GameState.level_up.connect(_on_level_up)


func _start_floor(num: int) -> void:
	floor_num = num
	GameState.floor = num
	world.generate(num)
	player.position = world.player_start
	player.hp = player.max_hp
	GameState.life = player.max_hp
	GameState.mana = GameState.max_mana
	camera.reset_smoothing()

	# Clear old mobs/projectiles.
	for m in mobs:
		if is_instance_valid(m):
			m.queue_free()
	mobs.clear()
	for p in projectiles:
		if is_instance_valid(p):
			p.queue_free()
	projectiles.clear()

	_spawn_floor_mobs()
	hud.show_floor_banner(num)
	Sfx.play("portal", -8.0)
	GameState.save()


func _spawn_floor_mobs() -> void:
	var pool := _monster_pool()
	for pos in world.spawn_points:
		if randf() < 0.12:
			continue  # some empty spawns
		var kind: String = pool[randi() % pool.size()]
		_spawn_mob(kind, pos)
	# Boss on the exit room every floor.
	_spawn_mob("grave_tyrant", world.exit_pos + Vector2(80, 0))


func _monster_pool() -> Array:
	var pool := ["rotting_dead", "rotting_dead", "bone_archer", "flesh_hound"]
	if floor_num >= 2:
		pool.append("void_reaver")
	if floor_num >= 3:
		pool.append("corpse_brute")
	if floor_num >= 4:
		pool.append("bone_archer")
		pool.append("void_reaver")
	return pool


func _spawn_mob(kind: String, pos: Vector2, minion := false) -> Node2D:
	var script: Script = load("res://src/game/mob.gd")
	var m: Node2D = script.new()
	m.world = world
	m.game = self
	m.position = pos
	m.z_index = int(pos.y)
	add_child(m)
	m.setup(kind, floor_num, minion)
	m.died.connect(_on_mob_died)
	mobs.append(m)
	return m


# ---------------------------------------------------------------- combat API
func nearest_enemy(from: Vector2, max_dist: float, my_team: int) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	if my_team == 0:
		for m in mobs:
			if m.dead:
				continue
			var d: float = from.distance_to(m.position)
			if d < best_d:
				best_d = d
				best = m
	else:
		if player and not player.dead:
			var d: float = from.distance_to(player.position)
			if d < best_d:
				best = player
	return best


func execute_skill(caster: Node2D, skill_id: String, sk: Dictionary) -> void:
	var kind: String = sk.get("kind", "melee")
	var elem: String = sk.get("elem", "phys")
	var dmg := _skill_damage(caster, sk)
	var dir: Vector2 = caster._facing_vec() if caster.has_method("_facing_vec") else Vector2.DOWN
	if caster.move_dir.length_squared() > 0.01:
		dir = caster.move_dir.normalized()

	match kind:
		"melee":
			caster.play_once("attack")
			_melee_queue.append({
				"t": 0.12, "caster": caster, "dir": dir,
				"range": sk.get("range", 110.0), "dmg": dmg, "elem": elem,
				"arc": 1.5, "skill": skill_id,
			})
		"slam":
			caster.play_once("attack" if skill_id == "_basic" else "cast")
			var at: Vector2 = dir * float(sk.get("range", 160.0)) * 0.75
			_melee_queue.append({
				"t": 0.16, "caster": caster, "dir": dir,
				"range": sk.get("range", 160.0), "dmg": dmg, "elem": elem,
				"arc": 2.4, "skill": skill_id, "offset": at, "aoe": true,
			})
		"proj":
			caster.play_once("attack" if skill_id == "_basic" else "cast")
			var count: int = sk.get("count", 1)
			for i in count:
				var spread := 0.0
				if count > 1:
					spread = deg_to_rad(-14.0 + 28.0 * i / float(count - 1))
				_spawn_projectile(caster, dir.rotated(spread), sk, dmg, elem)
		"nova":
			caster.play_once("cast")
			_nova_at(caster.position, sk.get("range", 180.0), dmg, elem, caster.team, skill_id)
		"zone":
			caster.play_once("cast")
			var zpos: Vector2 = caster.position + dir * sk.get("range", 200.0) * 0.6
			_spawn_zone(zpos, sk, dmg, elem, caster.team)
		"dash":
			caster.play_once("attack")
			if caster == player:
				player.is_dodging = true
				player.dodge_time = 0.18
				player.dodge_dir = dir
				player.invuln = 0.25
			_melee_queue.append({
				"t": 0.1, "caster": caster, "dir": dir,
				"range": sk.get("range", 240.0), "dmg": dmg, "elem": elem,
				"arc": 1.9, "skill": skill_id, "offset": dir * 70.0,
			})
		"summon":
			caster.play_once("cast")
			for i in 3:
				var off := Vector2(randf_range(-70, 70), randf_range(-70, 70))
				_spawn_mob("rotting_dead", caster.position + off, true)

	# FX + sound.
	if caster == player or true:
		var sfx_name := "slash"
		match elem:
			"fire": sfx_name = "fire"
			"ice": sfx_name = "ice"
			"lit": sfx_name = "zap"
			"chaos": sfx_name = "cast"
		if kind in ["proj", "nova", "zone", "summon"]:
			sfx_name = "cast" if elem in ["phys", "chaos"] else sfx_name
		if skill_id == "_basic" and kind == "proj":
			sfx_name = "bow" if DB.CLASSES[GameState.class_id]["weapon"] in ["bow", "crossbow"] else "cast"
		Sfx.play(sfx_name, -8.0)


func _skill_damage(caster: Node2D, sk: Dictionary) -> float:
	var base := 10.0 + GameState.level * 2.6
	if caster != player:
		base = sk.get("dmg", 1.0) * 12.0
	var kind_tag := "melee"
	if sk.get("kind", "") in ["proj"]:
		kind_tag = "proj"
	elif sk.get("kind", "") in ["nova", "zone", "slam"]:
		kind_tag = "spell"
	var mult := GameState.damage_multiplier(sk.get("elem", "phys"), kind_tag)
	return base * sk.get("dmg", 1.0) * mult


func _spawn_projectile(caster: Node2D, dir: Vector2, sk: Dictionary, dmg: float, elem: String) -> void:
	var p: Node2D = PROJ_SCRIPT.new()
	p.velocity = dir * (560.0 if elem != "fire" else 460.0)
	p.damage = dmg
	p.elem = elem
	p.team = caster.team
	p.game = self
	p.explode_radius = int(sk.get("explode", 0))
	p.radius = 14.0
	if caster == player and GameState.flags.has("resolute"):
		p.pierce = 0
	p.position = caster.position + dir * 26.0 + Vector2(0, -14)
	p.z_index = int(p.position.y)
	add_child(p)
	p.setup_visual()
	projectiles.append(p)
	p.tree_exited.connect(func(): projectiles.erase(p))


func _nova_at(pos: Vector2, radius: float, dmg: float, elem: String, team: int, skill_id: String) -> void:
	fx.nova(pos, elem)
	Sfx.play_at("boom" if elem == "fire" else "zap", pos, player.position, -8.0)
	for m in _targets_in_radius(pos, radius, team):
		_apply_hit(m, dmg, elem, (m.position - pos).normalized(), skill_id)
		fx.damage_number(m.position, dmg, false)


func _targets_in_radius(pos: Vector2, radius: float, team: int) -> Array:
	var out: Array = []
	if team == 0:
		for m in mobs:
			if not m.dead and m.position.distance_to(pos) <= radius + m.collision_radius():
				out.append(m)
	else:
		if player and not player.dead and player.position.distance_to(pos) <= radius + 16.0:
			out.append(player)
		# Minions (team 0) can be hit by AoE of monsters too — keep simple: skip.
	return out


func explode_at(pos: Vector2, radius: float, dmg: float, elem: String, team: int) -> void:
	fx.explosion(pos, radius)
	Sfx.play_at("boom", pos, player.position, -6.0)
	for m in _targets_in_radius(pos, radius, team):
		_apply_hit(m, dmg, elem, (m.position - pos).normalized(), "explode")
		fx.damage_number(m.position, dmg, false)


func _spawn_zone(pos: Vector2, sk: Dictionary, dmg: float, elem: String, team: int) -> void:
	fx.nova(pos, elem)
	# Damage immediately + once more after a beat (zone ticks twice).
	_zone_tickers.append({"t": 0.0, "pos": pos, "radius": sk.get("range", 200.0),
		"dmg": dmg, "elem": elem, "team": team, "ticks": 3, "interval": 0.7})
	fx.explosion(pos, sk.get("range", 200.0) * 0.7)


func _process(delta: float) -> void:
	if not running:
		return
	# Melee windup queue.
	for i in range(_melee_queue.size() - 1, -1, -1):
		var ev: Dictionary = _melee_queue[i]
		ev["t"] -= delta
		if ev["t"] > 0.0:
			continue
		_melee_queue.remove_at(i)
		_resolve_melee(ev)
	# Zone ticks.
	for i in range(_zone_tickers.size() - 1, -1, -1):
		var z: Dictionary = _zone_tickers[i]
		z["t"] -= delta
		if z["t"] > 0.0:
			continue
		z["t"] = z["interval"]
		z["ticks"] -= 1
		fx.nova(z["pos"], z["elem"])
		for m in _targets_in_radius(z["pos"], z["radius"], z["team"]):
			_apply_hit(m, z["dmg"] * 0.6, z["elem"], Vector2.UP, "zone")
			fx.damage_number(m.position, z["dmg"] * 0.6, false)
		if z["ticks"] <= 0:
			_zone_tickers.remove_at(i)
	# Camera + z-order.
	if player:
		camera.position = player.position
		player.z_index = int(player.position.y)
	for m in mobs:
		if is_instance_valid(m):
			m.z_index = int(m.position.y)
	# Dead mob cleanup after death anim.
	for i in range(mobs.size() - 1, -1, -1):
		var m: Node2D = mobs[i]
		if m.dead:
			m._death_t += delta
			if m._death_t > 1.2:
				m.modulate.a = maxf(0.0, m.modulate.a - delta * 2.0)
				if m.modulate.a <= 0.0:
					m.queue_free()
					mobs.remove_at(i)
	# Minion lifetime.
	for m in mobs:
		if m.get("is_minion") and not m.dead:
			m._life_t += delta
			if m._life_t > 25.0:
				m.take_damage(99999.0)


func _resolve_melee(ev: Dictionary) -> void:
	var caster: Node2D = ev["caster"]
	if caster == null or not is_instance_valid(caster) or caster.dead:
		return
	var center: Vector2 = caster.position + (ev.get("offset", Vector2.ZERO))
	var dir: Vector2 = ev["dir"]
	var reach: float = ev["range"]
	var arc: float = ev.get("arc", 1.5)
	var dmg: float = ev["dmg"]
	var elem: String = ev["elem"]
	fx.slash(center + dir * 30.0, dir, reach / 90.0)
	if ev.get("target") != null and is_instance_valid(ev["target"]):
		# Explicit-target melee (monster attacks).
		var t: Node2D = ev["target"]
		if not t.dead and t.position.distance_to(center) <= reach + t.collision_radius():
			_apply_hit(t, dmg, elem, dir, ev.get("skill", ""))
			fx.damage_number(t.position, dmg, false)
		return
	if caster.team == 0:
		for m in mobs:
			if m.dead:
				continue
			var to_m: Vector2 = m.position - center
			if to_m.length() > reach + m.collision_radius():
				continue
			if to_m.length() > 0.1 and absf(dir.angle_to(to_m.normalized())) > arc / 2.0:
				continue
			_apply_hit(m, dmg, elem, to_m.normalized(), ev.get("skill", ""))
			fx.damage_number(m.position, dmg, _is_crit())
			if _is_crit():
				Sfx.play_at("crit", m.position, player.position, -6.0)
	else:
		# Enemy melee already applied via enemy_melee; this is only for player skills.
		pass


func _is_crit() -> bool:
	return GameState.crit_chance > 0.0 and randf() * 100.0 < GameState.crit_chance


func _apply_hit(target: Node2D, dmg: float, _elem: String, dir: Vector2, _skill: String) -> void:
	var final := dmg
	if _is_crit():
		final *= GameState.crit_multi / 100.0
	# Player leech on hit.
	if target.team == 1 and GameState.leech > 0.0 and not GameState.flags.has("vaal_pact"):
		GameState.life = minf(GameState.max_life, GameState.life + final * 0.02)
	elif target.team == 1 and GameState.flags.has("vaal_pact"):
		GameState.life = minf(GameState.max_life, GameState.life + final * (GameState.leech / 100.0) * 0.5)
	target.take_damage(final, null)
	fx.blood_spray(target.position, dir)
	if target.dead or target.hp <= 0.0:
		pass  # death handled by died signal


func enemy_melee(m: Node2D, target: Node2D, dmg: float) -> void:
	var dir := (target.position - m.position).normalized()
	_melee_queue.append({
		"t": 0.15, "caster": m, "dir": dir, "range": m.stats.get("reach", 90.0),
		"dmg": dmg, "elem": "phys", "arc": 1.6,
		"skill": "_enemy", "target": target,
	})


func enemy_shoot(m: Node2D, target: Node2D) -> void:
	var dir := (target.position - m.position).normalized()
	var p: Node2D = PROJ_SCRIPT.new()
	p.velocity = dir * 380.0
	p.damage = m.stats["dmg"]
	p.elem = "phys"
	p.team = m.team
	p.game = self
	p.radius = 12.0
	p.position = m.position + dir * 20.0 + Vector2(0, -12)
	p.z_index = int(p.position.y)
	add_child(p)
	p.setup_visual()
	projectiles.append(p)
	p.tree_exited.connect(func(): projectiles.erase(p))
	Sfx.play_at("bow", m.position, player.position, -10.0)


func projectile_damage(p: Node2D, t: Node2D) -> void:
	_apply_hit(t, p.damage, p.elem, p.velocity.normalized(), "proj")
	fx.damage_number(t.position, p.damage, false)
	if p.explode_radius <= 0:
		fx.impact(p.position, p.elem)
		Sfx.play_at("hit", t.position, player.position, -10.0)


func _on_mob_died(m: Node2D) -> void:
	var dir := Vector2.ZERO
	if player:
		dir = (m.position - player.position).normalized()
	fx.gore_burst(m.position, dir if dir.length_squared() > 0.01 else Vector2.UP)
	Sfx.play_at("death", m.position, player.position, -8.0)
	if m.get("is_minion"):
		return
	# XP + flask charges.
	GameState.grant_xp(m.xp_value)
	hud.add_kill(m.position)
	# Boss death: drop portal buff.
	if m.kind == "grave_tyrant":
		hud.toast("The Grave Tyrant falls.")


func on_player_hurt() -> void:
	hud.flash_damage()


func _on_stats_changed() -> void:
	if player:
		player.max_hp = GameState.max_life
		player.hp = minf(player.hp, player.max_hp)


func _on_level_up() -> void:
	Sfx.play("levelup", -4.0)
	hud.toast("LEVEL %d - Passive point gained!" % GameState.level)
	if player:
		player.max_hp = GameState.max_life
		player.hp = player.max_hp
		GameState.life = player.hp


# ---------------------------------------------------------------- floor exit
func try_exit() -> void:
	if player.position.distance_to(world.exit_pos) < 56.0:
		Sfx.play("portal")
		_start_floor(floor_num + 1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		hud.toggle_pause()
