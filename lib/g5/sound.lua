-- Platinum's Underground theme, the music of Cynthia's battle and the sounds of
-- the dig in Black and White, played by the engine's own synthesizer from the
-- songs kept of the dump (g4/sound.sdat).  Unova's cartridges have none of them.
return function(U, A, patch, state, Ground)
  local S = { UNDERGROUND = 199060, CHAMPION = 199122 }
  local FALLBACK = { [S.UNDERGROUND] = 1078, [S.CHAMPION] = 1145 } -- a cave's, and Cynthia's in Unova
  local songs = { [S.UNDERGROUND] = 1060, [S.CHAMPION] = 1122 }
  -- SEQ_SE_DP_UG_001 and the like, by Platinum's numbers
  local effects = {
    pick = 1698, hammer = 1699, rock = 1700, found = 1467, radar = 1361, menu = 1500, alert = 1534,
    shine = 1701, collapse = 1697, drill = 1566, down = 1526, up = 1526, door = 1540, place = 1515,
    log = 1548, trade = 1507,
  }
  local EFFECT = 190000
  for _, id in pairs(effects) do songs[EFFECT + id] = id end

  local DSAudio = require('src.mods.DSAudio')
  local Story = require('src.core.game5.Story')
  local Archive = require('src.core.game5.audio.Archive')
  local Sequence = require('src.core.game5.audio.Sequence')

  -- Unova's instruments are all in one format and the engine knows no other.  Of
  -- Platinum's some are plain samples of 8 or 16 bits: those are read here.
  local function plain(r, offset)
    local kind = r.u8(offset)
    if kind > 1 then return nil end
    local start = r.u16(offset + 6) * 4
    local src = r.sub(offset + 12, start + r.u32(offset + 8) * 4)
    local wide = kind + 1
    local wave = { rate = r.u16(offset + 2), size = #src / wide }
    if r.u8(offset + 1) == 1 then wave.loop = start / wide end
    for i = 0, wave.size - 1 do
      local v
      if wide == 1 then
        v = src:byte(i + 1)
        wave[i] = (v >= 128 and v - 256 or v) / 128
      else
        v = src:byte(i * 2 + 1) + src:byte(i * 2 + 2) * 256
        wave[i] = (v >= 32768 and v - 65536 or v) / 32768
      end
    end
    wave[wave.size] = wave[wave.loop] or 0
    return wave
  end

  local archive
  local function platinum()
    if archive == nil then
      local bytes = A.read('g4/sound.sdat')
      local ok, made = pcall(function()
        local open = bytes and Archive.new(bytes)
        if open then setmetatable(open.waves, { __index = function(_, offset) return plain(open.r, offset) end }) end
        return open
      end)
      archive = ok and made or false
      if not ok then state.warn('music', made) end
    end
    return archive or nil
  end
  function S.reset() archive = nil end
  function S.song(id) return platinum() and id or FALLBACK[id] end

  patch(DSAudio, 'sequence', function(original, audio, kind, id, build, ...)
    local song = songs[id]
    if not song then return original(audio, kind, id, build, ...) end
    local ok, made = pcall(Sequence.new, assert(platinum(), 'no music was kept'), song)
    if ok then return made end
    if not FALLBACK[id] then error(made, 0) end
    state.warn('music', made)
    return build(audio.archive, FALLBACK[id], ...)
  end)
  patch(Story, 'fieldMusic', function(original, g)
    if g.player and Ground.ours(g.player.map) then return S.song(S.UNDERGROUND) end
    return original(g)
  end)

  function S.play(kind)
    local game = state.game()
    if game and effects[kind] and platinum() then pcall(game.audio.effect, game.audio, EFFECT + effects[kind]) end
  end
  return S
end
