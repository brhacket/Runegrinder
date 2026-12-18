# Runegrinder

A dark-fantasy action RPG for mobile, built with **Godot 4.8** — a Path of Exile 2
inspired survivor: 10 PoE2 classes, a PoE2-style shared-start passive tree with
keystones, visceral gore, and one-thumb twin-stick controls.

![status](https://img.shields.io/badge/engine-Godot%204.8-478cbf)

## Features

- **Pixel graphics, epic & serious tone** — hand-procedurally generated 64×64
  sprite sheets (silhouette → armor plates → highlights), dark palette
  (avg luminance ≈ 0.27), nearest-neighbour filtering, CRT vignette overlay.
- **Gore** — blood sprays, persistent ground splats, gib chunks (arm/leg/head)
  with physics, corpse dissolve.
- **Smooth animations** — 20-frame 4-direction sheets per actor
  (idle/walk/attack/cast/death), tweened VFX (slashes, explosions, novas,
  shockwaves), floating damage numbers with crit styling.
- **10 PoE2 classes** — Warrior, Ranger, Huntress, Sorceress, Mercenary,
  Monk, Druid, Witch, Duelist, Shadow, each with PoE2-accurate attribute
  spreads (Str/Dex/Int) and ascendancy lists (Titan, Deadeye, Stormweaver…).
- **PoE2-style passive tree** — ~1,000 nodes generated deterministically:
  6 shared class start points on an inner ring, attribute travel paths
  radiating into clusters, 38 keystones (Blood Magic, Chaos Inoculation,
  Mind Over Matter, Resolute Technique, …) whose effects actually recompute
  your stats via `GameState.recalc()`, jewel sockets, refundable leaves.
- **40 skills** across melee / projectile / nova / slam / zone / summon / dash,
  with element + weapon-tag scaling, crits, leech, and mana costs.
- **6 monsters** (rotting dead, bone archer, flesh hound, void reaver,
  corpse brute, grave tyrant) with chase/attack/projectile AI.
- **Mobile-first** — 1280×720 landscape, left virtual joystick + right
  4-skill cast bar + dodge button, touch→mouse emulation disabled (native
  touch), flask button with charges, XP bar, passive tree screen, toasts.
- **Persistence** — full save/load to `user://savegame.json`
  (character, passives, level/xp, floor, controls settings).

## Running

Open the project in **Godot 4.8** (any 4.x ≥ 4.3 should work):

```bash
godot --path .            # desktop play
godot --path . --headless # CI / smoke
```

Or press **F5** in the editor. First run imports assets automatically.

### Mobile export

`Project → Export…` → add Android/iOS preset (install export templates via
`Editor → Manage Export Templates`). The project is already configured for
mobile: `gl_compatibility` renderer, sensor landscape orientation,
`texture_filter = nearest`, touch input native (emulation off).

## Tests

```bash
godot --headless --path . res://tests/headless_test.tscn   # full integration
godot --headless --path . res://tests/visual_check.tscn    # asset/palette checks
godot --headless --path . res://tests/screens_smoke.tscn   # every screen boots
```

`headless_test` covers: data integrity (classes/skills/sprites/tree links),
passive allocation & refund, BFS path to a keystone + flag effect (Blood Magic,
Chaos Inoculation), character creation & stat computation, a 600-frame combat
simulation (mob AI, skills, kills, floor exit, flask), and save/load round-trip.

## Project layout

```
project.godot            # autoloads: DB, GameState, Sfx
assets/sprites/          # 142 PNGs: entities, tiles, effects, gore, UI
assets/audio/            # 18 WAVs: combat, spells, UI
fonts/                   # Cinzel (titles), EB Garamond (body)
src/autoload/db.gd       # all game data + passive tree generation
src/autoload/game_state.gd  # stats, passives, save/load
src/autoload/sfx.gd      # positional audio pool
src/screens/             # main_menu, char_create, game
src/game/                # world (dungeon gen), actor, player, mob, projectile, fx
src/ui/                  # hud (joystick/skillbar/xp), tree_view (passive tree)
tools/gen_sprites.py     # procedural pixel-art generator (Pillow)
tools/gen_audio.py       # procedural sound generator (numpy)
tests/                   # headless integration + visual + smoke tests
```

## Generate assets from scratch

```bash
python3 tools/gen_sprites.py   # rewrites all 142 PNGs
python3 tools/gen_audio.py     # rewrites all 18 WAVs
```
