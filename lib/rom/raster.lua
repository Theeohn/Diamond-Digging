-- Flattens a Platinum 3D model into a small picture, in software.
--
-- Diamond Digging draws the Secret Base as the game's own 2D cave, so each
-- decoration is a sprite.  This turns the model in the player's own ROM into
-- that sprite: an orthographic view from the front and above, textured,
-- depth tested, then shrunk with a box filter for clean edges.
-- Pure Lua, no love, so tests can run it.
local R = {}

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

-- view: x to the right; Y (up) and Z (toward the viewer) both move down
-- the picture, tilted like the field's camera.
local TILT_Y, TILT_Z = 0.82, 0.57

-- model.parts[i].verts is 9 floats a vertex (x y z u v r g b a), three a
-- triangle.  textures(part) -> { w, h, rgba } or nil.
-- tile: model units in one map tile.  o.fit: the footprint's width in
-- tiles; a model narrower than that is drawn bigger (at most o.grow times)
-- so it fills its footprint, as the eye expects of a decoration on a grid,
-- rather than keeping the DS's small size for a doll or a cushion.
-- Returns w, h, rgba, and the footprint offsets, or nil if the model has
-- no triangles.
function R.icon(model, textures, o)
  o = o or {}
  local tile = o.tile or 16
  local px = o.px or 16 -- pixels a tile becomes
  local ss = o.supersample or 2
  -- the bounds of the model in the picture
  local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
  local z0, z1 = math.huge, -math.huge
  for _, part in ipairs(model.parts) do
    local v = part.verts
    for i = 1, part.count * 9, 9 do
      local x, y, z = v[i], v[i + 1], v[i + 2]
      local sy = -y * TILT_Y + z * TILT_Z
      x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, sy), max(y1, sy)
      z0, z1 = min(z0, z), max(z1, z)
    end
  end
  if x0 == math.huge then return nil end
  local grow = 1
  if o.fit then
    local wide = (x1 - x0) / tile
    local want = o.fit * (o.fill or 0.875)
    if wide > 0 and wide < want then grow = min(o.grow or 2, want / wide) end
  end
  local scale = px / tile * ss * grow
  local W, H = max(1, ceil((x1 - x0) * scale)), max(1, ceil((y1 - y0) * scale))
  local color, depth = {}, {}
  for i = 1, W * H do depth[i] = -math.huge end

  for _, part in ipairs(model.parts) do
    local v = part.verts
    local tex = textures and part.texture and textures(part) or nil
    for i = 1, part.count * 9, 27 do
      local P = {}
      for k = 0, 2 do
        local b = i + k * 9
        local x, y, z = v[b], v[b + 1], v[b + 2]
        P[k + 1] = { (x - x0) * scale, (-y * TILT_Y + z * TILT_Z - y0) * scale,
          y * TILT_Y + z * TILT_Z, v[b + 3], v[b + 4], v[b + 5], v[b + 6], v[b + 7] }
      end
      local a, b, c = P[1], P[2], P[3]
      local area = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
      if math.abs(area) > 1e-6 then
        local minx, maxx = max(0, floor(min(a[1], b[1], c[1]))), min(W - 1, ceil(max(a[1], b[1], c[1])))
        local miny, maxy = max(0, floor(min(a[2], b[2], c[2]))), min(H - 1, ceil(max(a[2], b[2], c[2])))
        for y = miny, maxy do
          for x = minx, maxx do
            local qx, qy = x + 0.5, y + 0.5
            local w0 = ((b[1] - qx) * (c[2] - qy) - (b[2] - qy) * (c[1] - qx)) / area
            local w1 = ((c[1] - qx) * (a[2] - qy) - (c[2] - qy) * (a[1] - qx)) / area
            local w2 = 1 - w0 - w1
            if w0 >= -0.001 and w1 >= -0.001 and w2 >= -0.001 then
              local z = w0 * a[3] + w1 * b[3] + w2 * c[3]
              local idx = y * W + x + 1
              if z > depth[idx] then
                local cr = w0 * a[6] + w1 * b[6] + w2 * c[6]
                local cg = w0 * a[7] + w1 * b[7] + w2 * c[7]
                local cb = w0 * a[8] + w1 * b[8] + w2 * c[8]
                local r, g, bl, al = cr, cg, cb, 1
                if tex then
                  local u = (w0 * a[4] + w1 * b[4] + w2 * c[4])
                  local vv = (w0 * a[5] + w1 * b[5] + w2 * c[5])
                  u, vv = u - floor(u), vv - floor(vv)
                  local tx, ty = min(tex.w - 1, floor(u * tex.w)), min(tex.h - 1, floor(vv * tex.h))
                  local o4 = (ty * tex.w + tx) * 4
                  local s = tex.rgba
                  al = s:byte(o4 + 4) / 255
                  r, g, bl = s:byte(o4 + 1) / 255 * cr, s:byte(o4 + 2) / 255 * cg, s:byte(o4 + 3) / 255 * cb
                end
                if al > 0.5 then
                  depth[idx] = z
                  color[idx] = { min(1, r), min(1, g), min(1, bl) }
                end
              end
            end
          end
        end
      end
    end
  end

  -- shrink by the supersample factor
  local w, h = ceil(W / ss), ceil(H / ss)
  local out = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local r, g, b, n = 0, 0, 0, 0
      for dy = 0, ss - 1 do
        for dx = 0, ss - 1 do
          local sx, sy = x * ss + dx, y * ss + dy
          local c = sx < W and sy < H and color[sy * W + sx + 1]
          if c then r, g, b, n = r + c[1], g + c[2], b + c[3], n + 1 end
        end
      end
      local alpha = n / (ss * ss)
      if alpha >= 0.5 then
        out[#out + 1] = string.char(floor(r / n * 255 + 0.5), floor(g / n * 255 + 0.5), floor(b / n * 255 + 0.5), 255)
      else
        out[#out + 1] = "\0\0\0\0"
      end
    end
  end
  return w, h, table.concat(out), { x0 = x0, x1 = x1, z0 = z0, z1 = z1, width = (x1 - x0) / tile, grow = grow }
end

return R
