-- Diamond Digging headless suite.
--
-- Runs inside a gen1recomp checkout with the mod at mods/diamond_digging:
--
--   luajit mods/diamond_digging/tests/run.lua
--
-- 1. The DS readers against data built in (no ROM): bit fields, a NARC, the
--    4x4-compressed texture decoder.
-- 2. The mod booted on Red, Blue, Yellow, FireRed, LeafGreen, Ruby, Sapphire
--    and Emerald through the engine's own modkit loader and sandbox,
--    checking every engine seam it patches.  With $DD_GEN1_DATA (a Red
--    import's data/generated folder) the Gen 1 cave is learned and dressed.
-- 3. With a Platinum dump at mods/diamond_digging/baseroms/platinum.nds (the
--    launcher puts it there), the full build through mod.imports and
--    mod.cache, the way the game runs it, and the world it loads.

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local MOD = "mods/diamond_digging"
local H = dofile(MOD .. "/tests/harness.lua")
local passed, failed = 0, 0
local function check(cond, label)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. label) end
end
local function eq(a, b, label)
  check(a == b, label .. "  (got " .. tostring(a) .. ", want " .. tostring(b) .. ")")
end

-- ------------------------------------------------------------------ 1
local Bin, Nds, N3 = H.need("rom/bin"), H.need("rom/nds"), H.need("rom/nitro3d")
eq(Bin.bits(0xf806, 1, 1), 1, "bits")
eq(Bin.sbits(0x3ff, 0, 10), -1, "signed bits")
local r, g, b = Bin.rgb555(0x7fff)
check(r == 255 and g == 255 and b == 255, "rgb555 white")

-- a two-member NARC built by hand
local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function u32(n) return u16(n % 65536) .. u16(math.floor(n / 65536)) end

local fat = "BTAF" .. u32(12 + 16) .. u32(2) .. u32(0) .. u32(3) .. u32(4) .. u32(9)
local fnt = "BTNF" .. u32(16) .. u32(4) .. u32(0x10000)
local img = "GMIF" .. u32(8 + 12) .. "abc\255" .. "defgh\255\255\255"
local narc = "NARC" .. u16(0xfffe) .. u16(0x100) .. u32(16 + #fat + #fnt + #img) .. u16(16) .. u16(3) .. fat .. fnt .. img
local n = Nds.narcFromString(narc, "test")
eq(n.count, 2, "narc count")
eq(n.member(1), "defgh", "narc member")

-- 4x4 compressed: one block, mode 2 (four palette colours)
local set = {
  reader = Bin.reader(u32(0x1b) .. u16(0x8000) .. u16(0x001f) .. u16(0x03e0) .. u16(0x7c00) .. u16(0x7fff), "4x4"),
}
local tex = { width = 4, height = 4, format = 5, offset = 0, index = 4 }
local rgba = N3.decode(set, tex, { offset = 6 })
eq(#rgba, 64, "4x4 size")
eq(rgba:byte(1), 255, "4x4 texel 0 index 3 is white (r)")
eq(rgba:byte(7), 255, "4x4 texel 1 index 2 is blue (b)")
eq(rgba:byte(5), 0, "4x4 texel 1 has no red")

-- ------------------------------------------------------------------ 2
require("tests.modkit")
local Sdk = require("tests.modkit.sdk")
local ffi = require("ffi")
-- what the game's LÖVE has and the test stub lacks
love.data = love.data or {}
love.data.pack = love.data.pack or function(_, _, ...)
  local nums = { ... }
  local buf = ffi.new("float[?]", #nums)
  for i = 1, #nums do buf[i - 1] = nums[i] end
  return ffi.string(buf, #nums * 4)
end
love.data.hash = love.data.hash or function() error("no hash in tests") end
love.timer = love.timer or {}
love.timer.getTime = love.timer.getTime or os.clock

local runs = {}
for _, version in ipairs({ "firered", "leafgreen", "ruby", "sapphire", "emerald" }) do
  local GameVersion = require("src.core.GameVersion")
  if GameVersion.set then pcall(GameVersion.set, version) end
  local ok, res = pcall(Sdk.loadMod, MOD, { generation = 3, data = Sdk.gen3Data() })
  check(ok, version .. ": loader ran (" .. tostring(not ok and res or "") .. ")")
  if ok then
    for _, e in ipairs(res.errors or {}) do print("LOAD ERROR", version, e) end
    eq(#(res.errors or {}), 0, version .. ": no load errors")
    local ex = res.loader.exports.diamond_digging
    check(type(ex) == "table" and ex.assets ~= nil, version .. ": exports")
    runs[version] = { res = res, ex = ex }
    -- the seams it patches
    local Items = require("src.core.game3.items_data")
    eq(Items.info("MINING_TOOLS").name, "Mining Tools", version .. ": key item")
    -- a 0.4.0 save's DIAMOND_DIGGING comes back as MINING_TOOLS, once
    local Bag = require("src.core.game3.bag")
    local old = Bag.new()
    old.pockets.KEY_ITEMS = { { id = "DIAMOND_DIGGING", qty = 1 }, { id = "MINING_TOOLS", qty = 1 } }
    -- the rename runs before the engine's own migrate, which needs the
    -- item data pack this headless run doesn't have
    pcall(Bag.migrate, old)
    local keys = old.pockets.KEY_ITEMS
    check(#keys == 1 and keys[1].id == "MINING_TOOLS" and keys[1].qty == 1,
      version .. ": old key item id carried over")
    -- the mod claims no render pipeline any more: the engine draws the cave
    local Pipelines = require("src.render.Pipelines")
    Pipelines.install(res.data)
    Pipelines.applyOptions({})
    local found
    for _, e in ipairs(Pipelines.list()) do if e.def.label == "UNDERGROUND" then found = e end end
    check(found == nil, version .. ": no render pipeline")
    res.release()
  end
end

-- Red, Blue and Yellow: the key item, the two maps and their scripts
for _, version in ipairs({ "red", "blue", "yellow" }) do
  local GameVersion = require("src.core.GameVersion")
  if GameVersion.set then pcall(GameVersion.set, version) end
  local ok, res = pcall(Sdk.loadMod, MOD, { generation = 1 })
  check(ok, version .. ": loader ran (" .. tostring(not ok and res or "") .. ")")
  if ok then
    for _, e in ipairs(res.errors or {}) do print("LOAD ERROR", version, e) end
    eq(#(res.errors or {}), 0, version .. ": no load errors")
    local ex = res.loader.exports.diamond_digging
    check(type(ex) == "table" and type(ex.g1) == "table", version .. ": Gen 1 exports")
    local item = res.data.items and res.data.items.MINING_TOOLS
    check(item and item.name == "MINING TOOLS" and item.keyItem == true, version .. ": key item")
    check(res.data.maps.DIAMOND_UNDERGROUND and res.data.maps.DIAMOND_SECRET_BASE, version .. ": the two maps")
    res.release()
  end
end

-- Gold, Silver and Crystal: the key item in the KEY_ITEM pocket
for _, version in ipairs({ "gold", "silver", "crystal" }) do
  local GameVersion = require("src.core.GameVersion")
  if GameVersion.set then pcall(GameVersion.set, version) end
  local ok, res = pcall(Sdk.loadMod, MOD, { generation = 2 })
  check(ok, version .. ": loader ran (" .. tostring(not ok and res or "") .. ")")
  if ok then
    for _, e in ipairs(res.errors or {}) do print("LOAD ERROR", version, e) end
    eq(#(res.errors or {}), 0, version .. ": no load errors")
    local ex = res.loader.exports.diamond_digging
    check(type(ex) == "table" and type(ex.g2) == "table", version .. ": Gen 2 exports")
    local item = res.data.items and res.data.items.MINING_TOOLS
    check(item and item.pocket == "KEY_ITEM" and item.name == "MINING TOOLS", version .. ": key item")
    res.release()
  end
end

-- the Gen 1 cave from a real import's maps, when one is named
do
  local dir = os.getenv("DD_GEN1_DATA")
  local f = dir and io.open(dir .. "/tilesets.lua", "rb")
  if f then
    f:close()
    local data = { tilesets = dofile(dir .. "/tilesets.lua"), maps = dofile(dir .. "/maps.lua") }
    local C = H.need("g1/cave")()
    check(C.learn(data), "gen1 cave learned")
    eq(C.floor, 32, "gen1 floor is the cave floor")
    eq(C.cliff, 5, "gen1 deep rock is the clifftop")
    -- a one-cell wall between two corridors has a rim on both faces
    local rows = { "....", "####", "....", "...." }
    local grid = C.dress(4, 4, function(x, y) return rows[y + 1]:sub(x + 1, x + 1) == "." end)
    local block = C.tileset().blocks[grid[1] + 1]
    check(block[9] ~= block[13] and block[9] ~= 32 and block[13] ~= 32, "thin wall: top and bottom rims")
    for _, t in ipairs(C.tileset().walkable) do eq(t, C.floor, "only the floor is walkable") end
    -- a room's outer corner wears a cap piece the game's own caves use, not a plain-rock notch
    local room = C.dress(8, 8, function(x, y) return x >= 2 and x < 6 and y >= 2 and y < 6 end)
    local corner = C.tileset().blocks[room[1] + 1]
    check(corner[16] ~= C.cliff and corner[16] ~= C.floor, "room corner wears a cap piece")
  else
    print("gen1 cave: skipped (set DD_GEN1_DATA to a Red import's data/generated)")
  end
end

-- ------------------------------------------------------------------ 3
local GameVersionReset = require("src.core.GameVersion")
if GameVersionReset.set then pcall(GameVersionReset.set, "firered") end
local run = runs.firered
local romThere = io.open(MOD .. "/baseroms/platinum.nds", "rb")
if romThere then romThere:close() end
if run and run.ex and romThere then
  local A = run.ex.assets
  eq(A.state, "building", "build starts on load")
  local t0 = os.clock()
  local guard = 0
  while A.state == "building" and guard < 100000 do A.pump(0.05); guard = guard + 1 end
  eq(A.state, "ready", "build finished (" .. tostring(A.message) .. ")")
  print(("built in %.2fs; %s"):format(os.clock() - t0, A.index and A.index.game or "?"))
  if A.index then
    eq(A.index.map.width, 480, "map width")
    eq(A.index.map.chunksWide, 15, "map chunks")
    local goods = 0
    for _ in pairs(A.index.goods) do goods = goods + 1 end
    eq(goods, 138, "goods")
    for id = 1, 138 do
      local im = A.index.goods[id]
      -- 129 and 130 are the base's entrance mats, paper thin by design
      check(im and (id >= 129 and id <= 130 or (im.w >= 8 and im.h >= 8)), "good icon " .. id)
    end
    check(#(A.collision() or "") == 480 * 480, "collision")
    -- a second check finds the cache current
    A.state = "missing"
    eq(A.check(), "ready", "cache reused")
    -- the two field maps, built the way the game builds them
    local U = H.need("core").new({ id = "diamond_digging" }, H.need("data"))
    local okW = U:world(A)
    check(okW, "world from cache")
    check(#U.regions >= 3 and U.cynthia ~= nil and #U.vendors == 20, "regions, Cynthia and 20 traders")
    -- finds: only what the played game has, under whichever spelling it uses
    local D = H.need("data")
    for _, o in ipairs(D.mining) do
      if o.icon then eq(o.char, 1000 + o.icon, "icon find " .. o.item .. " keys its art") end
    end
    local function mines(have, count)
      local seen = {}
      U.itemExists = function(key) return have[key] == true end
      U.s = { records = { excavations = 0 }, seed = 4711 }
      for _ = 1, count do
        local m = U:newMine()
        for _, o in ipairs(m.objects) do seen[D.mining[o.id].item] = true end
      end
      return seen
    end
    local gen2 = mines({ THUNDERSTONE = true, NUGGET = true, RARE_CANDY = true }, 150)
    check(not gen2.MINING_TREASURE_SKULL_FOSSIL and not gen2.MINING_TREASURE_HELIX_FOSSIL, "no fossils where the game has none")
    check(gen2.MINING_TREASURE_THUNDERSTONE and gen2.MINING_TREASURE_NUGGET and gen2.MINING_TREASURE_RARE_CANDY, "the game's own items turn up")
    check(not gen2.MINING_TREASURE_IRON_BALL and not gen2.MINING_TREASURE_HEART_SCALE, "items the game lacks stay buried")
    eq(U:bagId("MINING_TREASURE_THUNDERSTONE"), "THUNDERSTONE", "id as the game spells it")
    U.itemExists = function(key) return key == "THUNDER_STONE" or key == "NEVERMELTICE" end
    eq(U:bagId("MINING_TREASURE_THUNDERSTONE"), "THUNDER_STONE", "other spelling of the same item")
    eq(U:bagId("MINING_TREASURE_NEVER_MELT_ICE"), "NEVERMELTICE", "spelling without underscores")
    check(U:bagId("MINING_TREASURE_SKULL_FOSSIL") == nil, "no Bag id for an item the game lacks")
    local modded = mines({ IRON_BALL = true, LIGHT_CLAY = true, SKULL_FOSSIL = true }, 150)
    check(modded.MINING_TREASURE_IRON_BALL and modded.MINING_TREASURE_LIGHT_CLAY and modded.MINING_TREASURE_SKULL_FOSSIL,
      "items a mod adds to the game turn up")
    U.itemExists, U.s = nil, nil
    -- Gen 1 and Gen 2: halls three cells across, padded to whole pieces
    local N = H.need("core").new({ id = "diamond_digging" }, H.need("data"))
    N.narrow = { pad = 32 }
    check(N:world(A), "narrow world from cache")
    eq(N.map.width % 32, 0, "narrow width whole pieces")
    eq(N.map.height % 32, 0, "narrow height whole pieces")
    check(N.map.width < 480 and N.map.height < 480, "narrow layout is smaller")
    local halls = {}
    for y = 0, N.map.height - 1 do
      local len = 0
      for x = 0, N.map.width do
        if x < N.map.width and N:open(x, y) then len = len + 1 elseif len > 0 then halls[len] = (halls[len] or 0) + 1 len = 0 end
      end
    end
    check((halls[3] or 0) > 1000 and (halls[5] or 0) < (halls[3] or 0) / 20, "halls three cells across")
    local px, py = N:toPlatinum(N:fromPlatinum(200, 300))
    check(math.abs(px - 200) <= 2 and math.abs(py - 300) <= 2, "Platinum cells map back")
    check(#N.regions >= 3 and N.cynthia ~= nil and #N.vendors == 20, "narrow regions, rival and traders")
    local ex = run.ex
    check(type(ex.ui) == "table" and type(ex.ui.kit) == "function", "explorer kit exported")
    check(type(ex.mining) == "table" and type(ex.mining.tap) == "function", "mining exported")
  end
else
  print("build: skipped (no " .. MOD .. "/baseroms/platinum.nds)")
end

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
