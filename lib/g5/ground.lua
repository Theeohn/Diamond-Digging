-- The Underground and the Secret Base as maps of Black and White.
--
-- Unova's field draws the same kind of 3D models as Platinum's, but keeps its
-- maps in another shape: a "zone" has a matrix of 32 by 32 tile blocks, and a
-- block is one file with a model, a grid of tiles and a list of buildings.  So
-- each of Platinum's pieces of Underground is put into such a block here, as it
-- is, and the engine draws, lights and walks it like a cave of Unova.
--
--   Field:zone, cell, block   our two zones, which piece lies where
--   Field:tile, actors        what can be walked on, who stands there
--   Scene:block               the decorations and the base's mouth, in 3D
--   Light                     the Underground's own light
return function(U, A, patch, state, HD)
  local M = { UNDERGROUND = 'zone:9990', BASE = 'zone:9991' }
  local AREA = 9990           -- a set of textures no cartridge has
  local PIECE = 32
  local FIRST, ROOM = 10000, 10900 -- numbers for our blocks: one for each place
  local ids = { [M.UNDERGROUND] = 9990, [M.BASE] = 9991 }
  local byId = { [9990] = M.UNDERGROUND, [9991] = M.BASE }

  local Binary = require('src.import.gen5.Binary')
  local Field = require('src.core.game5.Field')
  local Maps = require('src.core.game5.field.Maps')
  local Scene = require('src.core.game5.field.Scene')
  local Light = require('src.core.game5.field.Light')
  local Script = require('src.core.game5.script.Script')
  local Services = require('src.core.game5.Services')
  local Story = require('src.core.game5.Story')

  local function ours(map) return ids[map] ~= nil end
  M.ours = ours
  function M.id(map) return 'ZONE_' .. ids[map] end

  -- ------------------------------------------------------------ files
  local files = {}
  local function file(name)
    if files[name] == nil then files[name] = A.read('g4/' .. name) or false end
    return files[name] or nil
  end
  M.file = file

  local char, floor = string.char, math.floor
  local function u32(v) return char(v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216) % 256) end
  local function u32at(s, at)
    local a, b, c, d = s:byte(at + 1, at + 4)
    return a + b * 256 + c * 65536 + d * 16777216
  end
  -- A tile of Unova's grid is eight bytes: its slope, its terrain and its flags.
  -- The Underground is level, and a tile is either rock or floor.
  local OPEN, SHUT = '\1\0\0\0\0\0\0\0', '\1\0\0\0\0\0\1\0'
  -- Platinum's land (as lib/rom/gen4.lua keeps it): four sizes, a list of sounds
  -- and then the tiles, the buildings, the model and the heights
  local function pack(land)
    local tiles, props, model = u32at(land, 0), u32at(land, 4), u32at(land, 8)
    local at = 16 + 4
    local grid = {}
    for i = 0, 1023 do grid[i + 1] = land:byte(at + i * 2 + 2) >= 128 and SHUT or OPEN end
    local body = land:sub(at + tiles + props + 1, at + tiles + props + model)
    body = body .. ('\0'):rep(-#body % 4)
    local first = 20 + #body
    local last = first + 4 + 8192
    return 'WB\3\0' .. u32(20) .. u32(first) .. u32(last) .. u32(0) .. body .. '\32\0\32\0' .. table.concat(grid) .. u32(0)
  end
  local function wrap(model) -- a block that is nothing but a model
    model = model .. ('\0'):rep(-#model % 4)
    local first = 20 + #model
    return 'WB\3\0' .. u32(20) .. u32(first) .. u32(first + 4 + 8192) .. u32(0) .. model .. '\32\0\32\0' .. OPEN:rep(1024) .. u32(0)
  end

  -- ------------------------------------------------------------ zones
  local zones, sources = {}, {}
  function M.reset() files, zones, sources = {}, {}, {} end
  local function chunks()
    local map = A.index and A.index.map
    return map and map.chunksWide or 15, map and map.chunksHigh or 15
  end
  local function zone(field, map)
    if not zones[map] then
      local wide, high = chunks()
      if map == M.BASE then wide, high = 1, 1 end
      -- a battle down here looks like one in Wellspring Cave
      local scenery = 0
      for id = 0, field.zoneCount - 1 do
        if field.headers.u8(id * 48 + 26) == 53 then
          local like = field:zone(field:mapName(id))
          if like then scenery = like.background break end
        end
      end
      zones[map] = { id = ids[map], area = AREA, indoor = true, matrix = { width = wide, height = high },
        script = 65535, init = 65535, text = 0, music = 0, songs = { 0, 0, 0, 0 }, place = 53, parent = 0, weather = 0,
        background = scenery, cycling = false, fly = false, rideMusic = false,
        escape = true, -- (keeps the way out of a cave above: nothing leads out from here, see Services.exit)
        events = 65535, x = 0, y = 0, startHeight = 0, warpCount = 0, white = field.cart.version == 'white',
        actors = {}, list = {}, warps = {}, signs = {}, triggers = {}, stages = {} }
    end
    return zones[map]
  end
  function M.install(field)
    for map, id in pairs(ids) do field.ids[map], field.byZone[id] = id, map end
  end
  function M.uninstall(field)
    for map, id in pairs(ids) do field.ids[map], field.byZone[id] = nil, nil end
  end

  patch(Field, 'zone', function(original, field, map)
    if ours(map) then return zone(field, map) end
    return original(field, map)
  end)
  local function landOf(index)
    if index == ROOM then return 649 end
    local map = A.index and A.index.map
    return map and map.land[index - FIRST]
  end
  patch(Field, 'cell', function(original, field, p, cx, cy)
    if not ours(p.map) then return original(field, p, cx, cy) end
    if p.map == M.BASE then
      if cx == 0 and cy == 0 then return ROOM, ids[p.map] end
      return nil
    end
    local wide, high = chunks()
    if cx < 0 or cy < 0 or cx >= wide or cy >= high then return nil end
    local index = FIRST + cy * wide + cx + 1
    local land = landOf(index)
    if not land or land == 649 then return nil end -- the rooms kept for visitors' bases
    return index, ids[p.map]
  end)
  patch(Field, 'block', function(original, field, index)
    if type(index) ~= 'number' or index < FIRST then return original(field, index) end
    local land = landOf(index)
    if not land then return nil end
    if sources[land] == nil then
      local bytes = file(('land_%d.bin'):format(land))
      local ok, made = pcall(function() return bytes and Maps.parse(pack(bytes), index) end)
      sources[land] = ok and made or false
      if not ok then state.warn('the tunnels', made) end
    end
    return sources[land] or nil
  end)
  patch(Field, 'preset', function(original, field, p)
    if ours(p.map) then return field:lens(0) end -- the camera of nearly all of Unova
    return original(field, p)
  end)
  patch(Field, 'confine', function(original, field, p, x, y)
    if ours(p.map) then return x, y end
    return original(field, p, x, y)
  end)
  patch(Field, 'surroundings', function(original, field, p, ...) if not ours(p.map) then return original(field, p, ...) end end)

  -- ------------------------------------------------------------ tiles and people
  -- who stands there: state.people(map), a list of the engine's own actors
  patch(Field, 'actors', function(original, field, p)
    if ours(p.map) then return state.people(p.map) end
    return original(field, p)
  end)
  patch(Field, 'objectAt', function(original, field, p, x, y, rail)
    if not ours(p.map) then return original(field, p, x, y, rail) end
    for _, o in ipairs(state.people(p.map)) do
      if not o.passable and o.x == x and o.y == y then return o end
    end
  end)
  patch(Field, 'tile', function(original, field, p, x, y, rail)
    if not ours(p.map) then return original(field, p, x, y, rail) end
    if type(x) ~= 'number' or type(y) ~= 'number' or x % 1 ~= 0 or y % 1 ~= 0 or x < 0 or y < 0 then return 'wall' end
    local index = field:cell(p, floor(x / PIECE), floor(y / PIECE))
    local block = index and field:block(index)
    if not block or block.r.u16(block.grid + (x % 32 + y % 32 * 32) * 8 + 6) % 2 == 1 then return 'wall' end
    if p.map == M.BASE and state.covered and state.covered[x + y * 32] then return 'wall' end
    if field:objectAt(p, x, y) then return 'actor' end
    return 'floor'
  end)

  -- nothing of a zone's own happens there
  for _, key in ipairs({ 'enter', 'arrive' }) do
    patch(Script, key, function(original, g, z, fresh, landing)
      if not (z and byId[z.id]) then return original(g, z, fresh, landing) end
      if landing then g:place(landing) end
      return true
    end)
  end
  patch(Services, 'exit', function(original, g, ...)
    if g.player and ours(g.player.map) then return nil end -- no Escape Rope, no Dig
    return original(g, ...)
  end)

  -- ------------------------------------------------------------ light
  -- Platinum keeps it as text: when an entry ends, then four lamps (on, color,
  -- direction) and the colors of a surface
  local function direction(n)
    local v = floor(math.max(-4096, math.min(4096, n)) / 8)
    return ((v + 512) % 1024 - 512) / 512
  end
  local function entries(text)
    local rows = {}
    for line in text:gmatch('[^\r\n]+') do
      local row = {}
      for n in line:gmatch('%-?%d+') do row[#row + 1] = tonumber(n) end
      rows[#rows + 1] = row
    end
    local found = { lights = {} }
    for i = 1, 4 do
      local f = assert(rows[i + 1], 'the light is cut short')
      local on = f[1] == 1
      found.lights[i] = { color = on and { f[2], f[3], f[4] } or { 0, 0, 0 },
        dir = on and { direction(f[5]), direction(f[6]), direction(f[7]) } or { 0, 0, 0 } }
    end
    found.diffuse, found.ambient, found.emission = rows[6], rows[7], rows[9]
    assert(found.emission and #found.emission == 3, 'the light is cut short')
    return found
  end

  local light, entry
  local function lit()
    if light == nil then
      local ok, made = pcall(entries, file('light.txt') or '')
      light = false
      if ok then
        entry = made
        light = {}
        for i = 1, 4 do
          local l = entry.lights[i]
          local x, y, z = l.dir[1], l.dir[2], l.dir[3]
          local len = math.sqrt(x * x + y * y + z * z)
          light[i] = { on = l.color[1] + l.color[2] + l.color[3] > 0, color = l.color,
            dir = len > 0 and { x / len, y / len, z / len } or { 0, 0, 0 } }
        end
      else state.warn('light', made) end
    end
    return light or nil
  end
  patch(Light, 'current', function(original, field, p, season, time)
    return ours(p.map) and lit() or original(field, p, season, time)
  end)
  patch(Light, 'outdoors', function(original, field, z, ...)
    if byId[z.id] then return false end
    return original(field, z, ...)
  end)
  patch(Light, 'member', function(original, field, z, ...)
    if byId[z.id] then return 0 end
    return original(field, z, ...)
  end)

  -- ------------------------------------------------------------ models
  local draw -- the engine's own Scene:block
  local function nothing() end
  -- The meshes of a model, made by the engine as if it were a piece of land: it
  -- asks a cartridge for the area's textures, and here gets those of the model
  -- (or of the tunnels).
  local function meshes(scene, key, model, textures)
    scene.diamondModels = scene.diamondModels or {}
    local parts = scene.diamondModels[key]
    if parts == nil then
      local ok, made = pcall(function()
        local source = Maps.parse(wrap(assert(model, 'missing')), 0)
        local set = scene.diamondSets and scene.diamondSets[textures or key]
        local stage = setmetatable({ season = 1, blocks = {}, textures = { [AREA] = set }, banks = { [AREA] = set and nothing },
          field = { indoorBase = AREA, block = function() return source end },
          cart = setmetatable({ member = function(_, path, id)
            if path == 'a/0/1/4' then return textures and file(textures) or model end
            return scene.cart:member(path, id)
          end }, { __index = scene.cart }) }, { __index = scene })
        local parts = draw(stage, 1, { id = ids[M.UNDERGROUND], area = AREA, indoor = true }, {})[1].parts
        scene.diamondSets = scene.diamondSets or {}
        scene.diamondSets[textures or key] = stage.textures[AREA]
        return parts
      end)
      if not ok then state.warn('model ' .. key, made) end
      parts = ok and made or false
      if parts and lit() then
        -- Platinum's light says what the walls and floors are made of
        for _, part in ipairs(parts) do
          part.diffuse, part.ambient, part.emission = entry.diffuse, entry.ambient, entry.emission
        end
      end
      scene.diamondModels[key] = parts
    end
    return parts and HD.dress(parts) or nil
  end
  local function good(scene, id)
    local name = id < 1000 and ('good_%d.bin'):format(id) or 'hole_' .. ({ 'b', 'f', 'l', 'r' })[id - 999] .. '.bin'
    return meshes(scene, id, file(name))
  end

  patch(Scene, 'block', function(original, scene, index, z, p)
    draw = original
    if type(index) ~= 'number' or index < FIRST then return original(scene, index, z, p) end
    local land = landOf(index)
    local source = land and scene.field:block(index)
    if not source then return {} end
    local r = source.r
    local parts = meshes(scene, 'land' .. land, r.sub(r.u32(4), r.u32(8) - r.u32(4)), 'tex.bin')
    if not parts then return {} end
    local block = { { parts = parts, x = 0, y = 0, z = 0, angle = 0 } }
    local map = index == ROOM and M.BASE or M.UNDERGROUND
    local wide = chunks()
    local cx = index == ROOM and 0 or (index - FIRST - 1) % wide
    local cz = index == ROOM and 0 or floor((index - FIRST - 1) / wide)
    -- The decorations stand on the room's floor, and the mouth of a base on the
    -- piece it was drilled into.  They count from the middle of their piece, in
    -- the field's units of sixteen to a tile.
    for _, q in ipairs(state.props and state.props[map] or {}) do
      if q.x >= cx * PIECE and q.x < (cx + 1) * PIECE and q.z >= cz * PIECE and q.z < (cz + 1) * PIECE then
        local own = good(scene, q.id)
        if own then
          block[#block + 1] = { parts = own, angle = 0,
            x = q.x * 16 - cx * 512 - 256, y = q.y or 0, z = q.z * 16 - cz * 512 - 256 }
        end
      end
    end
    return block
  end)

  -- ------------------------------------------------------------ people
  -- A picture for the engine's `picture` of an actor: 32 by 32 frames side by
  -- side, four for each direction, standing first.
  local first = { up = 0, down = 4, left = 8, right = 12 }
  local sheets = {}
  function M.person(who)
    local sheet = sheets[who] or {}
    sheets[who] = sheet
    return function(o)
      local key = (first[o.dir] or 4) + ({ [0] = 0, 1, 3 })[(o.frame or 0) % 3]
      local pose = sheet[key]
      if pose == nil then
        local data = A.data('g4/' .. who .. '.img')
        pose = false
        if data then
          local frame = love.image.newImageData(32, 32)
          frame:paste(data, 0, 0, key * 32, 0, 32, 32)
          local image = love.graphics.newImage(frame)
          image:setFilter('nearest', 'nearest')
          pose = { image = image, width = 32, height = 32, feet = 29 }
        end
        sheet[key] = pose
      end
      return pose or nil
    end
  end

  return M
end
