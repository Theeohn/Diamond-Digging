-- The Underground and the Secret Base as maps of HeartGold and SoulSilver.
--
-- The two games and Platinum share a field: the same land files, models,
-- textures, heights, light tables and cameras.  So Platinum's own 15 by 15
-- pieces of Underground are given to the engine as they are (lib/rom/gen4.lua
-- only adds the one list HeartGold's layout has in addition), under numbers
-- its cartridge doesn't use, and it draws, lights and walks them like any cave
-- of Johto.
--
--   Maps[id]                 a row for each of the two maps
--   Cart:member(path, 9000+) Platinum's files
--   World                    which piece lies where, who stands there
--   Scene                    the decorations and the base's mouth, in 3D
return function(U, A, patch, state, HD)
  local M = { UNDERGROUND = 990, BASE = 991 }
  local AREA = 9000          -- member numbers from here up are ours
  local LIGHT = 9            -- the engine's own tables are 0 to 2
  local PIECE = 32

  local Cart = require('src.import.gen4.Cart')
  local Maps = require('src.core.game4.Maps')
  local World = require('src.core.game4.World')
  local Scene = require('src.core.game4.Scene')
  local Lighting = require('src.core.game4.field.Lighting')
  local MapNames = require('src.mods.gen4.MapNames')
  local Ids = require('src.mods.gen4.Ids')
  local Hud = require('src.core.game4.Hud')

  local names = { [M.UNDERGROUND] = 'DIAMOND_UNDERGROUND', [M.BASE] = 'DIAMOND_SECRET_BASE' }
  M.names = names
  local function ours(map) return names[map] ~= nil end
  M.ours = ours

  -- ------------------------------------------------------------ files
  local files = {}
  local function file(name)
    if files[name] == nil then files[name] = A.read('g4/' .. name) or false end
    return files[name] or nil
  end
  M.file = file
  -- path -> function(member number - AREA) -> bytes
  local shelves = {
    ['a/0/6/5'] = function(i) return file(('land_%d.bin'):format(i)) end,
    ['a/0/4/4'] = function() return file('tex.bin') end,
    ['a/0/7/0'] = function() return '\0\0\0\0' end, -- "no textures of its own", as caves have
    -- props, textures, no texture animation, indoor models, our light
    ['a/0/4/2'] = function() return '\40\35\40\35\255\255\0' .. string.char(LIGHT) end,
    ['a/1/4/8'] = function(i)
      if i < 1000 then return file(('good_%d.bin'):format(i)) end
      return file('hole_' .. ({ 'b', 'f', 'l', 'r' })[i - 999] .. '.bin')
    end,
  }
  M.shelves = shelves
  patch(Cart, 'member', function(original, cart, path, index)
    if type(index) == 'number' and index >= AREA then
      local shelf = shelves[path]
      local bytes = shelf and shelf(index - AREA)
      if bytes then return bytes end
    end
    return original(cart, path, index)
  end)
  M.AREA = AREA

  -- ------------------------------------------------------------ headers
  -- Union Cave's row: a cave, its battle scenery, its banner.  No wild
  -- Pokemon, Bicycle, Escape Rope, calls or radio this deep.
  local rows = {}
  for id in pairs(names) do
    local row = {}
    for k, v in pairs(Maps.all[99]) do row[k] = v end
    row.id, row.name, row.land, row.weather, row.camera, row.music = id, 'Underground', false, 0, 0, 1060
    row.matrix, row.area, row.indoors, row.kind = -1, AREA, false, 3
    row.bicycle, row.escapeRope, row.fly, row.callIn, row.callOut, row.radio = false, false, false, false, false, false
    row.tallPartner, row.noPartner = true, false
    rows[id] = row
  end
  function M.install()
    for id, row in pairs(rows) do
      Maps[id], Maps.all[id], MapNames[id], World.names[id] = row, row, names[id], row.name
    end
  end
  function M.uninstall()
    for id in pairs(rows) do Maps[id], Maps.all[id], MapNames[id], World.names[id] = nil, nil, nil, nil end
  end
  patch(Ids, 'mapNumber', function(original, name)
    for id, own in pairs(names) do if own == name then return id end end
    return original(name)
  end)
  patch(Hud, 'placeName', function(original, hud, map)
    if map == M.BASE then return 'Secret Base' end
    return ours(map) and 'Underground' or original(hud, map)
  end)

  -- ------------------------------------------------------------ where what lies
  local pieces = {}
  local function piece(map, x, z)
    if type(x) ~= 'number' or type(z) ~= 'number' then return nil end
    local cx, cz = math.floor(x / PIECE), math.floor(z / PIECE)
    if map == M.BASE then
      if cx ~= 0 or cz ~= 0 then return nil end
      pieces.room = pieces.room or { cx = 0, cz = 0, map = map, area = AREA, model = AREA + 649, altitude = 0 }
      pieces.room.covered = state.covered
      return pieces.room
    end
    local index = A.index and A.index.map
    if not index or cx < 0 or cz < 0 or cx >= index.chunksWide or cz >= index.chunksHigh then return nil end
    local i = cz * index.chunksWide + cx + 1
    local land = index.land[i]
    if land == 649 then return nil end -- the rooms kept for visitors' bases
    local cell = pieces[i]
    if not cell then
      cell = { cx = cx, cz = cz, map = map, area = AREA, model = AREA + land, altitude = 0 }
      pieces[i] = cell
    end
    return cell
  end
  function M.reset() pieces, files = {}, {} end

  patch(World, 'renderCell', function(original, world, map, x, z)
    if ours(map) then return piece(map, x, z) end
    return original(world, map, x, z)
  end)
  patch(World, 'cell', function(original, world, map, x, z)
    if ours(map) then return piece(map, x, z) end
    return original(world, map, x, z)
  end)
  -- Platinum marks some of the floor as ground that wild Pokemon live in
  patch(World, 'tile', function(original, world, map, x, z)
    local tile = original(world, map, x, z)
    if tile and ours(map) then return tile >= 0x8000 and 0x8000 or 0 end
    return tile
  end)
  patch(World, 'weather', function(original, world, map) return ours(map) and 0 or original(world, map) end)
  patch(World, 'camera', function(original, world, map) return ours(map) and rows[map].camera or original(world, map) end)
  patch(World, 'surroundings', function(original, world, map) if not ours(map) then return original(world, map) end end)
  patch(World, 'encounter', function(original, world, map, ...) if not ours(map) then return original(world, map, ...) end end)
  patch(World, 'warp', function(original, world, map, ...) if not ours(map) then return original(world, map, ...) end end)
  patch(World, 'roomExits', function(original, world, map) if not ours(map) then return original(world, map) end end)
  patch(World, 'warps', function(original, world, map) if ours(map) then return {} end return original(world, map) end)
  patch(World, 'bounds', function(original, world, map)
    if not ours(map) then return original(world, map) end
    if map == M.BASE then return 0, 0, PIECE, PIECE end
    return 0, 0, U.map.width, U.map.height
  end)
  -- who stands there: state.people(map), a list of the engine's own objects
  patch(World, 'allObjects', function(original, world, map)
    if not ours(map) then return original(world, map) end
    -- the engine's tests for a doorway look for the map's list of events
    world.events[map] = world.events[map] or { objects = {}, byId = {}, warps = {} }
    return state.people(map)
  end)
  patch(World, 'object', function(original, world, map, id)
    if not ours(map) then return original(world, map, id) end
    for _, o in ipairs(state.people(map)) do if o.id == id then return o end end
  end)
  patch(World, 'canStand', function(original, world, map, ...)
    if ours(map) then world.events[map] = world.events[map] or { objects = {}, byId = {}, warps = {} } end
    return original(world, map, ...)
  end)
  patch(World, 'step', function(original, world, map, ...)
    if ours(map) then world.events[map] = world.events[map] or { objects = {}, byId = {}, warps = {} } end
    return original(world, map, ...)
  end)

  -- ------------------------------------------------------------ light
  local light
  patch(Lighting, 'at', function(original, lighting, kind, seconds)
    if kind ~= LIGHT then return original(lighting, kind, seconds) end
    if light == nil then
      local ok, entries = pcall(Lighting.parse, file('light.txt') or '')
      light = ok and entries[1] or false
      if not ok then state.warn('light', entries) end
    end
    return light or original(lighting, 0, seconds)
  end)

  -- ------------------------------------------------------------ models
  local function good(scene, id) return scene:show('a/1/4/8', AREA + id) end
  local function models(scene, key, make)
    scene.diamondModels = scene.diamondModels or {}
    local parts = scene.diamondModels[key]
    if parts == nil then
      local ok, made = pcall(make)
      if not ok then state.warn('model ' .. key, made) end
      parts = ok and made or false
      scene.diamondModels[key] = parts
    end
    return parts or nil
  end

  -- The decorations stand on the room's floor as its props, and the mouth of a
  -- base on the piece it was drilled into.  Props count from the middle of
  -- their piece, in the field's units of sixteen to a tile.
  patch(Scene, 'land', function(original, scene, cell)
    local land = original(scene, cell)
    if not ours(cell.map) then return land end
    HD.dress(land.parts)
    for _, p in ipairs(land.diamond and land.props or {}) do HD.dress(p.parts) end
    if land.diamond ~= state.props then
      land.diamond, land.props = state.props, {}
    else return land end
    for _, p in ipairs(state.props and state.props[cell.map] or {}) do
      if p.x >= cell.cx * PIECE and p.x < (cell.cx + 1) * PIECE and p.z >= cell.cz * PIECE and p.z < (cell.cz + 1) * PIECE then
        local parts = models(scene, p.id, function() return good(scene, p.id) end)
        if parts then
          land.props[#land.props + 1] = { id = -1, parts = HD.dress(parts),
            x = p.x * 16 - cell.cx * 512 - 256, y = p.y or 0, z = p.z * 16 - cell.cz * 512 - 256 }
        end
      end
    end
    return land
  end)

  -- ------------------------------------------------------------ people
  -- A picture for the engine's `picture` of an object: 32 by 32 frames side by
  -- side, four for each direction, standing first.
  local first = { up = 0, down = 4, left = 8, right = 12 }
  local sheets = {}
  function M.person(who)
    local sheet = sheets[who]
    if not sheet then
      sheet = {}
      sheets[who] = sheet
    end
    return function(o)
      local key = (first[o.dir] or 4) + ({ [0] = 0, 1, 3 })[o.frame or 0]
      local pose = sheet[key]
      if pose == nil then
        local data = A.data('g4/' .. who .. '.img')
        pose = false
        if data then
          local frame = love.image.newImageData(32, 32)
          frame:paste(data, 0, 0, key * 32, 0, 32, 32)
          local image = love.graphics.newImage(frame)
          image:setFilter('nearest', 'nearest')
          pose = { image = image, width = 32, height = 32 }
        end
        sheet[key] = pose
      end
      return pose or nil
    end
  end

  return M
end
