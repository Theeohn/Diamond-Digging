-- Diamond Digging: the Sinnoh Underground's digging, spheres and Secret
-- Bases in FireRed and LeafGreen, for the Gen1Recomp Deluxe project.
--
-- Buy Diamond Digging once at a PokeMart, use it from the Bag, and the game
-- saves and takes you down; leaving brings you back where you were.  The
-- tunnels, goods, mining art and Cynthia are read from the player's own
-- Pokemon Platinum dump (a required import) into the mod's cache the first
-- time it starts; nothing from the games ships with the mod.
--
-- Layout:
--   lib/data.lua         goods, buried objects and their numbers (no art)
--   lib/assets.lua       builds and loads the cache from the Platinum dump
--   lib/rom/             the DS readers: card, NARC, 2D and 3D formats, and
--                        the extractor that runs them
--   lib/core.lua         Underground state, map, mining, spheres, bases
--   lib/controller.lua   controls and menus
--   lib/render.lua       drawing
--   lib/travel.lua       the Diamond Digging key item and PokeMart stock
--   lib/fossil_shop.lua  fossil trades through the game's shop screen
--   lib/cynthia.lua      Cynthia's battle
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

local A = need("assets")
local U = need("core").new(mod, need("data"))
local Map = require('src.core.game3.map')
local Runtime = require('src.core.game3.runtime')
local Layout = require('src.core.game3.layout_native')
local Warp = require('src.core.game3.warp')
local Game = require('src.core.Game3')
local Bag = require('src.core.game3.bag')
local Audio = require('src.core.game3.audio')
local Viewport = require('src.render.GameViewport')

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

A.check()

local C, R, E
local K = need("cynthia")(U, A)

-- The Underground map: an 8x8 FireRed/LeafGreen cave stub the engine can
-- load and warp to; the mod draws and runs everything inside it.
local function build(game)
  if game.data.maps[U.MAP] then return end
  local source = assert(game.data.maps.FR_MT_MOON_1F or game.data.maps.FR_MT_MOON_B1F, 'Cave data is missing. Import the game again.')
  Map.ensureMidLayout(game, source.id or 'FR_MT_MOON_1F', source)
  local floor
  for _, c in ipairs(source.midLayout.cells) do if c.elev == 3 and c.coll == 0 then floor = c.mid; break end end
  assert(floor, 'No cave floor metatile found')
  local cells = {}
  for i = 1, 64 do cells[i] = { mid = floor, coll = 0, elev = 3 } end
  local pair = source.midLayout.pair or source.pair
  game.data.maps[U.MAP] = { id = U.MAP, name = 'The Underground', width = 8, height = 8, pair = pair, tileset = source.tileset, native = true,
    environment = 'CAVE', kind = 'cave', mapType = 4, cave = 0, music = source.music,
    showMapName = 0, weather = 0, bikingAllowed = 0, allowRunning = 1, allowEscaping = 0, connections = {}, warps = {}, objects = {}, coordEvents = {}, bgEvents = {}, mapScripts = {},
    midLayout = Layout.fromDecoded({ width = 8, height = 8, cells = cells, borderWidth = 1, borderHeight = 1, borderMids = { floor } }, U.MAP, pair) }
end

local function active(game)
  return game and game.phase == 'field' and game.session and game.session.map == U.MAP and not Warp.isBusy()
end

-- what the bag is called on this cartridge, for messages
local function gameLabel()
  local ok, Profile = pcall(require, 'src.core.game3.profile')
  local row = ok and Profile.active and Profile.active()
  return row and row.label or 'your game'
end

-- items that exist in FireRed and LeafGreen and can go to the real Bag
local TRANSFER = { HELIX_FOSSIL = true, DOME_FOSSIL = true, OLD_AMBER = true, EVERSTONE = true, THUNDER_STONE = true,
  FIRE_STONE = true, WATER_STONE = true, LEAF_STONE = true, MOON_STONE = true, SUN_STONE = true, STAR_PIECE = true,
  HEART_SCALE = true, REVIVE = true, MAX_REVIVE = true, HARD_STONE = true }

local function controller(game)
  U:state(game.session)
  if not C or C.session ~= game.session then
    C = need('controller')(U, {
      sound = function(kind)
        local ids = { pick = 31, hammer = 20, rock = 7, found = 25, radar = 65, menu = 6 }
        if kind == 'alert' and Audio.playCry then pcall(Audio.playCry, 25, 0, 0)
        elseif ids[kind] and Audio.playSe then pcall(Audio.playSe, ids[kind]) end
      end,
      save = function() return game:saveGame() end,
      leave = function()
        -- Do not carry a battle transition's dark frame back to the surface.
        K.clearBattleFade()
        local dest = U:returnLocation(game)
        if not dest then C:say('This older save has no recorded entry location. Load your surface quick-save and enter again using Diamond Digging.'); return end
        local ok, err = Warp.request(nil, game, dest.map, dest.x, dest.y, dest.facing, { fade = false })
        if not ok then C:say('Could not leave: ' .. tostring(err)) end
      end,
      fossilShop = function() E:open(game) end,
      cynthiaBattle = function() K.battle(game, C) end,
      transfer = function(id)
        local key = id:gsub('^MINING_TREASURE_', ''):gsub('^MINING_', '')
        if not TRANSFER[key] then
          return false, ('%s has no %s. Keep it in Treasures or trade it Underground.'):format(key:gsub('_', ' '):lower():gsub('^%l', string.upper), gameLabel())
        end
        game.session.bag = game.session.bag or Bag.new()
        if Bag.add(game.session.bag, key, 1) then return true, 'The item was sent to your Bag.' end
        return false, 'Your Bag is full.'
      end,
    })
    C.session = game.session; C.game = game; C.exchange = E
    U:seedSpots()
    if not U.s.intro then
      U.s.intro = true
      C:say('Welcome to the Underground! Your Explorer Kit has mining tools and a Digger Drill. Look for shining walls, or press SELECT to scan. START opens your kit and the exit.')
    end
  end
  return C
end

-- Loading the Underground map places the player in the mod's own world.
local originalLoad = Map.load
Map.load = function(owner, game, id, opts)
  if id == U.MAP then
    build(game)
    if A.state ~= 'ready' then A.check() end
    -- a save made Underground needs the world before its state
    if A.state == 'ready' then U:world(A) end
    U:state(game.session or Runtime.getSession())
    local copy = {}
    for k, v in pairs(opts or {}) do copy[k] = v end
    copy.x, copy.y, copy.facing = 4, 4, 'down'
    return originalLoad(owner, game, U.MAP, copy)
  end
  return originalLoad(owner, game, id, opts)
end

local Travel = need('travel')(U, build, A)
E = need('fossil_shop')(U)

-- Underground frames run the mod's own loop; every frame also spends a few
-- milliseconds building the cache until it is ready.
local originalUpdate = Game.fixedUpdate
Game.fixedUpdate = function(game, dt)
  if A.state == 'building' then A.pump() end
  if K.active() then
    game.input:step()
    -- Battle needs Runtime's UI, transition, fade and field-lock updates.
    return Runtime.update(dt or 1 / 60)
  end
  if active(game) then
    if A.state ~= 'ready' or not U.collision then
      -- a save made Underground, loaded before the cache is ready: wait
      if A.state == 'ready' then U:world(A) end
      game.input:step()
      return
    end
    local c = controller(game); game.input:step()
    if game.input.softResetStep and game.input:softResetStep() then
      E:close(); game.input:reset(); game:returnToTitle(); C = nil; return
    end
    if E:isOpen() then E:tick(game.input) else c:tick(dt or 1 / 60, game.input) end
    if Runtime.pumpRtc then Runtime.pumpRtc(game, dt or 1 / 60) end
    if Audio.pumpBgm then Audio.pumpBgm() end
    return
  end
  return originalUpdate(game, dt)
end

local function waiting(w, h)
  local g = love.graphics
  g.setColor(.03, .03, .05); g.rectangle('fill', 0, 0, w, h)
  g.setColor(1, 1, .9)
  g.printf(A.reason(), w * .1, h * .45, w * .8, 'center')
end

local originalDraw = Game.draw
Game.draw = function(game)
  if K.active() then
    local Display = require('src.core.game3.display')
    return Display.present(game, love.graphics.getDimensions())
  end
  if active(game) then
    Viewport.begin(3)
    local w, h = Viewport.dimensions()
    Viewport.setTarget()
    if A.state == 'ready' and U.collision then
      local c = controller(game)
      R = R or need('render')(A, U)
      R.target = Viewport.target()
      R:draw(c, w, h)
    else
      waiting(w, h)
    end
    Viewport.finish(game)
    if game.touchControls then game.touchControls:draw() end
    return
  end
  return originalDraw(game)
end

local originalMouse = Game.mousepressed
Game.mousepressed = function(game, x, y, button, istouch)
  if active(game) and R and R.scale and button == 1 then
    if E:isOpen() then return end
    local lx, ly, inside = Viewport.toLocal(x, y)
    if not inside then return end
    local c = controller(game); local px, py = R:inputPoint(lx, ly, c)
    if px then c:click(px, py) end
    return
  end
  return originalMouse(game, x, y, button, istouch)
end

mod.exports = { travel = Travel, assets = A }
