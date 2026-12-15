-- Red, Blue, Yellow, Gold, Silver and Crystal: how the Underground's things
-- become field objects (the marks backend, see lib/marks.lua), and the
-- pictures they wear.
--
-- The pictures are the same ones Gen 3 shows, in their own colours: the
-- decorations flattened from the player's Platinum dump, the Spheres, the
-- sparkle and the PC drawn in code.  They are handed to the engine as
-- full-colour art (like a GBA sprite shown in a Game Boy game), so no
-- palette mode recolours them.  Only their size changes (lib/marks.lua's
-- `scale`): a Game Boy trainer is shorter than a GBA one, so the
-- decorations shrink by the same ratio and stand beside him as they do in
-- FireRed.  Nothing is shipped.
--
-- cfg (Gen 2): { sprites(), world(), maps(), current() -> map id the marks
--   see, place(mapId, x, y) -> real map id, x, y, objDef(sprite, x, y, kind),
--   palette(kind, key), mapIds() } -- by default Gen 1's field.
return function(U, mod, cfg)
  local F = {}
  local Assets = require('src.render.Assets')
  local PREFIX = 'SPRITE_DIAMOND_DIGGING_'
  local made = {} -- sprite id -> the record in the game's sprite table
  cfg = cfg or {}

  local function game() return require('src.core.Game') end
  local function data() return game().data end
  local function spriteTable() return cfg.sprites and cfg.sprites() or data().sprites end
  local function mapTable() return cfg.maps and cfg.maps() or data().maps end
  F.maps = mapTable
  local function overworld()
    if cfg.world then return cfg.world() end
    local g = game()
    local stack = g.stack and g.stack.states
    if stack then
      for i = #stack, 1, -1 do if stack[i].isOverworld then return stack[i] end end
    end
    return g.overworld
  end
  F.overworld = overworld

  -- ------------------------------------------------------- the sprite table
  -- A picture becomes a sprite of the game: `frames` across, each `fw`
  -- wide.  Its feet are the bottom of the cell it stands on (the engine
  -- puts a 16x16 walker's feet 4 pixels higher, at the cell's middle).
  function F.sprite(key, src, frames, fw, opts)
    opts = opts or {}
    local id = PREFIX .. key:upper():gsub('[^%w]', '_')
    if made[id] then return id end
    local w, h = src:getDimensions()
    fw = fw or w
    local sheet = love.image.newImageData(fw, h * frames)
    for f = 0, frames - 1 do sheet:paste(src, 0, f * h, f * fw, 0, fw, h) end
    local path = 'diamond_digging/g1/' .. id .. '.png'
    Assets.compose(path, function() return sheet:clone() end)
    -- where the picture has paint (in any frame), as rectangles of one
    -- frame: the parts a colour mode that tints the whole map must leave be
    local mask, open = {}, {}
    for y = 0, h - 1 do
      local runs, x = {}, 0
      while x < fw do
        local seen = false
        for f = 0, frames - 1 do
          local _, _, _, a = sheet:getPixel(x, f * h + y)
          if a > 0.02 then seen = true break end
        end
        if seen then
          local x0 = x
          repeat
            x = x + 1
            local more = false
            if x < fw then
              for f = 0, frames - 1 do
                local _, _, _, a = sheet:getPixel(x, f * h + y)
                if a > 0.02 then more = true break end
              end
            end
          until not more
          runs[#runs + 1] = x0 .. ':' .. x
        else
          x = x + 1
        end
      end
      local still = {}
      for _, run in ipairs(runs) do
        local r = open[run]
        if r then r.h = r.h + 1
        else
          local a, b = run:match('(%d+):(%d+)')
          r = { x = tonumber(a), y = y, w = tonumber(b) - tonumber(a), h = 1 }
          mask[#mask + 1] = r
        end
        still[run] = r
      end
      open = still
    end
    made[id] = { id = id, image = path, frames = frames, walker = false, mask = mask,
      frameWidth = fw, frameHeight = h, anchorX = fw / 2, anchorY = h - (opts.ground or 0),
      -- its own colours in every palette mode
      trueColor = true, gbaArt = true }
    spriteTable()[id] = made[id]
    return id
  end

  -- the painted rectangles of one of our sprites, by its sprite id
  function F.mask(id)
    local rec = made[id]
    return rec and rec.mask
  end

  -- ------------------------------------------------------- the backend
  local B = {}
  F.backend = B
  local npcs = {} -- object id -> { map, kind }

  function B.install(key, src, frames, fw, kind)
    -- a cell-sized mark sits on its cell like a person does; a decoration
    -- stands on the bottom of its front row
    local ground = (kind == 'sparkle' or kind == 'sphere') and 4 or 0
    return F.sprite(key, src, frames, fw, { ground = ground })
  end
  -- Gen 3's trainer is about 20 pixels tall, a Game Boy one 16
  B.scale = 0.8

  -- the engine's sprite table is rebuilt with the game's data now and then
  function B.keep()
    local sprites = spriteTable()
    for id, rec in pairs(made) do if sprites[id] ~= rec then sprites[id] = rec end end
  end

  function B.current()
    if cfg.current then return cfg.current() end
    local ow = overworld()
    return ow and ow.map and ow.map.id
  end

  function B.add(mapId, x, y, sprite, kind)
    if cfg.place then mapId, x, y = cfg.place(mapId, x, y) end
    if not mapId then return nil end
    local def = cfg.objDef and cfg.objDef(sprite, x, y, kind)
      or { sprite = sprite, x = x, y = y, movement = 'STAY', range = 'DOWN' }
    local id = mod.world:spawnNpc(mapId, def)
    if not id then return nil end
    npcs[id] = { map = mapId, kind = kind }
    -- a sphere lies on the floor and a placement cursor floats: walk over them
    if kind == 'sphere' or kind == 'cursor' then
      local h = mod.world:npc(mapId, id)
      if h then h:setPassable(true) end
    end
    return id
  end

  function B.remove(id)
    npcs[id] = nil
    mod.world:removeNpc(id)
  end

  function F.kindOf(id) local n = npcs[id] return n and n.kind end
  function F.forget() npcs = {} end

  -- the sparkle glints: every sparkle on the map shows the same frame
  local sparkleQuads
  function B.tick(t)
    local ow = overworld()
    if not (ow and ow.npcs) then return end
    local f = math.floor(t * 6) % 4
    for _, npc in ipairs(ow.npcs) do
      local n = npcs[npc.id]
      if n and n.kind == 'sparkle' and npc.sprite and npc.sprite.frames then
        local spr = npc.sprite
        spr._ddFrames = spr._ddFrames or { spr.frames[0], spr.frames[1], spr.frames[2], spr.frames[3] }
        sparkleQuads = spr._ddFrames
        spr.frames[0] = sparkleQuads[f + 1] or spr.frames[0]
      end
    end
  end

  -- every object this mod left on its maps, gone (a new session)
  function F.clear()
    local maps = mapTable()
    for _, id in ipairs(cfg.mapIds and cfg.mapIds() or { U.MAP, U.BASE }) do
      local def = maps[id]
      if def and def.objects then
        for i = #def.objects, 1, -1 do
          if def.objects[i].runtime and def.objects[i].owner == mod.id then table.remove(def.objects, i) end
        end
      end
    end
    npcs = {}
  end

  return F
end
