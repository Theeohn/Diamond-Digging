-- Nitro 2D: NCLR palettes, NCGR character data, NSCR screens and NCER
-- cells, drawn into RGBA8 images.  Colour 0 of each palette row is
-- see-through.  Formats per GBATEK and the pokeplatinum build tools.
local need = ...
local Bin = need("rom/bin")

local G = {}
local floor = math.floor
local UNPACK = unpack

-- the block that starts with `magic` after the file header
local function section(r, magic)
  local pos = r.u16(12)
  while pos + 8 <= r.size do
    local size = r.u32(pos + 4)
    if size < 8 then break end
    if r.sub(pos, 4) == magic then return pos, size end
    pos = pos + size
  end
  error("missing " .. magic .. " section", 0)
end

-- { [index] = { r, g, b } }, zero-based
function G.palette(data)
  local r = Bin.reader(data, "NCLR")
  if r.sub(0, 4) ~= "RLCN" then error("not a palette (NCLR)", 0) end
  local pos, size = section(r, "TTLP")
  local length = r.u32(pos + 16)
  if length == 0 or length > size - 0x18 then length = size - 0x18 end
  local out = {}
  for i = 0, floor(length / 2) - 1 do
    local cr, cg, cb = Bin.rgb555(r.u16(pos + 0x18 + i * 2))
    out[i] = { cr, cg, cb }
  end
  return out
end

-- Character data.  `pixel(tile, x, y)` gives a colour index.  Tiles are
-- 8x8; "scanned" (linear) data is read as one image `width` pixels wide.
function G.chars(data)
  local r = Bin.reader(data, "NCGR")
  if r.sub(0, 4) ~= "RGCN" then error("not character data (NCGR)", 0) end
  local pos, size = section(r, "RAHC")
  local tilesHigh, tilesWide = r.u16(pos + 8), r.u16(pos + 10)
  local depth = r.u32(pos + 12)
  local bpp = depth == 4 and 8 or 4
  local kind = r.u32(pos + 20)
  local length = r.u32(pos + 24)
  if length == 0 or length > size - 0x20 then length = size - 0x20 end
  local base = pos + 0x20
  local bytes = r.sub(base, length)
  local tileBytes = bpp * 8
  local c = {
    bpp = bpp, count = floor(length / tileBytes),
    tilesWide = tilesWide ~= 0xffff and tilesWide or nil,
    tilesHigh = tilesHigh ~= 0xffff and tilesHigh or nil,
    linear = kind == 1,
  }
  local byte = string.byte
  if c.linear and c.tilesWide then
    local w = c.tilesWide * 8
    function c.pixel(tile, x, y)
      local tx, ty = tile % c.tilesWide, floor(tile / c.tilesWide)
      local i = (ty * 8 + y) * w + tx * 8 + x
      if bpp == 8 then return byte(bytes, i + 1) or 0 end
      local b = byte(bytes, floor(i / 2) + 1) or 0
      return i % 2 == 0 and b % 16 or floor(b / 16)
    end
  else
    function c.pixel(tile, x, y)
      local i = tile * 64 + y * 8 + x
      if bpp == 8 then return byte(bytes, i + 1) or 0 end
      local b = byte(bytes, floor(i / 2) + 1) or 0
      return i % 2 == 0 and b % 16 or floor(b / 16)
    end
  end
  return c
end

-- A blank RGBA image as a table of bytes (1-based, 4 per pixel)
function G.image(w, h)
  local px = {}
  for i = 1, w * h * 4 do px[i] = 0 end
  return { w = w, h = h, px = px }
end

local function plot(img, x, y, rgb)
  if x < 0 or y < 0 or x >= img.w or y >= img.h then return end
  local i = (y * img.w + x) * 4
  local px = img.px
  px[i + 1], px[i + 2], px[i + 3], px[i + 4] = rgb[1], rgb[2], rgb[3], 255
end

function G.rgba(img)
  local px, out = img.px, {}
  local char = string.char
  local n = #px
  for i = 1, n, 4096 do
    out[#out + 1] = char(UNPACK(px, i, math.min(n, i + 4095)))
  end
  return table.concat(out)
end

-- one 8x8 tile with palette row `row`; flips optional
local function tile(img, chars, pal, t, row, ox, oy, hflip, vflip)
  local rowBase = chars.bpp == 8 and 0 or row * 16
  for y = 0, 7 do
    for x = 0, 7 do
      local v = chars.pixel(t, hflip and 7 - x or x, vflip and 7 - y or y)
      if v ~= 0 then
        local c = pal[rowBase + v]
        if c then plot(img, ox + x, oy + y, c) end
      end
    end
  end
end

-- Character data drawn as a grid of tiles, `tilesWide` across
function G.sheet(chars, pal, tilesWide, tilesHigh, row)
  tilesWide = tilesWide or chars.tilesWide or 1
  tilesHigh = tilesHigh or chars.tilesHigh or math.ceil(chars.count / tilesWide)
  local img = G.image(tilesWide * 8, tilesHigh * 8)
  for t = 0, math.min(chars.count, tilesWide * tilesHigh) - 1 do
    tile(img, chars, pal, t, row or 0, (t % tilesWide) * 8, floor(t / tilesWide) * 8)
  end
  return img
end

-- A background screen (NSCR) drawn with its characters and palette.  With
-- `backdrop`, see-through pixels take palette colour 0, as the hardware's
-- backdrop shows through an empty background.
function G.screen(data, chars, pal, backdrop)
  local r = Bin.reader(data, "NSCR")
  if r.sub(0, 4) ~= "RCSN" then error("not a screen (NSCR)", 0) end
  local pos = section(r, "NRCS")
  local w, h = r.u16(pos + 8), r.u16(pos + 10)
  local img = G.image(w, h)
  if backdrop and pal[0] then
    local c, px = pal[0], img.px
    for i = 1, #px, 4 do px[i], px[i + 1], px[i + 2], px[i + 3] = c[1], c[2], c[3], 255 end
  end
  local cols = w / 8
  for i = 0, (w / 8) * (h / 8) - 1 do
    local e = r.u16(pos + 0x14 + i * 2)
    tile(img, chars, pal, e % 1024, floor(e / 4096), (i % cols) * 8, floor(i / cols) * 8,
      Bin.bits(e, 10, 1) == 1, Bin.bits(e, 11, 1) == 1)
  end
  return img
end

local SIZES = {
  [0] = { { 8, 8 }, { 16, 16 }, { 32, 32 }, { 64, 64 } },
  [1] = { { 16, 8 }, { 32, 8 }, { 32, 16 }, { 64, 32 } },
  [2] = { { 8, 16 }, { 8, 32 }, { 16, 32 }, { 32, 64 } },
}

-- Cells (NCER): a list of cells, each a list of OAM pieces
function G.cells(data)
  local r = Bin.reader(data, "NCER")
  if r.sub(0, 4) ~= "RECN" then error("not a cell bank (NCER)", 0) end
  local pos = section(r, "KBEC")
  local count, kind = r.u16(pos + 8), r.u16(pos + 10)
  local mapping = r.u32(pos + 16)
  local tableStart = pos + 8 + r.u32(pos + 12)
  local entry = kind == 1 and 16 or 8
  local oamBase = tableStart + count * entry
  local cells = { mapping = mapping }
  for i = 0, count - 1 do
    local e = tableStart + i * entry
    local n, off = r.u16(e), r.u32(e + 4)
    local oams = {}
    for k = 0, n - 1 do
      local o = oamBase + off + k * 6
      local a0, a1, a2 = r.u16(o), r.u16(o + 2), r.u16(o + 4)
      local shape, sz = Bin.bits(a0, 14, 2), Bin.bits(a1, 14, 2)
      local dims = SIZES[shape] and SIZES[shape][sz + 1] or { 8, 8 }
      local x, y = a1 % 512, a0 % 256
      if x >= 256 then x = x - 512 end
      if y >= 128 then y = y - 256 end
      local affine = Bin.bits(a0, 8, 1) == 1
      oams[#oams + 1] = {
        x = x, y = y, w = dims[1], h = dims[2], tile = a2 % 1024, row = floor(a2 / 4096),
        priority = Bin.bits(a2, 10, 2), bpp8 = Bin.bits(a0, 13, 1) == 1,
        hflip = not affine and Bin.bits(a1, 12, 1) == 1, vflip = not affine and Bin.bits(a1, 13, 1) == 1,
      }
    end
    cells[i + 1] = oams
  end
  return cells
end

-- Draws one cell into a new `w` x `h` image with its origin at (ox, oy).
-- OAM pieces earlier in the list are on top, as on the hardware.
function G.cell(cells, index, chars, pal, w, h, ox, oy)
  local img = G.image(w, h)
  local list = cells[index]
  local step = 2 ^ (cells.mapping or 0) -- 1D mapping: tile units of 32 bytes << mode
  for k = #list, 1, -1 do
    local o = list[k]
    local tw, th = o.w / 8, o.h / 8
    local first = o.tile * step
    for ty = 0, th - 1 do
      for tx = 0, tw - 1 do
        local sx = o.hflip and (tw - 1 - tx) or tx
        local sy = o.vflip and (th - 1 - ty) or ty
        tile(img, chars, pal, first + sy * tw + sx, o.row, ox + o.x + tx * 8, oy + o.y + ty * 8, o.hflip, o.vflip)
      end
    end
  end
  return img
end

-- Gen 4 battle and trainer pictures: 4bpp pixels in reading order,
-- scrambled with the games' 16-bit stream cipher, seeded from the first
-- word (walking forward) or the last (walking back).  Both are tried and
-- the one leaving the most colour-0 pixels wins, as Prism Importer does
-- (ElvieBlooms/prism_importer, MIT).  Returns { w, h, index(x, y) }.
local function xor16(a, b)
  local r, p = 0, 1
  for _ = 1, 16 do
    local x, y = a % 2, b % 2
    if x ~= y then r = r + p end
    a, b, p = (a - x) / 2, (b - y) / 2, p * 2
  end
  return r
end

local function unscramble(words, dir)
  local n = #words
  local out = {}
  local seed = dir == 1 and words[1] or words[n]
  local a, b = 1, n
  if dir == -1 then a, b = n, 1 end
  for i = a, b, dir do
    out[i] = xor16(words[i], seed % 65536)
    local lo, hi = seed % 65536, floor(seed / 65536)
    local low = lo * 0x4E6D
    local mid = (lo * 0x41C6 + hi * 0x4E6D) % 65536
    seed = (low + mid * 65536 + 0x6073) % 4294967296
  end
  return out
end

function G.picture(data)
  local r = Bin.reader(data, "NCGR")
  if r.sub(0, 4) ~= "RGCN" then error("not a picture (NCGR)", 0) end
  local pos = section(r, "RAHC")
  local th, tw = r.u16(pos + 8), r.u16(pos + 10)
  local length = r.u32(pos + 24)
  local w, h = tw * 8, th * 8
  if w * h ~= length * 2 then error("unexpected picture size", 0) end
  local words = {}
  for i = 0, length / 2 - 1 do words[i + 1] = r.u16(pos + 0x20 + i * 2) end
  local function zeros(ws)
    local c = 0
    for i = 1, #ws do
      local v = ws[i]
      for _ = 1, 4 do if v % 16 == 0 then c = c + 1 end; v = floor(v / 16) end
    end
    return c
  end
  local best, most = words, zeros(words)
  for _, dir in ipairs({ 1, -1 }) do
    local cand = unscramble(words, dir)
    local z = zeros(cand)
    if z > most then best, most = cand, z end
  end
  return { w = w, h = h, index = function(x, y)
    local i = y * w + x
    return floor(best[floor(i / 4) + 1] / 16 ^ (i % 4)) % 16
  end }
end

-- a picture's region (sx, sy, w, h) as an RGBA image
function G.pictureImage(pic, pal, sx, sy, w, h)
  local img = G.image(w, h)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local v = pic.index(sx + x, sy + y)
      if v ~= 0 and pal[v] then plot(img, x, y, pal[v]) end
    end
  end
  return img
end

return G
