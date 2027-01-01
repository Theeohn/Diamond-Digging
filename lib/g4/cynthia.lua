-- Cynthia in HeartGold and SoulSilver: her own Platinum teams.  The engine
-- reads a trainer from the cartridge's files, whose layout Platinum shares, so
-- her record, her Pokemon with their moves and items, and her picture go in
-- under numbers of ours.  First the Champion's team, then the one she brings
-- to a rematch.
return function(U, A, patch, state, Ground, Sound)
  local K = {}
  local CLASS = Ground.AREA / 5 -- the picture's files are class * 5 and up
  local AS = 70                 -- a woman's class, for her Pokemon's numbers
  local first = Ground.AREA + 1

  local Trainer = require('src.core.game4.battle.Trainer')
  local Rules = require('src.core.game4.battle.Rules')
  local Roster = require('src.core.game4.battle.Roster')

  Ground.shelves['a/0/5/5'] = function(i)
    local bytes = Ground.file(('cynthia_trainer_%d.bin'):format(i))
    return bytes and bytes:sub(1, 1) .. string.char(AS) .. bytes:sub(3)
  end
  Ground.shelves['a/0/5/6'] = function(i) return Ground.file(('cynthia_team_%d.bin'):format(i)) end
  Ground.shelves['a/0/5/8'] = function(i) return Ground.file(('cynthia_pic_%d.bin'):format(i)) end

  local function hers(id) return id == first or id == first + 1 end
  local loading = false
  patch(Rules, 'message', function(original, cart, bank, id, ...)
    if loading and bank == 729 and hers(id) then return 'Cynthia' end
    if loading and bank == 730 and id == AS then return 'Champion' end
    return original(cart, bank, id, ...)
  end)
  patch(Trainer, 'load', function(original, cart, player, id)
    if not hers(id) then return original(cart, player, id) end
    loading = true
    local ok, trainer = pcall(original, cart, player, id)
    loading = false
    if not ok then error(trainer, 0) end
    trainer.class = CLASS
    trainer.battleMusic, trainer.victoryMusic = Sound.song(Sound.CHAMPION), 1131
    return trainer
  end)
  patch(Trainer, 'text', function(original, cart, id, kind)
    if not hers(id) then return original(cart, id, kind) end
    if kind == 1 then return 'Just a short while ago, you were a\nstranger. Now look at you!' end
  end)

  function K.battle()
    local game = state.game()
    if not (game and game.player) then return end
    local again = U.s.cynthiaDefeated == true
    local id = again and first + 1 or first
    local ok, err = pcall(game.contest, game, 'trainer', id, function(result)
      if result == 'won' then
        U.s.cynthiaDefeated = true
        state.later(function() state.say(again and 'Cynthia: Every time we battle, I learn something new.\\pThank you. Let us do this again!'
          or 'Cynthia: That was excellent. You and your Pokémon have come so far!\\pFind me here if you want to go again. I will bring a stronger team.') end)
      else
        Roster.heal(game.cart, game.player)
        state.later(function() state.say('Cynthia: Your Pokémon are healed.\\pCome see me when you are ready to battle again.') end)
      end
    end, nil, true)
    if not ok then
      game.battle = nil
      state.warn('Cynthia', err)
      state.say('Cynthia: Let us battle another time.')
    end
  end
  return K
end
