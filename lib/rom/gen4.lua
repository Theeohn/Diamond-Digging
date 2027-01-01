-- What the DS games (HeartGold, SoulSilver, Black and White) need besides the
-- shared art.  Their engines draw DS models themselves, so this keeps Platinum's own files instead of
-- pictures of them:
--
--   g4/land_<id>.bin    the tunnels' and the room's land (collision, model and
--                       heights), in HeartGold's layout of the same file
--   g4/tex.bin          the Underground's textures
--   g4/light.txt        the Underground's light
--   g4/good_<id>.bin    each Secret Base good's model
--   g4/hole_<dir>.bin   the mouth of a Secret Base, one for each wall
--   g4/<person>.img     the Hiker's and Cynthia's sixteen overworld frames
--   g4/cynthia_*.bin    her two teams and her battle picture's files
--   g4/sound.sdat       the Underground's theme, her battle's and the dig's sounds
--   mining/crack*.img, mining/hammer_*.img, mining/pick_*.img
--                       the wall's crack and the two buttons, as on the DS
local need = ...
local Bin = need("rom/bin")
local N3 = need("rom/nitro3d")
local G = need("rom/g2d")
local Data = need("data")

local Gen4 = {}
Gen4.STEPS = 9
Gen4.ROOM = 649                                  -- the Secret Base's land
Gen4.HOLES = { b = 429, f = 430, l = 431, r = 432 }
Gen4.PEOPLE = { hiker = 19, cynthia = 117 }
Gen4.CYNTHIA = { 267, 870 }                      -- the Champion, and her rematch
Gen4.MUSIC = { underground = 1060, champion = 1122 }
-- the sounds of the dig, which HeartGold still has and Unova's games do not
Gen4.EFFECTS = { 1361, 1467, 1500, 1507, 1515, 1526, 1534, 1540, 1548, 1566, 1697, 1698, 1699, 1700, 1701 }
Gen4.SOUND = "/data/sound/pl_sound_data.sdat"

Gen4.FILES = {
  light    = { "/data/arealight.narc" },
  trainer  = { "/poketool/trainer/trdata.narc" },
  team     = { "/poketool/trainer/trpoke.narc" },
}

-- Platinum's land file starts with four sizes and goes on with the tiles.
-- HeartGold's has the sizes, then a list of sounds, then the same.
function Gen4.land(bytes) return bytes:sub(1, 16) .. "\52\18\0\0" .. bytes:sub(17) end

local function le32(v) return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256) end
local function put32(s, at, v) return s:sub(1, at) .. le32(v) .. s:sub(at + 5) end

-- A sound archive with only some of its songs: the index as it is, and the
-- files that those songs reach.
function Gen4.sound(rom, songs)
  local base = assert(rom.find(Gen4.SOUND))
  local head = rom.read(base, 48)
  local r = Bin.reader(head, "sound archive")
  if r.sub(0, 4) ~= "SDAT" then error("the sound archive is not an SDAT", 0) end
  local infoAt, infoSize, fatAt, fatSize = r.u32(24), r.u32(28), r.u32(32), r.u32(36)
  local info, fat = rom.read(base + infoAt, infoSize), rom.read(base + fatAt, fatSize)
  local I, F = Bin.reader(info, "sound index"), Bin.reader(fat, "sound files")
  local function record(category, index)
    local entries = I.u32(8 + category * 4)
    return I.u32(entries + 4 + index * 4)
  end
  local wanted, order = {}, {}
  local function file(id) if not wanted[id] then wanted[id] = true; order[#order + 1] = id end end
  for _, song in ipairs(songs) do
    local seq = record(0, song)
    file(I.u16(seq))
    local bank = record(2, I.u16(seq + 4))
    file(I.u16(bank))
    for slot = 0, 3 do
      local wave = I.u16(bank + 4 + slot * 2)
      if wave ~= 0xFFFF then file(I.u16(record(3, wave))) end
    end
  end
  -- header, INFO, FAT, then the files
  local newInfo, newFat = 64, 64 + infoSize
  local at = newFat + fatSize
  local pieces, places = {}, {}
  for _, id in ipairs(order) do
    local first, size = F.u32(12 + id * 16), F.u32(16 + id * 16)
    local bytes = {}
    for offset = 0, size - 1, 0x400000 do
      bytes[#bytes + 1] = rom.read(base + first + offset, math.min(0x400000, size - offset))
    end
    pieces[#pieces + 1] = table.concat(bytes)
    local pad = -size % 32
    if pad > 0 then pieces[#pieces + 1] = ("\0"):rep(pad) end
    places[id] = { at, size }
    at = at + size + pad
  end
  local rows = {}
  for id = 0, F.u32(8) - 1 do
    local p = places[id] or { 0, 0 }
    rows[#rows + 1] = le32(p[1]) .. le32(p[2]) .. ("\0"):rep(8)
  end
  local table_ = fat:sub(1, 12) .. table.concat(rows) .. fat:sub(12 + #rows * 16 + 1)
  local header = head:sub(1, 8) .. le32(at) .. head:sub(13, 16) .. le32(0) .. le32(0)
    .. le32(newInfo) .. le32(infoSize) .. le32(newFat) .. le32(fatSize)
  header = header .. ("\0"):rep(64 - #header)
  return header .. info .. table_ .. table.concat(pieces)
end

-- The frames of each animation in a bank (NANR): { cell, ticks, x, y }
function Gen4.animations(data)
  local r = Bin.reader(data, "NANR")
  if r.sub(0, 4) ~= "RNAN" then error("not an animation bank (NANR)", 0) end
  local pos = r.u16(12)
  local base = pos + 8
  local count = r.u16(base)
  local seqs, frames, values = base + r.u32(base + 4), base + r.u32(base + 8), base + r.u32(base + 12)
  local out = {}
  for i = 0, count - 1 do
    local s = seqs + i * 16
    local n, kind = r.u16(s), r.u16(s + 4)
    local first = frames + r.u32(s + 12)
    local list = { loop = r.u32(s + 8) ~= 1 }
    for k = 0, n - 1 do
      local f = first + k * 8
      local v = values + r.u32(f)
      local x, y = 0, 0
      if kind == 1 then x, y = r.s16(v + 12), r.s16(v + 14)
      elseif kind == 2 then x, y = r.s16(v + 4), r.s16(v + 6) end
      list[k + 1] = { r.u16(v) + 1, r.u16(f + 4), x, y }
    end
    out[i + 1] = list
  end
  return out
end

local function crop(img, x0, y0, w, h)
  local out = G.image(w, h)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local s, d = ((y0 + y) * img.w + x0 + x) * 4, (y * w + x) * 4
      for k = 1, 4 do out.px[d + k] = img.px[s + k] end
    end
  end
  return out
end

-- The mining board with some of its tiles exchanged, as the game does it
local function board(archive, tiles)
  local screen = archive.member(2)
  local r = Bin.reader(screen, "NSCR")
  local start = r.u16(12) + 20
  local parts, last = {}, 0
  local list = {}
  for index, tile in pairs(tiles) do list[#list + 1] = { start + index * 2, tile } end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  for _, e in ipairs(list) do
    local old = r.u16(e[1])
    local v = old - old % 1024 + e[2]
    parts[#parts + 1] = screen:sub(last + 1, e[1]) .. string.char(v % 256, math.floor(v / 256))
    last = e[1] + 2
  end
  parts[#parts + 1] = screen:sub(last + 1)
  return G.screen(table.concat(parts), G.chars(archive.member(0)), G.palette(archive.member(1)))
end

-- ctx: { write(path, bytes), image(path, w, h, rgba), step(status),
--        archive(key), rom, index, area, matrixLands }
function Gen4.run(ctx)
  local archive, write, step = ctx.archive, ctx.write, ctx.step
  -- the tunnels and the room
  local seen, lands = {}, {}
  for _, id in ipairs(ctx.lands) do
    if not seen[id] then
      seen[id] = true
      lands[#lands + 1] = id
      write(("g4/land_%d.bin"):format(id), Gen4.land(archive("land").member(id)))
    end
  end
  step("Underground tunnels")
  local area = Bin.reader(archive("area").member(ctx.area), "area")
  write("g4/tex.bin", archive("maptex").member(area.u16(2)))
  write("g4/light.txt", archive("light").member(area.u16(6)))
  for dir, id in pairs(Gen4.HOLES) do write("g4/hole_" .. dir .. ".bin", archive("props").member(id)) end
  step("Underground tunnels")
  local set = Bin.reader(archive("propsets").member(ctx.area), "prop set")
  for _, good in ipairs(Data.goods) do
    write(("g4/good_%d.bin"):format(good.id), archive("props").member(set.u16(2 + (good.id - 1) * 2)))
  end
  step("Secret Base goods")

  -- people: sixteen 32x32 frames in a row (up, down, left, right, four each)
  for who, id in pairs(Gen4.PEOPLE) do
    local sheet = N3.btx(archive("people").member(id))
    local name = sheet.order[1]:match("^(.-)%.%d+$") or sheet.order[1]
    local palette = sheet.palettes[name] or select(2, next(sheet.palettes))
    local strip = G.image(32 * 16, 32)
    for frame = 1, 16 do
      local rgba = N3.decode(sheet, sheet.textures[name .. "." .. frame], palette)
      for y = 0, 31 do
        for x = 0, 31 do
          local s, d = (y * 32 + x) * 4, (y * strip.w + (frame - 1) * 32 + x) * 4
          for k = 1, 4 do strip.px[d + k] = rgba:byte(s + k) end
        end
      end
    end
    ctx.image(("g4/%s.img"):format(who), strip.w, 32, G.rgba(strip))
  end
  step("People")

  -- Cynthia: her two teams and her picture's five files
  for i, id in ipairs(Gen4.CYNTHIA) do
    write(("g4/cynthia_trainer_%d.bin"):format(i), archive("trainer").member(id))
    write(("g4/cynthia_team_%d.bin"):format(i), archive("team").member(id))
  end
  for k = 0, 4 do write(("g4/cynthia_pic_%d.bin"):format(k), archive("trainers").member(ctx.class * 5 + k)) end
  step("Cynthia")

  -- the wall's crack and the buttons
  local art = archive("board")
  local crack = {}
  for row = 0, 3 do
    for i = 0, 25 do crack[25 - i + row * 32] = 11 + row * 54 - i % 3 end
  end
  ctx.art("mining/crack.img", crop(board(art, crack), 23 * 8, 0, 24, 32))
  local function button(top, base)
    local tiles = {}
    for y = 0, 7 do for x = 0, 5 do tiles[(top + y) * 32 + 26 + x] = base + y * 54 + x end end
    return crop(board(art, tiles), 26 * 8, top * 8, 48, 64)
  end
  ctx.art("mining/hammer_off.img", button(6, 18))
  ctx.art("mining/hammer_on.img", button(6, 30))
  ctx.art("mining/pick_off.img", button(15, 36))
  ctx.art("mining/pick_on.img", button(15, 48))
  step("Mining board")
  local anim = archive("anim")
  local ends = G.cells(anim.member(2))
  for i = 1, #ends do
    ctx.art(("mining/crack_end_%d.img"):format(i),
      G.cell(ends, i, G.chars(anim.member(3)), G.palette(anim.member(0)), 64, 64, 32, 32))
  end
  ctx.index.crackEnds = Gen4.animations(anim.member(1))
  ctx.index.digAnims = Gen4.animations(anim.member(4))
  step("Mining board")

  local songs = { Gen4.MUSIC.underground, Gen4.MUSIC.champion }
  for _, id in ipairs(Gen4.EFFECTS) do songs[#songs + 1] = id end
  local okS, sound = pcall(Gen4.sound, ctx.rom, songs)
  if okS then write("g4/sound.sdat", sound) end
  ctx.index.sound = okS
  step("Music")
  ctx.index.gen4 = true
end

return Gen4
