-- A DS card image read in pieces through `read(offset, length)` (the engine's
-- mod.imports:read, 8 MiB a call), so the 128 MiB dump is never held whole.
-- Opens the header and the file name / allocation tables, then hands out
-- single files and NARC members.  Layout after Prism Importer's rom.lua
-- (MIT, ElvieBlooms/prism_importer) and GBATEK.
local need = ...
local Bin = need("rom/bin")

local Nds = { CHUNK = 8 * 1024 * 1024 }

local u16, u32 = function(s, o) local a, b = s:byte(o + 1, o + 2); return a + b * 256 end,
  function(s, o) local a, b, c, d = s:byte(o + 1, o + 4); return a + b * 256 + c * 65536 + d * 16777216 end

function Nds.open(read)
  local header = read(0, 512)
  if type(header) ~= "string" or #header < 512 then error("the file is too short to be a DS game", 0) end
  local rom = {
    title = header:sub(1, 12):gsub("%z+$", ""),
    code = header:sub(13, 16),
    revision = header:byte(0x1e + 1),
    read = read,
  }
  local fo, fl, ao, al = u32(header, 0x40), u32(header, 0x44), u32(header, 0x48), u32(header, 0x4c)
  if fl < 8 or fl > Nds.CHUNK or al == 0 or al % 8 ~= 0 or al > Nds.CHUNK then
    error("the DS file system tables are invalid", 0)
  end
  local fnt, fat = read(fo, fl), read(ao, al)
  if #fnt ~= fl or #fat ~= al then error("the DS file system tables are cut short", 0) end

  -- offset and length of a file, by its path ("/data/ug_parts.narc")
  function rom.find(path)
    local dir = 0
    local parts = {}
    for part in path:gmatch("[^/]+") do parts[#parts + 1] = part end
    for i, part in ipairs(parts) do
      local pos, id = u32(fnt, dir * 8), u16(fnt, dir * 8 + 4)
      local found = false
      while pos < fl do
        local control = fnt:byte(pos + 1); pos = pos + 1
        if control == 0 then break end
        local length, isDir = control % 128, control >= 128
        local name = fnt:sub(pos + 1, pos + length); pos = pos + length
        local child
        if isDir then child = u16(fnt, pos); pos = pos + 2 end
        if name == part then
          if i == #parts then
            if isDir then return nil, path .. " is a folder" end
            local first, last = u32(fat, id * 8), u32(fat, id * 8 + 4)
            return first, last - first
          end
          if not isDir then return nil, path .. ": " .. part .. " is not a folder" end
          dir, found = child - 0xf000, true
          break
        end
        if not isDir then id = id + 1 end
      end
      if not found then return nil, path .. " is not in this game" end
    end
    return nil, "empty path"
  end

  -- `length` bytes at `offset`, in 8 MiB reads
  local function span(offset, length, what)
    local pieces, done = {}, 0
    while done < length do
      local n = math.min(Nds.CHUNK, length - done)
      local piece = read(offset + done, n)
      if type(piece) ~= "string" or #piece ~= n then error("short read in " .. what, 0) end
      pieces[#pieces + 1] = piece
      done = done + n
    end
    return table.concat(pieces)
  end

  function rom.file(path)
    local offset, length = rom.find(path)
    if not offset then error(length, 0) end
    return span(offset, length, path)
  end

  -- A NARC opened by its table only; members are read when asked for.
  function rom.narc(path)
    local base, length = rom.find(path)
    if not base then error(length, 0) end
    local head = read(base, 16 + 12)
    local r = Bin.reader(head, path)
    if r.sub(0, 4) ~= "NARC" then error(path .. " is not a NARC", 0) end
    local fatPos = r.u16(12)
    local fatSize = r.u32(fatPos + 4)
    local count = r.u32(fatPos + 8)
    if count > 20000 or fatSize ~= 12 + count * 8 then error(path .. ": bad member table", 0) end
    local fatData = span(base + fatPos + 12, count * 8, path)
    local fntPos = fatPos + fatSize
    local fntSize = u32(read(base + fntPos + 4, 4), 0)
    local imgData = base + fntPos + fntSize + 8
    local archive = { count = count, path = path }
    function archive.member(i)
      if i < 0 or i >= count then error(("%s has no member %d"):format(path, i), 0) end
      local first, last = u32(fatData, i * 8), u32(fatData, i * 8 + 4)
      if last < first or imgData + last > base + length then error(("%s member %d is outside the file"):format(path, i), 0) end
      return span(imgData + first, last - first, path)
    end
    return archive
  end

  return rom
end

-- The same member interface over a NARC already in memory
function Nds.narcFromString(data, label)
  local r = Bin.reader(data, label)
  if r.sub(0, 4) ~= "NARC" then error((label or "data") .. " is not a NARC", 0) end
  local fatPos = r.u16(12)
  local fatSize = r.u32(fatPos + 4)
  local count = r.u32(fatPos + 8)
  local fntSize = r.u32(fatPos + fatSize + 4)
  local img = fatPos + fatSize + fntSize + 8
  return { count = count, member = function(i)
    local first, last = r.u32(fatPos + 12 + i * 8), r.u32(fatPos + 16 + i * 8)
    return r.sub(img + first, last - first)
  end }
end

return Nds
