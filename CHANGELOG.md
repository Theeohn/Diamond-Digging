# Changelog

Format: [keep a changelog](https://keepachangelog.com/en/1.1.0/).
Version headings match `manifest.json`'s `version`.

## [1.0.0] - 2026-12-31

### Added
- **HeartGold and SoulSilver**, with Platinum's own Underground instead of a
  redrawn one: its 3D tunnels, Secret Base, decorations, lights, mining board and
  music, all from the player's Platinum dump. The mod's menus, shops and questions
  are the game's own windows.
- With both screens on, mining is on the lower screen, by touch. With one it
  takes the screen over, by keys, mouse or touch.
- **Black and White**, the same way: Platinum's tunnels, Secret Base, decorations,
  mining board, music and the sounds of the dig in Unova's own field and windows.
  Hikers and Cynthia speak in balloons there, and she fights as Unova draws her.
- **Every fossil, in all four DS games.** All of them can be dug up, each as likely
  as the next (Platinum hides half of them by Trainer ID), and the fossil Hikers
  trade them all. In Black and White that includes the Cover and Plume Fossils.
- **3D Detail** (the DS games): SMOOTH, SHARP or AS GAME. The tunnels
  and decorations are drawn at the screen's own resolution; the player, Pokémon
  and everyone you meet keep their pixels.
- Cynthia with her League team from Platinum, then her rematch team.
- Saving in the Underground there keeps the spot you left from in the save file,
  so it loads without the mod as well.

### Changed
- **A new Mining Tools icon in every game:** a pickaxe and a hammer, crossed, with a
  diamond in the middle.
- Needs gen1recomp 0.4.35 or newer (the mod API of the DS games).
  Apart from the icon nothing changes in the other 11 games, and your
  Underground carries over. The first start builds the cache once more.

### Removed
- `assets/miner_kit.png` (the old icon) and `lib/world3d.lua` (unused since 0.5.0).

## [0.6.1] - 2026-12-14

### Fixed
- **A dig could end with a find the game doesn't have.** The Skull Fossil (and
  the other Sinnoh items) was dug up in Gen 1 and Gen 2 too; the Underground
  now only buries items the played game has, and each find goes to the Bag
  under the spelling that game uses (THUNDER STONE or THUNDERSTONE, NEVERMELTICE
  or NEVER_MELT_ICE).
- With Kanto Gear on a second display, the game screen showed black under the
  text; it now shows the field, as the board is on the other screen.
- A failure while the board is on Kanto Gear's display no longer stops the
  game: it is logged, the board comes back to the game screen, and the second
  display stays off until the game restarts. A failure in the board itself
  leaves the dig and logs it.

### Added
- Richer digs: evolution stones turn up more (Water, Leaf and Moon Stones most
  of all), plus Nuggets, Rare Candies, Pearls, healing herbs (Energy Root,
  Heal Powder, Revival Herb) and held items that sit in rock (Magnet, Charcoal,
  Mystic Water, Never-Melt Ice, Twisted Spoon, Black Glasses, Sharp Beak,
  Poison Barb, Spell Tag), in whichever games have them. Their pictures are
  built from the player's Platinum Bag icons, like the rest of the art.
- WoobleDex (national_dex_gen3): when it is installed, Dusk, Dawn and Shiny
  Stones, Iron Ball, Light Clay, the Icy, Heat, Damp and Smooth Rocks, Oval
  Stone and the plates are dug up in the games it covers.

### Known
- WoobleDex adds no fossils, so the Skull and Armor Fossils still stay buried
  until a mod gives the game those items. Detection of WoobleDex's items goes
  by the game's item list; it was not run with WoobleDex installed.

## [0.6.0] - 2026-12-15

Red, Blue, Yellow, Gold, Silver and Crystal join FireRed, LeafGreen, Ruby,
Sapphire and Emerald.

### Fixed (tile audit)
- **Every tile touches only tiles it touches in the game's own caves.** All
  neighbouring tile pairs in the Underground and the Secret Base were checked
  against the pairs that occur in the game's cave maps: Red, Blue and Yellow
  (1,436,512 pairs) and Gold, Silver and Crystal (1,587,456 pairs, piece seams
  included) have none the game never draws.
- Room corners in Gen 1 and Gen 2 are picked by which tile the game puts
  beside and above its neighbours, so top corners wear the game's own cap
  pieces and block corners its own corner pieces, not a plain-rock notch.
- The Secret Base's PC cells are floor you cannot walk on (blocked by
  collision) instead of a rock stub the game's caves never draw.
- Gen 3: no stray second wall column two cells from the wall face, which the
  tileset draws as a map-border piece.
- Kanto Gear is checked in all 11 games: the store entry registers, the board
  goes to the second display in Separate mode and a touch digs.
  Known remainder: in Gen 3 about 1.5% of neighbouring tile pairs join a fill
  variant to a wall-edge piece in a way the game's caves do not; they look
  alike on screen.

### Added
- **Gold, Silver and Crystal.** The Underground is dressed in the game's own
  TILESET_CAVE (learned from Union Cave, Mt. Moon, Victory Road, Silver Cave
  and the rest), with each cell's own collision. Gen 2 draws a whole map as
  one picture, so the Underground is cut into 32x32-cell pieces and joined by the game's own map connections:
  walking from one piece to the next is a seamless crossing, like a route
  into a town, and the map name sign reads UNDERGROUND. The Mining Tools are
  in the KEY ITEMS pocket, SELECT runs the radar, START → MINING opens the
  kit, and your base's door is Union Cave's own way out. Your rival (Silver) is down there with a team he dug up
  (Aerodactyl, Kabutops, Omastar, Steelix, Donphan, Tyranitar); Gen 2 has no
  fossils to give, so the fossil Hiker trades stones and rocks instead.
- **Red, Blue and Yellow.** The Underground and the Secret Base are maps of
  Gen 1's own field, laid out from Platinum and dressed in the game's own
  CAVERN tiles (`lib/g1/cave.lua`). As in Gen 3, which tile goes where is
  learned from the game's own caves (Mt. Moon, Rock Tunnel, Victory Road,
  Cerulean Cave): the floor people stand on, the raised clifftops for the
  deep rock, and the rims around them, quarter by quarter so a wall one cell
  thick still gets a rim on every side and every corner closes.
- The **MINING TOOLS** key item in Gen 1: every Poké Mart sells it (one, ¥500),
  it is used from ITEM, and START → MINING opens the kit down there.
- Gen 1's own windows: the text box, YES/NO and the item-list box carry the
  kit, the traders and the mining board's words; the board itself is drawn at
  the window's resolution, by keys, mouse or touch.
- **Halls three cells across** in Red, Blue, Yellow, Gold, Silver and
  Crystal, where a trainer is one cell tall: two rows are taken from the
  middle of each of Platinum's five-cell halls, so the cave itself is
  smaller and its walls keep their thickness. The radar still shows
  Platinum's picture, with you in the right place on it.
- **Decorations keep their own pictures and colours** in the Game Boy games,
  in every palette mode: only their size changes, so they stand against the
  Game Boy trainer as they do against FireRed's. Shining walls, Spheres, the
  PC and boulders are the same pictures as in Gen 3.
- **Your base's door is a real cave entrance**, drawn into the wall with the
  game's own tiles: the cave mouth on Route 4 in Red, Blue and Yellow, Union
  Cave's way out in Gold, Silver and Crystal.
- **Your rival** takes Cynthia's place in Red, Blue and Yellow: he is down
  there digging, with his Champion picture, the final battle's music, and a
  team he dug up (Aerodactyl, Omastar, Kabutops, Golem, Rhydon, Dragonite,
  levels 70-75). Losing to him heals your team instead of blacking out.
- **Kanto Gear** works in every supported game (Gen 1, 2 and 3): its Diamond
  Digging app and the second-screen mining board are no longer FireRed and
  LeafGreen only.

### Changed
- **The shop rule, in every game:** a Poké Mart sells the Mining Tools
  whenever your Bag doesn't hold them, for any reason (tossed, lost, a save
  edited, an older version's trouble), one at a time, and never a second
  copy. Having bought them before no longer hides them from the shelf.
- Decorations are drawn to fill their footprint: a doll, a cushion or a
  small tool is drawn up to twice the DS size so it stands as big on its cell
  as a chair does. The cache rebuilds once for this.
- The Mining Tools' Bag icon is the size of the game's own item icons
  (24x24) instead of a large picture scaled down by each screen, so it no
  longer shows huge in WoobOS. Ruby, Sapphire and Emerald now show it in the
  Bag and shops instead of the Return arrow, and its description fits their
  narrower box.
- `lib/ui.lua`, `lib/mining.lua` and `lib/marks.lua` take the game's own
  windows and field objects from the caller, so Gen 1 and Gen 3 share the
  Underground's rules, menus, mining board and placement.

## [0.5.0] - 2026-12-14

- Walls: rockfaces are whole, with every corner present. Rubble tiles are no longer used as corners (FireRed/LeafGreen), and water or ledge tiles are no longer learned as cave rock (Ruby/Sapphire/Emerald).

The Underground is now a real cave of the game you are playing, and the mod
works in Ruby, Sapphire and Emerald as well as FireRed and LeafGreen.

### Added
- **Hoenn.** Ruby, Sapphire and Emerald are supported. The maps wear the played
  game's own map-id prefix (`RU_`, `SA_`, `EM_`), the traders are Hoenn's
  hiker, and the cave is dressed in Hoenn's cave art. (Emerald is still marked
  beta by the engine itself. Kanto Gear is a FireRed and LeafGreen feature, so
  the second-screen mining board stays there.)
- `lib/cave.lua`: reads how the game builds its own caves (Mt. Moon in
  FireRed and LeafGreen, Granite Cave in Hoenn) and builds the Underground and
  the Secret Base from the same pieces, with the game's real walls, floors
  and collision.

### Changed
- **No more 3D tunnels.** From the player's Platinum dump the mod now reads
  only the Underground's *layout* (which cells are open) and translates it
  into the played game's own cave tiles. Walls, occlusion, zoom, Free Roam,
  followers and sprite or tileset mods behave exactly as in any vanilla cave,
  and the cave's art can be swapped like any other map's.
- Secret Base goods are flat pictures (the models are rendered once into small
  sprites when the cache is built), placed as field objects. Boulders, the PC
  and your decorations stand on the base's floor like any other object.
- Shining walls are a sparkle, buried Spheres are small coloured Spheres, and
  your base's entrance is a dark doorway, all as field objects instead of
  overlays.
- Cynthia stays Cynthia in every game.
- Thick rock in FireRed and LeafGreen is filled with the sandy plateau tiles
  from Mt. Moon (two tiles, alternating by row) instead of the flat black void
  Mt. Moon uses for its deepest rock. Hoenn's rock is unchanged.
- Your base's entrance is the cave mouth the game itself puts on the
  overworld (the tile at Route 4's Mt. Moon entrance in FireRed and LeafGreen,
  Route 106's Granite Cave entrance in Hoenn), copied at runtime from your own
  ROM.
- Decorations stand on their footprint only; you can walk behind a tall one
  and it covers you, as any object would.
- The Platinum cache now holds the layout, the flat goods, the mining art,
  the radar and Cynthia. It is rebuilt once on first start after updating
  (smaller than before; the 3D land models are no longer kept).

### Removed
- The 3D renderer and the depth-sorted actor drawing of 0.4.2 (the engine's
  own cave drawing replaces both).

### Known
- Decoration pictures have a dark outline from the Platinum models.

## [0.4.21] - 2026-12-14

Hotfix. No change to how the mod plays; the Underground, saves and the Platinum
cache are exactly as in 0.4.2 (the cache is kept, not rebuilt).

### Changed
- Version 0.4.21, so the launcher's updater has a newer release to find from
  0.4.2 (0.4.21 is newer than 0.4.2: the third number is 21, not 2.1).
- README: what a GitHub Release needs for the updater to see it.

## [0.4.2] - 2026-12-14

### Fixed
- **Characters are hidden by walls in front of them.** In 0.4.1 the player,
  followers, traders and Cynthia were pasted over the tunnels, so they showed
  through walls. The engine now draws its characters into the tunnel scene
  with the depth buffer on, each with the depth of a board standing at its
  feet, so a wall in front hides the part of a character it covers and a
  character in the open cell beside a wall stays fully visible. This holds at
  any zoom and for every actor the field draws, other mods' included. If that
  drawing ever fails, the mod logs a warning and goes back to drawing
  characters flat, as 0.4.1 did.

### Changed
- The key item is called **Mining Tools** everywhere: the Bag, the shop, the
  START menu row, messages and docs (the menu row was "Explorer Kit"; its
  field-use name is now `mining_tools`).
- Saves that already bought the item: the old `DIAMOND_DIGGING` item is
  recognised wherever a save puts it back (bag, sidecar, SELECT shortcut),
  and a save that bought the Mining Tools but lost them is given them again.
- The camera's lift is lower (0.5, was 0.7), so tall walls cover less of the
  corridor in front of them.

## [0.4.1] - 2026-12-14

Checked against gen1recomp v0.4.12 plus the two commits after it (f39b91e3).

### Changed
- **The Underground is part of the game's own overworld.** It and the Secret
  Base are real field maps, so walking, running, collision, the camera and
  the overworld zoom are the game's own. Free Roam, follower Pokémon mods,
  WoobleDex species and player sprite mods such as Emerald Lens work down
  there, with none of them required.
- The 3D tunnels are drawn at full window resolution (0.4.0 drew at 240x160
  and stretched), lined up cell for cell with the field, as a render pipeline
  that is on only in the Underground and the Secret Base.
- **The game's own text boxes and menus**: every message, question and list
  uses FireRed's message box, YES/NO window, scrolling list and font. The
  Mining Tools is a row of the START menu; SELECT runs the radar.
- The key item is now **Mining Tools**, with the item id `MINING_TOOLS`
  (was `DIAMOND_DIGGING`). Saves from 0.4.0 and 0.3.x get the Mining Tools
  in place of the old item when they load, and a SELECT registration moves
  with it.
- The traders and Cynthia are field characters. Cynthia uses her Platinum
  overworld frames, with walking poses.
- The Secret Base is entered with A at its entrance and left through the
  doorway at the bottom.
- Using the Mining Tools takes you back to where you last stood in the
  Underground.

### Added
- **Kanto Gear on a second display**: with Gear set to SEPARATE SCREENS, the
  mining board moves to Gear's screen and is played by touch, as on the DS.
  A Diamond Digging app in Gear's Silph Store shows the Underground radar.
- **Touch and mouse mining**: tap or click a cell to dig, tap a tool to
  switch, tap the text box to go on.
- **Higher-resolution art**: textures and mining art are drawn from 4x
  Scale2x copies made from your dump, smoothly filtered.
- Options: Radar Map, Gear Screen.
- Sparkles mark shining walls; buried spheres and your base entrance are
  marked in the tunnels.

### Fixed
- The mining cursor always draws all four sides. The board was shrunk by
  5/6 at 240x160 and nearest-filtered, so one-pixel sides fell between
  pixels; it now draws at window resolution with sides at least two screen
  pixels thick.
- The fossil trader charges spheres again under the game's own shop loop.

### Removed
- The mod's own zoom setting (the game's zoom replaces it) and its own text
  and menu drawing.
- The cache is LZ4-compressed: about 3 MB instead of 35 MB raw.

## [0.4.0] - 2026-12-13

Checked against gen1recomp v0.4.12 plus the two commits after it (f39b91e3).

### Changed
- Now **Diamond Digging** (id `diamond_digging`), formerly Diamond
  Underground - FireRed. It conflicts with the old id, so only one runs.
  Saves carry over: the save data is the same.
- No game art ships with the mod. The Underground is built from your own
  Pokémon Platinum dump, a required import, into the mod's cache the first
  time it starts. That replaces about 1,000 bundled files (12 MB) with one
  bag icon.
- The Underground uses Platinum's models and art instead of Diamond's: the
  same map and mining art, Platinum's goods (the Cardboard Box is now a real
  box).
- Cynthia's battle picture and overworld sprite are her own, from Platinum.
  They replace the generated stand-ins.
- Gameplay data (goods, buried objects, weights and shapes) lives in
  `lib/data.lua`. The code moved into `lib/`, laid out like the
  engine's other mods.
- The Underground draws through the engine's game viewport, so letterboxing
  and window mods apply to it, and mouse clicks follow it.
- Bag transfers and messages say "Bag" rather than "FireRed Bag".

### Added
- **LeafGreen** support.
- Headless tests (`tests/run.lua`) that boot the mod through the engine's
  loader on both games and, with a dump, run the full build.

### Fixed
- The fossil trader no longer needs the game's item table while mods load.
- Leaving the Underground accepts any map the game knows, not only `FR_`
  ones.

## [0.3.18]

The last Diamond Underground - FireRed release. See this repository's history
for 0.3.x.
