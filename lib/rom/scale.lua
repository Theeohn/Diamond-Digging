-- Scale2x (EPX, Andrea Mazzoleni's AdvMAME2x rule) for RGBA8 pixel art:
-- each source pixel becomes four, and a corner takes a neighbour's colour
-- where two neighbours agree, so diagonals and curves come out smooth while
-- flat areas and hard edges stay exactly as drawn.  Two passes give 4x.
--
-- Runs inside the extractor's coroutine: it yields every few rows so a big
-- image never holds a frame.
local Scale = {}

local byte, char, concat = string.byte, string.char, table.concat
local floor = math.floor

local function tick()
  if coroutine.running() then coroutine.yield() end
end

-- RGBA string -> array of packed 32-bit colours (as Lua numbers)
local function unpackPixels(rgba, n)
  local px = {}
  for i = 0, n - 1 do
    local r, g, b, a = byte(rgba, i * 4 + 1, i * 4 + 4)
    -- every fully clear pixel is one colour, so edges against
    -- transparency compare cleanly
    if a == 0 then px[i] = 0 else px[i] = ((a * 256 + b) * 256 + g) * 256 + r end
  end
  return px
end

local function packPixels(px, n)
  local out, chunk = {}, {}
  for i = 0, n - 1 do
    local v = px[i]
    local r = v % 256; v = floor(v / 256)
    local g = v % 256; v = floor(v / 256)
    local b = v % 256
    local a = floor(v / 256)
    chunk[#chunk + 1] = char(r, g, b, a)
    if #chunk == 2048 then out[#out + 1] = concat(chunk); chunk = {} end
  end
  out[#out + 1] = concat(chunk)
  return concat(out)
end

-- one Scale2x pass over packed pixels
local function pass(px, w, h)
  local out = {}
  local W = w * 2
  for y = 0, h - 1 do
    local row = y * w
    local up = (y > 0 and y - 1 or y) * w
    local dn = (y < h - 1 and y + 1 or y) * w
    for x = 0, w - 1 do
      local P = px[row + x]
      local A = px[up + x]
      local D = px[dn + x]
      local C = px[row + (x > 0 and x - 1 or x)]
      local B = px[row + (x < w - 1 and x + 1 or x)]
      local e0, e1, e2, e3 = P, P, P, P
      if C ~= B and A ~= D then
        if C == A then e0 = A end
        if A == B then e1 = B end
        if D == C then e2 = C end
        if B == D then e3 = D end
      end
      local o = (y * 2) * W + x * 2
      out[o], out[o + 1], out[o + W], out[o + W + 1] = e0, e1, e2, e3
    end
    if y % 32 == 31 then tick() end
  end
  return out
end

-- RGBA string, w, h -> RGBA string scaled by `factor` (2 or 4)
function Scale.up(rgba, w, h, factor)
  local px = unpackPixels(rgba, w * h)
  tick()
  local f = 1
  while f < (factor or 4) do
    px = pass(px, w * f, h * f)
    f = f * 2
  end
  return packPixels(px, w * h * f * f), w * f, h * f
end

return Scale
