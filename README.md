# Diamond Digging

The Sinnoh Underground in **Red**, **Blue**, **Yellow**, **Gold**,
**Silver**, **Crystal**, **FireRed**, **LeafGreen**, **Ruby**, **Sapphire**,
**Emerald**, **HeartGold**, **SoulSilver**, **Black** and **White**, for the
[Gen1Recomp Deluxe project](https://github.com/bryanthaboi/gen1recomp). Buy
the Mining Tools at a PokéMart, use them from the Bag, and dig shining walls
for spheres, fossils and stones, trade with the Hikers down there, decorate
a Secret Base, and take on Cynthia (or, in Gen 1 and Gen 2, your rival).

The Underground is a real cave of the game you are playing: the mod reads
the Underground's *layout* from **your own Pokémon Platinum dump** and builds
it from that game's own cave art (the CAVERN tiles of Mt. Moon and Rock
Tunnel in Red, Blue and Yellow, Union Cave's in Gold, Silver and Crystal,
Mt. Moon's in FireRed and LeafGreen, Granite Cave's in Hoenn), so walls, depth, zoom, Free Roam and followers behave as in
any vanilla cave. In **HeartGold, SoulSilver, Black and White** it is Platinum's own
Underground, in 3D (see below). The 138 Secret Base goods (flattened to
pictures), the mining board and its buried treasure, the dig effects, the
radar and Cynthia herself also come from your Platinum dump the first time
the mod starts. Nothing from the games ships with the mod, and nothing is
drawn from a ROM you did not import. Cynthia is Cynthia in every Gen 3 game,
HeartGold, SoulSilver, Black and White;
Red, Blue, Yellow, Gold, Silver and Crystal can't hold her Sinnoh team, so
your rival is down there instead.

**Status: 1.0.0.** Needs gen1recomp 0.4.35 or newer. Emerald is marked beta
by the engine itself. What's new is in [CHANGELOG.md](CHANGELOG.md).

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

- gen1recomp 0.4.35 or newer, with Red, Blue, Yellow, Gold, Silver, Crystal,
  FireRed, LeafGreen, Ruby, Sapphire, Emerald, HeartGold, SoulSilver, Black
  or White imported.
- A Pokémon Platinum `.nds` dump. US Platinum (either revision) is checked
  file by file against the known dump; other regions are used as they are.

## Install

1. In the game's launcher, use **Import mod .zip** (or drag
   `diamond_digging-1.0.0.zip` onto the game window). Or unzip it into a
   `diamond_digging` folder inside the game's `mods` folder.
2. The mod asks for **Pokemon Platinum (.nds)** in its imports. Pick your
   dump. The launcher copies it into the mod's own `baseroms/` folder.
3. Enable **Diamond Digging** for the game you play (Mod Manager, `F10`).

The first time the game starts with the mod, it builds the Underground from
your dump into the mod's cache, a few milliseconds each frame. It takes about
a second of work in total, so it's normally finished while you're still on
the title screen. After that it loads from the cache. It builds again only if
you import a different dump or install a new version.

## Updating

The launcher's **Check for updates** reads this repository's GitHub
**Releases** (`github` in `manifest.json`), not its files or tags. For it to
offer a new version, the repository needs a published (not draft) Release
whose tag is the version (`1.0.0` or `v1.0.0`) with the mod's zip attached,
named `diamond_digging-<version>.zip` (the zip with `manifest.json` at its
root, not the source zip and not GitHub's automatic "Source code" archive).
The launcher takes the most recently *created* non-pre-release release as the
newest, so publish releases in version order. It caches answers for six hours;
Check for updates forces a fresh look. Your Platinum dump in `baseroms/` is
kept through an update. The first start after 1.0.0 rebuilds the cache once.
In the source repository, delete `lib/world3d.lua` and `assets/miner_kit.png`
if they are still there: neither is used any more.

Coming from 0.4.0 or from Diamond Underground - FireRed (0.3.x): your
Underground progress and the key item carry over (the old key item becomes
the Mining Tools when the save loads). Disable or remove the old
mod first; the two can't run together.

## Playing

1. Buy the **Mining Tools** at any PokéMart for **500**. A Mart offers them
   whenever your Bag doesn't hold them, whatever the reason, one at a time;
   while you have them they aren't on the shelf.
2. **Bag → Key Items → Mining Tools → Use** (Red, Blue and Yellow: **ITEM →
   MINING TOOLS → USE**; Gold, Silver and Crystal: **PACK → KEY ITEMS →
   MINING TOOLS → USE**), then **Yes**. The game saves first; if saving fails
   you stay where you are. You arrive where you last stood in the
   Underground.
3. **START → MINING TOOLS → LEAVE** (Gen 1 and Gen 2: **START → MINING →
   LEAVE**) takes you back to the exact spot you left from.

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
  spheres for a Helix Fossil, Dome Fossil or Old Amber (through the game's
  own shop screen in Gen 3); treasure traders take your finds for spheres.
- **Treasures** are limited to what the game you play has. Gen 1 digs up
  fossils, its five evolution stones, Nuggets, Rare Candies, Revives and Max
  Revives. Gen 2 adds the Sun Stone, Star Pieces, Pearls, healing herbs (Energy
  Root, Heal Powder, Revival Herb) and held items (Everstone, Hard Stone,
  Magnet, Charcoal, Mystic Water, Never-Melt Ice, Twisted Spoon, Black
  Glasses, Sharp Beak, Poison Barb, Spell Tag). Gen 3 has the same, plus
  its fossils, shards and Heart Scales. The Skull and Armor Fossils, plates,
  Iron Ball and the other Sinnoh-only items are never dug up in a game
  that has no such item. Finds go to your Bag one by one; the rest stay
  Underground to trade.
- **With WoobleDex** ([national_dex_gen3](https://github.com/poooooby/national_dex_gen3))
  installed, the items it adds to the game join the dig: Dusk, Dawn and Shiny
  Stones, plus Iron Ball, Light Clay, the
  Icy, Heat, Damp and Smooth Rocks, Oval Stone and the 17 plates, in every game
  it covers. The check is the game's own item list, so any mod that adds an item
  by one of those names does the same.
- **Secret Base**: face a solid wall and use a Digger Drill (Mining Tools →
  GOODS), then face the entrance and press A. Inside, DECORATE places goods
  (arrows move it, A places, B cancels) and PUT AWAY packs them; a base holds
  10, around its boulders. Walk out through the doorway at the bottom.
- **Cynthia** is visiting in the third region (Mining Tools → REGIONS). Talk
  to her for a battle. In Red, Blue and Yellow it's your **rival**, with his
  Champion picture and music and a team he dug up (Aerodactyl, Omastar,
  Kabutops, Golem, Rhydon, Dragonite). Losing to either heals your team
  instead of blacking you out. In Gold, Silver and Crystal it's your rival
  (Silver) with Aerodactyl, Kabutops, Omastar, Steelix, Donphan and
  Tyranitar; Gen 2 has no fossils to give, so the fossil Hikers trade stones
  and rocks there instead.

### Red, Blue and Yellow

The same Underground, in Gen 1's own field: the game's text box, YES/NO and
item-list box, and its CAVERN tiles with the raised clifftops for the deep
rock. The halls are three cells across (Platinum's are five: two rows go
from the middle of every hall, so the cave is smaller and its walls keep
their thickness), to suit a trainer one cell tall. Decorations, the PC,
boulders and Spheres keep their own pictures and colours in every palette
mode, sized against the Game Boy trainer as they stand against FireRed's.
Your base's door is the cave mouth the game draws on its own Route 4, put
into the wall in the cave's own colours. SELECT runs the radar, and the
mining board is drawn at the window's full resolution.

### Gold, Silver and Crystal

The game's own Union Cave tiles and collision, its text box, YES/NO and
PACK, the same three-cell halls, decorations in their own colours and size
as in Red, and Union Cave's own way out (an opening in the rock) as your
base's door. Gen 2 draws each map as one picture, so the Underground is cut
into 32x32-cell pieces,
joined by the game's own map connections: walking from one piece into the
next is a seamless crossing, as from a route into a town, and the sign reads
UNDERGROUND. SELECT runs the radar.

### HeartGold, SoulSilver, Black and White

Here the Underground isn't redrawn: it is Platinum's own, read from your dump.

- **Platinum's 3D tunnels, Secret Base and decorations**, lit as they are
  there, with its mining board, its crack, hammer and pick, and its music for
  the Underground and for Cynthia.
- **Sharper than the DS.** The tunnels and decorations are drawn at your
  screen's own resolution with smooth edges. The player, your Pokémon, the
  Hikers and Cynthia keep every one of their pixels. **3D Detail** sets how far
  it goes.
- **Two screens:** with both screens on, you dig on the lower one by touch, as
  on the DS. With one screen the board takes it over, by keys, mouse or touch.
- **Bag → KEY ITEMS → Mining Tools → USE**, or register them to the Y button
  (HeartGold and SoulSilver). Down there, **START → TOOLS** has the kit, and **SELECT** runs the radar (in
  your base it opens the kit).
- **Saving down there is safe.** The save file itself says you're at the spot
  you left from, so it loads without the mod too; with it, you carry on below.
- **Cynthia** brings her own team from Platinum's League, and after a win her
  stronger rematch team.
- **Every fossil can be dug up, and every one is as likely as the next.**
  Platinum hides half of them from you by your Trainer ID; here you can find
  them all: Helix, Dome, Old Amber, Root, Claw, Skull and Armor, and in Black and
  White the **Cover and Plume Fossils** too, with the pictures your own game has
  of them. The fossil Hikers trade the same list.
- Text, lists and questions are the game's own windows. In Black and White the
  Hikers and Cynthia speak in balloons, as everybody there does, and Cynthia
  fights as Unova draws her.
- In Black and White the sounds of the dig are Platinum's as well, and the Mining
  Tools never go into the game's own item list: they are kept with the mod's data
  in the save, so the save is fine without the mod.

### Options

| Option | |
| --- | --- |
| Radar Map | the radar in the corner |
| Gear Screen | mining on Kanto Gear's second display (Gen 1 to 3) |
| 3D Detail | HeartGold, SoulSilver, Black and White. **SMOOTH**: full resolution, smooth edges, cleaned-up textures. SHARP: the same, but textures keep their pixels. AS GAME: like the rest of the game, and the lightest |

## Differences from Platinum

This recreates the Underground's play; it isn't the DS game's own code.

- Single player only: no other players, flags or flag ranks.
- The Underground's regions aren't joined, so the Mining Tools has a region
  picker.
- The Underground is drawn as a cave of the game you play, not as Platinum's
  3D tunnels: the layout is Platinum's, the walls and floors are the game's.
  (Not in HeartGold, SoulSilver, Black and White, which show Platinum's own.)
- Secret Base goods are flat pictures made from Platinum's models; tall ones
  block only their footprint and you walk behind them. Small ones (dolls,
  cushions, tools) are drawn up to twice the DS size so they fill their cell.
- Music and sounds are the played game's (HeartGold and SoulSilver: the music is
  Platinum's; Black and White: the music and the sounds).
- Trader prices, stock and sphere growth are this mod's own numbers.

## How it works

`lib/rom/` reads the dump the way the engine lets a mod read a required
import: `mod.imports:read`, 8 MiB at a time, never the whole card at once. It
opens the card's file table and the archives it needs:

| Archive | For |
| --- | --- |
| `fielddata/mapmatrix/map_matrix.narc`, `land_data/land_data.narc` | the 15x15 Underground map's layout (collision) |
| `fielddata/areadata/area_build_model/area_build.narc`, `build_model/build_model.narc` | each Secret Base good's model, flattened to a picture |
| `data/ug_parts.narc`, `ug_fossil.narc`, `ug_anim.narc` | buried objects, the mining board, dig effects |
| `itemtool/itemdata/item_icon.narc` | the Bag icons of finds the Underground never had (Nugget, Rare Candy, herbs, held items) |
| `data/underg_radar.narc` | the radar backdrop |
| `land_data.narc`, its map textures and lights, `pl_sound_data.sdat`, `poketool/trainer/` | the DS games only: the tunnels and base as models, two songs, the sounds of the dig, Cynthia's teams |
| `poketool/trgra/trfgra.narc`, `data/mmodel/mmodel.narc` | Cynthia's battle picture and overworld frames |

Each good's 3D model (NSBMD) is rendered once, in software
(`lib/rom/raster.lua`), into a small picture seen from the front and above;
textures (all seven DS formats) become RGBA. The 2D graphics (NCGR, NCLR,
NSCR, NCER) are drawn the way the hardware draws them. It all goes into the
mod's cache (`mod_cache/diamond_digging/` in the game's save folder, never
inside your saves), compressed with LZ4.

In the game, the Underground (480x480 cells) and the Secret Base (32x32) are
cave maps of the played game, named with that game's map-id prefix (`FR_`,
`RU_`, `SA_`, `EM_`; no prefix in Red, Blue and Yellow; in Gold, Silver and
Crystal the Underground is `DIAMOND_UNDERGROUND_<x>_<y>` pieces). `lib/cave.lua` learns, from the game's own caves, which
metatile it puts where (for each cell: which of its neighbours are open), and
dresses Platinum's layout the same way, copying the game's real collision and
elevation. Shining walls, buried Spheres, your base's door (the game's own overworld cave mouth), its PC, boulders
and decorations are the field's own objects (`lib/marks.lua`), drawn and
sorted by the engine like any NPC. Their small pictures are drawn in code or
come from the flattened goods.

Red, Blue and Yellow (`lib/g1/`) build their maps from 4x4-tile blocks.
`lib/g1/cave.lua` learns from the game's CAVERN maps which 8x8 tile each
quarter of a wall cell takes, given its three outward neighbours (open or
rock), and builds a tileset of its own from the game's cave image with just
the blocks the layout needs (a few dozen) and only the floor walkable.
`lib/g1/field.lua` hands the pictures to the engine as full-colour sprites
(and, in the colour modes that tint the whole map, gives their painted
pixels back untinted). `U:compact()` in `lib/core.lua` takes two rows out of
every five-cell hall for these games, and maps cells back to Platinum's for
the radar. Gold, Silver and Crystal (`lib/g2/main.lua`) use the same learner
on TILESET_CAVE, giving each new block its four collision bytes; the base's
door is a block of the cave's own exit tiles (Gen 2) or of the overworld
cave mouth's tiles added to the tileset picture (Gen 1).

HeartGold and SoulSilver (`lib/g4/`) use the same 3D formats as Platinum, so the
Underground's maps, models, lights and songs are kept as they are in the dump,
in the mod's cache, and handed to the game's own field as two more maps
(`lib/g4/ground.lua`). `lib/g4/hd.lua` is the sharper drawing, `lib/g4/sound.lua`
the music, `lib/g4/cynthia.lua` her teams. Every hook into the engine is undone
when the game ends.

Black and White (`lib/g5/`) keep their maps in a different shape, so there each
piece of the Underground is repacked as one of Unova's own map blocks, with
Platinum's model in it, before the game gets it. The rest is the same idea:
`ground.lua`, `hd.lua`, `sound.lua`, `cynthia.lua`. `lib/fossils.lua` sets the odds
of the fossils in the four DS games.

`lib/native.lua`: the DS games need mod API 3, which also changes what
a mod is given in the older games. This hands the older games' code what it has
always had.

## Testing

From a gen1recomp checkout, with the mod at `mods/diamond_digging`:

```sh
luajit mods/diamond_digging/tests/run.lua
```

It checks the readers, then boots the mod on the eleven older games through the
engine's own mod loader and sandbox (key item, maps). With `DD_GEN1_DATA` set
to a Red import's `data/generated` folder it also learns and dresses the
Gen 1 cave. With a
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
