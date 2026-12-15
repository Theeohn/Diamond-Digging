-- Dresses a grid of open and solid cells in the game's own cave art.
--
-- Nothing is drawn here and no art is stored.  The mod reads how the game
-- already builds a real cave (Mt. Moon in FireRed and LeafGreen, Granite
-- Cave in Hoenn): for every cell it notes which of the cells around it are
-- open and which metatile the game put there.  Then any layout, Platinum's
-- tunnels or the Secret Base room, gets the metatile the game used for the
-- same surroundings, so the Underground looks and walks like a vanilla cave
-- on whichever game is being played.
return function()
  local C = {}

  -- the eight cells around a cell, then four two cells away: the second
  -- ring tells the wall's outline from its fill
  local NEAR = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } }
  local FAR = { { 0, -2 }, { -2, 0 }, { 2, 0 }, { 0, 2 } }

  -- maps to learn from, best first; the first family the game has wins
  C.TEMPLATES = {
    { 'MT_MOON_1F', 'MT_MOON_B1F', 'MT_MOON_B2F' },
    { 'GRANITE_CAVE_1F', 'GRANITE_CAVE_B1F', 'GRANITE_CAVE_B2F' },
    { 'ROCK_TUNNEL_1F', 'ROCK_TUNNEL_B1F' },
    { 'VICTORY_ROAD_1F', 'VICTORY_ROAD_B1F', 'VICTORY_ROAD_B2F' },
    { 'METEOR_FALLS_1F_1R', 'METEOR_FALLS_1F_2R' },
  }

  local function walkable(coll)
    local ok, P = pcall(require, 'src.world.gen2.Permissions')
    if ok and P and P.isWalkable then
      C.walkable = function(c) return P.isWalkable(c) == true end
    else
      C.walkable = function(c) return c ~= 0x07 and c ~= 0xff and c ~= 0x29 end
    end
    return C.walkable(coll)
  end
  C.walkable = walkable

  local function bump(counter, key)
    counter[key] = (counter[key] or 0) + 1
  end

  -- the most seen record of a counter; ties go to the lower id
  local function mode(counter)
    local best, bestN
    for key, n in pairs(counter) do
      if not bestN or n > bestN or (n == bestN and key < best) then best, bestN = key, n end
    end
    return best
  end

  -- Some games draw their deepest rock as flat black (FireRed's Mt. Moon).
  -- That is a void, not rock, so it is spotted from the tile's own pixels
  -- and the cave's commonest real rock stands in for it.
  local voidMemo = {}
  local function isVoid(mid)
    if voidMemo[mid] ~= nil then return voidMemo[mid] end
    local result = false
    local ok, Native = pcall(require, 'src.core.game3.tileset_native')
    local ts = ok and C.pair and Native.get and Native.get(C.pair) or nil
    local slot = ts and ts.midToSlot and ts.midToSlot[mid]
    if slot and ts.imageData then
      local cols = ts.cols or 16
      local x0, y0 = (slot % cols) * 16, math.floor(slot / cols) * 16
      local dark, n = 0, 0
      for y = 0, 15, 2 do
        for x = 0, 15, 2 do
          local r, g, b, a = ts.imageData:getPixel(x0 + x, y0 + y)
          local over = ts.overImageData and select(4, ts.overImageData:getPixel(x0 + x, y0 + y)) or 0
          n = n + 1
          if a > 0.5 and r + g + b < 0.12 and over < 0.2 then dark = dark + 1 end
        end
      end
      result = n > 0 and dark / n > 0.9
    end
    voidMemo[mid] = result
    return result
  end
  C.isVoid = isVoid

  local function cellKey(cell) return cell.mid * 4096 + (cell.coll % 256) * 8 + (cell.elev % 8) end
  local function keyCell(key)
    return { mid = math.floor(key / 4096), coll = math.floor(key / 8) % 512 % 256, elev = key % 8 }
  end

  -- The game's cave maps for this game: { ids }, or nil and a reason.
  local function templateMaps(game)
    local maps = game.data.maps
    for _, family in ipairs(C.TEMPLATES) do
      local found = {}
      for _, suffix in ipairs(family) do
        for id, def in pairs(maps) do
          if id:match('^%u+_(.+)$') == suffix and not def.mod then found[#found + 1] = id end
        end
      end
      table.sort(found)
      if #found > 0 then return found end
    end
    return nil, 'This game has no cave to learn from. Import it again.'
  end

  -- Reads the cave maps.  Safe to call again; it learns once.
  function C.learn(game)
    if C.learned then return true end
    local ids, why = templateMaps(game)
    if not ids then return false, why end
    local Map = require('src.core.game3.map')

    -- the maps that share the first one's tileset pair, as open/solid grids
    local grids, pair, template = {}, nil, nil
    local floorColls, wallColls, floorElevs = {}, {}, {}
    for _, id in ipairs(ids) do
      local def = game.data.maps[id]
      local okLayout = pcall(Map.ensureMidLayout, game, id, def)
      local L = okLayout and def.midLayout
      if L and L.cells and (pair == nil or L.pair == pair) then
        pair, template = pair or L.pair, template or def
        local w, h = L.trueWidth or L.width, L.trueHeight or L.height
        local open = {}
        for y = 0, h - 1 do
          for x = 0, w - 1 do
            local cell = L.cells[y * L.width + x + 1]
            local o = cell ~= nil and walkable(cell.coll)
            open[y * w + x + 1] = o
            if cell then
              if o then bump(floorColls, cell.coll); bump(floorElevs, cell.elev)
              elseif cell.coll ~= 0xff then bump(wallColls, cell.coll) end
            end
          end
        end
        grids[#grids + 1] = { L = L, w = w, h = h, open = open }
      end
    end
    if #grids == 0 or not template then return false, 'The cave maps could not be read.' end
    C.pair = pair
    -- how the game itself marks a cave on the outside: the tile at the
    -- overworld warp that leads into one of these caves (Route 4's Mt. Moon
    -- mouth, Route 106's Granite Cave mouth)
    do
      local inside = {}
      for _, id in ipairs(ids) do inside[id] = true end
      for id, def in pairs(game.data.maps) do
        if not inside[id] and not def.mod then
          for _, w in ipairs(def.warps or {}) do
            if inside[w.destMap] and not C.entrance then
              local okL = pcall(Map.ensureMidLayout, game, id, def)
              local L = okL and def.midLayout
              if L and L.midAt and w.x and w.y then
                C.entrance = { pair = L.pair, mid = L:midAt(w.x, w.y) }
              end
            end
          end
        end
      end
    end
    -- the ordinary floor and wall: what most of the game's cave is made of
    local floorColl, floorElev, wallColl = mode(floorColls), mode(floorElevs), mode(wallColls)
    if not (floorColl and wallColl) then return false, 'The cave maps look empty.' end
    -- walkable water or a raised ledge is not the cave's floor: such cells
    -- stay out of what is learned, so no water or ledge piece is mistaken
    -- for the rock beside a corridor
    for _, gr in ipairs(grids) do
      for y = 0, gr.h - 1 do
        for x = 0, gr.w - 1 do
          local i = y * gr.w + x + 1
          if gr.open[i] then
            local cell = gr.L.cells[y * gr.L.width + x + 1]
            if cell.elev ~= floorElev then gr.open[i] = false end
          end
        end
      end
    end

    local rockKeys = {}
    local sawVoid = false
    local okP, Profile = pcall(require, 'src.core.game3.profile')
    local hoenn = okP and Profile.active and (Profile.active() or {}).family == 'rse'
    for _, gr in ipairs(grids) do
      for _, cell in pairs(gr.L.cells) do
        if not hoenn and cell.coll == wallColl and isVoid(cell.mid) then sawVoid = true; break end
      end
    end
    -- the cave's own doorway tile: what the game puts where its caves open
    -- onto another map (a warp), and its black void for a plain dark opening
    local doorMids = {}
    for _, gr in ipairs(grids) do
      for _, cell in pairs(gr.L.cells) do
        if cell.coll >= 0x60 and cell.coll <= 0x6f and cell.mid ~= nil and cell.coll ~= floorColl then bump(doorMids, cell.mid) end
      end
    end
    for _, gr in ipairs(grids) do
      local def = game.data.maps[gr.L.mapId]
      for _, w in ipairs(def and def.warps or {}) do
        local cell = gr.L.cells[(w.y or -1) * gr.L.width + (w.x or -1) + 1]
        if cell then doorMids[cell.mid] = (doorMids[cell.mid] or 0) + 1 end
      end
    end
    -- surroundings -> the cells the game used there
    local tab = { F8 = {}, F12 = {}, W8 = {}, W12 = {} }
    for _, gr in ipairs(grids) do
      local w, h, open, cells = gr.w, gr.h, gr.open, gr.L.cells
      local function isOpen(x, y)
        return x >= 0 and y >= 0 and x < w and y < h and open[y * w + x + 1] == true
      end
      for y = 0, h - 1 do
        for x = 0, w - 1 do
          local cell = cells[y * gr.L.width + x + 1]
          local o = open[y * w + x + 1]
          -- cells at the map's edge are drawn knowing the map ends there (a
          -- column of the wall's far side, beside the black beyond), which
          -- is not how rock looks in the middle of a map: they are left out
          local edge = x < 2 or y < 2 or x >= w - 2 or y >= h - 2
          if cell and not edge and ((o and cell.coll == floorColl and cell.elev == floorElev)
              or (not o and cell.coll == wallColl and not (sawVoid and isVoid(cell.mid)) and not (sawVoid and (cell.mid == 0x282 or cell.mid == 0x283)))) then
            local m8 = 0
            for i, d in ipairs(NEAR) do if isOpen(x + d[1], y + d[2]) then m8 = m8 + 2 ^ (i - 1) end end
            local m12 = m8
            for i, d in ipairs(FAR) do if isOpen(x + d[1], y + d[2]) then m12 = m12 + 2 ^ (7 + i) end end
            local c = o and 'F' or 'W'
            local k = cellKey(cell)
            if not o and not isVoid(cell.mid) then bump(rockKeys, k) end
            tab[c .. '8'][m8] = tab[c .. '8'][m8] or {}
            bump(tab[c .. '8'][m8], k)
            tab[c .. '12'][m12] = tab[c .. '12'][m12] or {}
            bump(tab[c .. '12'][m12], k)
          end
        end
      end
    end
    -- the winners, as records shared by every cell that uses them
    local made = {}
    local function record(key)
      if not made[key] then made[key] = keyCell(key) end
      return made[key]
    end
    -- only FireRed and LeafGreen draw their deep rock as black
    C.weighted = sawVoid
    C.table, C.count = {}, {}
    for name, byMask in pairs(tab) do
      C.table[name], C.count[name] = {}, {}
      for m, counter in pairs(byMask) do
        local n = 0
        for _, c in pairs(counter) do n = n + c end
        C.count[name][m] = n
      end
      for m, counter in pairs(byMask) do C.table[name][m] = record(mode(counter)) end
    end
    C.keys = { F8 = {}, W8 = {} }
    for _, name in ipairs({ 'F8', 'W8' }) do
      for m in pairs(C.table[name]) do C.keys[name][#C.keys[name] + 1] = m end
      table.sort(C.keys[name])
    end
    -- the stairway or ladder tile (a warp cell that is not plain floor)
    local floorMids = {}
    for _, rec in pairs(C.table.F8) do floorMids[rec.mid] = true end
    for _, rec in pairs(C.table.F12) do floorMids[rec.mid] = true end
    local stairs = {}
    for m, n in pairs(doorMids) do if not floorMids[m] then stairs[m] = n end end
    C.doorMid = mode(stairs)
    local anyWall, anyFloor
    for _, rec in pairs(C.table.W8) do anyWall = anyWall or rec end
    for _, rec in pairs(C.table.F8) do anyFloor = anyFloor or rec end
    C.fill = C.table.W8[0] or anyWall
    local rockKey = mode(rockKeys)
    C.rock = rockKey and record(rockKey) or nil
    -- FireRed and LeafGreen put black where the rock is deep.  Their caves
    -- also have the sandy plateau top (Mt. Moon's raised ledges); two of
    -- those tiles, one above the other, fill the deep rock instead.
    if sawVoid then
      local Native = select(2, pcall(require, 'src.core.game3.tileset_native'))
      local ts = type(Native) == 'table' and Native.get and Native.get(pair) or nil
      local slots = ts and ts.midToSlot
      if slots and slots[0x291] and slots[0x2ac] then
        local function wallRec(mid) return record(mid * 4096 + wallColl * 8) end
        C.rockRows = { wallRec(0x291), wallRec(0x2ac) }
        C.rock = C.rockRows[2]
      end
      if C.rock then C.fill = C.rock end
    end
    C.floor = C.table.F8[255] or anyFloor
    if not (C.fill and C.floor) then return false, 'The cave maps look empty.' end
    C.wallColl, C.floorColl, C.floorElev = wallColl, floorColl, floorElev
    C.pair, C.template = pair, template
    C.learned = true
    return true
  end

  -- the cell record for a surrounding of the given class, with the nearest
  -- known one standing in for a surrounding the game never drew
  local nearestMemo = { F = {}, W = {} }
  local SIDE = { [2] = true, [4] = true, [5] = true, [7] = true } -- N, W, E, S in NEAR order
  local function lookup(class, m8, m12)
    local t = C.table[class .. '12'][m12] or C.table[class .. '8'][m8]
    if t then
      if class == 'W' and C.rock and isVoid(t.mid) then return C.rock end
      return t
    end
    local memo = nearestMemo[class]
    if memo[m8] then return memo[m8] end
    -- nearest drawn surrounding: a side that differs costs more than a
    -- corner, and a surrounding the game drew often wins a tie
    local best, bestD, bestN
    for _, m in ipairs(C.keys[class .. '8']) do
      local d = 0
      local a, b = m, m8
      for i = 1, 8 do
        if a % 2 ~= b % 2 then d = d + (C.weighted and (SIDE[i] and 4 or 1.5) or 1) end
        a, b = math.floor(a / 2), math.floor(b / 2)
      end
      local n = C.count[class .. '8'][m] or 0
      if not bestD or d < bestD or (C.weighted and d == bestD and n > bestN) then best, bestD, bestN = m, d, n end
    end
    local rec = best and C.table[class .. '8'][best] or (class == 'F' and C.floor or C.fill)
    if class == 'W' and C.rock and isVoid(rec.mid) then rec = C.rock end
    memo[m8] = rec
    return rec
  end

  -- Cells for a w x h grid; open(x, y) says which are open.  Returns the
  -- 1-based cell array, row by row.  Outside the grid counts as solid.
  function C.dress(w, h, open)
    local grid = {}
    for y = 0, h - 1 do
      local row = {}
      for x = 0, w - 1 do row[x] = open(x, y) and true or false end
      grid[y] = row
    end
    local function isOpen(x, y)
      local row = grid[y]
      return row ~= nil and row[x] == true
    end
    local cells = {}
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local m8 = 0
        local p = 1
        for i = 1, 8 do
          local d = NEAR[i]
          if isOpen(x + d[1], y + d[2]) then m8 = m8 + p end
          p = p * 2
        end
        local m12 = m8
        for i = 1, 4 do
          local d = FAR[i]
          if isOpen(x + d[1], y + d[2]) then m12 = m12 + 2 ^ (7 + i) end
        end
        local rec
        if not grid[y][x] and m12 == 0 and C.rockRows then
          rec = C.rockRows[y % 2 + 1] -- deep rock, away from every opening
        else
          rec = lookup(grid[y][x] and 'F' or 'W', m8, m12)
        end
        cells[y * w + x + 1] = rec
      end
    end
    return cells
  end

  return C
end
