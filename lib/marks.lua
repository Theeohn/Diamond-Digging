-- Everything that sits on the Underground's floor and walls, as the
-- field's own objects: shining walls, buried Spheres, your base's door,
-- the base's PC, boulders and decorations.  They are drawn, sorted and
-- hidden behind walls by the engine like any other object.
--
-- Pictures come from two places: small shapes drawn here in code (sparkle,
-- Spheres, PC), and pictures read from the player's own games: the
-- decorations the importer flattened from the Platinum dump, and the cave
-- mouth of the played game's overworld for the base's door.  Nothing is
-- shipped.
--
-- What stands where is decided here for every game; how a picture becomes
-- one of the field's objects is the game's own business, so that part is a
-- backend: Gen 3's (below) by default, or lib/g1/field.lua's for Red, Blue
-- and Yellow.  A backend has:
--   install(key, imageData, frames, frameWidth, kind) -> sprite id
--   keep()                     put our sprites back if the engine dropped them
--   current() -> map id        the map the player is on
--   add(mapId, x, y, sprite, kind) -> object id
--   remove(id)
--   door() -> imageData|nil    the game's own cave mouth (none: the game
--                              draws the door into the map itself)
--   tick(t)                    animate the sparkle
--   scale                      (optional) decorations' size against Gen 3's
return function(U, A, mod, backend)
  local M = {}
  local sprites = {} -- cache key -> sprite id
  local B = backend

  -- ----------------------------------------------------- Gen 3's objects
  if not B then
    B = {}
    local GFX0 = 0x7D30 -- graphics ids this mod hands out; Cynthia is 0x7D1D
    local nextGfx = GFX0
    local registry = {} -- graphics id -> the sprite record handed to the engine
    function B.install(_, data, frames, width)
      local image = love.graphics.newImage(data)
      local Ow = require('src.core.game3.ow_sprites')
      Ow._loaded = Ow._loaded or {}
      local gid = nextGfx
      nextGfx = nextGfx + 1
      local quads = {}
      local height = data:getHeight()
      for i = 0, frames - 1 do quads[i] = love.graphics.newQuad(i * width, 0, width, height, image:getDimensions()) end
      registry[gid] = { graphicsId = gid, image = image, quads = quads, width = width, height = height,
        frameCount = frames, drawOffY = 0, inanimate = true }
      Ow._loaded[gid] = registry[gid]
      return gid
    end
    -- the engine can reset its sprite table (a new map's sheets); ours go back in
    function B.keep()
      local Ow = require('src.core.game3.ow_sprites')
      Ow._loaded = Ow._loaded or {}
      for gid, spec in pairs(registry) do if Ow._loaded[gid] ~= spec then Ow._loaded[gid] = spec end end
    end
    function B.current() return require('src.core.game3.map').current end
    -- The engine maps any object graphics id past the game's own table back
    -- to a stock character, so our objects are made with a plain id and given
    -- their own once they exist (M.pinAll, every frame).
    function B.add(mapId, x, y, gid)
      local Objects = require('src.core.game3.objects')
      local id = Objects.addRuntimeObject(mapId, { x = x, y = y, graphicsId = 16, facing = 'down',
        movementType = 8, elevation = 3 }, mod.id)
      if id then M.pin(id, gid) end
      return id
    end
    function B.remove(id)
      require('src.core.game3.objects').removeRuntimeObject(id, mod.id)
      M.pin(id, nil)
    end
    -- your base's door: the game's own cave mouth, as it stands on the
    -- overworld (the tile at the warp into Mt. Moon or Granite Cave), copied
    -- from the player's own tileset when needed
    function B.door()
      local Cave = M.cave
      local e = Cave and Cave.entrance
      if not e then return nil end
      local ok, Native = pcall(require, 'src.core.game3.tileset_native')
      local ts = ok and Native.get and Native.get(e.pair) or nil
      local slot = ts and ts.midToSlot and ts.midToSlot[e.mid]
      if not (slot and ts.imageData) then return nil end
      local cols = ts.cols or 16
      local x0, y0 = (slot % cols) * 16, math.floor(slot / cols) * 16
      local d = love.image.newImageData(16, 16)
      for y = 0, 15 do
        for x = 0, 15 do
          local r, g, b = ts.imageData:getPixel(x0 + x, y0 + y)
          d:setPixel(x, y, r, g, b, 1)
          if ts.overImageData then
            local r2, g2, b2, a2 = ts.overImageData:getPixel(x0 + x, y0 + y)
            if a2 > 0.5 then d:setPixel(x, y, r2, g2, b2, 1) end
          end
        end
      end
      return d
    end
    -- the sparkle breathes: its one drawn frame steps through four
    function B.tick(t)
      local Ow = require('src.core.game3.ow_sprites')
      local gid = sprites.sparkle
      local spr = gid and Ow._loaded and Ow._loaded[gid]
      if spr and spr.quads then
        local f = math.floor(t * 6) % 4
        local q = spr.quads
        if not spr.frames then spr.frames = { q[0], q[1], q[2], q[3] } end
        q[0] = spr.frames[f + 1]
      end
    end
  end

  local pinned = {} -- object id -> graphics id (Gen 3)
  function M.pin(objectId, gfx) pinned[objectId] = gfx end
  function M.pinAll()
    if next(pinned) == nil then return end
    local ok, Objects = pcall(require, 'src.core.game3.objects')
    if not ok or not Objects._byId then return end
    for _, eo in pairs(Objects._byId) do
      local id = eo.def and eo.def.id
      local gfx = id and pinned[id]
      if gfx and eo.graphicsId ~= gfx then eo.graphicsId = gfx end
    end
  end

  -- ----------------------------------------------------- drawn in code
  local function canvas(w, h) return love.image.newImageData(w, h) end
  local function plot(d, x, y, r, g, b, a)
    if x >= 0 and y >= 0 and x < d:getWidth() and y < d:getHeight() then d:setPixel(x, y, r, g, b, a or 1) end
  end
  local function disc(d, cx, cy, rad, r, g, b)
    for y = -rad, rad do
      for x = -rad, rad do
        if x * x + y * y <= rad * rad + rad * 0.4 then plot(d, cx + x, cy + y, r, g, b) end
      end
    end
  end

  -- a four-pointed glint, four frames growing and fading
  local function sparkleImage()
    local d = canvas(64, 16)
    local sizes = { 3, 5, 6, 4 }
    for f = 0, 3 do
      local cx, cy, n = f * 16 + 8, 7, sizes[f + 1]
      for i = -n, n do
        local a = 1 - math.abs(i) / (n + 1)
        plot(d, cx + i, cy, 1, 1, 0.75, a)
        plot(d, cx, cy + i, 1, 1, 0.75, a)
      end
      plot(d, cx, cy, 1, 1, 1, 1)
      for _, o in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
        plot(d, cx + o[1], cy + o[2], 1, 0.95, 0.6, 0.55)
      end
    end
    return d
  end

  local COLORS = {
    red = { 0.86, 0.22, 0.2 }, blue = { 0.27, 0.43, 0.92 }, green = { 0.25, 0.74, 0.34 },
    prism = { 0.95, 0.8, 0.95 }, pale = { 0.93, 0.89, 0.85 },
  }
  local function sphereImage(color)
    local d = canvas(16, 16)
    local c = COLORS[color] or COLORS.pale
    disc(d, 8, 10, 4, c[1] * 0.45, c[2] * 0.45, c[3] * 0.45) -- rim
    disc(d, 8, 10, 3, c[1], c[2], c[3])
    if color == 'prism' then
      plot(d, 6, 10, 0.5, 0.9, 1); plot(d, 7, 12, 1, 0.9, 0.5); plot(d, 9, 9, 0.7, 1, 0.7)
    end
    plot(d, 7, 8, 1, 1, 1); plot(d, 8, 8, 1, 1, 1, 0.8) -- glint
    for x = 5, 11 do plot(d, x, 14, 0, 0, 0, 0.25) end -- shadow
    return d
  end

  -- a PC on its stand, two cells wide
  local function pcImage()
    local d = canvas(32, 24)
    for y = 0, 23 do
      for x = 2, 29 do plot(d, x, y, 0.62, 0.64, 0.7) end
    end
    for y = 2, 15 do
      for x = 5, 26 do plot(d, x, y, 0.09, 0.12, 0.25) end
    end
    for x = 7, 24 do plot(d, x, 4, 0.35, 0.6, 1); plot(d, x, 7, 0.25, 0.45, 0.8); plot(d, x, 10, 0.25, 0.45, 0.8) end
    for x = 4, 27 do plot(d, x, 17, 0.45, 0.47, 0.52); plot(d, x, 23, 0.3, 0.3, 0.35) end
    for x = 8, 23 do plot(d, x, 19, 0.85, 0.85, 0.9); plot(d, x, 21, 0.85, 0.85, 0.9) end
    return d
  end

  -- the picture on a canvas that puts a footprint under an anchor cell:
  -- the object stands on its bottom-row cell, `left` cells from the left
  local function centred(src, left, evenWidth)
    local w, h = src:getDimensions()
    local pad = 16 * (2 * left + 1)
    local out = canvas(math.max(pad, w), h)
    local x = math.floor((out:getWidth() - w) / 2) - (evenWidth and 8 or 0)
    out:paste(src, math.max(0, x), 0, 0, 0, w, h)
    return out
  end

  local function spriteFor(key, make, frames, fw, kind)
    if sprites[key] then return sprites[key] end
    local data = make()
    if not data then return nil end
    local gid = B.install(key, data, frames or 1, fw or data:getWidth(), kind or 'thing')
    sprites[key] = gid
    return gid
  end

  local function sparkleGfx() return spriteFor('sparkle', sparkleImage, 4, 16, 'sparkle') end

  -- a picture at `k` times its size, each pixel the average of what it
  -- covers (so a shrunk decoration keeps its colours and lines)
  local function resized(src, k)
    if not k or k == 1 then return src end
    local sw, sh = src:getDimensions()
    local w, h = math.max(1, math.floor(sw * k + 0.5)), math.max(1, math.floor(sh * k + 0.5))
    local out = canvas(w, h)
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local x0, x1 = math.floor(x / k), math.max(math.floor(x / k), math.ceil((x + 1) / k) - 1)
        local y0, y1 = math.floor(y / k), math.max(math.floor(y / k), math.ceil((y + 1) / k) - 1)
        local r, g, b, a, n = 0, 0, 0, 0, 0
        for yy = y0, math.min(sh - 1, y1) do
          for xx = x0, math.min(sw - 1, x1) do
            local pr, pg, pb, pa = src:getPixel(xx, yy)
            r, g, b, a, n = r + pr * pa, g + pg * pa, b + pb * pa, a + pa, n + 1
          end
        end
        if a > 0 then out:setPixel(x, y, r / a, g / a, b / a, a / n) end
      end
    end
    return out
  end

  local function goodGfx(id)
    local g = U.goods[id]
    if not g then return nil end
    return spriteFor('good' .. id, function()
      local src = A.data(('goods/icon_%d.img'):format(id))
      if not src then return nil end
      src = resized(src, B.scale)
      local left = math.floor(g.width / 2)
      return centred(src, left, g.width % 2 == 0)
    end, 1, nil, 'good')
  end

  -- the cell a good's object stands on: the middle of its front row
  local function goodCell(g, x, y) return x + math.floor(g.width / 2), y + g.depth - 1 end

  -- ---------------------------------------------------------- the set
  -- wanted(): key -> { x, y, gfx, kind }, for the map the player is on
  local function wantedUnderground(near)
    local s, want = U.s, {}
    local px, py = s.x or 0, s.y or 0
    local function close(p) return math.abs(p.x - px) <= near and math.abs(p.y - py) <= near end
    local sp = sparkleGfx()
    for key, p in pairs(s.spots or {}) do
      if close(p) and sp then want['s' .. key] = { x = p.x, y = p.y, gfx = sp, kind = 'sparkle' } end
    end
    for key, p in pairs(s.buried or {}) do
      if close(p) and not (p.x == px and p.y == py) then
        local gfx = spriteFor('sphere' .. tostring(p.color), function() return sphereImage(p.color) end, 1, nil, 'sphere')
        if gfx then want['b' .. key] = { x = p.x, y = p.y, gfx = gfx, kind = 'sphere' } end
      end
    end
    local b = s.base
    if b and close(b) and B.door then
      local gfx = spriteFor('door', B.door, 1, nil, 'door')
      if gfx then want['door'] = { x = b.x, y = b.y, gfx = gfx, kind = 'door' } end
    end
    return want
  end

  local function wantedBase()
    local s, want = U.s, {}
    local pc = spriteFor('pc', function() return centred(resized(pcImage(), B.scale), 1, true) end, 1, nil, 'good')
    if pc then want['pc'] = { x = 16, y = 12, gfx = pc, kind = 'good' } end
    for i, p in ipairs((s.base and s.base.decorations) or {}) do
      local g = U.goods[p.id]
      local gfx = g and goodGfx(p.id)
      if gfx then
        local cx, cy = goodCell(g, p.x, p.y)
        want['d' .. i .. ':' .. p.id .. ':' .. p.x .. ',' .. p.y] = { x = cx, y = cy, gfx = gfx, kind = 'good' }
      end
    end
    local boulder = U.goods[6] and goodGfx(6)
    for i, p in ipairs((s.base and s.base.boulders) or {}) do
      if boulder then
        local cx, cy = goodCell(U.goods[6], p.x, p.y)
        want['r' .. i .. ':' .. p.x .. ',' .. p.y] = { x = cx, y = cy, gfx = boulder, kind = 'good' }
      end
    end
    local c = M.cursor
    if c then
      local g = U.goods[c.id]
      local gfx = g and goodGfx(c.id)
      if gfx then
        local cx, cy = goodCell(g, c.x, c.y)
        want['cursor:' .. c.id .. ':' .. c.x .. ',' .. c.y] = { x = cx, y = cy, gfx = gfx, kind = 'cursor' }
      end
    end
    return want
  end

  local live = {} -- mapId -> key -> { id, sig }
  local lastSync, lastX, lastY = -1, nil, nil

  -- Brings the field's objects in line with the Underground's state.  Cheap
  -- enough to call each frame; it works only when something changed.
  function M.sync(force)
    local mapId = B.current()
    if mapId ~= U.MAP and mapId ~= U.BASE then return end
    if not U.s then return end
    local now = love.timer.getTime()
    local px, py = U.s.x, U.s.y
    if not force and now - lastSync < 0.25 and px == lastX and py == lastY then return end
    lastSync, lastX, lastY = now, px, py
    B.keep()
    local want = mapId == U.MAP and wantedUnderground(11) or wantedBase()
    local mine = live[mapId] or {}
    live[mapId] = mine
    for key, rec in pairs(mine) do
      local w = want[key]
      if not w or w.gfx ~= rec.gfx or w.x ~= rec.x or w.y ~= rec.y then
        B.remove(rec.id)
        mine[key] = nil
      end
    end
    for key, w in pairs(want) do
      if not mine[key] then
        local id = B.add(mapId, w.x, w.y, w.gfx, w.kind)
        if id then mine[key] = { id = id, gfx = w.gfx, x = w.x, y = w.y, kind = w.kind } end
      end
    end
  end

  -- the record of one of our objects, by its object id (nil when not ours)
  function M.find(id)
    for _, mine in pairs(live) do
      for _, rec in pairs(mine) do if rec.id == id then return rec end end
    end
    return nil
  end

  function M.tick(t) B.tick(t) end

  function M.reset() live, pinned, lastX, lastY, M.cursor = {}, {}, nil, nil, nil end

  return M
end
