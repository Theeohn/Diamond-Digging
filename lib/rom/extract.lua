-- Builds everything Diamond Digging draws from the player's own Pokemon
-- Platinum dump, into the mod's cache (mod.cache, one folder per install):
--
--   map/    the Underground's 16 land models, its collision and layout
--   goods/  the 138 Secret Base decorations
--   tex/    their textures
--   hd/     4x Scale2x copies of the textures and mining art
--   mining/ the mining board, dirt layers and every buried object
--   fx/     the pick and hammer effects
--   ui/     the radar backdrop used for the minimap
--   npc/    Cynthia's overworld frames and battle picture
--
-- Runs as a coroutine: Extract.run(ctx) yields { done, total, status }
-- between steps, so the caller can spend a few milliseconds a frame on it.
-- ctx = { read(offset, length), cache, image(path, w, h, rgba),
--         floats(list) -> bytes, sha1(bytes) -> hex or nil, stamp }
-- Images are stored as "DDIMG1 <w> <h>\n" and raw RGBA8.
local need = ...
local Nds = need("rom/nds")
local Bin = need("rom/bin")
local N3 = need("rom/nitro3d")
local G = need("rom/g2d")
local Data = need("data")
local Scale = need("rom/scale")

local Extract = { VERSION = "0.4.1-1" }

-- The archives used, with their SHA-1 in Pokemon Platinum (USA), which both
-- revisions share (pret/pokeplatinum platinum.us/filesys.sha1).
Extract.FILES = {
  land     = { "/fielddata/land_data/land_data.narc", "fa044bf2e0599ed2bf42d3b632776af3b7e8452e" },
  matrix   = { "/fielddata/mapmatrix/map_matrix.narc", "992f33f6450613066830606d28e94b91031caddb" },
  area     = { "/fielddata/areadata/area_data.narc", "2df833d8f0145f29f21b23c06ba3561dec3f5180" },
  maptex   = { "/fielddata/areadata/area_map_tex/map_tex_set.narc", "74aded294b971d68f10554f86fd795b072a0b01f" },
  props    = { "/fielddata/build_model/build_model.narc" },
  propsets = { "/fielddata/areadata/area_build_model/area_build.narc" },
  parts    = { "/data/ug_parts.narc", "baea1d536bbf3364fa00a9ee7586075d69ef94e1" },
  board    = { "/data/ug_fossil.narc", "b95f318662fd141a2c6eec4bd8b0599e5a6e098f" },
  anim     = { "/data/ug_anim.narc", "fb20bce19e6550b9cf45d94cd09c298779b912ab" },
  radar    = { "/data/underg_radar.narc" },
  trainers = { "/poketool/trgra/trfgra.narc" },
  people   = { "/data/mmodel/mmodel.narc" },
}

-- Underground constants from pokeplatinum: map matrix 2 (ugmap), area 2,
-- and the field light it uses (res/field/lighting/lighting_set_001.json).
Extract.MATRIX = 2
Extract.AREA = 2
Extract.LIGHT = { lights = {
  { dir = { -0.498779296875, -0.8662109375, 0.02685546875 }, color = { 23, 23, 25 } },
  {},
  { dir = { 0, 0, 1 }, color = { 4, 4, 16 } },
  {},
} }
-- Cynthia: trainer class 69 (5 members a class, the picture is the 5th),
-- overworld model 117 ("champion")
Extract.CYNTHIA = { class = 69, model = 117, frames = { 5, 1, 9, 7, 8, 3, 4, 11, 12 } }

local function serialize(v, indent)
  indent = indent or ""
  local t = type(v)
  if t == "string" then return ("%q"):format(v) end
  if t ~= "table" then return tostring(v) end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    if type(a) == type(b) then return a < b end
    return type(a) == "number"
  end)
  local inner = indent .. " "
  local out = {}
  for _, k in ipairs(keys) do
    local key = type(k) == "number" and ("[" .. k .. "]") or ("[%q]"):format(k)
    out[#out + 1] = key .. "=" .. serialize(v[k], inner)
  end
  return "{" .. table.concat(out, ",") .. "}"
end
Extract.serialize = serialize

-- The stamp ties the cache to one dump: the extractor's version, the
-- dump's size and its header checksum.
function Extract.stamp(read, size)
  local header = read(0, 512)
  return ("%s|%s|%s|%d"):format(Extract.VERSION, tostring(size), header:sub(13, 16), Bin.reader(header).u16(0x15e))
end

-- one model as the mesh file the renderer loads: a text line with the
-- size of a Lua table of parts, the table, then each part's floats
local function meshFile(ctx, model, texPath)
  local meta, blobs = {}, {}
  for _, p in ipairs(model.parts) do
    meta[#meta + 1] = {
      texture = p.texture and texPath(p) or nil, count = p.count, alpha = p.alpha,
      wrapS = p.wrapS, wrapT = p.wrapT,
    }
    blobs[#blobs + 1] = ctx.floats(p.verts)
  end
  local src = "return " .. serialize(meta)
  return ("DDMESH1 %d\n"):format(#src) .. src .. table.concat(blobs)
end

function Extract.run(ctx)
  local done, total = 0, 1
  local function step(status)
    done = done + 1
    coroutine.yield({ done = done, total = total, status = status })
  end
  local rom = Nds.open(ctx.read)
  if rom.code:sub(1, 3) ~= "CPU" then
    error(("this is %s (%s), not Pokemon Platinum"):format(rom.title, rom.code), 0)
  end
  local index = { version = Extract.VERSION, game = rom.title .. " (" .. rom.code .. ")",
    revision = rom.revision, verified = false, checked = 0, unverified = {} }

  -- read each archive whole once, checking it against the known dump
  local arc = {}
  local function archive(key)
    if arc[key] then return arc[key] end
    local spec = Extract.FILES[key]
    local bytes = rom.file(spec[1])
    if spec[2] and ctx.sha1 then
      local sum = ctx.sha1(bytes)
      if sum == spec[2] then index.checked = index.checked + 1
      elseif sum then index.unverified[#index.unverified + 1] = spec[1] end
    end
    arc[key] = Nds.narcFromString(bytes, spec[1])
    return arc[key]
  end

  total = 16 + #Data.goods + #Data.mining + 6 + 23 + 2
  local cache = ctx.cache
  local function write(path, bytes)
    local ok, err = cache:write(path, bytes)
    if ok == nil and err then error("cache write failed for " .. path .. ": " .. tostring(err), 0) end
  end

  -- art kept twice: as drawn, and 4x through Scale2x for the smooth style
  local function art(path, w, h, rgba)
    ctx.image(path, w, h, rgba)
    local big, bw, bh = Scale.up(rgba, w, h, 4)
    ctx.image("hd/" .. path, bw, bh, big)
  end
  -- the same for a sheet of separate tiles, scaled one tile at a time so
  -- no tile borrows a neighbour's edge
  local function artTiles(path, w, h, rgba, tile)
    ctx.image(path, w, h, rgba)
    local f = 4
    local out = {}
    for i = 1, w * f * h * f do out[i] = "\0\0\0\0" end
    for ty = 0, h / tile - 1 do
      for tx = 0, w / tile - 1 do
        local rows = {}
        for y = 0, tile - 1 do
          local o = ((ty * tile + y) * w + tx * tile) * 4
          rows[#rows + 1] = rgba:sub(o + 1, o + tile * 4)
        end
        local big = Scale.up(table.concat(rows), tile, tile, f)
        local T = tile * f
        for y = 0, T - 1 do
          for x = 0, T - 1 do
            local si = (y * T + x) * 4
            out[(ty * T + y) * w * f + tx * T + x + 1] = big:sub(si + 1, si + 4)
          end
        end
      end
    end
    ctx.image("hd/" .. path, w * f, h * f, table.concat(out))
  end

  -- the Underground: matrix, area textures, land models and collision
  local m = Bin.reader(archive("matrix").member(Extract.MATRIX), "map matrix")
  local mw, mh = m.u8(0), m.u8(1)
  local hasHeaders, hasAltitudes, nameLen = m.u8(2), m.u8(3), m.u8(4)
  local p = 5 + nameLen
  if hasHeaders == 1 then p = p + mw * mh * 2 end
  if hasAltitudes == 1 then p = p + mw * mh end
  local land = {}
  for i = 0, mw * mh - 1 do land[i + 1] = m.u16(p + i * 2) end
  local texSetIndex = Bin.reader(archive("area").member(Extract.AREA), "area data").u16(2)
  local texSet = N3.btx(archive("maptex").member(texSetIndex))
  local mapTex = {}
  local function mapTexture(part)
    local key = part.texture .. "|" .. tostring(part.palette)
    if not mapTex[key] then
      local tex = texSet.textures[part.texture]
      local pal = part.palette and texSet.palettes[part.palette]
      local path = "tex/map_" .. part.texture .. ".img"
      art(path, tex.width, tex.height, N3.decode(texSet, tex, tex.format ~= 7 and pal or nil))
      mapTex[key] = path
    end
    return mapTex[key]
  end

  local W, H = mw * 32, mh * 32
  local collision = {}
  for i = 1, W * H do collision[i] = 0 end
  local unique, models = {}, {}
  for i, id in ipairs(land) do
    if not unique[id] then unique[id] = true; models[#models + 1] = id end
    local data = archive("land").member(id)
    local r = Bin.reader(data, "land data " .. id)
    local cx, cy = (i - 1) % mw, math.floor((i - 1) / mw)
    for t = 0, 1023 do
      local attr = r.u16(16 + t * 2)
      local x, y = cx * 32 + t % 32, cy * 32 + math.floor(t / 32)
      collision[y * W + x + 1] = Bin.bits(attr, 15, 1) == 0 and 1 or 0
    end
  end
  table.sort(models)
  local chars = {}
  for i = 1, #collision, 4096 do
    chars[#chars + 1] = string.char(unpack(collision, i, math.min(#collision, i + 4095)))
  end
  write("map/collision.bin", table.concat(chars))
  for _, id in ipairs(models) do
    local data = archive("land").member(id)
    local r = Bin.reader(data, "land data " .. id)
    local a, b, c = r.u32(0), r.u32(4), r.u32(8)
    local model = N3.model(data:sub(16 + a + b + 1, 16 + a + b + c), texSet, Extract.LIGHT)
    write(("map/land_%d.mesh"):format(id), meshFile(ctx, model, mapTexture))
    step("Underground tunnels")
  end
  index.map = { width = W, height = H, chunksWide = mw, chunksHigh = mh, land = land, base = models[1] }

  -- Secret Base goods: the area's prop list gives each good's model
  local set = Bin.reader(archive("propsets").member(Extract.AREA), "prop set")
  index.goods = {}
  for _, good in ipairs(Data.goods) do
    local id = set.u16(2 + (good.id - 1) * 2)
    local model = N3.model(archive("props").member(id), nil, Extract.LIGHT)
    local done_ = {}
    local function goodTexture(part)
      local key = part.texture .. "|" .. tostring(part.palette)
      if not done_[key] then
        local s = part.set
        local tex = s.textures[part.texture]
        local pal = part.palette and s.palettes[part.palette]
        local path = ("tex/prop_%d_%s.img"):format(id, part.texture)
        art(path, tex.width, tex.height, N3.decode(s, tex, tex.format ~= 7 and pal or nil))
        done_[key] = path
      end
      return done_[key]
    end
    write(("goods/prop_%d.mesh"):format(id), meshFile(ctx, model, goodTexture))
    index.goods[good.id] = id
    step("Secret Base goods")
  end

  -- mining: the board, the dirt layers and each buried object
  local board = archive("board")
  local img = G.screen(board.member(2), G.chars(board.member(0)), G.palette(board.member(1)))
  art("mining/board.img", img.w, img.h, G.rgba(img))
  step("Mining board")
  local parts = archive("parts")
  local dirt = G.sheet(G.chars(parts.member(Data.DIRT.chars)), G.palette(parts.member(Data.DIRT.palette)), 16, 2, Data.DIRT.row)
  artTiles("mining/dirt.img", dirt.w, dirt.h, G.rgba(dirt), 16)
  step("Mining board")
  local drawn = {}
  for _, o in ipairs(Data.mining) do
    local key = o.char .. "_" .. o.palette
    if not drawn[key] then
      local im = G.sheet(G.chars(parts.member(o.char)), G.palette(parts.member(o.palette)), o.width * 2, o.height * 2)
      art("mining/" .. key .. ".img", im.w, im.h, G.rgba(im))
      drawn[key] = true
    end
    step("Buried treasure")
  end

  -- pick and hammer effects: each cell of the effect bank, centred
  local anim = archive("anim")
  local cells = G.cells(anim.member(5))
  local ac, ap = G.chars(anim.member(6)), G.palette(anim.member(7))
  for i = 1, #cells do
    local im = G.cell(cells, i, ac, ap, 128, 128, 64, 64)
    ctx.image(("fx/dig_%d.img"):format(i), im.w, im.h, G.rgba(im))
    step("Digging effects")
  end
  index.fxFrames = #cells
  for _ = #cells + 1, 23 do step("Digging effects") end

  -- the radar backdrop for the minimap
  local radar = archive("radar")
  local rim = G.screen(radar.member(2), G.chars(radar.member(1)), G.palette(radar.member(0)), true)
  ctx.image("ui/radar.img", rim.w, rim.h, G.rgba(rim))
  step("Radar")

  -- Cynthia: her battle picture fitted to the 64x64 trainer slot, and her
  -- overworld frames, in the order the engine poses them
  local tr = archive("trainers")
  local base = Extract.CYNTHIA.class * 5
  local pic = G.picture(tr.member(base + 4))
  local full = G.pictureImage(pic, G.palette(tr.member(base + 1)), 0, 0, 80, 80)
  local fit = G.image(64, 64)
  for y = 0, 63 do
    for x = 0, 63 do
      local sx, sy = math.floor(x * 80 / 64), math.floor(y * 80 / 64)
      local si, di = (sy * 80 + sx) * 4, (y * 64 + x) * 4
      for k = 1, 4 do fit.px[di + k] = full.px[si + k] end
    end
  end
  ctx.image("npc/cynthia_battle.img", 64, 64, G.rgba(fit))
  local people = N3.btx(archive("people").member(Extract.CYNTHIA.model))
  local name = people.order[1]:match("^(.-)%.%d+$") or "champion"
  local pal = people.palettes[name]
  -- FireRed's frame order: down, up, left, then two walk frames each for
  -- down, up and left (right is left mirrored by the engine).  Platinum's
  -- sheet runs up 1-4, down 5-8, left 9-16, stand first in each group.
  local strip = G.image(32 * #Extract.CYNTHIA.frames, 32)
  for col, frame in ipairs(Extract.CYNTHIA.frames) do
    local tex = people.textures[name .. "." .. frame]
    local rgba = N3.decode(people, tex, pal)
    for y = 0, 31 do
      for x = 0, 31 do
        local si = (y * 32 + x) * 4
        local di = (y * strip.w + (col - 1) * 32 + x) * 4
        for k = 1, 4 do strip.px[di + k] = rgba:byte(si + k) end
      end
    end
  end
  ctx.image("npc/cynthia.img", strip.w, 32, G.rgba(strip))
  step("Cynthia")

  -- verified: every archive with a known hash matched US Platinum
  local known = 0
  for _, spec in pairs(Extract.FILES) do if spec[2] then known = known + 1 end end
  index.verified = index.checked == known
  index.stamp = ctx.stamp
  write("index.lua", "return " .. serialize(index))
  return index
end

return Extract
