-- Runs the full extraction against a real Platinum dump ($PLATINUM_ROM)
-- into a memory cache and checks what it wrote.  ROM-free runs skip it.
local H = dofile((arg and arg[0] or "tests/extract_rom.lua"):gsub("extract_rom%.lua$", "harness.lua"))
local read = H.rom()
if not read then print("extract_rom: skipped (set PLATINUM_ROM to a Pokemon Platinum dump)"); return end
local Extract = H.need("rom/extract")
local ffi = require("ffi")
local cache = H.memoryCache()
local pngs = {}
local ctx = {
  read = read, cache = cache, stamp = "test",
  floats = function(list)
    local n = #list
    local buf = ffi.new("float[?]", n)
    for i = 1, n do buf[i - 1] = list[i] end
    return ffi.string(buf, n * 4)
  end,
  image = function(path, w, h, rgba)
    assert(#rgba == w * h * 4, path .. ": wrong pixel count")
    pngs[path] = { w = w, h = h, rgba = rgba }
    cache:write(path, rgba)
  end,
}
local t0 = os.clock()
local co = coroutine.create(function() return Extract.run(ctx) end)
local steps, last = 0
while true do
  local ok, v = coroutine.resume(co)
  assert(ok, v)
  if coroutine.status(co) == "dead" then last = v break end
  if type(v) == "table" then
    steps = steps + 1
    assert(v.done <= v.total, "progress past total")
  end
end
local index = last
print(("extracted in %.2fs, %d steps, game %s"):format(os.clock() - t0, steps, index.game))
local n, bytes = 0, 0
for _, b in pairs(cache.files) do n = n + 1; bytes = bytes + #b end
print(("%d files, %.1f MB"):format(n, bytes / 1e6))
-- the map
assert(#cache.files["map/collision.bin"] == 480 * 480)
assert(index.map.width == 480 and index.map.chunksWide == 15)
local open = 0
for i = 1, #cache.files["map/collision.bin"] do if cache.files["map/collision.bin"]:byte(i) == 1 then open = open + 1 end end
print("open tiles", open)
-- goods are flat pictures, and nothing of the 3D scenery is kept
local icons = 0
for p, im in pairs(pngs) do
  if p:match("^goods/icon_%d+%.img$") then
    icons = icons + 1
    if not (im.w >= 8 and im.h >= 8 and im.w <= 96 and im.h <= 96) then print("ODD", p, im.w, im.h) end
  end
  assert(not p:match("^tex/") and not p:match("%.mesh$"), "3D scenery left in the cache: " .. p)
end
for p in pairs(cache.files) do assert(not p:match("%.mesh$"), "mesh left in the cache: " .. p) end
print("good icons", icons)
assert(icons == 138, "a good has no picture")
assert(pngs["hd/mining/board.img"] and pngs["hd/mining/board.img"].w == 1024)
assert(pngs["npc/cynthia.img"].w == 288)
assert(pngs["npc/cynthia.img"] and pngs["npc/cynthia_battle.img"] and pngs["ui/radar.img"] and pngs["mining/board.img"])
print("extract_rom: ok")
