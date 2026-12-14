# Diamond Digging

The Sinnoh Underground in **FireRed** and **LeafGreen**, for the
[Gen1Recomp Deluxe project](https://github.com/bryanthaboi/gen1recomp). Buy
Diamond Digging at a PokéMart, use it from the Bag, and dig shining walls for
spheres, fossils and stones, trade with the Hikers down there, decorate a
Secret Base, and take on Cynthia.

Everything the Underground draws (the tunnels, the 138 Secret Base goods, the
mining board and its buried treasure, the dig effects, the radar and Cynthia
herself) is read from **your own Pokémon Platinum dump** the first time the
mod starts. Nothing from the games ships with the mod.

**Status: 0.4.0.** Needs gen1recomp 0.4.12 or newer. What's new is in
[CHANGELOG.md](CHANGELOG.md).

## What you need

- gen1recomp 0.4.12 or newer, with FireRed or LeafGreen imported.
- A Pokémon Platinum `.nds` dump. US Platinum (either revision) is checked
  file by file against the known dump; other regions are used as they are.

## Install

1. In the game's launcher, use **Import mod .zip** (or drag
   `diamond_digging-0.4.0.zip` onto the game window). Or unzip it into a
   `diamond_digging` folder inside the game's `mods` folder.
2. The mod asks for **Pokemon Platinum (.nds)** in its imports. Pick your
   dump. The launcher copies it into the mod's own `baseroms/` folder.
3. Enable **Diamond Digging** for FireRed or LeafGreen (Mod Manager, `F10`).

The first time the game starts with the mod, it builds the Underground from
your dump into the mod's cache, a few milliseconds each frame. It takes about
a second of work in total, so it's normally finished while you're still on the
title screen. If you use Diamond Digging before it's done, the game tells you
how far along it is. After that it loads from the cache. It builds again only
if you import a different dump or install a new Diamond Digging.

### Coming from Diamond Underground - FireRed (0.3.x)

Disable or remove **Diamond Underground - FireRed** first; the two can't run
together. Your Underground progress (spheres, treasures, goods, your Secret
Base, your entry point) is kept: Diamond Digging reads the same save data.

## Playing

1. Buy **Diamond Digging** at any PokéMart for **500**. There's only one; it
   leaves the shop's stock once bought.
2. **Bag → Key Items → Diamond Digging → Use**, then **Yes**. The game saves
   first; if saving fails you stay where you are.
3. **START → Leave Underground** takes you back to the exact spot you left
   from. It's also there while mining.

Down there:

- **Shining walls**: face one and press A to dig. The pick is gentle, the
  hammer clears more but shakes the wall harder; when the crack reaches the
  end the wall collapses (anything already uncovered is yours). SELECT scans
  for walls nearby.
- **Spheres**: bury one (Explorer Kit → Spheres) and it grows a little every
  real day; same-colour spheres buried together combine. The pocket holds 40;
  extra finds wait under *Collect stored finds*.
- **Traders** (the Hikers): goods traders sell decorations and Digger Drills
  for spheres, with a stock that changes daily; fossil traders swap 25
  spheres for a Helix Fossil, Dome Fossil or Old Amber through the game's own
  shop screen; treasure traders take your finds for spheres.
- **Treasures** that exist in FireRed and LeafGreen (fossils, evolution
  stones, Star Piece, Heart Scale, Revives, Hard Stone) can be sent to your
  Bag. Sinnoh-only finds stay Underground to trade.
- **Secret Base**: face a solid wall and use a Digger Drill (Goods / Secret
  Base), then face the entrance and press A. Place and put away decorations
  from its menu; a base holds 10, around its 16 boulders.
- **Cynthia** is visiting in the third region (Explorer Kit → Underground
  region). Talk to her for a battle.
- **Zoom out**: Explorer Kit → Settings, 1x to 10x.

### Controls

| Action | Default |
| --- | --- |
| Move | Arrow keys / WASD |
| Examine, dig, confirm | A (Z, Enter, Space) |
| Cancel, switch pick/hammer | B (X, Backspace) |
| Run | Hold B |
| Radar scan | SELECT (Tab, Shift) or click |
| Explorer Kit and exit | START |
| Dig with the mouse | Click a cell; click the tool panel to switch |

## Differences from Platinum

This recreates the Underground's play; it isn't the DS game's own code.

- Single player only: no other players, flags or flag ranks.
- The Underground's regions aren't joined, so the Explorer Kit has a region
  picker.
- Buttons and the mouse stand in for the touch screen and microphone.
- Music and sounds are FireRed's.
- Trader prices, stock and sphere growth are this mod's own numbers.
- The Cardboard Box is Platinum's 3D box (Diamond's was a flat picture).

## How it works

`lib/rom/` reads the dump the way the engine lets a mod read a required
import: `mod.imports:read`, 8 MiB at a time, never the whole card at once.
It opens the card's file table and the archives it needs:

| Archive | For |
| --- | --- |
| `fielddata/mapmatrix/map_matrix.narc`, `land_data/land_data.narc` | the 15x15 Underground map, its models and collision |
| `fielddata/areadata/area_data.narc`, `area_map_tex/map_tex_set.narc` | the tunnels' textures |
| `fielddata/areadata/area_build_model/area_build.narc`, `build_model/build_model.narc` | each Secret Base good's model |
| `data/ug_parts.narc`, `ug_fossil.narc`, `ug_anim.narc` | buried objects, the mining board, dig effects |
| `data/underg_radar.narc` | the radar backdrop |
| `poketool/trgra/trfgra.narc`, `data/mmodel/mmodel.narc` | Cynthia's battle picture and overworld frames |

The 3D models (NSBMD) become flat triangle lists with lighting baked into
their colours, and textures (all seven DS formats) become RGBA. The 2D
graphics (NCGR, NCLR, NSCR, NCER) are drawn the way the hardware draws them.
It all goes into the mod's cache (`mod_cache/diamond_digging/` in the
game's save folder, never inside your saves).

## Testing

From a gen1recomp checkout, with the mod at `mods/diamond_digging`:

```sh
luajit mods/diamond_digging/tests/run.lua
```

It checks the readers, then boots the mod on FireRed and LeafGreen through
the engine's own mod loader and sandbox. With a dump at
`mods/diamond_digging/baseroms/platinum.nds`, it also runs the full build
through `mod.imports` and `mod.cache` and loads the world it made.
`PLATINUM_ROM=<dump> luajit tests/extract_rom.lua` runs the build on its own,
with no engine.

The build was checked against Pokémon Platinum (USA) Rev 1. Its archives
match the pret/pokeplatinum hashes, and it reproduces the art the 0.3.x
releases bundled from Diamond. Every mining picture, dig effect, the board
and the radar match pixel for pixel. 151 of the 154 models match exactly, and
the other three differ only where Platinum's own models do.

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
- [apicula](https://github.com/scurest/apicula) and GBATEK: the Nitro 3D
  formats, as documentation.
- Built for the Pokémon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC
  (https://github.com/bryanthaboi/gen1recomp).

Pokémon and its art belong to Nintendo, Game Freak and The Pokémon Company.
