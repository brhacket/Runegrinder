extends Node2D
## Procedural dungeon: rooms + corridors on a tile grid, rendered as a single
## _draw() pass (fast on mobile), collision via the solid[] grid.

enum { T_FLOOR, T_WALL, T_WALL_DARK, T_PILLAR, T_BRAZIER, T_CRATE, T_BONES, T_EXIT }

const TILE := 64
const MAP_W := 64
const MAP_H := 64

var solid: Array = []          # bool per cell (walls/pillars/crates block)
var tiles: Array = []          # tile type per cell
var floor_var: Array = []      # floor texture variant per cell
var rooms: Array = []          # {rect: Rect2i, center: Vector2}
var spawn_points: Array = []   # Vector2 world positions for mobs
var player_start := Vector2.ZERO
var exit_pos := Vector2.ZERO
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _floor_tex: Array = []
var _wall_tex: Texture2D
var _wall_dark_tex: Texture2D
var _pillar_tex: Texture2D
var _brazier_tex: Texture2D
var _crate_tex: Texture2D
var _bones_tex: Array = []


func _ready() -> void:
	_wall_tex = load("res://assets/sprites/tiles/wall.png")
	_wall_dark_tex = load("res://assets/sprites/tiles/wall_dark.png")
	_pillar_tex = load("res://assets/sprites/tiles/pillar.png")
	_brazier_tex = load("res://assets/sprites/tiles/brazier.png")
	_crate_tex = load("res://assets/sprites/tiles/crate.png")
	for i in 6:
		_floor_tex.append(load("res://assets/sprites/tiles/floor_%d.png" % i))
	for i in 2:
		_bones_tex.append(load("res://assets/sprites/tiles/bones_%d.png" % i))


func generate(floor_num: int, seed_val: int = -1) -> void:
	rng.seed = seed_val if seed_val >= 0 else hash([floor_num, Time.get_unix_time_from_system()])
	solid = []
	tiles = []
	floor_var = []
	rooms.clear()
	spawn_points.clear()

	for y in MAP_H:
		var row_s := []
		var row_t := []
		var row_f := []
		for x in MAP_W:
			row_s.append(true)
			row_t.append(T_WALL)
			row_f.append(rng.randi_range(0, 5))
		solid.append(row_s)
		tiles.append(row_t)
		floor_var.append(row_f)

	# Random room placement.
	var room_count: int = 7 + mini(floor_num, 6)
	for _i in room_count * 12:
		if rooms.size() >= room_count:
			break
		var w := rng.randi_range(5, 10)
		var h := rng.randi_range(5, 9)
		var x := rng.randi_range(2, MAP_W - w - 2)
		var y := rng.randi_range(2, MAP_H - h - 2)
		var rect := Rect2i(x, y, w, h)
		var overlaps := false
		for r in rooms:
			if r["rect"].grow(2).intersects(rect):
				overlaps = true
				break
		if overlaps:
			continue
		_carve_room(rect)
		rooms.append({"rect": rect, "center": Vector2(x + w / 2.0, y + h / 2.0)})

	# Connect rooms with L corridors in order of placement + a few extra links.
	for i in range(1, rooms.size()):
		_carve_corridor(rooms[i - 1]["center"], rooms[i]["center"])
	for _i in range(1, 3):
		if rooms.size() >= 2:
			var a = rooms[rng.randi_range(0, rooms.size() - 1)]["center"]
			var b = rooms[rng.randi_range(0, rooms.size() - 1)]["center"]
			_carve_corridor(a, b)

	# Pillars/crates/bones decoration inside rooms.
	for r in rooms:
		var rect: Rect2i = r["rect"]
		for _i in range(rng.randi_range(0, 3)):
			var px := rng.randi_range(rect.position.x + 1, rect.end.x - 2)
			var py := rng.randi_range(rect.position.y + 1, rect.end.y - 2)
			if tiles[py][px] == T_FLOOR:
				if rng.randf() < 0.5:
					tiles[py][px] = T_PILLAR
					solid[py][px] = true
				elif rng.randf() < 0.7:
					tiles[py][px] = T_CRATE
					solid[py][px] = true
				else:
					tiles[py][px] = T_BONES

	# Braziers along walls of the first and last room.
	for r in [rooms[0], rooms[rooms.size() - 1]]:
		var rect: Rect2i = r["rect"]
		for x in range(rect.position.x, rect.end.x):
			_try_brazier(x, rect.position.y - 1)
			_try_brazier(x, rect.end.y)
		for y in range(rect.position.y, rect.end.y):
			_try_brazier(rect.position.x - 1, y)
			_try_brazier(rect.end.x, y)

	# Player start in first room, exit stairs in last room.
	player_start = _room_world(rooms[0])
	exit_pos = _room_world(rooms[rooms.size() - 1])
	var ex := int(exit_pos.x / TILE)
	var ey := int(exit_pos.y / TILE)
	tiles[ey][ex] = T_EXIT
	solid[ey][ex] = false

	# Mob spawn points: every room except the first, plus corridor midpoints.
	for i in range(1, rooms.size()):
		var rect: Rect2i = rooms[i]["rect"]
		var count: int = 2 + rng.randi_range(0, 2) + (1 if i == rooms.size() - 1 else 0)
		for _i in count:
			var sx := rng.randi_range(rect.position.x + 1, rect.end.x - 2)
			var sy := rng.randi_range(rect.position.y + 1, rect.end.y - 2)
			if not solid[sy][sx]:
				spawn_points.append(Vector2(sx * TILE + TILE / 2, sy * TILE + TILE / 2))

	queue_redraw()


func _try_brazier(x: int, y: int) -> void:
	if x <= 0 or y <= 0 or x >= MAP_W or y >= MAP_H:
		return
	if tiles[y][x] == T_WALL and rng.randf() < 0.4:
		tiles[y][x] = T_BRAZIER
		solid[y][x] = false


func _carve_room(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			tiles[y][x] = T_FLOOR
			solid[y][x] = false


func _carve_corridor(a: Vector2, b: Vector2) -> void:
	var x0 := int(a.x)
	var y0 := int(a.y)
	var x1 := int(b.x)
	var y1 := int(b.y)
	# Horizontal then vertical (L shape), width 1.
	for x in range(min(x0, x1), max(x0, x1) + 1):
		_carve_cell(x, y0)
	for y in range(min(y0, y1), max(y0, y1) + 1):
		_carve_cell(x1, y)


func _carve_cell(x: int, y: int) -> void:
	if x <= 0 or y <= 0 or x >= MAP_W - 1 or y >= MAP_H - 1:
		return
	if tiles[y][x] == T_WALL or tiles[y][x] == T_WALL_DARK:
		tiles[y][x] = T_FLOOR
		solid[y][x] = false


func _room_world(room: Dictionary) -> Vector2:
	var c: Vector2 = room["center"]
	return Vector2(c.x * TILE + TILE / 2, c.y * TILE + TILE / 2)


func is_solid_world(pos: Vector2) -> bool:
	var x := int(pos.x / TILE)
	var y := int(pos.y / TILE)
	if x < 0 or y < 0 or x >= MAP_W or y >= MAP_H:
		return true
	return solid[y][x]


## Circle-vs-grid movement with per-axis sliding. Returns the new position.
func move_circle(pos: Vector2, delta: Vector2, radius: float) -> Vector2:
	var p := pos
	# X axis.
	p.x += delta.x
	if _circle_hits(p, radius):
		p.x = pos.x
	# Y axis.
	p.y += delta.y
	if _circle_hits(p, radius):
		p.y = pos.y
	return p


func _circle_hits(p: Vector2, radius: float) -> bool:
	for oy in [-radius, 0.0, radius]:
		for ox in [-radius, 0.0, radius]:
			if is_solid_world(p + Vector2(ox, oy)):
				return true
	# Also check the center.
	return is_solid_world(p)


func world_size() -> Vector2:
	return Vector2(MAP_W * TILE, MAP_H * TILE)


func _draw() -> void:
	# Floor + features.
	for y in MAP_H:
		for x in MAP_W:
			var t: int = tiles[y][x]
			var origin := Vector2(x * TILE, y * TILE)
			if t == T_WALL or t == T_WALL_DARK or t == T_BRAZIER:
				continue
			var ftex: Texture2D = _floor_tex[floor_var[y][x]]
			draw_texture(ftex, origin)
			match t:
				T_BONES:
					draw_texture(_bones_tex[(x + y) % 2], origin)
				T_BRAZIER:
					draw_texture(_brazier_tex, origin)
				T_CRATE:
					draw_texture(_crate_tex, origin)
				T_PILLAR:
					draw_texture(_pillar_tex, origin)
				T_EXIT:
					draw_texture(_floor_tex[0], origin)
					draw_circle(origin + Vector2(32, 32), 20, Color(0.5, 0.2, 0.9, 0.55))
					draw_circle(origin + Vector2(32, 32), 12, Color(0.75, 0.5, 1.0, 0.75))

	# Walls on top (with a slight south-face shading for depth).
	for y in MAP_H:
		for x in MAP_W:
			var t: int = tiles[y][x]
			var origin := Vector2(x * TILE, y * TILE)
			if t == T_WALL:
				draw_texture(_wall_tex, origin)
				# South-facing wall face when floor is below.
				if y + 1 < MAP_H and tiles[y + 1][x] == T_FLOOR:
					draw_rect(Rect2(origin.x, origin.y + 40, TILE, 24), Color(0, 0, 0, 0.28), true)
			elif t == T_WALL_DARK:
				draw_texture(_wall_dark_tex, origin)
			elif t == T_BRAZIER:
				# brazier cell sits in a wall slot: draw wall behind it
				draw_texture(_wall_tex, origin)
				draw_texture(_brazier_tex, origin)
