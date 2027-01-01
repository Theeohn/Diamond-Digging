-- Platinum's Underground theme, and the music of Cynthia's battle, played by
-- the engine's own DS synthesizer from the two songs kept of the Platinum dump
-- (g4/sound.sdat).  Every sound down here is already on the HeartGold and
-- SoulSilver cartridges: they still carry Platinum's Underground effects.
return function(U, A, patch, state, Ground)
  local S = { UNDERGROUND = 199060, CHAMPION = 199122 }
  local songs = { [S.UNDERGROUND] = 1060, [S.CHAMPION] = 1122 }
  local FALLBACK = { [S.UNDERGROUND] = 1073, [S.CHAMPION] = 1124 } -- Union Cave, HeartGold's Champion

  local DSAudio = require('src.mods.DSAudio')
  local MapMusic = require('src.core.game4.field.MapMusic')
  local Archive = require('src.core.game4.audio.Archive')

  local archive
  local function platinum()
    if archive == nil then
      local bytes = A.read('g4/sound.sdat')
      local ok, made = pcall(function() return bytes and Archive.new(bytes) end)
      archive = ok and made or false
      if not ok then state.warn('music', made) end
    end
    return archive or nil
  end
  function S.reset() archive = nil end

  -- a song's number for the engine: ours, or the cartridge's when the dump's
  -- could not be kept
  function S.song(id) return platinum() and id or FALLBACK[id] end

  patch(DSAudio, 'sequence', function(original, audio, kind, id, build, ...)
    local song = songs[id]
    if song and platinum() then
      local ok, made = pcall(build, platinum(), song, ...)
      if ok then return made end
      state.warn('music', made)
      return build(audio.archive, FALLBACK[id], ...)
    end
    return original(audio, kind, id, build, ...)
  end)
  patch(MapMusic, 'of', function(original, player, map)
    if Ground.ours(map) then return S.song(S.UNDERGROUND) end
    return original(player, map)
  end)

  -- SEQ_SE_DP_UG_001 and the like, by HeartGold's numbers
  local effects = {
    pick = 1697, hammer = 1698, rock = 1699, found = 1490, radar = 1378, menu = 1500, alert = 1533,
    shine = 1700, collapse = 1696, drill = 1565, down = 1525, up = 1525, door = 1539, place = 1515,
    log = 1547, trade = 1507,
  }
  function S.play(kind)
    local game = state.game()
    if game and effects[kind] and game.effect then pcall(game.effect, game, effects[kind]) end
  end
  return S
end
