-- Little-endian reads over a byte string, bounds-checked.  Offsets are
-- zero-based, as in every DS format document.
local Bin = {}

local floor = math.floor

function Bin.reader(data, label)
  assert(type(data) == "string", "binary data must be a string")
  local size = #data
  local r = { size = size, data = data }
  label = label or "data"
  local function check(o, n)
    if o < 0 or o + n > size then
      error(("%s: read of %d byte(s) at 0x%x is outside its %d bytes"):format(label, n, o, size), 0)
    end
  end
  function r.u8(o) check(o, 1); return data:byte(o + 1) end
  function r.u16(o) check(o, 2); local a, b = data:byte(o + 1, o + 2); return a + b * 256 end
  function r.u32(o)
    check(o, 4)
    local a, b, c, d = data:byte(o + 1, o + 4)
    return a + b * 256 + c * 65536 + d * 16777216
  end
  function r.s16(o) local n = r.u16(o); return n >= 32768 and n - 65536 or n end
  function r.s32(o) local n = r.u32(o); return n >= 2147483648 and n - 4294967296 or n end
  function r.sub(o, n) check(o, n); return data:sub(o + 1, o + n) end
  function r.str(o, n) return (r.sub(o, n):gsub("%z.*$", "")) end
  return r
end

-- bits [shift, shift + count) of a non-negative integer
function Bin.bits(n, shift, count)
  return floor(n / 2 ^ shift) % 2 ^ count
end

-- a signed `count`-bit field
function Bin.sbits(n, shift, count)
  local v = floor(n / 2 ^ shift) % 2 ^ count
  if v >= 2 ^ (count - 1) then v = v - 2 ^ count end
  return v
end

-- RGB555 to 0-255 channels, the DS way (5-bit value, top bits repeated)
function Bin.rgb555(v)
  local r, g, b = v % 32, floor(v / 32) % 32, floor(v / 1024) % 32
  return r * 8 + floor(r / 4), g * 8 + floor(g / 4), b * 8 + floor(b / 4)
end

-- A Nitro file: magic, BOM, version, size, header size, block count, then
-- the block offsets.  Returns { [magic] = offset } for each block.
function Bin.blocks(r, magic)
  if r.sub(0, 4) ~= magic then error(("expected %s, found %q"):format(magic, r.sub(0, 4)), 0) end
  local count = r.u16(14)
  local out = {}
  for i = 0, count - 1 do
    local off = r.u32(16 + i * 4)
    out[r.sub(off, 4)] = off
  end
  return out
end

-- A Nitro "info list" (resource dictionary): count, a tree we don't need,
-- then fixed-size entries and 16-byte names.  Returns a list of
-- { offset = <entry offset>, name = <string> }.
function Bin.dict(r, pos)
  local count = r.u8(pos + 1)
  local p = pos + 4 + 8 + 4 * count
  local entrySize = r.u16(p)
  p = p + 4
  local names = p + entrySize * count
  local out = {}
  for i = 0, count - 1 do
    out[i + 1] = { offset = p + i * entrySize, name = r.str(names + i * 16, 16) }
  end
  return out
end

return Bin
