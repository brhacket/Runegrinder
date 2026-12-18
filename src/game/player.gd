extends "res://src/game/actor.gd"
## Player: joystick movement, skill bar (basic attack + 4 class skills),
## dodge roll, life/mana, XP collection via game screen.

signal skill_used(index)
signal dodge_started

const DODGE_SPEED := 480.0
const DODGE_TIME := 0.22
const DODGE_CD := 1.0

var move_dir := Vector2.ZERO     # set by HUD joystick
var basic_cd := 0.0
var skill_cds := [0.0, 0.0, 0.0, 0.0]
var dodge_cd := 0.0
var dodge_time := 0.0
var dodge_dir := Vector2.DOWN
var invuln := 0.0
var is_dodging := false

var game = null                  # game screen (for FX/spawns)


func _ready() -> void:
	team = 0
	setup_sheet(DB.sprite_path(GameState.class_id))
	max_hp = GameState.max_life
	hp = max_hp
	move_speed = 150.0 * (1.0 + GameState.ms_pct / 100.0)
	_base_modulate = Color.WHITE


func _process(delta: float) -> void:
	super._process(delta)
	if dead:
		return
	basic_cd = maxf(0.0, basic_cd - delta)
	dodge_cd = maxf(0.0, dodge_cd - delta)
	invuln = maxf(0.0, invuln - delta)
	for i in skill_cds.size():
		skill_cds[i] = maxf(0.0, skill_cds[i] - delta)

	# Regen (PoE2-ish: mana regen always; life regen from passives).
	if GameState.max_mana > 0.0 and not GameState.flags.has("blood_magic"):
		GameState.mana = minf(GameState.max_mana,
			GameState.mana + GameState.max_mana * 0.018 * delta)
	if GameState.regen_pct > 0.0 and not GameState.flags.has("vaal_pact"):
		GameState.life = minf(GameState.max_life,
			GameState.life + GameState.max_life * (GameState.regen_pct / 100.0) * delta)
	if GameState.leech > 0.0:
		GameState.life = minf(GameState.max_life,
			GameState.life + GameState.max_life * (GameState.leech / 100.0) * delta * 0.5)

	if is_dodging:
		dodge_time -= delta
		move_world(dodge_dir * DODGE_SPEED * delta)
		if dodge_time <= 0.0:
			is_dodging = false
		return

	if move_dir.length_squared() > 0.01:
		var v := move_dir.normalized() * move_speed * delta
		move_world(v)
		set_facing_from_dir(move_dir)
		play("walk")
	else:
		play("idle")


func try_dodge() -> void:
	if dead or is_dodging or dodge_cd > 0.0:
		return
	is_dodging = true
	dodge_time = DODGE_TIME
	dodge_cd = DODGE_CD
	invuln = DODGE_TIME + 0.05
	dodge_dir = move_dir.normalized() if move_dir.length_squared() > 0.01 else _facing_vec()
	Sfx.play("whiff", -10.0)
	dodge_started.emit()


func _facing_vec() -> Vector2:
	match facing:
		0: return Vector2.DOWN
		1: return Vector2.UP
		2: return Vector2.LEFT
		_: return Vector2.RIGHT


func skill_available(index: int) -> bool:
	if dead or index < 0 or index >= skill_cds.size():
		return false
	return skill_cds[index] <= 0.0


func cast_skill(index: int) -> void:
	if not skill_available(index):
		return
	var cls: Dictionary = DB.CLASSES[GameState.class_id]
	var skill_id: String = cls["skills"][index]
	var sk: Dictionary = DB.SKILLS[skill_id]
	if not _pay_cost(sk.get("cost", 0)):
		Sfx.play("whiff", -14.0)
		return
	skill_cds[index] = sk["cd"]
	_face_target_or_move()
	skill_used.emit(index)
	if game:
		game.execute_skill(self, skill_id, sk)


func cast_basic() -> void:
	if dead or basic_cd > 0.0:
		return
	var cls: Dictionary = DB.CLASSES[GameState.class_id]
	var atk: Dictionary = DB.BASIC[cls["weapon"]]
	if not _pay_cost(atk.get("cost", 0)):
		return
	basic_cd = atk["cd"] * (1.0 - minf(0.5, GameState.attack_speed_pct / 100.0))
	_face_target_or_move()
	if game:
		game.execute_skill(self, "_basic", atk)


func _face_target_or_move() -> void:
	# Face movement direction, or nearest enemy if standing still.
	if move_dir.length_squared() > 0.01:
		set_facing_from_dir(move_dir)
	elif game:
		var nearest = game.nearest_enemy(position, 500.0, team)
		if nearest:
			set_facing_from_dir((nearest.position - position).normalized())


func _pay_cost(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if GameState.flags.has("blood_magic"):
		if GameState.life <= cost + 1.0:
			return false
		GameState.life -= cost
		return true
	if GameState.mana < cost:
		return false
	GameState.mana -= cost
	return true


func take_damage(amount: float, source: Node2D = null) -> void:
	if dead or invuln > 0.0:
		return
	# Mitigation: armour (flat reduction curve) then evasion chance.
	var mitigated := amount
	if GameState.armor > 0.0:
		mitigated *= GameState.armor / (GameState.armor + amount * 8.0)
	if GameState.evasion > 0.0:
		var ev_chance := clampf(GameState.evasion / (GameState.evasion + amount * 12.0), 0.0, 0.65)
		if randf() < ev_chance:
			Sfx.play("whiff", -12.0)
			return
	mitigated *= (1.0 + GameState.taken_pct / 100.0)
	if randf() * 100.0 < GameState.block:
		Sfx.play("clang", -8.0)
		return
	# Mind Over Matter: mana absorbs damage first.
	if GameState.flags.has("mom") and GameState.mana > 0.0:
		var from_mana := minf(GameState.mana, mitigated * 0.5)
		GameState.mana -= from_mana
		mitigated -= from_mana
	super.take_damage(mitigated, source)
	GameState.life = hp
	Sfx.play("hurt", -6.0)
	if game:
		game.on_player_hurt()


func on_hurt(_amount: float, _source: Node2D) -> void:
	pass


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	GameState.life = hp


func refill_mana() -> void:
	GameState.mana = GameState.max_mana
