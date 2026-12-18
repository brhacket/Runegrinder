extends Node
## Character state: stats, XP/levels, passive points, save/load.

signal stats_changed
signal xp_changed
signal level_up
signal points_changed

const SAVE_PATH := "user://savegame.json"

var class_id := "warrior"
var ascendancy := ""
var char_name := "Exile"

# Base attributes (before passives).
var base_str := 15
var base_dex := 7
var base_int := 7

# Progress.
var level := 1
var xp := 0
var passive_points := 0
var allocated: Dictionary = {}  # node id -> true

# Derived stats (recalculated by recalc()).
var max_life := 100.0
var max_mana := 50.0
var life := 100.0
var mana := 50.0
var armor := 0.0
var evasion := 0.0
var damage_pct := 0.0
var melee_pct := 0.0
var spell_pct := 0.0
var proj_pct := 0.0
var fire_pct := 0.0
var ice_pct := 0.0
var lit_pct := 0.0
var chaos_pct := 0.0
var elem_pct := 0.0
var attack_speed_pct := 0.0
var cast_speed_pct := 0.0
var crit_chance := 5.0
var crit_multi := 150.0
var ms_pct := 0.0
var aoe_pct := 0.0
var accuracy := 0.0
var regen_pct := 0.0
var leech := 0.0
var stun_pct := 0.0
var minion_pct := 0.0
var es := 0.0
var es_pct := 0.0
var block := 0.0
var taken_pct := 0.0
var bleed_pct := 0.0
var trap_pct := 0.0
var ailment_pct := 0.0
var flask_effect := 0.0
var totem_pct := 0.0
var all_attrs := 0
var str_attr := 0
var dex_attr := 0
var int_attr := 0

# Keystone flags.
var flags: Dictionary = {}

# Floor/run state (not persisted between sessions beyond floor index).
var floor := 1


func _ready() -> void:
	recalc()
	life = max_life
	mana = max_mana


func new_character(cls: String) -> void:
	class_id = cls
	var c: Dictionary = DB.CLASSES[cls]
	base_str = c["str"]
	base_dex = c["dex"]
	base_int = c["int"]
	ascendancy = c["ascendancies"][0]
	level = 1
	xp = 0
	passive_points = 1  # first point immediately, like PoE2's early tree
	allocated = {}
	allocated_start_for(cls)
	floor = 1
	recalc()
	life = max_life
	mana = max_mana
	save()


func xp_needed(lv: int) -> int:
	return int(80 * pow(lv, 1.6))


func grant_xp(amount: int) -> void:
	xp += amount
	var leveled := false
	while xp >= xp_needed(level):
		xp -= xp_needed(level)
		level += 1
		passive_points += 1
		leveled = true
		level_up.emit()
	if leveled:
		recalc()
		life = max_life
		mana = max_mana
	xp_changed.emit()
	points_changed.emit()


func can_allocate(node_id: int) -> bool:
	if allocated.has(node_id):
		return false
	if passive_points <= 0:
		return false
	# Other class starts are passable junctions (like real PoE2); your own
	# start is already allocated so can never be re-allocated anyway.
	for link in DB.tree_index[node_id]["links"]:
		if allocated.has(link):
			return true
	return false


func allocate(node_id: int) -> bool:
	if not can_allocate(node_id):
		return false
	allocated[node_id] = true
	passive_points -= 1
	recalc()
	points_changed.emit()
	stats_changed.emit()
	return true


func deallocate(node_id: int) -> bool:
	if not allocated.has(node_id):
		return false
	# Only leaves can be refunded (keeps the allocated tree connected).
	# Your class start is permanent.
	var node: Dictionary = DB.tree_index[node_id]
	if node_id == DB.start_nodes.get(GameState.class_id, -1):
		return false
	var allocated_neighbors := 0
	for link in node["links"]:
		if allocated.has(link):
			allocated_neighbors += 1
	if allocated_neighbors > 1:
		return false
	allocated.erase(node_id)
	passive_points += 1
	recalc()
	points_changed.emit()
	stats_changed.emit()
	return true


func allocated_start_for(cls: String) -> void:
	# Ensure the class start node is allocated (free).
	if DB.start_nodes.has(cls):
		allocated[DB.start_nodes[cls]] = true


func recalc() -> void:
	# Reset accumulators.
	var acc := {
		"life": 0, "mana": 0, "es": 0, "es_pct": 0.0, "armor_pct": 0.0,
		"evasion_pct": 0.0, "damage_pct": 0.0, "melee_pct": 0.0,
		"spell_pct": 0.0, "proj_pct": 0.0, "fire_pct": 0.0, "ice_pct": 0.0,
		"lit_pct": 0.0, "chaos_pct": 0.0, "elem_pct": 0.0,
		"attack_speed_pct": 0.0, "cast_speed_pct": 0.0, "crit_chance": 0.0,
		"crit_multi": 0.0, "ms_pct": 0.0, "aoe_pct": 0.0, "accuracy": 0.0,
		"regen_pct": 0.0, "leech": 0.0, "stun_pct": 0.0, "minion_pct": 0.0,
		"block": 0.0, "taken_pct": 0.0, "bleed_pct": 0.0, "trap_pct": 0.0,
		"ailment_pct": 0.0, "flask_effect": 0.0, "totem_pct": 0.0,
		"all_attrs": 0, "str": 0, "dex": 0, "int": 0,
	}
	flags.clear()
	for node_id in allocated:
		if not DB.tree_index.has(node_id):
			continue
		var node: Dictionary = DB.tree_index[node_id]
		for m in node["mods"]:
			if acc.has(m):
				acc[m] += node["mods"][m]
		for f in node["flags"]:
			flags[f] = true

	str_attr = base_str + acc["str"] + acc["all_attrs"]
	dex_attr = base_dex + acc["dex"] + acc["all_attrs"]
	int_attr = base_int + acc["int"] + acc["all_attrs"]

	# PoE2-ish life/mana curve: base + level scaling + attribute contribution.
	var base_life := 40.0 + level * 9.0 + str_attr * 1.2
	var base_mana := 30.0 + level * 4.0 + int_attr * 1.1
	max_life = (base_life + acc["life"]) * (1.0 + _pct_of("life_pct"))
	if flags.has("ci"):
		max_life = 1.0
	max_mana = (base_mana + acc["mana"]) * (1.0 + _pct_of("mana_pct"))
	if flags.has("blood_magic") or flags.has("eldritch_battery"):
		max_mana = 0.0 if flags.has("blood_magic") else max_mana

	armor = (10.0 + level * 2.0 + str_attr * 0.8) * (1.0 + acc["armor_pct"] / 100.0)
	evasion = (8.0 + level * 1.5 + dex_attr * 0.7) * (1.0 + acc["evasion_pct"] / 100.0)
	if flags.has("iron_reflexes"):
		armor += evasion
		evasion = 0.0

	damage_pct = acc["damage_pct"]
	melee_pct = acc["melee_pct"] + acc["damage_pct"]
	spell_pct = acc["spell_pct"] + acc["damage_pct"]
	proj_pct = acc["proj_pct"] + acc["damage_pct"]
	fire_pct = acc["fire_pct"]
	ice_pct = acc["ice_pct"]
	lit_pct = acc["lit_pct"]
	chaos_pct = acc["chaos_pct"]
	elem_pct = acc["elem_pct"]
	attack_speed_pct = acc["attack_speed_pct"]
	cast_speed_pct = acc["cast_speed_pct"]
	crit_chance = (5.0 + acc["crit_chance"]) if not flags.has("resolute") else 0.0
	crit_multi = 150.0 + acc["crit_multi"]
	ms_pct = acc["ms_pct"]
	aoe_pct = acc["aoe_pct"]
	accuracy = 50 + level * 4 + acc["accuracy"]
	regen_pct = acc["regen_pct"]
	leech = acc["leech"]
	stun_pct = acc["stun_pct"]
	minion_pct = acc["minion_pct"]
	es = (acc["es"] + int_attr * 0.5) * (1.0 + acc["es_pct"] / 100.0)
	if flags.has("eldritch_battery"):
		max_mana += es
		es = 0.0
	block = acc["block"]
	taken_pct = acc["taken_pct"]
	bleed_pct = acc["bleed_pct"]
	trap_pct = acc["trap_pct"]
	ailment_pct = acc["ailment_pct"]
	flask_effect = acc["flask_effect"]
	totem_pct = acc["totem_pct"]
	all_attrs = acc["all_attrs"]

	life = min(life, max_life)
	mana = min(mana, max_mana)


func _pct_of(key: String) -> float:
	# life_pct etc. accumulated via allocated nodes.
	var total := 0.0
	for node_id in allocated:
		if not DB.tree_index.has(node_id):
			continue
		var node: Dictionary = DB.tree_index[node_id]
		if node["mods"].has(key):
			total += node["mods"][key]
	return total / 100.0


func damage_multiplier(elem: String, kind: String) -> float:
	var m := 1.0 + damage_pct / 100.0
	if kind == "melee":
		m += melee_pct / 100.0
	elif kind == "proj":
		m += proj_pct / 100.0
	elif kind == "spell":
		m += spell_pct / 100.0
	match elem:
		"fire":
			m += fire_pct / 100.0
		"ice":
			m += ice_pct / 100.0
		"lit":
			m += lit_pct / 100.0
		"chaos":
			m += chaos_pct / 100.0
		"elem":
			m += elem_pct / 100.0
	return m


# ---------------------------------------------------------------- save/load
func save() -> void:
	var data := {
		"class": class_id,
		"ascendancy": ascendancy,
		"name": char_name,
		"level": level,
		"xp": xp,
		"points": passive_points,
		"allocated": allocated.keys(),
		"floor": floor,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	if not DB.CLASSES.has(parsed.get("class", "")):
		return false
	class_id = parsed["class"]
	var c: Dictionary = DB.CLASSES[class_id]
	base_str = c["str"]
	base_dex = c["dex"]
	base_int = c["int"]
	ascendancy = parsed.get("ascendancy", c["ascendancies"][0])
	char_name = parsed.get("name", "Exile")
	level = int(parsed.get("level", 1))
	xp = int(parsed.get("xp", 0))
	passive_points = int(parsed.get("points", 0))
	floor = int(parsed.get("floor", 1))
	allocated = {}
	for id in parsed.get("allocated", []):
		if DB.tree_index.has(int(id)):
			allocated[int(id)] = true
	allocated_start_for(class_id)
	recalc()
	life = max_life
	mana = max_mana
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func wipe() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
