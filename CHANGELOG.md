# Changelog

Format: [keep a changelog](https://keepachangelog.com/en/1.1.0/).
Version headings match `manifest.json`'s `version`.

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
