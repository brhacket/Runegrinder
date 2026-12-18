extends Node2D
## Generic projectile: flies straight, hits first enemy of opposing team or a
## wall. Visuals depend on element (uses generated effect sprites).

var velocity := Vector2.ZERO
var damage := 10.0
var elem := "phys"
var team := 0
var pierce := 0
var radius := 10.0
var explode_radius := 0     # >0: explodes on hit
var game: Control = null
var life := 2.5
var from_player := true
var _sprite: Sprite2D
var _trail_t := 0.0


func setup_visual() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var path := ""
	match elem:
		"fire":
			path = "res://assets/sprites/effects/fireball_0.png"
		"ice":
			path = "res://assets/sprites/effects/ice_shard.png"
		"lit":
			path = "res://assets/sprites/effects/bolt_0.png"
		"chaos":
			path = "res://assets/sprites/effects/ice_shard.png"
		_:
			path = "res://assets/sprites/effects/arrow.png"
	_sprite.texture = load(path)
	_sprite.scale = Vector2(0.9, 0.9)
	add_child(_sprite)
	rotation = velocity.angle()
	if elem == "chaos":
		_sprite.modulate = Color(0.6, 0.3, 0.9)


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var world = game.world if game else null
	var step := velocity * delta
	if world and world.has_method("move_circle"):
		# Check wall collision along the path with coarse steps.
		var steps := maxi(1, int(step.length() / 12.0))
		for i in steps:
			var p := position + step * (float(i) / steps)
			if world.is_solid_world(p):
				_hit_wall()
				return
	position += step

	# Enemy collision.
	if game:
		var targets: Array = game.mobs if team == 0 else [game.player]
		for t in targets:
			if t == null or t.dead:
				continue
			if t.team == team:
				continue
			if position.distance_to(t.position) <= radius + t.collision_radius():
				_hit_actor(t)
				return

	# Trail spark.
	_trail_t += delta
	if _trail_t > 0.05 and elem in ["fire", "lit"]:
		_trail_t = 0.0
		game.spawn_spark(position, elem)


func _hit_actor(t: Node2D) -> void:
	if game:
		game.projectile_damage(self, t)
	if pierce > 0:
		pierce -= 1
		return
	if explode_radius > 0 and game:
		game.explode_at(position, explode_radius, damage, elem, team)
	queue_free()


func _hit_wall() -> void:
	if explode_radius > 0 and game:
		game.explode_at(position, explode_radius, damage, elem, team)
	elif game:
		game.spawn_impact(position, elem)
	queue_free()
