-- The fossils of HeartGold, SoulSilver, Black and White: every one the played
-- game has can be dug up, and the fossil Hikers trade them all.
--
-- Platinum hides half of its fossils from each player, by Trainer ID: one finds
-- Helix, Claw and Skull Fossils and hardly ever a Dome or Root Fossil, the next
-- the other way round.  There is one Underground here and nobody to trade with,
-- so each fossil is as likely as any other.
--
-- Platinum has pictures of the fossils it knows.  Unova's Cover and Plume
-- Fossils are newer: theirs are the game's own item pictures, brought to the
-- size of a buried fossil by the same Scale2x rule as the rest of the board.
local need = ...
local Scale = need('rom/scale')

local F = {}
F.ALL = { 'HELIX_FOSSIL', 'DOME_FOSSIL', 'OLD_AMBER', 'ROOT_FOSSIL', 'CLAW_FOSSIL', 'SKULL_FOSSIL', 'ARMOR_FOSSIL',
  'COVER_FOSSIL', 'PLUME_FOSSIL' }
local SHARE = 12 -- what Platinum gives the fossils it lets a player find
local known = {}
for _, key in ipairs(F.ALL) do known['MINING_TREASURE_' .. key] = key end

-- a 32 by 32 picture (RGBA) as a buried object: cut to what is drawn, twice as
-- large, in the middle of as few squares of the board as hold it
function F.buried(key, rgba)
  local job, big = coroutine.create(function() return Scale.up(rgba, 32, 32, 2) end), nil
  repeat
    local ok, out = coroutine.resume(job)
    if not ok then error(out, 0) end
    big = out
  until coroutine.status(job) == 'dead'
  local data = love.image.newImageData(64, 64, 'rgba8', big)
  local x0, y0, x1, y1 = 64, 64, -1, -1
  for y = 0, 63 do
    for x = 0, 63 do
      if select(4, data:getPixel(x, y)) > 0.5 then
        x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
      end
    end
  end
  assert(x1 >= x0, 'the picture is empty')
  local wide, high = math.ceil((x1 - x0 + 1) / 16), math.ceil((y1 - y0 + 1) / 16)
  local image = love.image.newImageData(wide * 16, high * 16)
  image:paste(data, math.floor((wide * 16 - (x1 - x0 + 1)) / 2), math.floor((high * 16 - (y1 - y0 + 1)) / 2),
    x0, y0, x1 - x0 + 1, y1 - y0 + 1)
  -- a square with next to nothing of it need not be dug out
  local mask = {}
  for cy = 0, high - 1 do
    for cx = 0, wide - 1 do
      local filled = 0
      for y = 0, 15 do
        for x = 0, 15 do
          if select(4, image:getPixel(cx * 16 + x, cy * 16 + y)) > 0.5 then filled = filled + 1 end
        end
      end
      mask[#mask + 1] = filled > 24 and 1 or 0
    end
  end
  local picture = love.graphics.newImage(image)
  picture:setFilter('nearest', 'nearest')
  return { item = 'MINING_TREASURE_' .. key, picture = picture, width = wide, height = high, weight = SHARE, mask = mask }
end

-- U's list of buried objects with fair odds, and with `more` of them
function F.install(U, more)
  if U.fairFossils then return end
  U.fairFossils = true
  local poses = {}
  for _, o in ipairs(U.mining_objects) do
    if known[o.item] then poses[o.item] = (poses[o.item] or 0) + 1 end
  end
  local list = {}
  for i, o in ipairs(U.mining_objects) do
    local own = {}
    for k, v in pairs(o) do own[k] = v end
    if poses[o.item] then own.weight = SHARE / poses[o.item] end
    list[i] = own
  end
  for _, o in ipairs(more or {}) do list[#list + 1] = o end
  U.mining_objects = list
end

return F
