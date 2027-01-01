-- Diamond Digging: the Sinnoh Underground in Red, Blue, Yellow, Gold,
-- Silver, Crystal, FireRed, LeafGreen, Ruby, Sapphire, Emerald, HeartGold,
-- SoulSilver, Black and White, for the Gen1Recomp Deluxe project.
--
-- Buy Mining Tools once at a PokeMart, use them from the Bag, and the game
-- saves and takes you down; leaving brings you back where you were.  The
-- tunnels, goods, mining art and Cynthia are read from the player's own
-- Pokemon Platinum dump (a required import) into the mod's cache the first
-- time it starts; nothing from the games ships with the mod.
--
-- The Underground is a real map of the game's field: the engine walks the
-- player, follower Pokemon and every other character, zooms the view and
-- runs its text boxes and menus; this mod lays Platinum's tunnels out in
-- the played game's own cave tiles and adds the Underground's rules.
-- This file wires Gen 3; Red, Blue and Yellow are wired in lib/g1/main.lua,
-- Gold, Silver and Crystal in lib/g2/main.lua, HeartGold and SoulSilver (where
-- the Underground is Platinum's own, in 3D) in lib/g4/main.lua.
--
-- Layout:
--   lib/data.lua         goods, buried objects and their numbers (no art)
--   lib/assets.lua       builds and loads the cache from the Platinum dump
--   lib/rom/             the DS readers and the extractor that runs them
--   lib/core.lua         Underground state, mining, spheres, bases
--   lib/maps.lua         the Underground and Secret Base as field maps
--   lib/cave.lua         dresses a layout in the game's own cave art
--   lib/marks.lua        shining walls, Spheres, base furniture as field objects
--   lib/ui.lua           menus, traders and talk, in the game's own windows
--   lib/mining.lua       the mining minigame (keys, mouse, touch)
--   lib/hud.lua          the radar minimap and placement help
--   lib/gear.lua         Kanto Gear's second display, when it is there
--   lib/travel.lua       the Mining Tools key item and PokeMart stock
--   lib/fossil_shop.lua  fossil trades through the game's shop screen
--   lib/cynthia.lua      Cynthia's battle
--   lib/g1/              Red, Blue and Yellow: their caves, field objects and wiring
--   lib/g2/              Gold, Silver and Crystal's wiring (with lib/g1's cave and objects)
--   lib/g4/              HeartGold and SoulSilver: Platinum's own tunnels, room,
--                        decorations, people, music and battle, drawn smoothly
--   lib/g5/              Black and White: the same in Unova's field
--   lib/fossils.lua      the DS games: every fossil, each as likely
--   lib/native.lua       the engine's own hooks for Gen 1 to 3 under API 3
local mod = ...

-- ------- modules: mod:read + load (a mod folder is not on package.path)
local modules = {}
local function need(name)
  local hit = modules[name]
  if hit ~= nil then return hit end
  local source = mod:read("lib/" .. name .. ".lua")
  if not source then error("diamond_digging: lib/" .. name .. ".lua is missing -- reinstall the mod", 0) end
  local chunk, err = load(source, "=diamond_digging/lib/" .. name)
  if not chunk then error("diamond_digging: lib/" .. name .. " did not compile: " .. tostring(err), 0) end
  local value = chunk(need, mod)
  modules[name] = value == nil and true or value
  return modules[name]
end

-- the DS games need API 3; Gen 1 to 3 keep the handles they had
mod = need("native")

local A = need("assets")
local U = need("core").new(mod, need("data"))
A.check()

-- Red, Blue and Yellow have a field of their own kind
do
  local okV, GameVersion = pcall(require, 'src.core.GameVersion')
  local version = okV and GameVersion.get and GameVersion.get()
  if version and GameVersion.generation(version) == 1 then
    need("g1/main")(U, A, mod, need)
    return
  end
  if version and GameVersion.generation(version) == 2 then
    need("g2/main")(U, A, mod, need)
    return
  end
  if version and GameVersion.generation(version) == 4 then
    need("g4/main")(U, A, mod, need)
    return
  end
  if version and GameVersion.generation(version) == 5 then
    need("g5/main")(U, A, mod, need)
    return
  end
end

-- The Underground's maps wear the played game's own map-id prefix, which the
-- engine needs to treat them as maps of that game (FR_, EM_, ...).
do
  local okP, Profile = pcall(require, 'src.core.game3.profile')
  local prefix = okP and Profile.active and (((Profile.active() or {}).map or {}).prefixes or {})[1]
  if type(prefix) == 'string' and prefix ~= '' then
    U.MAP, U.BASE = prefix .. 'DIAMOND_UNDERGROUND', prefix .. 'DIAMOND_SECRET_BASE'
  end
end
local Map = require('src.core.game3.map')
local Runtime = require('src.core.game3.runtime')
local Warp = require('src.core.game3.warp')
local Game = require('src.core.Game3')
local Bag = require('src.core.game3.bag')
local Audio = require('src.core.game3.audio')
local Field = require('src.core.game3.field')
local Player = require('src.core.game3.player')
local Viewport = require('src.render.GameViewport')

-- ------- options (options.lua): Kanto Gear screen, minimap
local function option(key, default)
  local ok, v = pcall(function() return mod.options:get(key) end)
  if not ok or v == nil then return default end
  return v
end

-- Game3.saveGame rebuilds meta before writing.  Keep this mod's keys through
-- that rebuild; keeping them only in Schema.toSaveTable is too late.
local SaveData = require('src.core.SaveData')
local buildMeta = SaveData.buildMeta
SaveData.buildMeta = function(mods, previous, started)
  local meta = buildMeta(mods, previous, started)
  if type(previous) == 'table' then
    meta.diamondUnderground = previous.diamondUnderground
    meta.diamondDiggingPurchased = previous.diamondDiggingPurchased
  end
  return meta
end

local Maps = need('maps')(U, A, mod)
local Marks = need('marks')(U, A, mod)
Maps.pin = Marks.pin
Marks.cave = Maps.cave
local Hud = need('hud')(U, A)

local function ours(id) id = id or Map.current; return id == U.MAP or id == U.BASE end
local function gameNow() return Runtime._game end

local function sound(kind)
  local ids = { pick = 31, hammer = 20, rock = 7, found = 25, radar = 65, menu = 6 }
  if kind == 'alert' and Audio.playCry then pcall(Audio.playCry, 25, 0, 0)
  elseif ids[kind] and Audio.playSe then pcall(Audio.playSe, ids[kind]) end
end

local function warp(map, x, y, facing)
  local game = gameNow()
  if not game then return end
  local ok, err = Warp.request(nil, game, map, x, y, facing or 'down', { fade = true })
  if not ok then require('src.ui.game3.message').show('The way is blocked: ' .. tostring(err)) end
end

-- a find goes to the real Bag when the game has the item; a mod that adds
-- items to the game (WoobleDex's stones, plates and held items) makes more
local ItemsData = require('src.core.game3.items_data')
U.itemExists = function(key)
  local n = ItemsData.toNumericId(key)
  return n ~= nil and n ~= 0
end

local placement, placementNote
local UI, Mining, K, E
UI = need('ui')(U, {
  sound = sound,
  warp = warp,
  leave = function()
    local game = gameNow()
    local dest = game and U:returnLocation(game)
    if not dest then
      UI.say('This save has no recorded way back. Load your surface save and use the Mining Tools again.')
      return
    end
    warp(dest.map, dest.x, dest.y, dest.facing)
  end,
  exitBase = function()
    local x, y, f = U:exitBase()
    warp(U.MAP, x, y, f)
  end,
  baseChanged = function() Maps.syncBase() end,
  fossilShop = function() E:open(gameNow()) end,
  cynthiaBattle = function() K.battle(gameNow()) end,
  mine = function() Mining.start() end,
  place = function(id)
    placement = { id = id, x = math.max(10, math.min(21, U.s.bx or 15)), y = math.max(10, math.min(21, (U.s.by or 20) - 2)) }
    placementNote = nil
    Marks.cursor = placement
  end,
  transfer = function(id)
    local key = U:bagId(id)
    if not key then
      return false, ('There is no %s here. Keep it, or trade it Underground.'):format(UI.pretty(id))
    end
    local game = gameNow()
    game.session.bag = game.session.bag or Bag.new()
    if Bag.add(game.session.bag, key, 1) then return true, 'It was sent to your Bag.' end
    return false, 'Your Bag is full.'
  end,
})
K = need('cynthia')(U, A, UI.say)
E = need('fossil_shop')(U)
Mining = need('mining')(U, A, { pretty = UI.pretty, sound = sound })

local Gear = need('gear')(mod, {
  enabled = function() return option('gear_screen', true) ~= false end,
  underground = function() return ours() and U.collision ~= nil end,
  drawRadar = function(x, y, w, h) Hud.radar(x, y, w, h, 4, true) end,
})
Gear.register()

-- ------- maps: build ours on demand
local originalLoad = Map.load
Map.load = function(owner, game, id, opts)
  if ours(id) then
    if A.state ~= 'ready' then
      -- a save made down here, loaded before the cache finished: finish now
      A.check()
      while A.state == 'building' do A.pump(1) end
    end
    local ok, why = Maps.build(game)
    if not ok then
      if mod.log then pcall(mod.log, mod, 'warn', 'cannot build the Underground: %s', tostring(why)) end
      print('[diamond_digging] cannot build the Underground: ' .. tostring(why))
      -- no Underground to load: put the explorer back on the surface
      local dest = U.s and U:returnLocation(game)
      if dest then return originalLoad(owner, game, dest.map, { x = dest.x, y = dest.y, facing = dest.facing }) end
      error('Diamond Digging: ' .. tostring(why), 0)
    end
    U:state(game.session or Runtime.getSession())
  end
  local result = originalLoad(owner, game, id, opts)
  if id == U.MAP then Maps.spawn()
  elseif id == U.BASE then Maps.syncBase() end
  if ours(id) then Marks.sync(true) end
  return result
end

local Travel = need('travel')(U, Maps, A, warp)
Travel.kit = function() UI.kit() end

-- ------- the A button: shining walls, buried Spheres, the base entrance
local interact = Field.interact
Field.interact = function(game, ...)
  if Map.current == U.MAP and U.s and not Field.locked and not Player.moving
      and not (Runtime.uiBusy and Runtime.uiBusy()) then
    if UI.interact() then return true end
  end
  return interact(game, ...)
end

-- traders and Cynthia are the field's own objects; talking to one is ours
mod.hooks:wrap('world.talk', function(next, game, eo)
  local person = Maps.person(eo)
  if not person then return next(game, eo) end
  local Objects = require('src.core.game3.objects')
  pcall(Objects.facePlayer, eo.localId or (eo.def and eo.def.localId), game)
  if person.kind == 'vendor' then UI.trader(person.vendor) else UI.cynthia() end
end)

-- START: the Mining Tools joins the game's own menu down here
mod.hooks:wrap('ui.start_menu.items', function(next, game, items)
  items = next(game, items)
  if ours() and type(items) == 'table' then
    table.insert(items, 1, { label = 'MINING TOOLS', onSelect = function()
      require('src.ui.game3.start_menu').close(true)
      UI.kit()
    end })
  end
  return items
end)

-- SELECT: the radar, instead of a registered item, while down here
local registered = Game._handleRegisteredItem
Game._handleRegisteredItem = function(game, ...)
  local input = game.input
  if Map.current == U.MAP and input and input.wasPressed and input:wasPressed('select')
      and not Field.locked and not (Runtime.uiBusy and Runtime.uiBusy()) then
    UI.scan()
    return
  end
  return registered(game, ...)
end

-- ------- every frame
local lastSession
local originalUpdate = Game.fixedUpdate
Game.fixedUpdate = function(game, dt)
  dt = dt or 1 / 60
  if A.state == 'building' then A.pump() end
  if game.session ~= lastSession then
    lastSession = game.session
    Travel.migrateSession(game.session)
    Maps.reset()
    Mining.mine, placement, Marks.cursor = nil, nil, nil
    Marks.reset()
  end
  if game.phase == 'field' and ours() and U.s then
    Gear.pump(game, Mining)
    Marks.tick(love.timer.getTime())
    Maps.keepSprites()
    Marks.sync(placement ~= nil)
    Marks.pinAll()
    UI.radar = math.max(0, (UI.radar or 0) - dt)
    if Mining.active() then
      game.input:step()
      Mining.update(dt, game.input)
      if Runtime.pumpRtc then Runtime.pumpRtc(game, dt) end
      if Audio.pumpBgm then Audio.pumpBgm() end
      return
    end
    if placement then
      game.input:step()
      local input = game.input
      for dir, d in pairs(U.dirs) do
        if input:wasPressed(dir) then
          placement.x = math.max(10, math.min(21, placement.x + d[1]))
          placement.y = math.max(10, math.min(21, placement.y + d[2]))
        end
      end
      if input:wasPressed('b') then
        placement, Marks.cursor = nil, nil
      elseif input:wasPressed('a') then
        local ok, msg = U:placeGood(placement.id, placement.x, placement.y)
        if ok then
          placement, Marks.cursor = nil, nil
          Maps.syncBase()
          sound('found')
          UI.say(msg)
        else
          placementNote = msg
          sound('rock')
        end
      end
      if Audio.pumpBgm then Audio.pumpBgm() end
      return
    end
    U:sync(Map.current, Player.cellX, Player.cellY, Player.facing)
    -- the base's doorway: stepping into it takes you back out
    if Map.current == U.BASE and not Player.moving and Player.cellY >= 22 and not Warp.isBusy() then
      local x, y, f = U:exitBase()
      warp(U.MAP, x, y, f)
    end
  end
  return originalUpdate(game, dt)
end

local originalDraw = Game.draw
Game.draw = function(game)
  if game.phase == 'field' and ours() and Mining.active() and not Gear.owning then
    Viewport.begin(3)
    local w, h = Viewport.dimensions()
    Viewport.setTarget()
    local Display = require('src.core.game3.display')
    local s, ox, oy = Display.fit(w, h)
    Mining.draw(w, h, s, ox or 0, oy or 0)
    Viewport.finish(game)
    if game.touchControls then game.touchControls:draw() end
    return
  end
  return originalDraw(game)
end

-- the minimap, the radar pulse, the placement help, and (with the board on
-- Kanto Gear's screen) the mining text box
mod.hooks:wrap('render.hud', function(next, game, vp)
  local r = next(game, vp)
  if not (game and game.phase == 'field' and ours() and U.s and vp) then return r end
  if Mining.active() then
    if Gear.owning then
      local s, ox, oy = Hud.gba(vp)
      love.graphics.push('all')
      love.graphics.translate(ox, oy)
      love.graphics.scale(s, s)
      Mining.drawText(true)
      love.graphics.pop()
    end
    return r
  end
  local busy = Runtime.uiBusy and Runtime.uiBusy()
  Hud.draw(vp, {
    minimap = Map.current == U.MAP and not busy and option('minimap', true) ~= false,
    radar = UI.radar,
    help = placement and (placementNote or 'Arrows: move   A: place   B: cancel') or nil,
  })
  return r
end)

-- mouse and touch: the mining board
mod.hooks:wrap('input.pointer', function(next, game, ev)
  if not (Mining.active() and not Gear.owning and ours()) then return next(game, ev) end
  if ev.phase ~= 'pressed' then return true end
  local lx, ly, inside = Viewport.toLocal(ev.x, ev.y)
  if not inside then return true end
  local bx, by = Mining.toBoard(lx, ly)
  if bx then Mining.tap(bx, by) end
  return true
end)

mod.exports = { travel = Travel, assets = A, mining = Mining, ui = UI, gear = Gear, underground = U }
