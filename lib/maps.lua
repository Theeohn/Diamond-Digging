-- The Underground and the Secret Base as real maps of the game's own field.
--
-- The player walks them with the engine's movement and collision, so
-- anything that changes walking (Free Roam, running, follower Pokemon,
-- player sprite packs) works down here exactly as on the surface.  The
-- tiles are the game's own cave art, learned from its real caves by
-- lib/cave.lua; only Platinum's layout is used.
--
-- Underground: 480x480 cells, open where Platinum's collision is open.
-- Secret Base: 32x32 cells around the 12x12 room of land model 649, with
-- decorations and boulders blocking as they are placed.
local need = ...
return function(U, A, mod)
  local M = {}
  local Map = require('src.core.game3.map')
  local Layout = require('src.core.game3.layout_native')

  local BASE_W = 32
  -- the base room: open 10..21 x 10..21, the PC at (15..16, 12), and the
  -- doorway below it at (15..16, 22) that takes you back out
  M.BASE_DOOR = { { 15, 22 }, { 16, 22 } }
  M.BASE_START = { x = 15, y = 21 }

  local Cave = need('cave')()
  M.cave = Cave
  local pair, source
  local function tiles(game)
    if Cave.learned then return true end
    local ok, why = Cave.learn(game)
    if not ok then return false, why end
    source, pair = Cave.template, Cave.pair
    return true
  end

  local function mapDef(id, name, w, h, cells)
    local tl = source.midLayout
    return {
      id = id, name = name, width = w, height = h, pair = pair, tileset = source.tileset, native = true,
      environment = 'CAVE', kind = 'cave', mapType = source.mapType or 4, cave = source.cave or 0,
      music = source.music,
      showMapName = 0, weather = 0, bikingAllowed = 0, allowRunning = 1, allowEscaping = 0,
      connections = {}, warps = {}, objects = {}, coordEvents = {}, bgEvents = {}, mapScripts = {},
      midLayout = Layout.fromDecoded({ width = w, height = h, cells = cells,
        borderWidth = tl.borderWidth or 1, borderHeight = tl.borderHeight or 1,
        borderMids = tl.borderMids or { Cave.fill.mid } }, id, pair),
    }
  end

  -- Builds both maps into game.data.maps (once a session).  The Underground
  -- needs the Platinum cache; without it the call answers why not.
  function M.build(game)
    local maps = game.data.maps
    if maps[U.MAP] and maps[U.BASE] then return true end
    local ok, err = tiles(game)
    if not ok then return false, err end
    if A.state ~= 'ready' then return false, A.reason() end
    local okWorld, why = U:world(A)
    if not okWorld then return false, why end
    if not maps[U.MAP] then
      local w, h, col = U.map.width, U.map.height, U.collision
      local byte = string.byte
      local cells = Cave.dress(w, h, function(x, y) return byte(col, y * w + x + 1) == 1 end)
      maps[U.MAP] = mapDef(U.MAP, 'The Underground', w, h, cells)
    end
    if not maps[U.BASE] then
      local function open(x, y)
        local o = x >= 10 and x <= 21 and y >= 10 and y <= 21 and not ((x == 15 or x == 16) and y == 12)
        for _, d in ipairs(M.BASE_DOOR) do if d[1] == x and d[2] == y then o = true end end
        return o
      end
      maps[U.BASE] = mapDef(U.BASE, 'Secret Base', BASE_W, BASE_W, Cave.dress(BASE_W, BASE_W, open))
    end
    return true
  end

  -- Decorations and boulders block their cells in the base's live layout.
  function M.syncBase()
    local Collision = require('src.core.game3.collision')
    local game = require('src.core.game3.runtime')._game
    local def = game and game.data and game.data.maps[U.BASE]
    if not (def and def.midLayout) then return end
    local layout = def.midLayout
    local base = U.s and U.s.base
    local blocked = {}
    if base then
      for _, p in ipairs(base.boulders or {}) do
        for dy = 0, 1 do for dx = 0, 1 do blocked[(p.y + dy) * 1024 + p.x + dx] = true end end
      end
      for _, p in ipairs(base.decorations or {}) do
        local g = U.goods[p.id]
        for dy = 0, g.depth - 1 do for dx = 0, g.width - 1 do blocked[(p.y + dy) * 1024 + p.x + dx] = true end end
      end
    end
    -- drop overrides that no longer apply, add the new ones
    for key in pairs(layout.overrides) do
      if not blocked[key] then
        layout.overrides[key] = nil
        Collision.patchCell(U.BASE, def, key % 1024, math.floor(key / 1024))
      end
    end
    for key in pairs(blocked) do
      local x, y = key % 1024, math.floor(key / 1024)
      if not layout.overrides[key] then
        layout:applyOverride(x, y, Cave.floor.mid, Cave.wallColl, Cave.floorElev)
        Collision.patchCell(U.BASE, def, x, y)
      end
    end
  end

  -- ------------------------------------------------------------- people
  -- Cynthia's Platinum frames become an overworld sprite of the engine's
  -- own kind, so the field draws, faces and collides her like anyone else.
  M.CYNTHIA_GFX = 0x7D1D
  M.HIKER_GFX = 56 -- FireRed and LeafGreen share their object graphics ids; Hoenn's hiker is 55
  do
    local ok, Profile = pcall(require, 'src.core.game3.profile')
    if ok and Profile.active and (Profile.active() or {}).family == 'rse' then M.HIKER_GFX = 55 end
  end
  local cynthiaSprite
  local function installCynthia()
    local Ow = require('src.core.game3.ow_sprites')
    Ow._loaded = Ow._loaded or {}
    if not cynthiaSprite then
      local image = A.image('npc/cynthia.img')
      if not image then return false end
      local frames = math.floor(image:getWidth() / 32)
      local quads = {}
      for i = 0, frames - 1 do quads[i] = love.graphics.newQuad(i * 32, 0, 32, 32, image:getDimensions()) end
      cynthiaSprite = { graphicsId = M.CYNTHIA_GFX, image = image, quads = quads, width = 32, height = 32,
        frameCount = frames, drawOffY = 0 }
    end
    Ow._loaded[M.CYNTHIA_GFX] = cynthiaSprite
    return true
  end

  -- the engine resets its sprite table now and then; Cynthia goes back in
  function M.keepSprites()
    if cynthiaSprite then
      local Ow = require('src.core.game3.ow_sprites')
      Ow._loaded = Ow._loaded or {}
      Ow._loaded[M.CYNTHIA_GFX] = cynthiaSprite
    end
  end

  M.people = {} -- runtime object id -> { kind = 'vendor' | 'cynthia', vendor = v }
  local spawned = {}

  -- Spawns the traders and Cynthia on the Underground once it is the
  -- current map.  Runtime NPCs last the session and are re-made on load.
  function M.spawn()
    if Map.current ~= U.MAP or spawned[U.MAP] or not U.vendors then return end
    local Objects = require('src.core.game3.objects')
    spawned[U.MAP] = true
    for _, v in ipairs(U.vendors) do
      local id = Objects.addRuntimeObject(U.MAP, { x = v.x, y = v.y, graphicsId = M.HIKER_GFX, facing = 'down',
        movementType = 8, elevation = 3 }, mod.id)
      if id then M.people[id] = { kind = 'vendor', vendor = v } end
    end
    if installCynthia() and U.cynthia then
      local id = Objects.addRuntimeObject(U.MAP, { x = U.cynthia.x, y = U.cynthia.y, graphicsId = 16,
        facing = 'down', movementType = 8, elevation = 3 }, mod.id)
      if id then
        M.people[id] = { kind = 'cynthia' }
        if M.pin then M.pin(id, M.CYNTHIA_GFX) end
      end
    end
  end

  -- a new session (title screen, another save): spawn again on entry
  function M.reset()
    spawned, M.people = {}, {}
  end

  -- the record for a talked-to object, if it is one of ours
  function M.person(eo)
    local def = eo and eo.def
    local id = def and (def.publicId or def.id)
    return id and M.people[id] or nil
  end

  return M
end
