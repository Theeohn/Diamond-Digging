-- Red, Blue, Yellow, Gold, Silver and Crystal: dresses a layout in the
-- game's own cave tiles.
--
-- Nothing here is drawn or shipped.  The tiles are the game's own cave
-- tileset (CAVERN in Gen 1: Mt. Moon, Rock Tunnel, Victory Road, Cerulean
-- Cave; TILESET_CAVE in Gen 2: Union Cave, Mt. Moon, Victory Road, Silver
-- Cave), and which tile goes where is learned from those maps, the way
-- lib/cave.lua learns Gen 3's:
--
--   * the floor is the cell that people and items stand on;
--   * the clifftop is the commonest other plain walkable cell, and fills
--     the rock away from every opening (Gen 1's raised plateaus);
--   * each wall cell is four 8x8 quarters, and a quarter's tile follows from
--     its three outward neighbours (side, above/below, corner): open or not.
--
-- Walls are drawn quarter by quarter because a Gen 1 rim is half a cell
-- thick, so a quarter only ever sees its own corner of the cell; a wall one
-- cell thick gets a rim on both faces and every corner is closed.
--
-- The result is a tileset record of its own (the cave image, its own
-- 4x4-tile blocks, only the floor walkable: by walkable tile in Gen 1, by
-- each cell's collision byte in Gen 2) and the block grid of a map.
return function()
  local C = {}
  local GEN1 = { tileset = 'CAVERN',
    templates = { 'MT_MOON', 'ROCK_TUNNEL', 'VICTORY_ROAD', 'CERULEAN_CAVE', 'SEAFOAM', 'DIGLETTS_CAVE' } }

  local function bump(t, k) t[k] = (t[k] or 0) + 1 end
  local function top(t)
    local best, n = nil, -1
    for k, c in pairs(t) do
      if c > n or (c == n and tostring(k) < tostring(best)) then best, n = k, c end
    end
    return best, n
  end

  -- the tile grid of a map (4 tiles a block side), and cell helpers
  local function tileGrid(def, ts)
    local w, h = def.width * 4, def.height * 4
    local T, K = {}, {}
    for by = 0, def.height - 1 do
      for bx = 0, def.width - 1 do
        local id = def.blocks[by * def.width + bx + 1] or 0
        local block = ts.blocks[id + 1] or {}
        for i = 0, 15 do
          T[(by * 4 + math.floor(i / 4)) * w + bx * 4 + i % 4] = block[i + 1] or 0
        end
        -- Gen 2: each cell's collision byte (block 0 is the solid sentinel)
        local quad = ts.collision and ts.collision[id + 1]
        if quad then
          for i = 0, 3 do
            K[(by * 2 + math.floor(i / 2)) * (w / 2) + bx * 2 + i % 2] = id == 0 and 0xff or quad[i + 1]
          end
        end
      end
    end
    return { T = T, K = K, tw = w, th = h, cw = w / 2, ch = h / 2 }
  end
  local function cell(g, cx, cy)
    if cx < 0 or cy < 0 or cx >= g.cw or cy >= g.ch then return nil end
    local T, w = g.T, g.tw
    local i = cy * 2 * w + cx * 2
    return T[i], T[i + 1], T[i + w], T[i + w + 1]
  end

  -- The quarter at (sx, sy) of a cell looks outward: its side neighbour,
  -- its above/below neighbour and its corner neighbour.
  local QUARTERS = { { 0, 0, -1, -1 }, { 1, 0, 1, -1 }, { 0, 1, -1, 1 }, { 1, 1, 1, 1 } }
  local function qkey(q, h, v, d) return q * 8 + (h and 4 or 0) + (v and 2 or 0) + (d and 1 or 0) end

  -- Learns from the game's caves.  nil, why when it cannot.
  -- opts (Gen 2): { tilesets, maps, tileset = id, templates = { prefixes },
  --   walkable = function(coll) -> bool } -- by default Gen 1's CAVERN.
  function C.learn(data, opts)
    if C.learned then return true end
    opts = opts or GEN1
    local tilesets, maps = opts.tilesets or data.tilesets, opts.maps or data.maps
    local ts = tilesets and tilesets[opts.tileset]
    if not (ts and ts.blocks and ts.image) then return nil, 'This game has no cave tiles.' end
    local gen2 = opts.walkable ~= nil
    local walkable = {}
    for _, t in ipairs(ts.walkable or {}) do walkable[t] = true end
    local grids = {}
    for id, def in pairs(maps or {}) do
      if type(def) == 'table' and def.tileset == opts.tileset and def.blocks and def.width then
        for _, p in ipairs(opts.templates) do
          if id:find(p, 1, true) == 1 then
            local g = tileGrid(def, ts)
            g.def = def
            grids[#grids + 1] = g
            break
          end
        end
      end
    end
    if #grids == 0 then return nil, 'The cave maps could not be read.' end

    -- can a cell be walked on (Gen 1: its bottom-left tile; Gen 2: its byte)
    local function walk(g, cx, cy, c)
      if gen2 then return opts.walkable(g.K[cy * g.cw + cx] or 0xff) end
      return walkable[c] == true
    end
    -- the floor: what the caves' people and items stand on
    local under, floorColls, wallColls = {}, {}, {}
    for _, g in ipairs(grids) do
      for _, o in ipairs(g.def.objects or {}) do
        local a, b, c, d = cell(g, o.x or -1, o.y or -1)
        if a and a == b and b == c and c == d and walk(g, o.x, o.y, c) then bump(under, a) end
      end
    end
    local floor = top(under)
    if not floor then return nil, 'The cave floor could not be found.' end
    -- the clifftop: the commonest other plain cell (Gen 1's are walkable
    -- plateaus; Gen 2 walls its in)
    local plain = {}
    for _, g in ipairs(grids) do
      for cy = 0, g.ch - 1 do
        for cx = 0, g.cw - 1 do
          local a, b, c, d = cell(g, cx, cy)
          if a == b and b == c and c == d and c ~= floor and (gen2 or walk(g, cx, cy, c)) then bump(plain, c) end
          if gen2 then
            local k = g.K[cy * g.cw + cx]
            if a == floor and b == floor and c == floor and d == floor and walk(g, cx, cy, c) then bump(floorColls, k)
            elseif k and not opts.walkable(k) and k ~= 0xff then bump(wallColls, k) end
          end
        end
      end
    end
    local cliff = top(plain)
    if not cliff then return nil, 'The cave rock could not be found.' end

    -- the rock's pieces: the other tiles of cells that hold some clifftop
    -- (a plateau's edges and corners all do; a boulder pile or a ladder
    -- does not)
    local rock = { [cliff] = true }
    for _, g in ipairs(grids) do
      for cy = 0, g.ch - 1 do
        for cx = 0, g.cw - 1 do
          local t = { cell(g, cx, cy) }
          if t[1] and (t[1] == cliff or t[2] == cliff or t[3] == cliff or t[4] == cliff) then
            for i = 1, 4 do rock[t[i]] = true end
          end
        end
      end
    end
    -- what each quarter of a rock cell is, by what it looks out on
    local seen = {}
    for _, g in ipairs(grids) do
      local function kind(cx, cy)
        local a, b, c, d = cell(g, cx, cy)
        if not a then return nil end
        if a == floor and b == floor and c == floor and d == floor then return 'o' end
        if rock[a] and rock[b] and rock[c] and rock[d] then return 'w' end
        return nil
      end
      for cy = 0, g.ch - 1 do
        for cx = 0, g.cw - 1 do
          if kind(cx, cy) == 'w' then
            local tiles = { cell(g, cx, cy) }
            for q, Q in ipairs(QUARTERS) do
              local h, v, d = kind(cx + Q[3], cy), kind(cx, cy + Q[4]), kind(cx + Q[3], cy + Q[4])
              if h and v and d then
                local k = qkey(q, h == 'o', v == 'o', d == 'o')
                seen[k] = seen[k] or {}
                bump(seen[k], tiles[(Q[2] * 2) + Q[1] + 1])
              end
            end
          end
        end
      end
    end
    -- the quarter table: the commonest tile for each outlook.  With a side
    -- open the corner beyond it changes nothing (the rim follows the open
    -- side), so both are counted together.  An inner corner (only the
    -- corner open) takes a piece of its own when the game has one, else the
    -- clifftop, so the rims of the two walls meet cleanly.
    local quarter = {}
    for q = 1, 4 do
      quarter[q * 8] = cliff
      for k = 2, 7, 2 do
        local merged = {}
        for _, kk in ipairs({ k, k + 1 }) do
          for t, c in pairs(seen[q * 8 + kk] or {}) do merged[t] = (merged[t] or 0) + c end
        end
        local best = top(merged)
        -- a corner the game never draws (Gen 2's caves have no top corner
        -- piece) continues the side's rim up to it
        if not best and k == 6 then best = quarter[q * 8 + 4] end
        best = best or cliff
        quarter[q * 8 + k], quarter[q * 8 + k + 1] = best, best
      end
    end
    -- The rock's corners.  Where a rim turns into a side the game draws a cap
    -- piece, and where a block of rock sticks out (both its sides open) it
    -- draws a corner piece: each is the tile the game's own caves put with all
    -- four neighbours it has here (found by how often the game puts each pair
    -- together), the likeliest such tile if there are several, and a vote
    -- over the samples only where the game has none.
    local beside, above = {}, {}
    local leftOf, rightOf, upOf, downOf = {}, {}, {}, {} -- how often a tile is that side of a pair
    local every = {}
    for _, g in ipairs(grids) do
      for ty = 0, g.th - 1 do
        for tx = 0, g.tw - 1 do
          local t = g.T[ty * g.tw + tx]
          every[t] = true
          if tx + 1 < g.tw then
            local n = g.T[ty * g.tw + tx + 1]
            bump(beside, t * 1024 + n); bump(leftOf, t); bump(rightOf, n)
          end
          if ty + 1 < g.th then
            local n = g.T[(ty + 1) * g.tw + tx]
            bump(above, t * 1024 + n); bump(upOf, t); bump(downOf, n)
          end
        end
      end
    end
    local function quarterAt(tx, ty)
      for i, Q in ipairs(QUARTERS) do if Q[1] == tx and Q[2] == ty then return i end end
    end
    -- how likely `a` is, given the tile `b` that has to sit against it
    local function given(pairs_, a, b, total)
      local n = pairs_[a * 1024 + b]
      return n and n / total[b] or nil
    end
    -- the likelihood of `cand` for quarter q with these tiles around it: in
    -- its own cell (inH beside it, inV above or below it) and across the
    -- cell edges (outH, outV); nil when the game never pairs them so
    local function fit(q, cand, inH, outH, inV, outV)
      local Q = QUARTERS[q]
      local h1, h2, v1, v2
      if Q[1] == 0 then
        h1, h2 = given(beside, cand, inH, rightOf), given(beside, outH, cand, leftOf)
      else
        h1, h2 = given(beside, inH, cand, leftOf), given(beside, cand, outH, rightOf)
      end
      if Q[2] == 0 then
        v1, v2 = given(above, cand, inV, downOf), given(above, outV, cand, upOf)
      else
        v1, v2 = given(above, inV, cand, upOf), given(above, cand, outV, downOf)
      end
      return h1 and h2 and v1 and v2 and h1 * h2 * v1 * v2 or nil
    end
    local function likeliest(q, inH, outH, inV, outV, keep)
      local best, bestScore = nil, fit(q, keep, inH, outH, inV, outV) or 0
      if bestScore > 0 then return keep end
      for cand in pairs(every) do
        if cand ~= cliff and cand ~= floor then
          local score = fit(q, cand, inH, outH, inV, outV)
          if score and score > bestScore then best, bestScore = cand, score end
        end
      end
      return best or keep
    end
    -- a block's corner (both sides open): rims along both of its edges, floor
    -- beyond them
    for q, Q in ipairs(QUARTERS) do
      local inH = quarter[quarterAt(1 - Q[1], Q[2]) * 8 + 3]
      local inV = quarter[quarterAt(Q[1], 1 - Q[2]) * 8 + 5]
      local pick = likeliest(q, inH, floor, inV, floor, quarter[q * 8 + 6])
      quarter[q * 8 + 6], quarter[q * 8 + 7] = pick, pick
    end
    -- a rim turning into a side (only the corner open): the cap over the side
    -- rim below, where the rock turns toward the floor.  Where it turns away
    -- (the bottom of a room) the game draws no piece and the corner is rock.
    for q, Q in ipairs(QUARTERS) do
      local best = cliff
      if Q[2] == 1 then
        local nh = quarter[quarterAt(1 - Q[1], 1) * 8 + 2]
        local nv = quarter[quarterAt(Q[1], 0) * 8 + 4]
        best = likeliest(q, cliff, nh, cliff, nv, cliff)
      end
      quarter[q * 8 + 1] = best
    end

    -- the way out: the cell at a warp that leaves the cave for the outdoors,
    -- as the cave itself draws it; best an opening in a wall with floor in
    -- front (rock above it, floor below), the commonest such picture
    local exits, anyExit = {}, {}
    for _, g in ipairs(grids) do
      for _, wp in ipairs(g.def.warps or {}) do
        local dest = wp.destMap or wp.mapId or wp.dest
        local dd = dest and maps[dest]
        if dest == 'LAST_MAP' or (type(dd) == 'table' and dd.tileset ~= opts.tileset) then
          local t = { cell(g, wp.x or -1, wp.y or -1) }
          if t[1] then
            local key = table.concat(t, ',')
            local a = { cell(g, wp.x, wp.y - 1) }
            local b = { cell(g, wp.x, wp.y + 1) }
            local rockAbove = a[1] and not (a[1] == floor and a[3] == floor)
            local floorBelow = b[1] and b[1] == floor and b[3] == floor
            local isFloor = t[1] == floor and t[2] == floor and t[3] == floor and t[4] == floor
            if not isFloor then
              bump(anyExit, key)
              if rockAbove and floorBelow then bump(exits, key) end
            end
          end
        end
      end
    end
    local exitKey = top(exits) or top(anyExit)
    if exitKey then
      C.exit = {}
      for t in exitKey:gmatch('%d+') do C.exit[#C.exit + 1] = tonumber(t) end
    end
    C.source, C.floor, C.cliff, C.quarter = ts, floor, cliff, quarter
    C.gen2 = gen2
    if gen2 then
      C.floorColl = top(floorColls) or 0
      C.wallColl = top(wallColls) or 7
    end
    C.learned = true
    return true
  end

  -- The tileset our maps use: the game's cave image and palettes (its id
  -- stays CAVERN, which is what colour packs key on), our own blocks, and
  -- only the floor walkable.  Blocks are added as maps are dressed.
  function C.tileset()
    if C.ts then return C.ts end
    local src = C.source
    local fill = {}
    for i = 1, 16 do fill[i] = C.cliff end
    if C.gen2 then
      -- Gen 2: the cave tileset itself (its image, palettes and animation),
      -- with our blocks and their collision; block 0 is solid rock
      C.ts = {}
      for k, v in pairs(src) do C.ts[k] = v end
      C.ts.blocks = { fill }
      C.ts.collision = { { 0xff, 0xff, 0xff, 0xff } }
    else
      C.ts = {
        id = src.id or 'CAVERN', image = C.image or src.image, imageWidth = src.imageWidth,
        imageHeight = C.imageHeight or src.imageHeight,
        tilesPerRow = src.tilesPerRow, trueColor = src.trueColor, tileSources = C.tileSources or src.tileSources,
        walkable = { C.floor }, doorTiles = {}, warpTiles = {}, counterTiles = {},
        blocks = { fill }, grassTile = nil,
      }
    end
    C.byKey = { [table.concat(fill, ',') .. '|' .. (C.gen2 and '255,255,255,255' or '')] = 0 }
    return C.ts
  end

  local function blockId(tiles, quad)
    local k = table.concat(tiles, ',') .. '|' .. (quad and table.concat(quad, ',') or '')
    local id = C.byKey[k]
    if id then return id end
    local blocks = C.ts.blocks
    blocks[#blocks + 1] = { unpack(tiles) }
    id = #blocks - 1
    if quad then C.ts.collision[id + 1] = { unpack(quad) } end
    C.byKey[k] = id
    return id
  end

  -- Gen 1's caves have no doorway of their own inside (their way out is the
  -- floor at the map's edge), so the door is the cave mouth the game draws
  -- on its overworld: four tiles added under the cave tileset's own picture
  -- (`image`, a path the caller composes, `height` its new height), drawn
  -- with the cave's palette like every other tile there.
  function C.useExit(tiles, image, height, sources)
    C.exit = tiles
    C.image, C.imageHeight, C.tileSources = image, height, sources
    if C.ts then C.ts.image, C.ts.imageHeight, C.ts.tileSources = image, height, sources end
  end

  -- A block like `id` with one of its cells (0..3, row by row) drawn as the
  -- game's own way out; that cell stays solid (Gen 2: the wall's byte).
  function C.doorBlock(id, ci)
    local ts = C.tileset()
    if not C.exit then return nil end
    local src = ts.blocks[id + 1]
    if not src then return nil end
    local tiles = { unpack(src) }
    local ox, oy = (ci % 2) * 2, math.floor(ci / 2) * 2
    tiles[oy * 4 + ox + 1], tiles[oy * 4 + ox + 2] = C.exit[1], C.exit[2]
    tiles[(oy + 1) * 4 + ox + 1], tiles[(oy + 1) * 4 + ox + 2] = C.exit[3], C.exit[4]
    local quad
    if C.gen2 then
      quad = { unpack(ts.collision[id + 1] or { C.wallColl, C.wallColl, C.wallColl, C.wallColl }) }
      quad[ci + 1] = C.wallColl
    end
    return blockId(tiles, quad)
  end

  -- Dresses a w x h cell layout (w, h even); open(x, y) says which cells
  -- are floor.  Returns the block grid ((w/2) x (h/2), row-major).
  function C.dress(w, h, open)
    local ts = C.tileset()
    assert(ts and w % 2 == 0 and h % 2 == 0)
    local quarter, floor = C.quarter, C.floor
    local function o(x, y) return x >= 0 and y >= 0 and x < w and y < h and open(x, y) end
    local out, tiles = {}, {}
    local quad = C.gen2 and {} or nil
    local bw, bh = w / 2, h / 2
    for by = 0, bh - 1 do
      for bx = 0, bw - 1 do
        for ci = 0, 3 do
          local x, y = bx * 2 + ci % 2, by * 2 + math.floor(ci / 2)
          local ox, oy = (ci % 2) * 2, math.floor(ci / 2) * 2
          if quad then quad[ci + 1] = o(x, y) and C.floorColl or C.wallColl end
          for q, Q in ipairs(QUARTERS) do
            local t
            if o(x, y) then
              t = floor
            else
              t = quarter[qkey(q, o(x + Q[3], y), o(x, y + Q[4]), o(x + Q[3], y + Q[4]))]
            end
            tiles[(oy + Q[2]) * 4 + ox + Q[1] + 1] = t
          end
        end
        out[by * bw + bx + 1] = blockId(tiles, quad)
      end
    end
    return out
  end

  return C
end
