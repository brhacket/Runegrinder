extends Node
## Static game data: classes, skills, monsters, keystones, and the passive
## tree. Sprite sheet contract (must match tools/gen_sprites.py):
##   64x64 frames, 4 rows (0 down, 1 up, 2 left, 3 right), 20 columns:
##   idle 2 | walk 6 | attack 4 | cast 4 | death 4

const FRAME := 64
const ANIMS := {
	"idle": [2, 0],
	"walk": [6, 2],
	"attack": [4, 8],
	"cast": [4, 12],
	"death": [4, 16],
}

const CLASSES := {
	"warrior": {
		"name": "Warrior", "str": 15, "dex": 7, "int": 7,
		"desc": "Melee, fire, armour, stun, block, totems.",
		"ascendancies": ["Titan", "Warbringer", "Smith of Kitava"],
		"weapon": "melee",
		"skills": ["rolling_slam", "earthquake", "leap_slam", "boneshatter"],
	},
	"ranger": {
		"name": "Ranger", "str": 7, "dex": 15, "int": 7,
		"desc": "Projectiles, lightning, evasion, flasks, companions.",
		"ascendancies": ["Deadeye", "Pathfinder"],
		"weapon": "bow",
		"skills": ["lightning_arrow", "ice_shot", "poisonburst_arrow", "tornado_shot"],
	},
	"huntress": {
		"name": "Huntress", "str": 7, "dex": 15, "int": 7,
		"desc": "Spears, bleed, companions, lightning.",
		"ascendancies": ["Amazon", "Ritualist", "Spirit Walker"],
		"weapon": "spear",
		"skills": ["puncture", "twister", "explosive_spear", "storm_lance"],
	},
	"sorceress": {
		"name": "Sorceress", "str": 7, "dex": 7, "int": 15,
		"desc": "Spells, cold, lightning, elemental warding.",
		"ascendancies": ["Stormweaver", "Chronomancer", "Disciple of Varashta"],
		"weapon": "staff",
		"skills": ["spark", "ice_nova", "flame_wall", "fireball"],
	},
	"mercenary": {
		"name": "Mercenary", "str": 11, "dex": 11, "int": 7,
		"desc": "Crossbows, grenades, armour break, tactics.",
		"ascendancies": ["Witchhunter", "Gemling Legionnaire", "Tactician"],
		"weapon": "crossbow",
		"skills": ["crossbow_shot", "explosive_grenade", "flash_grenade", "gas_grenade"],
	},
	"monk": {
		"name": "Monk", "str": 7, "dex": 11, "int": 11,
		"desc": "Quarterstaffs, cold and lightning, channelling.",
		"ascendancies": ["Invoker", "Acolyte of Chayula", "Martial Artist"],
		"weapon": "quarterstaff",
		"skills": ["falling_thunder", "glacial_cascade", "killing_palm", "tempest_flurry"],
	},
	"druid": {
		"name": "Druid", "str": 11, "dex": 7, "int": 11,
		"desc": "Shapeshifting, plants and storms, totems.",
		"ascendancies": ["Shaman", "Oracle"],
		"weapon": "talisman",
		"skills": ["maul", "volcano", "thunderstorm", "entangle"],
	},
	"witch": {
		"name": "Witch", "str": 7, "dex": 7, "int": 15,
		"desc": "Chaos, minions, curses, blood magic.",
		"ascendancies": ["Infernalist", "Blood Mage", "Lich"],
		"weapon": "wand",
		"skills": ["contagion", "unearth", "skeletal_warriors", "soul_extraction"],
	},
	"duelist": {
		"name": "Duelist", "str": 11, "dex": 11, "int": 7,
		"desc": "Swords, parry, bleed, speed.",
		"ascendancies": ["Knight", "Master at Arms"],
		"weapon": "sword",
		"skills": ["bloodied_blade", "charged_slash", "engage", "cyclone"],
	},
	"shadow": {
		"name": "Shadow", "str": 7, "dex": 11, "int": 11,
		"desc": "Daggers, traps, poison, chaos.",
		"ascendancies": ["Assassin", "Infiltrator"],
		"weapon": "dagger",
		"skills": ["ethereal_knives", "freezing_trap", "viper_strike", "blade_vortex"],
	},
}

# kind: melee | proj | nova | slam | zone | summon | dash
# elem: phys | fire | ice | lit | chaos
const SKILLS := {
	"rolling_slam": {"name": "Rolling Slam", "icon": "slam", "kind": "slam",
		"dmg": 1.6, "cost": 9, "cd": 2.5, "elem": "phys", "range": 150},
	"earthquake": {"name": "Earthquake", "icon": "quake", "kind": "slam",
		"dmg": 2.2, "cost": 16, "cd": 5.0, "elem": "phys", "range": 190},
	"leap_slam": {"name": "Leap Slam", "icon": "leap", "kind": "dash",
		"dmg": 1.4, "cost": 12, "cd": 4.0, "elem": "phys", "range": 260},
	"boneshatter": {"name": "Boneshatter", "icon": "bloodied_blade", "kind": "melee",
		"dmg": 2.6, "cost": 14, "cd": 3.5, "elem": "phys", "range": 110},
	"lightning_arrow": {"name": "Lightning Arrow", "icon": "lightning_arrow", "kind": "proj",
		"dmg": 1.5, "cost": 10, "cd": 1.8, "elem": "lit", "range": 620},
	"ice_shot": {"name": "Ice Shot", "icon": "glacial", "kind": "proj",
		"dmg": 1.4, "cost": 9, "cd": 1.6, "elem": "ice", "range": 600},
	"poisonburst_arrow": {"name": "Poisonburst Arrow", "icon": "poison_arrow", "kind": "proj",
		"dmg": 1.2, "cost": 11, "cd": 2.2, "elem": "chaos", "range": 580},
	"tornado_shot": {"name": "Tornado Shot", "icon": "twister", "kind": "proj",
		"dmg": 1.1, "cost": 14, "cd": 3.0, "elem": "phys", "range": 640, "count": 3},
	"puncture": {"name": "Puncture", "icon": "puncture", "kind": "proj",
		"dmg": 1.5, "cost": 9, "cd": 1.7, "elem": "phys", "range": 560},
	"twister": {"name": "Twister", "icon": "twister", "kind": "proj",
		"dmg": 1.3, "cost": 10, "cd": 2.0, "elem": "phys", "range": 540, "count": 2},
	"explosive_spear": {"name": "Explosive Spear", "icon": "explosive_spear", "kind": "proj",
		"dmg": 1.9, "cost": 13, "cd": 3.2, "elem": "fire", "range": 560},
	"storm_lance": {"name": "Storm Lance", "icon": "lightning_arrow", "kind": "proj",
		"dmg": 1.6, "cost": 12, "cd": 2.4, "elem": "lit", "range": 600},
	"spark": {"name": "Spark", "icon": "spark", "kind": "proj",
		"dmg": 1.0, "cost": 7, "cd": 0.8, "elem": "lit", "range": 520, "count": 2},
	"ice_nova": {"name": "Ice Nova", "icon": "ice_nova", "kind": "nova",
		"dmg": 1.8, "cost": 15, "cd": 4.0, "elem": "ice", "range": 190},
	"flame_wall": {"name": "Flame Wall", "icon": "firewall", "kind": "zone",
		"dmg": 1.3, "cost": 14, "cd": 5.0, "elem": "fire", "range": 240},
	"fireball": {"name": "Fireball", "icon": "volcano", "kind": "proj",
		"dmg": 2.4, "cost": 18, "cd": 3.4, "elem": "fire", "range": 640, "explode": 90},
	"crossbow_shot": {"name": "Crossbow Shot", "icon": "basic", "kind": "proj",
		"dmg": 1.5, "cost": 8, "cd": 1.4, "elem": "phys", "range": 620},
	"explosive_grenade": {"name": "Explosive Grenade", "icon": "grenade", "kind": "proj",
		"dmg": 2.3, "cost": 15, "cd": 4.0, "elem": "fire", "range": 480, "explode": 130},
	"flash_grenade": {"name": "Flash Grenade", "icon": "flash", "kind": "nova",
		"dmg": 0.8, "cost": 12, "cd": 5.5, "elem": "phys", "range": 220},
	"gas_grenade": {"name": "Gas Grenade", "icon": "gas", "kind": "zone",
		"dmg": 1.4, "cost": 14, "cd": 6.0, "elem": "chaos", "range": 230},
	"falling_thunder": {"name": "Falling Thunder", "icon": "falling_thunder", "kind": "slam",
		"dmg": 1.9, "cost": 12, "cd": 2.8, "elem": "lit", "range": 160},
	"glacial_cascade": {"name": "Glacial Cascade", "icon": "glacial", "kind": "slam",
		"dmg": 1.7, "cost": 14, "cd": 3.2, "elem": "ice", "range": 210},
	"killing_palm": {"name": "Killing Palm", "icon": "engage", "kind": "melee",
		"dmg": 2.2, "cost": 9, "cd": 2.0, "elem": "phys", "range": 100},
	"tempest_flurry": {"name": "Tempest Flurry", "icon": "tempest_bell", "kind": "melee",
		"dmg": 1.2, "cost": 8, "cd": 1.1, "elem": "lit", "range": 95},
	"maul": {"name": "Maul", "icon": "furious_slam", "kind": "melee",
		"dmg": 1.9, "cost": 10, "cd": 2.2, "elem": "phys", "range": 110},
	"volcano": {"name": "Volcano", "icon": "volcano", "kind": "slam",
		"dmg": 2.5, "cost": 18, "cd": 5.5, "elem": "fire", "range": 220},
	"thunderstorm": {"name": "Thunderstorm", "icon": "spark", "kind": "zone",
		"dmg": 1.6, "cost": 16, "cd": 6.0, "elem": "lit", "range": 260},
	"entangle": {"name": "Entangle", "icon": "entangle", "kind": "proj",
		"dmg": 1.1, "cost": 11, "cd": 3.0, "elem": "phys", "range": 520},
	"contagion": {"name": "Contagion", "icon": "contagion", "kind": "zone",
		"dmg": 1.5, "cost": 13, "cd": 3.5, "elem": "chaos", "range": 210},
	"unearth": {"name": "Unearth", "icon": "unearth", "kind": "slam",
		"dmg": 1.6, "cost": 12, "cd": 2.6, "elem": "phys", "range": 180},
	"skeletal_warriors": {"name": "Skeletal Warriors", "icon": "skeleton", "kind": "summon",
		"dmg": 0.9, "cost": 20, "cd": 8.0, "elem": "phys", "range": 0},
	"soul_extraction": {"name": "Soul Extraction", "icon": "ethereal", "kind": "nova",
		"dmg": 1.7, "cost": 15, "cd": 4.5, "elem": "chaos", "range": 170},
	"bloodied_blade": {"name": "Bloodied Blade", "icon": "bloodied_blade", "kind": "melee",
		"dmg": 1.8, "cost": 9, "cd": 1.8, "elem": "phys", "range": 115},
	"charged_slash": {"name": "Charged Slash", "icon": "charged_slash", "kind": "melee",
		"dmg": 2.4, "cost": 13, "cd": 3.0, "elem": "phys", "range": 130},
	"engage": {"name": "Engage", "icon": "engage", "kind": "dash",
		"dmg": 1.3, "cost": 10, "cd": 3.5, "elem": "phys", "range": 240},
	"cyclone": {"name": "Cyclone", "icon": "furious_slam", "kind": "nova",
		"dmg": 1.4, "cost": 14, "cd": 3.8, "elem": "phys", "range": 150},
	"ethereal_knives": {"name": "Ethereal Knives", "icon": "ethereal", "kind": "proj",
		"dmg": 1.3, "cost": 10, "cd": 1.6, "elem": "phys", "range": 560, "count": 3},
	"freezing_trap": {"name": "Freezing Trap", "icon": "freezing_trap", "kind": "nova",
		"dmg": 1.6, "cost": 14, "cd": 4.5, "elem": "ice", "range": 200},
	"viper_strike": {"name": "Viper Strike", "icon": "viper", "kind": "melee",
		"dmg": 1.5, "cost": 9, "cd": 1.5, "elem": "chaos", "range": 95},
	"blade_vortex": {"name": "Blade Vortex", "icon": "ethereal", "kind": "nova",
		"dmg": 1.2, "cost": 12, "cd": 2.8, "elem": "phys", "range": 140},
}

# Attack kind per weapon: basic attack definition.
const BASIC := {
	"melee": {"kind": "melee", "dmg": 1.0, "cd": 0.85, "elem": "phys", "range": 105, "cost": 0},
	"sword": {"kind": "melee", "dmg": 1.0, "cd": 0.8, "elem": "phys", "range": 105, "cost": 0},
	"dagger": {"kind": "melee", "dmg": 0.8, "cd": 0.6, "elem": "phys", "range": 95, "cost": 0},
	"quarterstaff": {"kind": "melee", "dmg": 1.1, "cd": 0.95, "elem": "phys", "range": 115, "cost": 0},
	"spear": {"kind": "melee", "dmg": 1.0, "cd": 0.85, "elem": "phys", "range": 125, "cost": 0},
	"talisman": {"kind": "proj", "dmg": 0.9, "cd": 0.9, "elem": "phys", "range": 520, "cost": 0},
	"staff": {"kind": "proj", "dmg": 0.9, "cd": 0.9, "elem": "lit", "range": 540, "cost": 0},
	"wand": {"kind": "proj", "dmg": 0.8, "cd": 0.75, "elem": "chaos", "range": 520, "cost": 0},
	"bow": {"kind": "proj", "dmg": 1.0, "cd": 0.8, "elem": "phys", "range": 620, "cost": 0},
	"crossbow": {"kind": "proj", "dmg": 1.05, "cd": 0.85, "elem": "phys", "range": 620, "cost": 0},
}

const MONSTERS := {
	"rotting_dead": {"name": "Rotting Dead", "hp": 46, "dmg": 7, "speed": 62,
		"xp": 14, "reach": 78, "atk_cd": 1.3, "aggro": 340, "ranged": false},
	"bone_archer": {"name": "Bone Archer", "hp": 34, "dmg": 9, "speed": 55,
		"xp": 18, "reach": 430, "atk_cd": 1.7, "aggro": 460, "ranged": true},
	"flesh_hound": {"name": "Flesh Hound", "hp": 58, "dmg": 9, "speed": 105,
		"xp": 22, "reach": 74, "atk_cd": 0.9, "aggro": 420, "ranged": false},
	"void_reaver": {"name": "Void Reaver", "hp": 70, "dmg": 12, "speed": 82,
		"xp": 30, "reach": 88, "atk_cd": 1.15, "aggro": 400, "ranged": false},
	"corpse_brute": {"name": "Corpse Brute", "hp": 150, "dmg": 17, "speed": 48,
		"xp": 55, "reach": 105, "atk_cd": 1.8, "aggro": 360, "ranged": false},
	"grave_tyrant": {"name": "Grave Tyrant", "hp": 620, "dmg": 22, "speed": 58,
		"xp": 320, "reach": 130, "atk_cd": 1.5, "aggro": 9999, "ranged": false, "boss": true},
}

# ---------------------------------------------------------------- keystones
# mods are applied by GameState.recalc(). flags: blood_magic, ci, mom,
# avatar_fire, iron_reflexes, unwavering, resolute, eternal_youth, vaal_pact,
# hollow_palm, eldritch_battery.
const KEYSTONES := {
	"Blood Magic": {"area": "warrior",
		"desc": "Removes Mana. Skill costs are subtracted from Life instead.",
		"flags": ["blood_magic"], "mods": {}},
	"Resolute Technique": {"area": "warrior",
		"desc": "Never deal Critical Hits. Cannot be Blocked or Evaded.",
		"flags": ["resolute"], "mods": {"accuracy": 9999}},
	"Avatar of Fire": {"area": "warrior",
		"desc": "75% of Physical, Cold and Lightning Damage converted to Fire Damage.",
		"flags": ["avatar_fire"], "mods": {"fire_pct": 25}},
	"Giant's Blood": {"area": "warrior",
		"desc": "You can Triple Wield. Strength requirements of Weapons are tripled.",
		"flags": [], "mods": {"life_pct": 10, "melee_pct": 15}},
	"Bulwark": {"area": "warrior",
		"desc": "Dodge Roll cannot avoid Damage. Take 30% less Damage while rolling.",
		"flags": [], "mods": {"armor_pct": 25}},
	"Unwavering Stance": {"area": "warrior",
		"desc": "Cannot be Light Stunned. Sprinting hits cause 35% Heavy Stun buildup.",
		"flags": ["unwavering"], "mods": {"life": 40}},
	"Eldritch Battery": {"area": "witch",
		"desc": "Energy Shield is converted to Mana. Mana Costs are doubled.",
		"flags": ["eldritch_battery"], "mods": {"mana": 60}},
	"Whispers of Doom": {"area": "witch",
		"desc": "You can apply an additional Curse.",
		"flags": [], "mods": {"spell_pct": 20}},
	"Blackflame Covenant": {"area": "witch",
		"desc": "Ignites you inflict deal Chaos Damage instead of Fire Damage.",
		"flags": [], "mods": {"chaos_pct": 30}},
	"Necromantic Talisman": {"area": "witch",
		"desc": "Minions deal 30% increased Damage, 20% increased maximum Life.",
		"flags": [], "mods": {"minion_pct": 30}},
	"Elemental Equilibrium": {"area": "witch",
		"desc": "Hits with Elemental Damage apply adjacent Resistance changes.",
		"flags": [], "mods": {"elem_pct": 20}},
	"Indomitable Will": {"area": "witch",
		"desc": "% of maximum Energy Shield added to Stun Threshold adds Mana instead.",
		"flags": [], "mods": {"mana": 50, "life": 30}},
	"Withering Disintegration": {"area": "witch",
		"desc": "Withered increases Chaos Hit Damage taken, but no Damage over Time.",
		"flags": [], "mods": {"chaos_pct": 35, "spell_pct": 10}},
	"Ritual Cadence": {"area": "witch",
		"desc": "Repeated casts of the same Spell in sequence deal increasing Damage.",
		"flags": [], "mods": {"cast_speed_pct": 12}},
	"Chaos Inoculation": {"area": "shadow",
		"desc": "Maximum Life becomes 1. Immune to Chaos Damage, Poison and Bleeding.",
		"flags": ["ci"], "mods": {"es": 250}},
	"Hollow Palm Technique": {"area": "shadow",
		"desc": "Grants Quarterstaff Skills. Cannot equip Body Armour or Gloves.",
		"flags": ["hollow_palm"], "mods": {"attack_speed_pct": 25}},
	"Resonance": {"area": "shadow",
		"desc": "Gain Frenzy, Power and Endurance Charges on kill; duration halved.",
		"flags": [], "mods": {"crit_chance": 8}},
	"Embrace the Night": {"area": "shadow",
		"desc": "You have no Spirit. Damage is reserved from Nightguard before Life.",
		"flags": [], "mods": {"life": 50, "evasion_pct": 20}},
	"Eternal Youth": {"area": "shadow",
		"desc": "Life recharges instead of Energy Shield. Flasks drain faster.",
		"flags": ["eternal_youth"], "mods": {"regen_pct": 2.0}},
	"Oasis": {"area": "ranger",
		"desc": "You and your Companions regenerate Life while moving.",
		"flags": [], "mods": {"life_pct": 8}},
	"Trusted Kinship": {"area": "ranger",
		"desc": "Companions deal 40% increased Damage and take 30% less Damage.",
		"flags": [], "mods": {"minion_pct": 25}},
	"Arcane Archery": {"area": "ranger",
		"desc": "Equip a Wand while wielding a Bow, with 50% reduced Wand bonuses.",
		"flags": [], "mods": {"proj_pct": 25}},
	"Heartstopper": {"area": "ranger",
		"desc": "Critical Hits against you randomise between 50% and 150% Damage.",
		"flags": [], "mods": {"life_pct": 10, "crit_multi": 20}},
	"Vaal Pact": {"area": "duelist",
		"desc": "Life Leech is instant. You cannot regenerate Life.",
		"flags": ["vaal_pact"], "mods": {"leech": 8}},
	"Iron Reflexes": {"area": "duelist",
		"desc": "Evasion Rating is converted to Armour. You have no Evasion Rating.",
		"flags": ["iron_reflexes"], "mods": {}},
	"Glancing Blows": {"area": "duelist",
		"desc": "Block applies to Hits at 50% value. Chance to Block is doubled.",
		"flags": [], "mods": {"block": 25}},
	"Trarthan Ingenuity": {"area": "duelist",
		"desc": "Use Grenade skills with any Main Hand Martial Weapon.",
		"flags": [], "mods": {"damage_pct": 15}},
	"Emergency Aid": {"area": "duelist",
		"desc": "Your Companions use your Life Flasks at Low Life.",
		"flags": [], "mods": {"life_pct": 8}},
	"Mind Over Matter": {"area": "druid",
		"desc": "Damage is taken from Mana before Life.",
		"flags": ["mom"], "mods": {"mana_pct": 20}},
	"Conduit": {"area": "druid",
		"desc": "Share Endurance, Frenzy and Power Charges with nearby Allies.",
		"flags": [], "mods": {"damage_pct": 12}},
	"Zealot's Oath": {"area": "druid",
		"desc": "Life Regeneration applies to Energy Shield instead of Life.",
		"flags": [], "mods": {"es": 120}},
	"Ancestral Bond": {"area": "druid",
		"desc": "Totems cannot deal Damage, but you can summon an additional Totem.",
		"flags": [], "mods": {"totem_pct": 40}},
	"Wildsurge Incantation": {"area": "druid",
		"desc": "Spell Damage is doubled while you have an active Spirit Boost.",
		"flags": [], "mods": {"spell_pct": 25}},
	"Pain Attunement": {"area": "druid",
		"desc": "Gain 20% more Damage for 8s when hit while on Low Life.",
		"flags": [], "mods": {"damage_pct": 18}},
	"Scarred Faith": {"area": "druid",
		"desc": "You take 10% increased Damage, but deal 30% increased Damage.",
		"flags": [], "mods": {"damage_pct": 30, "taken_pct": 10}},
	"Lord of the Wilds": {"area": "druid",
		"desc": "Your Shapeshifting Forms inherit your Armour and Evasion.",
		"flags": [], "mods": {"armor_pct": 20, "evasion_pct": 20}},
	"Primal Hunger": {"area": "druid",
		"desc": "Eat your Flasks to gain their effect permanently for the floor.",
		"flags": [], "mods": {"flask_effect": 40}},
	"Crimson Assault": {"area": "shared",
		"desc": "Bleeding you inflict deals Damage faster, but no Poison.",
		"flags": [], "mods": {"bleed_pct": 35}},
}

const SECTORS := [
	{"id": "witch", "angle": -90.0, "classes": ["witch", "sorceress"], "theme": "int",
		"keystones": ["Eldritch Battery", "Whispers of Doom", "Blackflame Covenant",
			"Necromantic Talisman", "Elemental Equilibrium", "Indomitable Will",
			"Withering Disintegration", "Ritual Cadence"]},
	{"id": "shadow", "angle": -30.0, "classes": ["shadow", "monk"], "theme": "dexint",
		"keystones": ["Chaos Inoculation", "Hollow Palm Technique", "Resonance",
			"Embrace the Night", "Eternal Youth"]},
	{"id": "ranger", "angle": 30.0, "classes": ["ranger", "huntress"], "theme": "dex",
		"keystones": ["Oasis", "Trusted Kinship", "Arcane Archery", "Heartstopper"]},
	{"id": "duelist", "angle": 90.0, "classes": ["duelist", "mercenary"], "theme": "strdex",
		"keystones": ["Vaal Pact", "Iron Reflexes", "Glancing Blows",
			"Trarthan Ingenuity", "Emergency Aid"]},
	{"id": "warrior", "angle": 150.0, "classes": ["warrior"], "theme": "str",
		"keystones": ["Blood Magic", "Resolute Technique", "Avatar of Fire",
			"Giant's Blood", "Bulwark", "Unwavering Stance"]},
	{"id": "druid", "angle": 210.0, "classes": ["druid"], "theme": "strint",
		"keystones": ["Ancestral Bond", "Wildsurge Incantation", "Pain Attunement",
			"Scarred Faith", "Zealot's Oath", "Lord of the Wilds", "Primal Hunger"]},
]

const NOTABLE_POOLS := {
	"warrior": [
		["Brutal", "16% increased Melee Damage, 10% increased Stun Buildup, +10 Strength"],
		["Relentless", "15% increased Armour, Regenerate 0.5% of maximum Life per second, +10 Strength"],
		["Sturdy Metal", "80% increased Armour from Equipped Body Armour"],
		["Smash", "20% increased Melee Damage, 40% increased Damage against Heavy Stunned enemies"],
		["Devastation", "12% increased Area of Effect for Attacks, 15% increased Attack Area Damage"],
		["Singular Purpose", "Skills deal 20% increased Damage but are 10% slower"],
		["Crushing Verdict", "Hits Heavy Stun enemies for 25% increased Damage"],
		["Beef", "+30 Strength"],
		["Unyielding", "15% increased Stun Buildup, 10% increased Armour"],
		["Burning Strikes", "Gain 12% of Physical Damage as Extra Fire Damage"],
		["Admonisher", "Warcries have 30% increased Effect"],
		["Roaring Cries", "Warcries cost no Mana, 20% increased Warcry Cooldown Recovery"],
	],
	"witch": [
		["Bringer of Flame", "All Damage from you and Allies contributes to Flammability and Ignite Magnitudes"],
		["Bringer of Order", "20% increased Damage Minions deal, 20% increased Damage"],
		["Deadly Swarm", "Minions deal 15% increased Damage, Minions have 20% increased Critical Hit Chance"],
		["Building Toxins", "25% reduced Poison Duration, targets can be affected by +1 of your Poisons"],
		["Grasp of the Void", "Grants Skill: Void Illusion"],
		["Goring", "3% increased maximum Life, 20% increased amount of Life Leeched"],
		["Mystic Avalanche", "Final Echo of Cascadable Spells also Cascades to either side"],
		["Replenishing Horde", "25% Chance to revive a random Permanent Minion on Command Skill use"],
		["Magnum Opus", "Charms applied to you have 100% increased Effect per empty Charm slot"],
		["Prospero's Due", "20% chance to gain a Power Charge when your Shades die"],
	],
	"shadow": [
		["Gore Spike", "1% increased Critical Damage Bonus per 50 current Life"],
		["Briny Carapace", "100% increased Stun Threshold for each time you've been Stunned Recently"],
		["Brute Strength", "10% reduced maximum Mana, 1% increased Damage per 15 Strength"],
		["Bullseye", "Apply 10 Critical Weakness to Enemies when Consuming a Mark"],
		["Relentless Vindicator", "10% increased Damage, 10% increased Critical Hit Chance, +5 Str and Int"],
		["Breaking Point", "30% increased Magnitude of Non-Damaging Ailments you inflict"],
		["Thaumaturgic Generator", "Grants Thaumaturgical Dynamism"],
		["Unfettered", "Unaffected by Bleeding, 10% increased Movement Speed while Sprinting"],
	],
	"ranger": [
		["Stand and Deliver", "Projectiles deal 25% increased Damage against Enemies within 2m"],
		["Pierce the Heart", "Arrows Pierce an additional Target"],
		["Rapid Strike", "8% increased Melee Attack Speed, +30 Accuracy Rating"],
		["Aggravation", "10% chance to Aggravate Bleeding on targets you Hit with Attacks"],
		["Internal Bleeding", "Empowered Attacks deal 30% increased Damage"],
		["Bullseye", "Apply 10 Critical Weakness to Enemies when Consuming a Mark"],
		["Desert's Scorn", "Enemies on Chilled Ground take 25% increased Fire Damage"],
		["Grace of the Ancestors", "10% increased Attack Speed, every Rage grants 1% Evasion"],
	],
	"duelist": [
		["Paragon", "+5% to Quality of all Skills, +5 to all Attributes"],
		["Bastion of Light", "Blind enemies 3 metres in front of you while Blocking"],
		["Storm's Rebuke", "Fully Broken Armour you inflict increases Cold and Lightning Damage Taken"],
		["Polished Iron", "20% increased Armour, 10% increased Armour Break"],
		["Momentum", "10% increased Movement Speed, 15% increased Damage while moving"],
		["Light on your Feet", "12% increased Movement Speed, 10% reduced Skill Effect Duration"],
		["Blade Catcher", "Parried attacks restore 2% of maximum Life"],
		["Escalation", "15% increased Attack Speed at close range"],
	],
	"druid": [
		["Echoing Thunder", "30% increased Elemental Damage if you've Shocked an Enemy Recently"],
		["Ancient Aegis", "60% increased Armour from Equipped Body Armour"],
		["Dominion", "Archon Buffs have no recovery period after you lose one"],
		["Recoup Warden", "4% of Damage taken Recouped as Life, 10% increased Recoup rate"],
		["Storm Chaser", "15% increased Lightning Damage, 8% increased Cast Speed"],
		["Wild Shape", "10% increased Shapeshift effect, 15% increased Life while Transformed"],
		["Totemic Binding", "Totems deal 20% increased Damage, +1 Totem limit"],
		["Verdant Path", "Plants you grow deal 25% increased Damage"],
	],
	"shared": [
		["Roaring Cries", "Warcries cost no Mana, 20% increased Cooldown Recovery"],
		["Cacophony", "Warcries echo, repeating 50% of their effect"],
		["Vocal Empowerment", "Warcries grant 10% increased Damage per active Warcry"],
	],
}

const SMALL_POOL := {
	"str": [
		["10% increased Melee Damage", {"melee_pct": 10}],
		["15% increased Armour", {"armor_pct": 15}],
		["20 maximum Life", {"life": 20}],
		["10% increased Stun Buildup", {"stun_pct": 10}],
		["8% increased Attack Speed", {"attack_speed_pct": 8}],
		["10% increased Fire Damage", {"fire_pct": 10}],
		["12% increased Area of Effect", {"aoe_pct": 12}],
		["6% increased Movement Speed", {"ms_pct": 6}],
	],
	"dex": [
		["12% increased Evasion Rating", {"evasion_pct": 12}],
		["10% increased Projectile Damage", {"proj_pct": 10}],
		["8% increased Attack Speed", {"attack_speed_pct": 8}],
		["20 maximum Life", {"life": 20}],
		["10% increased Accuracy Rating", {"accuracy": 60}],
		["6% increased Movement Speed", {"ms_pct": 6}],
		["10% increased Lightning Damage", {"lit_pct": 10}],
		["12% increased Trap Damage", {"trap_pct": 12}],
	],
	"int": [
		["10% increased Spell Damage", {"spell_pct": 10}],
		["15 maximum Mana", {"mana": 15}],
		["10% increased Cast Speed", {"cast_speed_pct": 10}],
		["20 maximum Life", {"life": 20}],
		["10% increased Cold Damage", {"ice_pct": 10}],
		["12% increased Area of Effect", {"aoe_pct": 12}],
		["8% increased Chaos Damage", {"chaos_pct": 8}],
		["15% increased Energy Shield", {"es_pct": 15}],
	],
	"strdex": [
		["10% increased Melee Damage", {"melee_pct": 10}],
		["12% increased Evasion Rating", {"evasion_pct": 12}],
		["15% increased Armour", {"armor_pct": 15}],
		["20 maximum Life", {"life": 20}],
		["8% increased Attack Speed", {"attack_speed_pct": 8}],
		["10% increased Projectile Damage", {"proj_pct": 10}],
		["6% increased Movement Speed", {"ms_pct": 6}],
	],
	"dexint": [
		["10% increased Spell Damage", {"spell_pct": 10}],
		["12% increased Evasion Rating", {"evasion_pct": 12}],
		["15 maximum Mana", {"mana": 15}],
		["20 maximum Life", {"life": 20}],
		["8% increased Cast Speed", {"cast_speed_pct": 8}],
		["10% increased Chaos Damage", {"chaos_pct": 10}],
	],
	"strint": [
		["10% increased Melee Damage", {"melee_pct": 10}],
		["15% increased Armour", {"armor_pct": 15}],
		["15 maximum Mana", {"mana": 15}],
		["20 maximum Life", {"life": 20}],
		["10% increased Spell Damage", {"spell_pct": 10}],
		["12% increased Area of Effect", {"aoe_pct": 12}],
	],
}

const ATTR_BY_THEME := {
	"str": "str", "dex": "dex", "int": "int",
	"strdex": "str", "dexint": "dex", "strint": "str",
}

# Tree state filled by _gen_tree().
var tree: Array = []
var tree_links: Array = []
var tree_index: Dictionary = {}   # id -> node
var start_nodes: Dictionary = {}  # class id -> node id


func _ready() -> void:
	_gen_tree()


func skill_icon_path(icon: String) -> String:
	return "res://assets/sprites/ui/icon_%s.png" % icon


func sprite_path(entity: String) -> String:
	return "res://assets/sprites/entities/%s.png" % entity


func portrait_path(cls: String) -> String:
	return "res://assets/sprites/ui/portrait_%s.png" % cls


# ---------------------------------------------------------------- tree gen
func _gen_tree() -> void:
	tree.clear()
	tree_links.clear()
	tree_index.clear()
	start_nodes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211  # PoE2 1.0 launch date

	var inner := 250.0
	var outer := 950.0

	# Start nodes on the inner ring.
	for sector in SECTORS:
		var a := deg_to_rad(sector["angle"])
		var id := _add_node("start", polar(inner, a), {
			"name": "Start", "theme": sector["theme"],
			"classes": sector["classes"], "mods": {}, "desc": "",
		})
		for cls in sector["classes"]:
			start_nodes[cls] = id

	# Ring roads between adjacent starts (attribute travel).
	for i in SECTORS.size():
		var a0 = deg_to_rad(SECTORS[i]["angle"])
		var a1 = deg_to_rad(SECTORS[(i + 1) % SECTORS.size()]["angle"])
		if a1 < a0:
			a1 += TAU
		var from_id: int = start_nodes[SECTORS[i]["classes"][0]]
		var theme: String = SECTORS[i]["theme"]
		for k in range(1, 5):
			var t := k / 5.0
			var aa := lerpf(a0, a1, t)
			var attr: String = ATTR_BY_THEME[theme]
			var n_id := _add_node("attr", polar(inner, aa), {
				"name": "+5 %s" % attr.capitalize(), "theme": theme,
				"mods": {attr: 5}, "desc": "+5 to %s" % attr.capitalize(),
			})
			_tree_link(from_id, n_id)
			from_id = n_id
		_tree_link(from_id, start_nodes[SECTORS[(i + 1) % SECTORS.size()]["classes"][0]])

	# Radial highways + clusters per sector.
	for sector in SECTORS:
		var base := deg_to_rad(sector["angle"])
		var theme: String = sector["theme"]
		var ks_names: Array = sector["keystones"].duplicate()
		var notable_pool: Array = (NOTABLE_POOLS[sector["id"]] as Array).duplicate(true)
		var paths := 5
		for p in paths:
			var spread := deg_to_rad(-24.0 + 48.0 * p / float(paths - 1))
			var pa := base + spread
			var n_nodes := 7 + rng.randi_range(0, 3)
			var prev: int = start_nodes[sector["classes"][0]]
			var last_k := -1
			for k in range(1, n_nodes + 1):
				var t := k / float(n_nodes)
				var r := lerpf(inner + 40.0, outer, t)
				var ja := pa + deg_to_rad(rng.randf_range(-2.0, 2.0))
				var kind := "small"
				var theme_key := theme
				var mods: Dictionary = {}
				var name := ""
				var desc := ""
				var pool: Array = SMALL_POOL[theme_key if SMALL_POOL.has(theme_key) else "str"]
				if k <= 2:
					kind = "attr"
					var attr: String = ATTR_BY_THEME[theme]
					name = "+5 %s" % attr.capitalize()
					desc = "+5 to %s" % attr.capitalize()
					mods = {attr: 5}
				else:
					var pick: Array = pool[rng.randi_range(0, pool.size() - 1)]
					name = pick[0]
					mods = pick[1]
					desc = pick[0]
				var id := _add_node(kind, polar(r, ja), {
					"name": name, "theme": theme, "mods": mods, "desc": desc,
				})
				_tree_link(prev, id)
				prev = id
				last_k = k

				# Side cluster: 2-3 smalls ending in a notable or jewel.
				if k >= 3 and k <= n_nodes - 1 and rng.randf() < 0.55:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var ca := ja + side * deg_to_rad(9.0 + rng.randf() * 5.0)
					var cr := r + rng.randf_range(30.0, 60.0)
					var c_prev := id
					var branch_len := 2 + rng.randi_range(0, 1)
					for c in branch_len:
						var bpick: Array = pool[rng.randi_range(0, pool.size() - 1)]
						var cid := _add_node("small", polar(cr + c * 46.0, ca + side * deg_to_rad(c * 2.5)), {
							"name": bpick[0], "theme": theme, "mods": bpick[1], "desc": bpick[0],
						})
						_tree_link(c_prev, cid)
						c_prev = cid
					if notable_pool.size() > 0 and rng.randf() < 0.8:
						var npick: Array = notable_pool.pop_at(rng.randi_range(0, notable_pool.size() - 1))
						var nid := _add_node("notable", polar(cr + branch_len * 46.0 + 50.0, ca + side * deg_to_rad(branch_len * 2.5)), {
							"name": npick[0], "theme": theme,
							"mods": _notable_mods(npick[0]), "desc": npick[1],
						})
						_tree_link(c_prev, nid)
						if rng.randf() < 0.35:
							var jid := _add_node("jewel", polar(cr + branch_len * 46.0 + 110.0, ca + side * deg_to_rad(branch_len * 3.5)), {
								"name": "Jewel Socket", "theme": theme, "mods": {}, "desc": "Socket a Jewel.",
							})
							_tree_link(nid, jid)
					elif rng.randf() < 0.5:
						var jid := _add_node("jewel", polar(cr + branch_len * 46.0 + 50.0, ca + side * deg_to_rad(branch_len * 2.5)), {
							"name": "Jewel Socket", "theme": theme, "mods": {}, "desc": "Socket a Jewel.",
						})
						_tree_link(c_prev, jid)

			# Highway terminus: keystone or notable.
			if ks_names.size() > 0:
				var kname: String = ks_names.pop_front()
				var ks: Dictionary = KEYSTONES[kname]
				var kid := _add_node("keystone", polar(outer + 70.0, pa), {
					"name": kname, "theme": theme,
					"mods": ks["mods"], "desc": ks["desc"], "flags": ks["flags"],
				})
				_tree_link(prev, kid)
			elif notable_pool.size() > 0:
				var npick: Array = notable_pool.pop_at(rng.randi_range(0, notable_pool.size() - 1))
				var nid := _add_node("notable", polar(outer + 60.0, pa), {
					"name": npick[0], "theme": theme,
					"mods": _notable_mods(npick[0]), "desc": npick[1],
				})
				_tree_link(prev, nid)

		# Leftover keystones beyond highway count get their own outer branches.
		while ks_names.size() > 0:
			var kname2: String = ks_names.pop_front()
			var ks2: Dictionary = KEYSTONES[kname2]
			var la := base + deg_to_rad(rng.randf_range(-32.0, 32.0))
			var lid := _add_node("keystone", polar(outer + 70.0, la), {
				"name": kname2, "theme": theme,
				"mods": ks2["mods"], "desc": ks2["desc"], "flags": ks2["flags"],
			})
			# Link to the nearest same-theme node.
			var nearest := -1
			var best := 1e18
			for n in tree:
				if n["id"] == lid or n["theme"] != theme:
					continue
				var d: float = (n["pos"] - tree[lid]["pos"]).length_squared()
				if d < best:
					best = d
					nearest = n["id"]
			if nearest >= 0:
				_tree_link(nearest, lid)

	# Remaining keystones that didn't fit a highway (extra pool) go on arcs.
	# Shared keystones between sectors (Druid/Witch boundary and Ranger/Duelist).
	var shared_ks := [
		["Mind Over Matter", -60.0], ["Conduit", -118.0], ["Crimson Assault", 60.0],
	]
	for entry in shared_ks:
		var kname: String = entry[0]
		if not KEYSTONES.has(kname):
			continue
		var ks: Dictionary = KEYSTONES[kname]
		var aa := deg_to_rad(entry[1])
		var kid := _add_node("keystone", polar(outer + 70.0, aa), {
			"name": kname, "theme": "shared",
			"mods": ks["mods"], "desc": ks["desc"], "flags": ks["flags"],
		})
		# Link to nearest existing node.
		var nearest := -1
		var best := 1e18
		for n in tree:
			if n["id"] == kid:
				continue
			var d: float = (n["pos"] - tree[kid]["pos"]).length_squared()
			if d < best:
				best = d
				nearest = n["id"]
		if nearest >= 0:
			_tree_link(nearest, kid)

	# Cross-links between neighbouring highways for mesh feel.
	for sector in SECTORS:
		var sector_nodes: Array = []
		for n in tree:
			if n["theme"] == sector["theme"] and n["kind"] != "start":
				sector_nodes.append(n)
		for n in sector_nodes:
			if rng.randf() > 0.12:
				continue
			var nearest := -1
			var best := 1e18
			for m in sector_nodes:
				if m["id"] == n["id"]:
					continue
				var d: float = (m["pos"] - n["pos"]).length_squared()
				if d < best and d > 1.0:
					best = d
					nearest = m["id"]
			if nearest >= 0 and best < 150.0 * 150.0:
				_tree_link(n["id"], nearest)


func _notable_mods(nname: String) -> Dictionary:
	# Map known notables to gameplay mods; generic fallback.
	var table := {
		"Brutal": {"melee_pct": 16, "str": 10},
		"Relentless": {"armor_pct": 15, "regen_pct": 0.5, "str": 10},
		"Sturdy Metal": {"armor_pct": 40},
		"Smash": {"melee_pct": 20},
		"Devastation": {"aoe_pct": 12, "melee_pct": 8},
		"Beef": {"str": 30},
		"Unyielding": {"armor_pct": 15, "stun_pct": 10},
		"Burning Strikes": {"fire_pct": 12},
		"Goring": {"life_pct": 3, "leech": 4},
		"Gore Spike": {"crit_multi": 25},
		"Stand and Deliver": {"proj_pct": 25},
		"Pierce the Heart": {"proj_pct": 15},
		"Rapid Strike": {"attack_speed_pct": 8},
		"Paragon": {"all_attrs": 5},
		"Echoing Thunder": {"elem_pct": 30},
		"Ancient Aegis": {"armor_pct": 30},
		"Deadly Swarm": {"minion_pct": 15},
		"Bringer of Order": {"minion_pct": 20, "damage_pct": 10},
		"Relentless Vindicator": {"damage_pct": 10, "crit_chance": 10},
		"Breaking Point": {"ailment_pct": 30},
		"Brute Strength": {"damage_pct": 15, "mana": -20},
		"Momentum": {"ms_pct": 10, "damage_pct": 10},
		"Light on your Feet": {"ms_pct": 12},
		"Polished Iron": {"armor_pct": 20},
	}
	if table.has(nname):
		return table[nname]
	return {"damage_pct": 12}


func polar(r: float, a: float) -> Vector2:
	return Vector2(cos(a) * r, sin(a) * r)


func _add_node(kind: String, pos: Vector2, data: Dictionary) -> int:
	var id := tree.size()
	var node := {
		"id": id, "kind": kind, "pos": pos,
		"name": data.get("name", ""), "desc": data.get("desc", ""),
		"mods": data.get("mods", {}), "flags": data.get("flags", []),
		"theme": data.get("theme", ""), "classes": data.get("classes", []),
		"links": [],
	}
	tree.append(node)
	tree_index[id] = node
	return id


func _tree_link(a: int, b: int) -> void:
	if a == b:
		return
	var key := [min(a, b), max(a, b)]
	for l in tree_links:
		if l[0] == key[0] and l[1] == key[1]:
			return
	tree_links.append(key)
	tree_index[a]["links"].append(b)
	tree_index[b]["links"].append(a)
