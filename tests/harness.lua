-- Plain-LuaJIT loader for the mod's lib/ modules, for tests and tools.
-- Usage: local H = dofile("tests/harness.lua"); local Nds = H.need("rom/nds")
local H = {}
local root = (debug.getinfo(1, "S").source:match("^@(.*)/tests/harness%.lua$")) or "."
H.root = root
local loaded = {}
function H.need(name)
  if loaded[name] ~= nil then return loaded[name] end
  local path = root .. "/lib/" .. name .. ".lua"
  local f = assert(io.open(path, "rb"), "missing " .. path)
  local src = f:read("*a"); f:close()
  local chunk = assert(loadstring(src, "@" .. path))
  local value = chunk(H.need)
  loaded[name] = value == nil and true or value
  return loaded[name]
end

-- read(offset, length) over a file on disk
function H.fileReader(path)
  local f = assert(io.open(path, "rb"), "cannot open " .. path)
  return function(offset, length)
    f:seek("set", offset)
    return f:read(length) or ""
  end
end

-- the Platinum dump, if the tester has one: $PLATINUM_ROM
function H.rom()
  local path = os.getenv("PLATINUM_ROM")
  if not path or path == "" then return nil end
  return H.fileReader(path)
end

-- an in-memory cache with the mod.cache interface
function H.memoryCache()
  local files = {}
  return {
    files = files,
    write = function(_, p, b) files[p] = b; return true end,
    read = function(_, p) return files[p] end,
    exists = function(_, p) return files[p] ~= nil end,
    info = function(_, p) return files[p] and { size = #files[p] } or nil end,
  }
end

return H
