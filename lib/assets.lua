-- The art the Underground draws, from the player's Platinum dump.
--
-- On first start (or after a new dump, or a new Diamond Digging) the
-- extractor runs a few milliseconds a frame until the cache is built, then
-- everything loads from mod.cache: images as LÖVE Images, models as Meshes.
-- States: "missing" (no dump imported), "building", "ready", "failed".
local need, mod = ...
local Extract = need("rom/extract")

local A = {
  state = "missing", done = 0, total = 1, status = nil, message = nil,
  index = nil, images = {}, meshes = {},
}
local IMPORT = "platinum"
local BUDGET = 0.004
local FORMAT = { { "VertexPosition", "float", 3 }, { "VertexTexCoord", "float", 2 }, { "VertexColor", "float", 4 } }

local function log(level, fmt, ...)
  local l = mod.log
  if l and l[level] then pcall(l[level], l, fmt, ...) end
end

local function reader()
  return function(offset, length)
    local bytes, err = mod.imports:read(IMPORT, offset, length)
    if not bytes then error("could not read the Platinum dump: " .. tostring(err), 0) end
    return bytes
  end
end

-- love.data.pack in slices (a single call takes a bounded argument list)
local function floats(list)
  local out, n = {}, #list
  local pack, unpack_ = love.data.pack, unpack
  for i = 1, n, 240 do
    local j = math.min(n, i + 239)
    out[#out + 1] = pack("string", "<" .. ("f"):rep(j - i + 1), unpack_(list, i, j))
  end
  return table.concat(out)
end

local function sha1(bytes)
  local ok, digest = pcall(love.data.hash, "sha1", bytes)
  if not ok then return nil end
  return love.data.encode("string", "hex", digest)
end

local function loadIndex()
  local ok, src = pcall(mod.cache.read, mod.cache, "index.lua")
  if not (ok and type(src) == "string") then return nil end
  local chunk = load(src, "=diamond_digging/index", "t", {})
  local okRun, index = pcall(chunk or error)
  if okRun and type(index) == "table" and index.version == Extract.VERSION then return index end
end

-- Is the cache current for the imported dump?  Starts building when not.
function A.check()
  local ok, info = pcall(mod.imports.info, mod.imports, IMPORT)
  if not (ok and type(info) == "table") then
    A.state, A.message = "missing", "Import your Pokemon Platinum dump for Diamond Digging in the launcher."
    return A.state
  end
  if A.state == "building" or A.state == "failed" then return A.state end
  local okStamp, stamp = pcall(Extract.stamp, reader(), info.size)
  if not okStamp then
    A.state, A.message = "failed", tostring(stamp)
    return A.state
  end
  local okOld, old = pcall(mod.cache.read, mod.cache, "stamp.txt")
  local index = okOld and old == stamp and loadIndex()
  if index then
    A.index, A.state = index, "ready"
    if #(index.unverified or {}) > 0 then
      log("warn", "Platinum dump differs from US Platinum in %s; using it anyway", table.concat(index.unverified, ", "))
    end
    return A.state
  end
  A.stamp = stamp
  A.start()
  return A.state
end

function A.start()
  A.images, A.meshes, A.index = {}, {}, nil
  A.state, A.done, A.total, A.status, A.message = "building", 0, 1, "Opening the dump", nil
  local ctx = {
    read = reader(), cache = mod.cache, floats = floats, sha1 = sha1, stamp = A.stamp,
    image = function(path, w, h, rgba)
      -- LZ4 keeps the cache small (the art is mostly flat colour) and is
      -- fast to undo at load
      local okZ, packed = pcall(love.data.compress, "string", "lz4", rgba)
      local bytes = okZ and type(packed) == "string"
        and ("DDIMG2 %d %d\n"):format(w, h) .. packed
        or ("DDIMG1 %d %d\n"):format(w, h) .. rgba
      local ok, err = mod.cache:write(path, bytes)
      if ok == nil and err then error(err, 0) end
    end,
  }
  A.job = coroutine.create(function() return Extract.run(ctx) end)
  log("info", "building the Underground from the Platinum dump")
end

-- Spends up to `budget` seconds on the build.  Call once a frame.
function A.pump(budget)
  if A.state ~= "building" or not A.job then return end
  local clock = love.timer.getTime
  local deadline = clock() + (budget or BUDGET)
  repeat
    local ok, value = coroutine.resume(A.job)
    if not ok then
      A.state, A.message, A.job = "failed", tostring(value), nil
      log("warn", "building the Underground failed: %s", tostring(value))
      return
    end
    if coroutine.status(A.job) == "dead" then
      A.job = nil
      mod.cache:write("stamp.txt", A.stamp)
      A.index = loadIndex()
      if A.index then
        A.state = "ready"
        log("info", "the Underground is ready (%s%s)", A.index.game,
          A.index.verified and ", checked against US Platinum"
            or #(A.index.unverified or {}) > 0 and ", not the US release; using it anyway" or "")
      else
        A.state, A.message = "failed", "the built index did not load"
      end
      return
    end
    if type(value) == "table" then A.done, A.total, A.status = value.done, value.total, value.status end
  until clock() >= deadline
end

function A.percent()
  if A.state == "ready" then return 100 end
  return math.floor(100 * (A.done or 0) / math.max(1, A.total or 1))
end

-- A short line for messages: why the Underground can't open yet
function A.reason()
  if A.state == "building" then
    return ("Diamond Digging is still reading your Platinum dump (%d%%). Try again in a moment."):format(A.percent())
  elseif A.state == "failed" then
    return "Diamond Digging could not read your Platinum dump: " .. tostring(A.message)
  end
  return A.message or "Import your Pokemon Platinum dump for Diamond Digging in the launcher."
end

-- ------------------------------------------------------------ loading
local function read(path)
  local ok, bytes = pcall(mod.cache.read, mod.cache, path)
  if ok and type(bytes) == "string" then return bytes end
  return nil
end

-- Art with a 4x Scale2x copy (hd/...) is drawn from that copy, smoothly
-- filtered; the art as drawn stays in the cache as the fallback.
A.scales = {}

local function loadImage(path)
  local bytes = read(path)
  if not bytes then return nil end
  local kind, w, h, start = bytes:match("^DDIMG(%d) (%d+) (%d+)\n()")
  if not kind then return nil end
  local raw = bytes:sub(start)
  if kind == "2" then
    local okD, out = pcall(love.data.decompress, "string", "lz4", raw)
    if not okD then return nil end
    raw = out
  end
  local ok, data = pcall(love.image.newImageData, tonumber(w), tonumber(h), "rgba8", raw)
  if not ok then return nil end
  return love.graphics.newImage(data), tonumber(w)
end

-- A cached picture as a LÖVE Image.  `upscaled`: prefer the 4x copy;
-- A.scaleOf(path) then says how many pixels make one.
function A.image(path, upscaled)
  local hd = upscaled
  local key = hd and ("hd/" .. path) or path
  local im = A.images[key]
  if im == nil then
    local image, width
    if hd then image, width = loadImage("hd/" .. path) end
    if image then
      image:setFilter("linear", "nearest")
      local base = read(path)
      local bw = base and tonumber(base:match("^DDIMG%d (%d+)"))
      A.scales[path] = bw and width / bw or 4
    else
      image = loadImage(path)
      if image then image:setFilter("nearest", "nearest") end
      A.scales[path] = 1
    end
    im = image or false
    if not im then log("warn", "missing cached image %s", path) end
    A.images[key] = im
  end
  return im or nil
end

function A.scaleOf(path) return A.scales[path] or 1 end

-- A model as a list of { mesh, alpha }
function A.model(path)
  local m = A.meshes[path]
  if m == nil then
    m = false
    local bytes = read(path)
    local len, start
    if bytes then len, start = bytes:match("^DDMESH1 (%d+)\n()") end
    if len then
      len = tonumber(len)
      local chunk = load(bytes:sub(start, start + len - 1), "=" .. path, "t", {})
      local okMeta, meta = pcall(chunk or error)
      if okMeta and type(meta) == "table" then
        m = {}
        local pos = start + len
        for _, part in ipairs(meta) do
          local size = part.count * 36
          if part.count > 0 then
            local mesh = love.graphics.newMesh(FORMAT, part.count, "triangles", "static")
            mesh:setVertices(love.data.newByteData(bytes:sub(pos, pos + size - 1)))
            if part.texture then
              local im = A.image(part.texture, true)
              if im then
                im:setWrap(part.wrapS or "clamp", part.wrapT or "clamp")
                mesh:setTexture(im)
              end
            end
            m[#m + 1] = { mesh = mesh, alpha = part.alpha or 1, textured = part.texture ~= nil }
          end
          pos = pos + size
        end
      end
    end
    if not m then log("warn", "missing cached model %s", path) end
    A.meshes[path] = m
  end
  return m or nil
end

function A.collision() return read("map/collision.bin") end

-- drop loaded Images and Meshes (a session ends)
function A.release()
  for _, im in pairs(A.images) do if im and im.release then im:release() end end
  for _, m in pairs(A.meshes) do
    if m then for _, p in ipairs(m) do if p.mesh.release then p.mesh:release() end end end
  end
  A.images, A.meshes = {}, {}
end

return A
