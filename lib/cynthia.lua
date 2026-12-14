-- Cynthia, visiting from Sinnoh: her battle (pictures from the Platinum
-- dump) and what happens after it.
return function(U, A)
  local K = {
    trainer = { id = 9999, name = 'Cynthia', class = 90, className = 'CHAMPION', pic = 9999, partySize = 6,
      lastLevel = 77, aiFlags = 7, items = { 0, 0, 0, 0 }, dialogs = {} },
    party = { { species = 142, level = 65 }, { species = 141, level = 67 }, { species = 149, level = 72 },
      { species = 145, level = 71 }, { species = 9, level = 77 }, { species = 151, level = 75 } },
  }
  local Battle

  local function clearBattleFade()
    local ok, Fade = pcall(require, 'src.ui.game3.fade')
    if ok and Fade and Fade.clear then Fade.clear() end
  end
  K.clearBattleFade = clearBattleFade

  -- her trainer record and picture, through the game's own tables
  local Trainers = require('src.core.game3.scripting.trainers')
  local trainerGet = Trainers.get
  Trainers.get = function(id)
    if tonumber(id) == K.trainer.id then return K.trainer end
    return trainerGet(id)
  end
  local Pics = require('src.core.game3.trainer_pic')
  local front = Pics.front
  Pics.front = function(id)
    if tonumber(id) ~= K.trainer.pic then return front(id) end
    if not K.art then
      local image = A.image('npc/cynthia_battle.img')
      if not image then return front(0) end
      K.art = { image = image, w = 64, h = 64 }
    end
    return K.art
  end

  function K.battle(game, C)
    Battle = Battle or require('src.core.game3.battle')
    if Battle.isActive() then return end
    local t = K.trainer
    local ok, err = Battle.start({ session = game.session, playerParty = game.session.party, foe = { party = K.party },
      trainerId = t.id, trainerName = t.name, trainerPicId = t.pic, trainerClass = t.class, aiFlags = t.aiFlags,
      defeatText = 'Cynthia: That was an excellent battle. Your Pokémon have great potential!', terrain = 'CAVE',
      onDone = function(result)
        clearBattleFade()
        if result == 'win' then
          U.s.cynthiaDefeated = true
          C:say('Cynthia: You have shown remarkable strength. I am glad we could battle!')
        else
          require('src.core.game3.party').healAll(game.session.party)
          C:say('Cynthia: All healed up. Come see me when you are ready to fight again.')
        end
      end })
    if not ok then C:say('Cynthia cannot battle right now: ' .. tostring(err)) end
  end

  function K.active()
    Battle = Battle or require('src.core.game3.battle')
    return Battle.isActive()
  end

  return K
end
