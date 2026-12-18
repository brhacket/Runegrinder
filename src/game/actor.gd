extends Node2D
## Base combat actor: 4-direction sprite-sheet animation, movement with
## grid collision, HP, hit reactions. Subclasses: player.gd, mob.gd.

signal died(actor)

const SHEET_COLS := 20

var sprite: Sprite2D
var max_hp := 100.0
var hp := 100.0
var move_speed := 130.0
var facing := 0            # 0 down, 1 up, 2 left, 3 right
var team := 0              # 0 player, 1 monsters
var dead := false
var hit_flash := 0.0
var world: Node2D = null   # set by spawner; provides move_circle()

var _once_then := ""
var _death_t := 0.0
var _anim := "idle"
var _anim_time := 0.0
var _frame := 0
var _base_modulate := Color.WHITE


func setup_sheet(path: String, scale := 1.0) -> void:
	var tex: Texture2D = load(path)
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.hframes = SHEET_COLS
	sprite.vframes = 4
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(scale, scale)
	# Anchor the sprite so feet sit near origin: sheet art is 64px, feet ~60.
	sprite.offset = Vector2(0, -30)
	add_child(sprite)
	play("idle")


func play(anim_name: String) -> void:
	if _anim == anim_name:
		return
	# Never interrupt death.
	if _anim == "dead":
		return
	_anim = anim_name
	_anim_time = 0.0
	_frame = 0


func play_once(anim_name: String, then := "idle") -> void:
	_anim = anim_name
	_anim_time = 0.0
	_frame = 0
	_once_then = then


func _process(delta: float) -> void:
	if hit_flash > 0.0:
		hit_flash -= delta
		var t := clampf(hit_flash / 0.12, 0.0, 1.0)
		sprite.modulate = _base_modulate.lerp(Color(2.0, 0.4, 0.4), t) if t > 0 else _base_modulate

	var spec: Array = DB.ANIMS.get(_anim, DB.ANIMS["idle"])
	var count: int = spec[0]
	var start: int = spec[1]
	var fps := 8.0
	match _anim:
		"idle":
			fps = 4.0
		"walk":
			fps = 10.0
		"attack", "cast":
			fps = 12.0
		"death":
			fps = 8.0
	_anim_time += delta * fps
	if dead and _anim == "death":
		_frame = min(int(_anim_time), count - 1)
	else:
		_frame = int(_anim_time) % count
	if _once_then != "" and int(_anim_time) >= count:
		_once_then = ""
		play("idle")
	if sprite and (not dead or _anim == "death"):
		sprite.frame_coords = Vector2i(start + _frame, facing)


func set_facing_from_dir(dir: Vector2) -> void:
	if dir.length_squared() < 0.001:
		return
	if absf(dir.x) >= absf(dir.y):
		facing = 2 if dir.x < 0 else 3
	else:
		facing = 0 if dir.y > 0 else 1


func take_damage(amount: float, source: Node2D = null) -> void:
	if dead:
		return
	hp -= amount
	hit_flash = 0.12
	if hp <= 0.0:
		hp = 0.0
		_die()
	else:
		on_hurt(amount, source)


func on_hurt(_amount: float, _source: Node2D) -> void:
	pass


func _die() -> void:
	dead = true
	_anim = "death"
	_anim_time = 0.0
	_frame = 0
	play_once("death", "")
	# Death anim runs via _process until frame end; then fade handled by caller.
	died.emit(self)


func move_world(delta: Vector2) -> void:
	if world and world.has_method("move_circle"):
		position = world.move_circle(position, delta, collision_radius())


func collision_radius() -> float:
	return 16.0


func flash_red() -> void:
	hit_flash = 0.12
