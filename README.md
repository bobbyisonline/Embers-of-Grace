# Embers of Grace

A tactical turn-based RPG set during the Black Plague in 14th century England, built with Godot 4.

## Story

England, 1349. Six hundred years of Grace burned in a single flame at Hallowmere, until it broke. Its embers are falling across a country already dying of plague, and each gives whoever picks it up one kind of miracle, at a price. Elara, one of the women who kept the flame, means to carry them home before her own ember burns her out. Aldric, a knight who obeyed one terrible order too many, has a horse, a sword, and a wooden bird that won't go cold.

The full outline is in `docs/STORY.md`.

## Current Status

**Prototype Phase** - Basic combat system implemented

### Completed Features

- Grid-based tactical combat system (15x10)
- Unit movement with pathfinding (A* algorithm)
- Turn-based combat flow (player/enemy phases)
- Basic unit stats system (HP, Strength, Defense, Speed, Faith, Luck)
- Weapons with might, weight, critical chance and quality (no weapon triangle)
- Movement range calculation with terrain costs
- Attack range display and targeting
- State machine for combat actions
- Event bus for decoupled system communication
- Health bars and visual feedback
- Exchanges: defenders strike back, much faster units strike twice, terrain gives defense and avoid (rules: `scripts/combat/CombatMath.gd`)
- Attack forecast (damage, hit, crit, HP after) and enemy reach shown in red (hover an enemy, or Z for all)
- Close-up clash scenes: attacks cut to an angled close-up of the two fighters, drawn as jointed, animated figures (`scripts/art/BattleFigure.gd`), on a landscape painted from the ground they're fought on (`scripts/combat/ClashScene.gd`). Enter or a click speeds one up; turn them off under Settings > Battle scenes
- 3D clash scenes (trial, Chapter 1 only): a battle with `"clash_3d": true` in its JSON stages the close-up in 3D instead (`scripts/combat/ClashScene3D.gd`). The fighters are the same jointed figures and key poses built from low-poly shapes (`scripts/art/Figure3D.gd`) on generated ground with a real sun or moon (`scripts/art/Stage3D.gd`), rendered smooth at the window's full resolution with anti-aliasing (`scripts/art/View3D.gd`, shared by every 3D view). The field is thick grass of thousands of blades swaying in the wind (`scripts/art/Grass3D.gd`, one multimesh and a wind shader). Trees and bushes are crowns of hundreds of fluttering leaves, and pines tiers of needle clumps (`scripts/art/Foliage3D.gd`). By day the sky is painted in a sky shader with drifting clouds, with a warm sun and a thin haze; ambient occlusion shades the creases. The stage is filled out by `scripts/art/Scenery3D.gd`: woods on the hills, bushes, wildflowers, a fence, stumps and a fallen log, butterflies and birds by day, fireflies by night, chimney smoke, plaster, stone, thatch and wood surfaces, plus what the battle's own map holds (the village's cottages with lit windows, its well and graves; the broken cart on the Ditch Road). Heals get the same treatment (`scripts/combat/HealScene3D.gd`): warm light, the staff's orb flaring, light streaming across and falling on the wounded as a column and a ring. To check them without playing up to one, run `res://tools/preview/Clash3DPreview.tscn` (it plays four Chapter 1 fights and two heals and saves screenshots; see the script for `--out=` and `--only=`)
- 3D battle maps (trial, Chapter 1 only): a battle with `"map_3d": true` shows its battlefield in 3D (`scripts/combat/BattleView3D.gd`). The map is built from the same rows in the clash scenes' style (`scripts/art/Map3D.gd`), so it matches the figures standing on it: one sheet of ground painted by a shader from a mask of the map (grass with dry patches, mud roads with damp edges and puddles, trodden paths from each door to the road), real grass and wildflowers, timber-framed cottages in plaster and thatch with shuttered windows, chimney smoke and lit windows at night (a plague-marked house is boarded up and dark), each lived in (woodpile, water butt, bench, sacks, ladder), leafy trees, inked props, and past the edge either the village carrying on (cottages, gardens, a haystack, fences) or open country (a field fence, hedge, stumps, a milestone), with real shadows, ambient occlusion and, at night, moonlight and lamplit doorways. Up close it holds up beside the scanned figures: the ground and every timber, stone, thatch and plaster surface carry fine relief from high-resolution grain textures, boxes have bevelled edges, round things are smooth, and shadows are sharp. Aldric's plate and Gristle are toned down to meet it halfway (`RiggedFigure3D.matte`): satin rather than mirror steel, shallower dents, a matte hide. The units are the clash scenes' 3D figures: they run when they move (Aldric's rigged figure walks, at the pace of its stride), turn to where they're going, flinch when hit and kneel when they fall. The battle itself still runs on the 2D grid underneath; the 3D view mirrors the units and the highlights every frame and turns mouse clicks back into grid cells. Houses and trees fade when someone is behind them. `res://tools/preview/Map3DPreview.tscn` opens both battles, checks the mouse picks every cell right, selects and moves Aldric, and saves screenshots
- 3D exploration (all six areas): an area with `"map_3d": true` is shown in 3D in the battle maps' style (`scripts/world/AreaView3D.gd`). The map is built by Map3D from the area's rows, with `scripts/art/Town3D.gd` adding what the battle maps never needed: water with a wandering shore, the milestone, covered wagons, market stalls, upturned boats, open graves, fences, the thorn barricade, the bridge (parapets, paving, the great lantern) and the town wall, and for walled maps ("w") a room: flagstones or boards, walls cut low at the front so the camera sees in, pews and altar with candles, table, hearth with its fire. Aldric is his rigged figure, Gristle the rigged horse, everyone else their clash figure (a crow is a crow); they walk when their 2D node moves and turn to Aldric while he talks to them. The 2D area still runs underneath, unseen: movement, collision, triggers and talking are unchanged. The camera is closer than the 2D one (9 tiles top to bottom, `VIEW_TILES`), so Aldric walks at the pace of his stride at the figures' size (`AreaView3D.pace()`). Houses, trees and the town wall fade when the party is behind them; the "!" markers and the examine bubble are drawn over the figures. People and the camera are drawn between physics ticks, so movement doesn't judder on fast screens. Gristle walks or trots with his hooves matched to the ground. Built areas are kept (the last four), and the areas a door or road leads to are built ahead on a worker thread, so moving on is quick; Aldric's model stays loaded for the run. `res://tools/preview/Area3DPreview.tscn` opens every area, walks Aldric a little and saves screenshots. Take the key out to get the 2D area back
- Rigged Aldric in exploration (trial, all three of Chapter 1's areas): an area with `"player_3d": true` draws Aldric as his animated rig, the battle map's figure unaltered, with its lighting and camera angle, rendered at screen resolution and sized so the walk keeps pace with him (`scripts/world/HeroFigure2D.gd`). Everyone else stays a sprite, bar Gristle in Ditch Road and Ashby (`"figure_3d": true` on the follower, `scripts/world/HorseFigure2D.gd`; model credits in `assets/models/gristle/CREDITS.txt`). Take the key out to get the sprite back
- Heal scenes: Elara's heals get their own warm-lit close-up with her in the foreground and the wounded ally further off: she lifts her staff, light flows to them and they straighten as their HP fills (`scripts/combat/HealScene.gd`)
- Rigged Elara, Osric and Perrin: in every 3D scene (battle maps, clashes, heals, exploration) they're skinned, animated models put together from Quaternius's Universal Base Characters and Modular Character Outfits (`scripts/art/KitFigure3D.gd`). Each is an outfit wearing a base body's head and hands, a hairstyle, the kits' painted textures recoloured to their colours (`scripts/art/kit_cloth.gdshader`), and what the kits lack: Elara's white gown and Osric's cassock (skirts skinned to the hips and legs), his collar and cross, a staff, spear or sword as their gear says (Elara's staff is in the hand she casts with, and she holds it out toward whoever she's healing). The kits share Aldric's skeleton, so they play his clips (`RiggedFigure3D`, a rig with a `"kit"`). The models load and are cut once, on a worker thread while the title screen shows. `res://tools/preview/KitPreview.tscn` renders them beside Aldric standing, walking and acting, front and back (`--set=people` for Chapter 1's people)
- Rigged Chapter 1 people, built the same way: the Hungry Brigand (hood, beard, axe) and the Thin Brigand (spear), Maud in her wimple and apron, the gravedigger with his leather apron and spade, Wat with the bread, the sick man lying on a pallet under a blanket in the chapel (held in the first frame of the library's `LayToIdle`), and the Risen in torn grave shrouds, a man and a woman by turns (`BattleFigure.config_for`), who hunch, shamble and claw with the library's zombie clips (a look's `"moves": "risen"`)
- YOUR TURN / ENEMY TURN banners at the start of each phase

### Test Scene Features

The current build includes a combat test scene with:
- 2 player units (Aldric with sword, Elara with staff)
- 2 enemy units (Brigand with axe, Raider with lance)
- Interactive grid with click-to-move/attack
- Turn management (SPACE to end turn)
- Camera controls (WASD/Arrow keys)

## The Story So Far (two chapters, ~50 minutes)

The game starts at a title screen and plays straight through:

- **Chapter 1, Ashby** (`docs/FIRST_20_MINUTES.md`): prologue → the Ditch Road (exploration + tutorial fight) → Ashby village → the chapel → the night battle
- **Chapter 2, The Toll** (`docs/CHAPTER_2.md`): the River Road (exploration + fight) → Staithe → the tollhouse (a choice) → the bridge battle → ending

**Most story content is plain JSON in `data/`. You can edit it without touching code:**

| What | Where |
|------|-------|
| Dialogue (every line in the game) | `data/dialogue/chapter1.json`, `chapter2.json` (line types: `autoload/Dialogue.gd`) |
| Exploration maps, NPCs, triggers | `data/areas/*.json` (map legend: `scripts/world/TileArt.gd`) |
| Battles (map, units, goal, events) | `data/battles/*.json` |
| Unit stats | `data/units.json` |
| Party members and their starting gear | `data/party.json` |
| Items and equipment (stat bonuses, who can use them) | `data/items.json` |
| Compendium entries (unlocked by story flags) | `data/compendium.json` |
| Text-card cutscenes | `data/cutscenes/*.json` |
| Music, and which track plays where | `assets/music/README.md` |
| Voice recordings | `assets/voice/README.md` |

**Debug jumps** (when `DEBUG_MODE` is on in `scripts/core/Constants.gd`): F2 prologue · F3 road · F4 road fight ·
F5 Ashby · F6 chapel · F7 night fight · F8 ending of Chapter 1 ·
F9 River Road · F10 Staithe · F11 tollhouse · F12 bridge fight · F1 ending of Chapter 2. Press **T** on the title screen for the old combat test.

**Live reload** (also `DEBUG_MODE`, `autoload/LiveReload.gd`): save a file while the game runs and it takes effect.
Saving a `.gd` file swaps the new code in and keeps the game's state. It's first compiled in a second, headless Godot (a second or two,
`tools/live_reload/check_scripts.gd`): if it doesn't compile, or breaks a script that uses it, the old code keeps running and the error shows
on screen and in the console. Swaps also wait until nothing is playing out (a move, clash, heal, enemy turn, dialogue or cutscene), because reloading
a script cancels whatever it is in the middle of. Saving a `.tscn`, map, battle, cutscene or unit JSON rebuilds the current scene at once, and in an area Aldric stays where he was.
Dialogue, items and compendium JSON are read fresh the next time they're used. Press **Ctrl+R** to rebuild the scene yourself, for
example after changing `_ready` code; it also takes waiting scripts at once, except during dialogue or a scene change. Clash and heal close-ups take every key, so it
does nothing during those. Changes to `project.godot`, to `LiveReload.gd` itself, to cached static data (such as `RiggedFigure3D`'s `CLIPS`) or to which autoloads exist
still need a restart. So does a new script with a `class_name`: run Godot once with `--headless --import` so the game learns the new class, then restart.

All art is placeholder pixel art drawn in code (`scripts/art/PixelSprites.gd`, `scripts/world/TileArt.gd`).

## How to Run

1. **Install Godot 4.3+**
   - Download from [godotengine.org](https://godotengine.org/)

2. **Open Project**
   - Launch Godot
   - Click "Import"
   - Navigate to this folder and select `project.godot`
   - Click "Import & Edit"

3. **Run the Combat Test**
   - Press F5 or click the Play button
   - The combat test scene will launch automatically

## Controls

- **Left Click**: Select unit, choose move/attack destination
- **WASD / Arrow Keys**: Move camera
- **SPACE**: End player turn
- **ESC**: Deselect unit
- **Tab / M** (or **Esc** while exploring): open the menu: Party (equipment), Items, Compendium, Save, Load, Settings
- **Q / E** in the menu: switch companion or compendium section
- **O**: Settings (volume, text speed, fullscreen)

## Menus and saving

The game opens on a painted title screen (`scripts/art/TitleArt.gd`) with Continue, New Game, Load Game,
Settings and Quit. In game, the menu (`scripts/ui/GameMenu.gd`) pauses play. Equipment can be changed at any time,
including on your turn in battle, where it takes effect at once. You can save in three slots while exploring. The
game also autosaves each time you arrive in an area. Saves are JSON files in `user://saves/`.

## Project Structure

See [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) for detailed organization.

```
/scenes/          # Scene files (.tscn)
  /combat/        # Combat-related scenes
  /units/         # Unit templates
  /ui/            # UI scenes

/scripts/         # GDScript files
  /core/          # Core systems (Constants, etc.)
  /combat/        # Combat logic (GridManager, CombatState)
  /units/         # Unit classes (Unit, UnitStats)

/autoload/        # Singleton scripts
  EventBus.gd     # Global event system

/resources/       # Custom resources
/assets/          # Art, audio, fonts
/data/            # External data files
```

## Core Systems

### Grid System
- 15x10 grid with 64px cells
- Supports multiple terrain types (plains, forest, mountain, water, buildings, plague zones)
- Dynamic movement cost based on terrain
- Pathfinding using A* algorithm

### Unit System
- Stats-based combat (Strength vs Defense)
- Movement range calculation via BFS
- Weapon might, weight and quality
- Critical hits and dodge mechanics
- Level-up system with growth rates
- Grace system for Elara (unique abilities)

### Combat Flow
- Player phase → Enemy phase → repeat
- Select unit → Show movement range → Move → Show attack range → Attack
- Turn-based with initiative order (planned)

### Event System
- Global EventBus for decoupled communication
- Signals for combat events, unit actions, UI updates
- Easy to extend and debug

## Next Development Steps

### Phase 1: Core Combat Polish
- [ ] Enemy AI (basic tactical behavior)
- [ ] Combat animations (attack, damage, death)
- [ ] UI improvements (unit info panel, action menu)
- [ ] Victory/defeat conditions
- [ ] Multiple battle scenarios

### Phase 2: Character Systems
- [ ] Inventory system (weapons, armor, consumables)
- [ ] Equipment and stat bonuses
- [ ] Character classes (Knight, Brigand, Cleric, Plague Doctor)
- [ ] Elara's Grace abilities (Heal, Protect, Reveal)
- [ ] Permadeath option

### Phase 3: World Exploration
- [ ] Overworld map system
- [ ] Location discovery and travel
- [ ] Random encounter system
- [ ] Day/night cycle
- [ ] Plague zones and environmental hazards

### Phase 4: Narrative
- [ ] Dialogue system
- [ ] Quest system
- [ ] Character relationship/bond system
- [ ] Branching story choices
- [ ] Save/load system

### Phase 5: Content
- [ ] Character roster (10+ recruitable units)
- [ ] Enemy variety (brigands, plague victims, cosmic horrors)
- [ ] Locations (villages, monasteries, ruins)
- [ ] Pixel art sprites and animations
- [ ] Medieval-inspired UI art
- [ ] Music and sound effects

## Design Philosophy

- **No over-engineering**: Keep systems simple and focused
- **Fire Emblem inspiration**: Classic tactical RPG mechanics
- **Dark atmosphere**: Somber tone with moments of hope
- **Meaningful choices**: Permadeath, branching dialogue, consequences
- **Scavenging survival**: Resource management appropriate to setting

## Technical Notes

- Built for Godot 4.3+
- GDScript for game logic
- Resource-based data for easy editing
- Signal-based architecture for maintainability
- Component-style unit composition
- State machine for complex flow control

## Theme & Setting

**14th Century England during the Black Plague**
- Historical backdrop with dark fantasy elements
- Cosmic horror influences (things beyond comprehension)
- Moral ambiguity (survival vs. honor)
- Religious themes (faith, doubt, divine grace)
- Social collapse and human cruelty

## Contributing

This is a personal/learning project. Feedback and suggestions welcome.

## Credits

- Gristle's model: "Horse Rigged All Gaits" by fdoss001 (https://blendswap.com/blend/28627, CC0 1.0), whose body mesh a commenter there identifies as "Horse" by Tarnyloo (https://blendswap.com/blend/17172, CC BY 4.0, https://creativecommons.org/licenses/by/4.0/); modified, see `assets/models/gristle/CREDITS.txt`.

- Elara's, Osric's and Perrin's bodies, hair and outfits, and Chapter 1's people's: Universal Base Characters and Modular Character Outfits - Fantasy by Quaternius (https://quaternius.com, CC0 1.0), recoloured and cut; see `assets/models/quaternius/`.

## License

TBD

---

**Current Version**: 0.1.0 - Prototype
**Engine**: Godot 4.3
**Target Platform**: PC (Windows/Linux/Mac)
