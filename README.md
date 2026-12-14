# Diamond Digging

The Sinnoh Underground in **FireRed** and **LeafGreen**, for the
[Gen1Recomp Deluxe project](https://github.com/bryanthaboi/gen1recomp). Buy
the Mining Tools at a PokéMart, use them from the Bag, and dig shining walls
for spheres, fossils and stones, trade with the Hikers down there, decorate
a Secret Base, and take on Cynthia.

Everything the Underground draws (the tunnels, the 138 Secret Base goods,
the mining board and its buried treasure, the dig effects, the radar and
Cynthia herself) is read from **your own Pokémon Platinum dump** the first
time the mod starts. Nothing from the games ships with the mod.

**Status: 0.4.2.** Needs gen1recomp 0.4.12 or newer. What's new is in
[CHANGELOG.md](CHANGELOG.md).

## Pairs best with Kanto Gear on a second screen

With [Kanto Gear](https://github.com/AverageConsumer/kanto-gear) set to
**SEPARATE SCREENS** (a dual-screen handheld's second display, or Gear's
desktop window), the mining board moves to Gear's screen and you dig by
touch, the way it worked on the DS. The game window keeps the text box. Gear
also gets a **Diamond Digging** app in its Silph Store that shows the
Underground radar on its screen.

Kanto Gear is optional. Without it, or in its Combined, Fullscreen or Phone
modes, the board plays in the game window by keys, mouse or touch. The
**Gear Screen** option turns the hand-off off.

## Works with the game's own overworld

The Underground and your Secret Base are real maps of the game's field.
Walking, running, collision, the camera and text boxes are all the
game's own, so mods that change those work down here too, and none of them
is required:

- the overworld **zoom** (mouse wheel, the ZOOM option, hotkey `4`)
- [Free Roam](https://github.com/Theeohn/Free-Roam)'s free movement
- follower Pokémon from vivid-worlds-og, wilds-of-hoenn, Untamed-Tohjo or
  Untamed-Advanced, including the newer species and art styles from
  national_dex_gen3 and gen3-hd-sprites
- player sprite mods such as
  [Emerald Lens](https://github.com/ElvieBlooms/emerald_lens)

The traders and Cynthia are the field's own characters, so they're drawn,
lit and collided with like any other NPC.

## What you need

- gen1recomp 0.4.12 or newer, with FireRed or LeafGreen imported.
- A Pokémon Platinum `.nds` dump. US Platinum (either revision) is checked
  file by file against the known dump; other regions are used as they are.

## Install

1. In the game's launcher, use **Import mod .zip** (or drag
   `diamond_digging-0.4.2.zip` onto the game window). Or unzip it into a
   `diamond_digging` folder inside the game's `mods` folder.
2. The mod asks for **Pokemon Platinum (.nds)** in its imports. Pick your
   dump. The launcher copies it into the mod's own `baseroms/` folder.
3. Enable **Diamond Digging** for FireRed or LeafGreen (Mod Manager, `F10`).

The first time the game starts with the mod, it builds the Underground from
your dump into the mod's cache, a few milliseconds each frame. It takes about
a second of work in total, so it's normally finished while you're still on
the title screen. After that it loads from the cache. It builds again only if
you import a different dump or install a new version.

Coming from 0.4.0 or from Diamond Underground - FireRed (0.3.x): your
Underground progress and the key item carry over (the old key item becomes
the Mining Tools when the save loads). Disable or remove the old
mod first; the two can't run together.

## Playing

1. Buy the **Mining Tools** at any PokéMart for **500**. There's only one
   set; it leaves the shop once bought.
2. **Bag → Key Items → Mining Tools → Use**, then **Yes**. The game saves
   first; if saving fails you stay where you are. You arrive where you last
   stood in the Underground.
3. **START → MINING TOOLS → LEAVE** takes you back to the exact spot you
   left from.

Down there:

- **Shining walls** sparkle. Face one and press A to dig. **SELECT** runs the
  radar: it scatters new shining walls nearby and shows them on the radar
  map in the corner.
- **Mining**: the pick is gentle, the hammer clears more but shakes the wall
  harder; the crack across the top grows with every strike, and when it
  reaches the end the wall collapses. Anything already uncovered is yours.
  Move the cursor with the arrows and dig with A, or click or tap a cell.
  Switch tools with B or by tapping them. START asks whether to stop.
- **Spheres**: bury one (Mining Tools → SPHERES) and it grows a little every
  real day; same-colour spheres buried together combine. The pocket holds
  40; extra finds wait under STORED FINDS.
- **Traders** (the Hikers): goods traders sell nine decorations a day and
  Digger Drills for spheres, and buy goods back; fossil traders swap 25
  spheres for a Helix Fossil, Dome Fossil or Old Amber through the game's
  own shop screen; treasure traders take your finds for spheres.
- **Treasures** that exist in FireRed and LeafGreen (fossils, evolution
  stones, Star Piece, Heart Scale, Revives, Hard Stone) can be sent to your
  Bag. Sinnoh-only finds stay Underground to trade.
- **Secret Base**: face a solid wall and use a Digger Drill (Mining Tools →
  GOODS), then face the entrance and press A. Inside, DECORATE places goods
  (arrows move it, A places, B cancels) and PUT AWAY packs them; a base holds
  10, around its boulders. Walk out through the doorway at the bottom.
- **Cynthia** is visiting in the third region (Mining Tools → REGIONS). Talk
  to her for a battle.

### Options

| Option | |
| --- | --- |
| Radar Map | the radar in the corner |
| Gear Screen | mining on Kanto Gear's second display |

## Differences from Platinum

This recreates the Underground's play; it isn't the DS game's own code.

- Single player only: no other players, flags or flag ranks.
- The Underground's regions aren't joined, so the Mining Tools has a region
  picker.
- The view is the game's own overhead camera, with Platinum's 3D models
  standing up from the ground, rather than the DS camera. Characters are
  flat sprites standing in that scene.
- Music and sounds are FireRed's.
- Trader prices, stock and sphere growth are this mod's own numbers.
- The Cardboard Box is Platinum's 3D box (Diamond's was a flat picture).

## How it works

`lib/rom/` reads the dump the way the engine lets a mod read a required
import: `mod.imports:read`, 8 MiB at a time, never the whole card at once. It
opens the card's file table and the archives it needs:

| Archive | For |
| --- | --- |
| `fielddata/mapmatrix/map_matrix.narc`, `land_data/land_data.narc` | the 15x15 Underground map, its models and collision |
| `fielddata/areadata/area_data.narc`, `area_map_tex/map_tex_set.narc` | the tunnels' textures |
| `fielddata/areadata/area_build_model/area_build.narc`, `build_model/build_model.narc` | each Secret Base good's model |
| `data/ug_parts.narc`, `ug_fossil.narc`, `ug_anim.narc` | buried objects, the mining board, dig effects |
| `data/underg_radar.narc` | the radar backdrop |
| `poketool/trgra/trfgra.narc`, `data/mmodel/mmodel.narc` | Cynthia's battle picture and overworld frames |

The 3D models (NSBMD) become flat triangle lists with lighting baked into
their colours, and textures (all seven DS formats) become RGBA, plus 4x
Scale2x copies. The 2D graphics (NCGR, NCLR, NSCR, NCER) are drawn the way
the hardware draws them. It all goes into the mod's cache
(`mod_cache/diamond_digging/` in the game's save folder, never inside your
saves), compressed with LZ4: about 3 MB.

In the game, the Underground (480x480 cells) and the Secret Base (32x32) are
field maps whose collision comes from Platinum's. A render pipeline
(`lib/world3d.lua`) claims the field on those two maps only. It draws the 3D
tunnels at full window resolution, with the ground matched cell for cell to
the field, and has the engine draw its characters into the same picture
with the depth buffer on, so walls in front of a character hide it. It switches itself
off on every other map, so Tilt and other display modes are untouched
elsewhere.

## Testing

From a gen1recomp checkout, with the mod at `mods/diamond_digging`:

```sh
luajit mods/diamond_digging/tests/run.lua
```

It checks the readers, then boots the mod on FireRed and LeafGreen through
the engine's own mod loader and sandbox (key item, render pipeline). With a
dump at `mods/diamond_digging/baseroms/platinum.nds`, it also runs the full
build through `mod.imports` and `mod.cache` and loads the world it made.
`PLATINUM_ROM=<dump> luajit tests/extract_rom.lua` runs the build on its own,
with no engine.

## Credits

- **Theeohn**: Diamond Digging.
- The original Diamond Underground port for FireRed, which this is forked
  from (see this repository's history).
- **Claude** (Anthropic): co-developer.
- [pret/pokeplatinum](https://github.com/pret/pokeplatinum): file layout,
  archive orders, the Underground's map, area and lighting data, and the
  mining tables.
- [Prism Importer](https://github.com/ElvieBlooms/prism_importer) by Elvie
  (MIT): the approach of reading a DS dump through `mod.imports` into
  `mod.cache`, the card reader's layout and Gen 4 trainer picture
  unscrambling. [Facets](https://github.com/ElvieBlooms/facets) for showing
  how a mod uses its player's own DS games.
- [Kanto Gear](https://github.com/AverageConsumer/kanto-gear) by
  AverageConsumer, whose store module interface carries the second screen.
- [apicula](https://github.com/scurest/apicula) and GBATEK: the Nitro 3D
  formats, as documentation. Scale2x/EPX by Andrea Mazzoleni (AdvanceMAME).
- Built for the Pokémon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC
  (https://github.com/bryanthaboi/gen1recomp).

Pokémon and its art belong to Nintendo, Game Freak and The Pokémon Company.
