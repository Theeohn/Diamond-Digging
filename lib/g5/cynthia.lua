-- Cynthia in Black and White: she is in Unova's data too, so her battle picture
-- and her class are the game's own, and the teams are hers from Platinum.  First
-- the Champion's, then the one she brings to a rematch.
return function(U, A, patch, state, Ground, Sound)
  local K = {}
  local FIRST = 9001 -- numbers of ours for the two battles
  local UNOVAN = 567 -- her own record on both cartridges

  local Data = require('src.core.game5.battle.Data')
  local Theme = require('src.core.game5.battle.Theme')
  local Binary = require('src.import.gen5.Binary')

  -- Platinum rolls a trainer's Pokemon from what is known of them, so they have
  -- the same natures in every game: its 32-bit generator, one turn for each
  -- number of the trainer's class, and 120 below it for a woman's.
  local PLATINUM = { 267, 870 }
  local function nature(seed, class)
    for _ = 1, class do
      local low, high = seed % 65536, math.floor(seed / 65536)
      local a = low * 20077 + 24691 -- 1103515245 = 16838 * 65536 + 20077
      local b = high * 20077 + low * 16838 + math.floor(a / 65536)
      seed = b % 65536 * 65536 + a % 65536
    end
    return (math.floor(seed / 65536) * 256 + 120) % 25
  end

  patch(Data, 'trainer', function(original, data, index)
    local which = index == FIRST and 1 or index == FIRST + 1 and 2
    if not which then return original(data, index) end
    local trainer = original(data, UNOVAN)
    local record = Binary.reader(assert(Ground.file(('cynthia_trainer_%d.bin'):format(which)), 'her record is missing'))
    local team = Binary.reader(assert(Ground.file(('cynthia_team_%d.bin'):format(which)), 'her team is missing'))
    local kind, count = record.u8(0), record.u8(3)
    for i = 1, 4 do trainer.items[i] = record.u16(2 + 2 * i) end
    local moves, items = kind % 2 == 1, kind >= 2
    local stride = 8 + (items and 2 or 0) + (moves and 8 or 0) -- with the number of a Ball Seal at the end
    local party = {}
    for i = 0, count - 1 do
      local at = i * stride
      local iv, level, species = team.u16(at), team.u16(at + 2), team.u16(at + 4)
      local mon = data:mon(species % 1024, level, math.floor(iv % 256 * 31 / 255), math.floor(species / 1024))
      local ratio = data:personal(mon.id, mon.form).genderRatio
      if ratio ~= 255 then mon.gender = ratio > 120 and 1 or 0 end
      mon.nature, mon.abilitySlot = nature(iv % 256 + level + species + PLATINUM[which], record.u8(1)), 0
      at = at + 6
      if items then mon.item = team.u16(at) at = at + 2 end
      if moves then
        mon.moves = {}
        for k = 0, 3 do
          local id = team.u16(at + k * 2)
          if id > 0 then mon.moves[#mon.moves + 1] = { id = id, pp = data:move(id).pp } end
        end
      end
      mon.hp = data:stat(mon, 1)
      mon.maxHp = mon.hp
      party[i + 1] = mon
    end
    trainer.party, trainer.quotes, trainer.format = party, {}, 0
    return trainer
  end)

  -- runs inside an event of the game's
  function K.battle(g)
    local again = U.s.cynthiaDefeated == true
    local theme = Theme.trainer(100)
    local result = g:fight('trainer', { trainerId = again and FIRST + 1 or FIRST,
      theme = { song = Sound.song(Sound.CHAMPION), win = theme.win, opening = theme.opening } })
    if result == 'win' then
      U.s.cynthiaDefeated = true
      state.say(again and 'Cynthia: Every time we battle, I learn something new.\\pThank you. Let us do this again!'
        or 'Cynthia: That was excellent. You and your Pokémon have come so far!\\pFind me here if you want to go again. I will bring a stronger team.')
    else
      g.battle:heal(g.player)
      state.say('Cynthia: Your Pokémon are healed.\\pCome see me when you are ready to battle again.')
    end
  end
  return K
end
