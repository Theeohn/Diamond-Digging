# Changelog

Format: [keep a changelog](https://keepachangelog.com/en/1.1.0/).
Version headings match `manifest.json`'s `version`.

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
