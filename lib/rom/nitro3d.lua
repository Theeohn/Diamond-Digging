-- Nitro 3D: BMD0 models and BTX0 texture sets to flat triangle lists.
--
-- A model comes out as parts, one per material in draw order:
--   { texture = "name" or nil, palette = "name" or nil, alpha = 0..1,
--     wrapS, wrapT = "clamp" | "repeat" | "mirroredrepeat",
--     verts = { x, y, z, u, v, r, g, b, a, ... }, count = <vertices> }
-- in world units (a map tile is 16), with lighting baked into the colour.
-- Textures decode to RGBA8 strings.
--
-- Formats per GBATEK (3D engine) and the NITRO-System G3D layout as
-- documented by apicula (scurest/apicula, MIT/Apache-2.0); no code from either.
local need = ...
local Bin = need("rom/bin")

local N3 = {}
local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min
local bits, sbits = Bin.bits, Bin.sbits

-- ------------------------------------------------------------------ matrices
-- DS matrices act on row vectors: v' = v * M.  Stored as 12 numbers, the
-- 3x3 part row by row, then the translation row.
local function identity() return { 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0 } end

-- a * b (row-vector order: a applies first)
local function mul(a, b)
  local o = {}
  for r = 0, 3 do
    local x, y, z = a[r * 3 + 1], a[r * 3 + 2], a[r * 3 + 3]
    for c = 1, 3 do
      o[r * 3 + c] = x * b[c] + y * b[3 + c] + z * b[6 + c] + (r == 3 and b[9 + c] or 0)
    end
  end
  return o
end
N3.mul = mul

local function point(m, x, y, z)
  return x * m[1] + y * m[4] + z * m[7] + m[10],
    x * m[2] + y * m[5] + z * m[8] + m[11],
    x * m[3] + y * m[6] + z * m[9] + m[12]
end

local function direction(m, x, y, z)
  local a, b, c = x * m[1] + y * m[4] + z * m[7], x * m[2] + y * m[5] + z * m[8], x * m[3] + y * m[6] + z * m[9]
  local l = sqrt(a * a + b * b + c * c)
  if l > 0 then return a / l, b / l, c / l end
  return 0, 1, 0
end

-- ------------------------------------------------------------------ textures
local FORMAT_BITS = { [1] = 8, [2] = 2, [3] = 4, [4] = 8, [6] = 8 }

-- TEX0 block at `t`: texture and palette tables
function N3.tex0(r, t)
  local texInfo = r.u16(t + 0x0e)
  local texData = r.u32(t + 0x14)
  local cmpData = r.u32(t + 0x24)
  local cmpInfo = r.u32(t + 0x28)
  local palInfo = r.u32(t + 0x34)
  local palData = r.u32(t + 0x38)
  local set = { reader = r, textures = {}, palettes = {}, order = {} }
  for _, e in ipairs(Bin.dict(r, t + texInfo)) do
    local word = r.u32(e.offset)
    local format = bits(word, 26, 3)
    local off = bits(word, 0, 16) * 8
    set.textures[e.name] = {
      name = e.name, format = format,
      width = 8 * 2 ^ bits(word, 20, 3), height = 8 * 2 ^ bits(word, 23, 3),
      clear = bits(word, 29, 1) == 1,
      offset = t + (format == 5 and cmpData or texData) + off,
      index = format == 5 and (t + cmpInfo + off / 2) or nil,
    }
    set.order[#set.order + 1] = e.name
  end
  for _, e in ipairs(Bin.dict(r, t + palInfo)) do
    set.palettes[e.name] = { name = e.name, offset = t + palData + r.u16(e.offset) * 8 }
  end
  return set
end

function N3.btx(data)
  local r = Bin.reader(data, "BTX0")
  local blocks = Bin.blocks(r, "BTX0")
  assert(blocks.TEX0, "texture set has no TEX0 block")
  return N3.tex0(r, blocks.TEX0)
end

local function colour(r, palOffset, i)
  local v = r.u16(palOffset + i * 2)
  local cr, cg, cb = Bin.rgb555(v)
  return cr, cg, cb
end

-- RGBA8 string for texture `tex` with palette `pal` (nil for direct colour)
function N3.decode(set, tex, pal)
  local r = set.reader
  local w, h, f = tex.width, tex.height, tex.format
  local out = {}
  local n = 0
  local char = string.char
  local function put(cr, cg, cb, ca)
    n = n + 1; out[n] = char(cr, cg, cb, ca)
  end
  local po = pal and pal.offset
  if f == 7 then
    for i = 0, w * h - 1 do
      local v = r.u16(tex.offset + i * 2)
      local cr, cg, cb = Bin.rgb555(v)
      put(cr, cg, cb, v >= 32768 and 255 or 0)
    end
  elseif f == 5 then
    -- 4x4 compressed: per block, 16 two-bit texels and a palette word
    local px = {}
    local bw = w / 4
    for b = 0, bw * (h / 4) - 1 do
      local texels = r.u32(tex.offset + b * 4)
      local info = r.u16(tex.index + b * 2)
      local base = bits(info, 0, 14) * 4
      local mode = bits(info, 14, 2)
      local c = {}
      local function pc(i) local a, g2, b2 = colour(r, po + base, i); return { a, g2, b2, 255 } end
      c[1], c[2] = pc(0), pc(1)
      if mode == 0 then c[3] = pc(2); c[4] = { 0, 0, 0, 0 }
      elseif mode == 1 then
        c[3] = { floor((c[1][1] + c[2][1]) / 2), floor((c[1][2] + c[2][2]) / 2), floor((c[1][3] + c[2][3]) / 2), 255 }
        c[4] = { 0, 0, 0, 0 }
      elseif mode == 2 then c[3] = pc(2); c[4] = pc(3)
      else
        c[3] = { floor((c[1][1] * 5 + c[2][1] * 3) / 8), floor((c[1][2] * 5 + c[2][2] * 3) / 8), floor((c[1][3] * 5 + c[2][3] * 3) / 8), 255 }
        c[4] = { floor((c[1][1] * 3 + c[2][1] * 5) / 8), floor((c[1][2] * 3 + c[2][2] * 5) / 8), floor((c[1][3] * 3 + c[2][3] * 5) / 8), 255 }
      end
      local bx, by = (b % bw) * 4, floor(b / bw) * 4
      for i = 0, 15 do
        px[(by + floor(i / 4)) * w + bx + i % 4] = c[bits(texels, i * 2, 2) + 1]
      end
    end
    for i = 0, w * h - 1 do local p = px[i]; put(p[1], p[2], p[3], p[4]) end
  else
    local depth = FORMAT_BITS[f]
    if not depth then error("unsupported texture format " .. tostring(f), 0) end
    local per = 8 / depth
    local cache = {}
    for i = 0, w * h - 1 do
      local byte = r.u8(tex.offset + floor(i / per))
      local v = depth == 8 and byte or bits(byte, (i % per) * depth, depth)
      local index, alpha = v, 255
      if f == 1 then index, alpha = v % 32, floor(bits(v, 5, 3) * 255 / 7 + 0.5)
      elseif f == 6 then index, alpha = v % 8, floor(bits(v, 3, 5) * 255 / 31 + 0.5)
      elseif index == 0 and tex.clear then alpha = 0 end
      local key = index
      local cc = cache[key]
      if not cc then
        local cr, cg, cb = colour(r, po, index)
        cc = { cr, cg, cb }
        cache[key] = cc
      end
      put(cc[1], cc[2], cc[3], alpha)
    end
  end
  return table.concat(out)
end

-- ------------------------------------------------------------------ models
local function fx16(r, o) return r.s16(o) / 4096 end
local function fx32(r, o) return r.s32(o) / 4096 end

local PIVOT = { { 4, 5, 7, 8 }, { 3, 5, 6, 8 }, { 3, 4, 6, 7 }, { 1, 2, 7, 8 }, { 0, 2, 6, 8 },
  { 0, 1, 6, 7 }, { 1, 2, 4, 5 }, { 0, 2, 3, 5 }, { 0, 1, 3, 4 } }

-- a node's local matrix: scale, then rotation, then translation
local function nodeMatrix(r, o)
  local flag = r.u16(o)
  local p = o + 4
  local tx, ty, tz = 0, 0, 0
  if bits(flag, 0, 1) == 0 then tx, ty, tz = fx32(r, p), fx32(r, p + 4), fx32(r, p + 8); p = p + 12 end
  local m = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
  if bits(flag, 1, 1) == 0 then
    if bits(flag, 3, 1) == 1 then
      local a, b = fx16(r, p), fx16(r, p + 2); p = p + 4
      local idx = bits(flag, 4, 4)
      local u = PIVOT[idx + 1]
      m = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
      m[idx + 1] = bits(flag, 8, 1) == 1 and -1 or 1
      m[u[1] + 1] = a
      m[u[2] + 1] = b
      m[u[3] + 1] = bits(flag, 9, 1) == 1 and -b or b
      m[u[4] + 1] = bits(flag, 10, 1) == 1 and -a or a
    else
      m[1] = fx16(r, o + 2)
      for i = 2, 9 do m[i] = fx16(r, p); p = p + 2 end
    end
  end
  local sx, sy, sz = 1, 1, 1
  if bits(flag, 2, 1) == 0 then sx, sy, sz = fx32(r, p), fx32(r, p + 4), fx32(r, p + 8) end
  return { m[1] * sx, m[2] * sx, m[3] * sx, m[4] * sy, m[5] * sy, m[6] * sy, m[7] * sz, m[8] * sz, m[9] * sz, tx, ty, tz }
end

local function materials(r, base)
  local texPair, palPair = r.u16(base), r.u16(base + 2)
  local mats = {}
  for i, e in ipairs(Bin.dict(r, base + 4)) do
    local o = base + r.u32(e.offset)
    local diffAmb, specEmi, polyAttr = r.u32(o + 4), r.u32(o + 8), r.u32(o + 12)
    local teximg = r.u32(o + 20)
    local flag = r.u16(o + 30)
    local m = {
      name = e.name, diffAmb = diffAmb, specEmi = specEmi, polyAttr = polyAttr,
      repeatS = bits(teximg, 16, 1) == 1, repeatT = bits(teximg, 17, 1) == 1,
      flipS = bits(teximg, 18, 1) == 1, flipT = bits(teximg, 19, 1) == 1,
      sS = 1, sT = 1, tS = 0, tT = 0,
      origW = r.u16(o + 32), origH = r.u16(o + 34),
    }
    if bits(flag, 0, 1) == 1 then
      local p = o + 44
      if bits(flag, 1, 1) == 0 then m.sS, m.sT = fx32(r, p), fx32(r, p + 4); p = p + 8 end
      if bits(flag, 2, 1) == 0 then p = p + 4 end
      if bits(flag, 3, 1) == 0 then m.tS, m.tT = fx32(r, p), fx32(r, p + 4) end
    end
    mats[i - 1] = m
  end
  local function bind(pos, key)
    for _, e in ipairs(Bin.dict(r, base + pos)) do
      local list, num = base + r.u16(e.offset), r.u8(e.offset + 2)
      for k = 0, num - 1 do
        local m = mats[r.u8(list + k)]
        if m then m[key] = e.name end
      end
    end
  end
  bind(texPair, "texture")
  bind(palPair, "palette")
  return mats
end

local PARAMS = {
  [0x10] = 1, [0x11] = 0, [0x12] = 1, [0x13] = 1, [0x14] = 1, [0x15] = 0, [0x16] = 16, [0x17] = 12,
  [0x18] = 16, [0x19] = 12, [0x1a] = 9, [0x1b] = 3, [0x1c] = 3, [0x20] = 1, [0x21] = 1, [0x22] = 1,
  [0x23] = 2, [0x24] = 1, [0x25] = 1, [0x26] = 1, [0x27] = 1, [0x28] = 1, [0x29] = 1, [0x2a] = 1,
  [0x2b] = 1, [0x30] = 1, [0x31] = 1, [0x32] = 1, [0x33] = 1, [0x34] = 32, [0x40] = 1, [0x41] = 0,
  [0x50] = 1, [0x60] = 1, [0x70] = 3, [0x71] = 2, [0x72] = 1,
}

local function c555(v) return v % 32, floor(v / 32) % 32, floor(v / 1024) % 32 end

-- Runs one shape's display list, appending triangles to `part`.
local function runList(r, start, size, state, part, light)
  local stack, mat, tex = state.stack, state.mat, state.tex
  local cur = state.cur
  local vx, vy, vz = 0, 0, 0
  local s, t = 0, 0
  local cr, cg, cb = state.r, state.g, state.b
  local prim, poly = nil, {}
  local verts, count = part.verts, part.count
  -- texture coordinates are authored against the material's original
  -- texture size; the hardware rescales them when a different one is bound
  local tw = (mat.origW and mat.origW > 0) and mat.origW or (tex and tex.width or 8)
  local th = (mat.origH and mat.origH > 0) and mat.origH or (tex and tex.height or 8)
  local scale = state.posScale

  local function emitVertex(v)
    local n = #verts
    verts[n + 1], verts[n + 2], verts[n + 3] = v[1], v[2], v[3]
    verts[n + 4], verts[n + 5] = v[4], v[5]
    verts[n + 6], verts[n + 7], verts[n + 8], verts[n + 9] = v[6], v[7], v[8], v[9]
    count = count + 1
  end
  local function tri(a, b, c) emitVertex(a); emitVertex(b); emitVertex(c) end
  local function vertex()
    local x, y, z = point(cur, vx, vy, vz)
    local u = (s * mat.sS + mat.tS) / tw
    local v = (t * mat.sT + mat.tT) / th
    local v9 = { x * scale, y * scale, z * scale, u, v, cr / 31, cg / 31, cb / 31, part.alpha }
    poly[#poly + 1] = v9
    local k = #poly
    if prim == 0 and k == 3 then tri(poly[1], poly[2], poly[3]); poly = {}
    elseif prim == 1 and k == 4 then tri(poly[1], poly[2], poly[3]); tri(poly[1], poly[3], poly[4]); poly = {}
    elseif prim == 2 and k >= 3 then
      if k % 2 == 1 then tri(poly[k - 2], poly[k - 1], poly[k]) else tri(poly[k - 1], poly[k - 2], poly[k]) end
    elseif prim == 3 and k >= 4 and k % 2 == 0 then
      tri(poly[k - 3], poly[k - 2], poly[k]); tri(poly[k - 3], poly[k], poly[k - 1])
    end
  end

  local p, stop = start, start + size
  while p + 4 <= stop do
    local ops = { r.u8(p), r.u8(p + 1), r.u8(p + 2), r.u8(p + 3) }
    p = p + 4
    for _, op in ipairs(ops) do
      local np = PARAMS[op]
      if op ~= 0 and np == nil then error(("unknown 3D command 0x%02x"):format(op), 0) end
      if op ~= 0 then
        local a = np > 0 and r.u32(p) or 0
        if op == 0x14 then cur = stack[a % 32] or cur
        elseif op == 0x15 then cur = identity()
        elseif op == 0x1b then
          local m = identity(); m[1], m[5], m[9] = r.s32(p) / 4096, r.s32(p + 4) / 4096, r.s32(p + 8) / 4096
          cur = mul(m, cur)
        elseif op == 0x1c then
          local m = identity(); m[10], m[11], m[12] = r.s32(p) / 4096, r.s32(p + 4) / 4096, r.s32(p + 8) / 4096
          cur = mul(m, cur)
        elseif op == 0x20 then cr, cg, cb = c555(a)
        elseif op == 0x21 then
          local nx, ny, nz = sbits(a, 0, 10) / 512, sbits(a, 10, 10) / 512, sbits(a, 20, 10) / 512
          nx, ny, nz = direction(cur, nx, ny, nz)
          cr, cg, cb = light(nx, ny, nz)
        elseif op == 0x22 then s, t = sbits(a, 0, 16) / 16, sbits(a, 16, 16) / 16
        elseif op == 0x23 then
          vx, vy, vz = sbits(a, 0, 16) / 4096, sbits(a, 16, 16) / 4096, sbits(r.u32(p + 4), 0, 16) / 4096
          vertex()
        elseif op == 0x24 then vx, vy, vz = sbits(a, 0, 10) / 64, sbits(a, 10, 10) / 64, sbits(a, 20, 10) / 64; vertex()
        elseif op == 0x25 then vx, vy = sbits(a, 0, 16) / 4096, sbits(a, 16, 16) / 4096; vertex()
        elseif op == 0x26 then vx, vz = sbits(a, 0, 16) / 4096, sbits(a, 16, 16) / 4096; vertex()
        elseif op == 0x27 then vy, vz = sbits(a, 0, 16) / 4096, sbits(a, 16, 16) / 4096; vertex()
        elseif op == 0x28 then
          vx, vy, vz = vx + sbits(a, 0, 10) / 4096, vy + sbits(a, 10, 10) / 4096, vz + sbits(a, 20, 10) / 4096
          vertex()
        elseif op == 0x30 then
          if bits(a, 15, 1) == 1 then cr, cg, cb = c555(a % 32768) end
        elseif op == 0x40 then prim, poly = a % 4, {}
        elseif op == 0x41 then poly = {}
        end
        p = p + np * 4
      end
    end
  end
  part.count = count
  state.cur, state.r, state.g, state.b = cur, cr, cg, cb
end

-- DS-style lighting for a material, as the field lights it.
-- `env` = { lights = { { dir = {x,y,z}, color = {r,g,b} }, ... } } (0-31)
local function lighter(m, env)
  local dr, dg, db = c555(m.diffAmb % 32768)
  local ar, ag, ab = c555(bits(m.diffAmb, 16, 15))
  local er, eg, eb = c555(bits(m.specEmi, 16, 15))
  local enabled = bits(m.polyAttr, 0, 4)
  return function(nx, ny, nz)
    local r, g, b = er, eg, eb
    for i, l in ipairs(env.lights) do
      if bits(enabled, i - 1, 1) == 1 and l.color then
        local d = max(0, -(l.dir[1] * nx + l.dir[2] * ny + l.dir[3] * nz))
        local lr, lg, lb = l.color[1], l.color[2], l.color[3]
        r = r + (dr * lr * d + ar * lr) / 31
        g = g + (dg * lg * d + ag * lg) / 31
        b = b + (db * lb * d + ab * lb) / 31
      end
    end
    return min(31, r), min(31, g), min(31, b)
  end
end

local function wrap(rep, flip)
  if not rep then return "clamp" end
  return flip and "mirroredrepeat" or "repeat"
end

-- Converts the first model in a BMD0.  `texSet` (from N3.btx) supplies
-- textures when the model has none of its own.
function N3.model(data, texSet, env)
  local r = Bin.reader(data, "BMD0")
  local blocks = Bin.blocks(r, "BMD0")
  local mdl = assert(blocks.MDL0, "model has no MDL0 block")
  local own = blocks.TEX0 and N3.tex0(r, blocks.TEX0)
  env = env or { lights = {} }
  local entry = Bin.dict(r, mdl + 8)[1]
  local base = mdl + r.u32(entry.offset)
  local sbc = base + r.u32(base + 4)
  local matBase = base + r.u32(base + 8)
  local shpBase = base + r.u32(base + 12)
  local posScale = fx32(r, base + 0x1c)
  local nodeDict = Bin.dict(r, base + 0x40)
  local nodes = {}
  for i, e in ipairs(nodeDict) do nodes[i - 1] = nodeMatrix(r, base + 0x40 + r.u32(e.offset)) end
  local mats = materials(r, matBase)
  local shapes = {}
  for i, e in ipairs(Bin.dict(r, shpBase)) do
    local o = shpBase + r.u32(e.offset)
    shapes[i - 1] = { start = o + r.u32(o + 8), size = r.u32(o + 12) }
  end

  local state = { stack = {}, cur = identity(), posScale = posScale, r = 31, g = 31, b = 31 }
  local parts, byMat = {}, {}
  local current, visible = nil, true
  local p = sbc
  local guard = 0
  while true do
    guard = guard + 1
    if guard > 100000 then error("render commands never end", 0) end
    local op = r.u8(p)
    local cmd, var = op % 32, floor(op / 32)
    if cmd == 0x00 then p = p + 1
    elseif cmd == 0x01 then break
    elseif cmd == 0x02 then visible = r.u8(p + 2) == 1; p = p + 3
    elseif cmd == 0x03 then state.cur = state.stack[r.u8(p + 1)] or state.cur; p = p + 2
    elseif cmd == 0x04 then
      local m = mats[r.u8(p + 1)]
      current = m
      if m and bits(m.diffAmb, 15, 1) == 1 then state.r, state.g, state.b = c555(m.diffAmb % 32768) end
      p = p + 2
    elseif cmd == 0x05 then
      local shape = shapes[r.u8(p + 1)]
      if shape and current and visible then
        local m = current
        local part = byMat[m]
        if not part then
          local set = (own and m.texture and own.textures[m.texture]) and own or texSet
          local tex = m.texture and set and set.textures[m.texture]
          part = {
            texture = tex and m.texture or nil, palette = tex and m.palette or nil, set = tex and set or nil,
            alpha = bits(m.polyAttr, 16, 5) / 31,
            wrapS = wrap(m.repeatS, m.flipS), wrapT = wrap(m.repeatT, m.flipT),
            verts = {}, count = 0, tex = tex,
          }
          if part.alpha == 0 then part.alpha = 1 end -- wireframe on the DS; drawn solid here
          byMat[m] = part
          parts[#parts + 1] = part
        end
        state.mat, state.tex = m, part.tex
        runList(r, shape.start, shape.size, state, part, lighter(m, env))
      end
      p = p + 2
    elseif cmd == 0x06 then
      local node, src, dest = r.u8(p + 1), nil, nil
      local n = 4
      if var == 1 then dest = r.u8(p + 4); n = 5
      elseif var == 2 then src = r.u8(p + 4); n = 5
      elseif var == 3 then dest, src = r.u8(p + 4), r.u8(p + 5); n = 6 end
      if src then state.cur = state.stack[src] or identity() end
      state.cur = mul(nodes[node] or identity(), state.cur)
      if dest then state.stack[dest] = state.cur end
      p = p + n
    elseif cmd == 0x07 or cmd == 0x08 then
      local n = 2
      if var == 1 or var == 2 then n = 3 elseif var == 3 then n = 4 end
      p = p + n
    elseif cmd == 0x09 then
      local dest, count = r.u8(p + 1), r.u8(p + 2)
      -- skinning: keep the heaviest matrix (these models barely use it)
      local best, bw = nil, -1
      for k = 0, count - 1 do
        local w = r.u8(p + 3 + k * 3 + 2)
        if w > bw then best, bw = state.stack[r.u8(p + 3 + k * 3)], w end
      end
      state.stack[dest] = best or state.cur
      p = p + 3 + count * 3
    elseif cmd == 0x0a then p = p + 9
    elseif cmd == 0x0b then
      -- POSSCALE: scale vertices by the model's position scale (0x2b undoes
      -- it), applied before the node transform like any other multiply
      local k = var == 1 and 1 / posScale or posScale
      local m = identity(); m[1], m[5], m[9] = k, k, k
      state.cur = mul(m, state.cur)
      state.posScale = 1
      p = p + 1
    elseif cmd == 0x0c or cmd == 0x0d then p = p + 3
    else error(("unknown render command 0x%02x"):format(op), 0) end
  end
  -- DS colours are 5-bit; the mod has always drawn them as linear-light
  -- 8-bit values (the darker cave look), so convert once here.
  local lin = {}
  for i = 0, 31 do
    local c = (i * 8 + floor(i / 4)) / 255
    lin[i] = c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
  end
  local function linear(v)
    local i = floor(v * 31 + 0.5)
    return lin[max(0, min(31, i))]
  end
  local out = {}
  for _, part in ipairs(parts) do
    if part.count > 0 then
      local v = part.verts
      for i = 6, #v, 9 do v[i], v[i + 1], v[i + 2] = linear(v[i]), linear(v[i + 1]), linear(v[i + 2]) end
      out[#out + 1] = part
    end
  end
  return { parts = out, texSet = own }
end

return N3
