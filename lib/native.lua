-- The mod handle the other files are given.
--
-- The DS games only run mods of API 3, and a manifest has one API
-- level for all its games.  API 3 also puts a translation layer between a mod
-- and the content, hooks, events and world of Gen 1, 2 and 3, which this mod is
-- not written against: it uses those games' own shapes.  So on Gen 1 to 3 this
-- answers those four with the engine's own, exactly what an API 2 mod gets, and
-- passes everything else through.  On Gen 4 and 5 it is the engine's handle, unchanged.
local _, mod = ...
if (tonumber(mod.generation) or 1) >= 4 then return mod end
local okR, Runtime = pcall(require, 'src.mods.Runtime')
if not (okR and Runtime.hooks and Runtime.hooks.wrap and Runtime.events) then return mod end

local hooks, events = Runtime.hooks, Runtime.events
local own = {
  hooks = { wrap = function(_, name, fn, priority) return hooks:wrap(name, fn, priority, mod.id) end },
  events = {
    on = function(_, name, fn, priority) return events:on(name, fn, priority, mod.id) end,
    once = function(_, name, fn, priority) return events:once(name, fn, priority, mod.id) end,
    emit = function(_, name, payload) return mod.events:emit(name, payload) end,
  },
}

-- the registries: the loader behind this handle has them.  `mod.game` asks it,
-- so for that one read it answers with itself.
local okL, Loader = pcall(require, 'src.mods.Loader')
local loader
if okL and type(Loader._game) == 'function' and type(Loader._contentApi) == 'function' then
  local ask = Loader._game
  Loader._game = function(self) loader = self end
  pcall(function() return mod.game end)
  Loader._game = ask
end
local entry = loader and loader.mods and loader.mods[mod.id]
if entry and loader.content then
  local made = {}
  own.content = setmetatable({}, { __index = function(_, name)
    if not made[name] then
      local registry = loader.content[name]
      made[name] = registry and loader:_contentApi(entry, registry) or mod.content[name]
    end
    return made[name]
  end })
end

local world
return setmetatable(own, {
  __index = function(_, key)
    if key ~= 'world' then return mod[key] end
    if world then return world end
    local game = mod.game
    local okV, GameVersion = pcall(require, 'src.core.GameVersion')
    local path = okL and Loader.apiModule and Loader.apiModule('world', mod.generation, okV and GameVersion.get() or nil)
    if not (game and path) then return mod.world end
    world = require(path).new(game, mod.id)
    return world
  end,
  __newindex = function(_, key, value) mod[key] = value end,
})
