-- Everything the explorer reads and chooses, in the game's own windows:
-- the message box, the YES/NO box and the scrolling list, so the
-- Underground's text looks, prints and pages like the rest of the game.
--
-- callbacks: sound(kind), leave(), fossilShop(), cynthiaBattle(),
--   transfer(itemId) -> ok, message, mine(), place(goodId), warp(map, x, y, facing)
-- cb.widgets (optional): { say(text, done), ask(text, onYes, onNo),
--   list(prompt, rows, back) } for a game whose windows are not Gen 3's;
--   without it FireRed's own Message, Choice and ListMenu are used.
-- cb.champion (optional): the visitor's name and lines; Cynthia by default.
--   With a `rematch` line the visitor battles again after being beaten.
return function(U, cb)
  local UI = { radar = 0 }
  local CANCEL = 0x7F
  local MAX_ROWS = 6
  local W = cb.widgets
  local Message, Choice, ListMenu
  if not W then
    Message = require('src.ui.game3.message')
    Choice = require('src.ui.game3.choice')
    ListMenu = require('src.core.game3.scripting.natives_listmenu')
  end
  local champion = cb.champion or {
    defeated = 'Cynthia: Our battle was wonderful. Keep discovering the strength of your Pokémon!',
    challenge = 'Cynthia: I am visiting from Sinnoh, and I have brought some Pokémon you may not know.'
      .. '\\pWould you like to take on my challenge?',
    later = 'Cynthia: Come back whenever you are ready.',
  }

  local function pretty(s)
    return (s:gsub('MINING_TREASURE_', ''):gsub('MINING_', ''):gsub('_', ' '):lower()
      :gsub('%a[%w]*', function(w) return w:sub(1, 1):upper() .. w:sub(2) end))
  end
  UI.pretty = pretty
  local function sound(kind) if cb.sound then cb.sound(kind) end end

  -- ---------------------------------------------------------- widgets
  -- a message in the game's box; `done` after the last page is read
  function UI.say(text, done)
    if W then return W.say(text, done) end
    Message.show(text, { done = done })
  end

  -- a question with the game's YES/NO window
  function UI.ask(text, onYes, onNo)
    if W then return W.ask(text, onYes, onNo) end
    Message.showStay(text)
    Choice.yesNo(function(yes)
      Message.close()
      if yes then if onYes then onYes() end
      elseif onNo then onNo() end
    end)
  end

  -- A scrolling list.  rows = { { label, action } }; `prompt` stays in the
  -- message box while the list is up; B (or picking nothing) runs `back`.
  function UI.list(prompt, rows, back)
    if #rows == 0 then
      UI.say('There is nothing here yet.', back)
      return
    end
    if W then return W.list(prompt, rows, back) end
    local labels = {}
    for i, r in ipairs(rows) do labels[i] = r.label end
    local shown = math.min(#rows, MAX_ROWS)
    if prompt then Message.showStay(prompt) end
    ListMenu.Menu.showItems('diamond_digging', labels,
      { count = #rows, maxShowed = shown, left = 1, top = 1, height = shown * 2 }, 0, 0,
      function(index)
        if prompt then Message.close() end
        if index == CANCEL or index == nil then
          if back then back() end
          return
        end
        local row = rows[index + 1]
        if row and row.action then row.action() end
      end)
  end

  -- ---------------------------------------------------------- the kit
  function UI.kit()
    UI.list('What would you like to do?', {
      { label = 'SPHERES', action = UI.spheres },
      { label = 'TREASURES', action = function() UI.treasures() end },
      { label = 'GOODS', action = UI.base },
      { label = 'RADAR', action = UI.scan },
      { label = 'REGIONS', action = UI.regions },
      { label = 'RECORDS', action = function()
        local r = U.s.records
        UI.say(('Walls excavated: %d\nFinds recovered: %d\\pSpheres harvested: %d')
          :format(r.excavations, r.recovered, r.spheres), UI.kit)
      end },
      { label = 'LEAVE', action = function()
        UI.ask('Return to the surface?', function() cb.leave() end, UI.kit)
      end },
    })
  end

  -- SELECT, or RADAR in the kit: scatter shining walls and show them
  function UI.scan()
    if U.s.inBase then UI.say('The radar does not work inside a Secret Base.'); return end
    U:seedSpots()
    UI.radar = 4
    sound('radar')
  end

  function UI.spheres()
    local rows = {}
    for index, p in ipairs(U.s.spheres) do
      rows[#rows + 1] = { label = ('%s SPHERE  %d'):format(pretty(p.color):upper(), p.size), action = function()
        UI.ask(('Bury the %s Sphere here?'):format(pretty(p.color)), function()
          local _, msg = U:bury(index)
          UI.say(msg, UI.spheres)
        end, UI.spheres)
      end }
    end
    if U.s.overflow and #U.s.overflow > 0 then
      rows[#rows + 1] = { label = ('STORED FINDS  %d'):format(#U.s.overflow), action = function()
        local got = 0
        while #U.s.spheres < 40 and #U.s.overflow > 0 do
          local p = table.remove(U.s.overflow, 1)
          U:addSphere(p.color, p.size); got = got + 1
        end
        UI.say(got > 0 and ('You collected %d stored find%s.'):format(got, got == 1 and '' or 's')
          or 'Your Sphere pocket is full.', UI.spheres)
      end }
    end
    UI.list(('Spheres: %d/40. Which one?'):format(#U.s.spheres), rows, UI.kit)
  end

  -- your finds; `vendor` is a treasure trader buying them
  function UI.treasures(vendor)
    local function again() UI.treasures(vendor) end
    local rows = {}
    for item, n in pairs(U.s.treasures) do
      if n > 0 then
        local id = item
        rows[#rows + 1] = { label = ('%s x%d'):format(pretty(id):upper(), n), action = function()
          if vendor then
            local color = U.colors[(#id % 5) + 1]
            local size = 5 + (#id % 16)
            UI.ask(('Trade it for a %s Sphere (%d)?'):format(pretty(color), size), function()
              local ok, msg = U:addSphere(color, size)
              if ok then U.s.treasures[id] = U.s.treasures[id] - 1; msg = 'Trade complete!' end
              UI.say(msg, again)
            end, again)
          else
            UI.ask(('Send the %s to your Bag?'):format(pretty(id)), function()
              local ok, msg = cb.transfer(id)
              if ok then U.s.treasures[id] = U.s.treasures[id] - 1 end
              UI.say(msg, again)
            end, again)
          end
        end }
      end
    end
    table.sort(rows, function(a, b) return a.label < b.label end)
    UI.list(vendor and 'Hiker: Which treasure will you trade?' or 'Your treasures.', rows,
      not vendor and UI.kit or nil)
  end

  -- Secret Base actions
  function UI.base()
    local s = U.s
    local rows = { { label = ('DIGGER DRILL  %d'):format(s.drills), action = function()
      local function drill()
        local _, msg = U:makeBase()
        UI.say(msg)
      end
      local x, y = U:front()
      if s.inBase or U:open(x, y) or s.drills < 1 then
        UI.say('Face a solid wall with a Digger Drill in your kit.', UI.base)
      elseif s.base then
        UI.ask('Move your Secret Base here? Its goods come back to your kit.', function()
          for i = #s.base.decorations, 1, -1 do U:removeGood(i) end
          drill()
        end, UI.base)
      else
        drill()
      end
    end } }
    if s.inBase then
      rows[#rows + 1] = { label = 'DECORATE', action = UI.goods }
      rows[#rows + 1] = { label = 'PUT AWAY', action = function()
        local rr = {}
        for index, p in ipairs(s.base.decorations) do
          rr[#rr + 1] = { label = U.goods[p.id].name:upper(), action = function()
            U:removeGood(index); cb.baseChanged()
            UI.say('It was put back in your kit.', UI.base)
          end }
        end
        UI.list('Put away which decoration?', rr, UI.base)
      end }
      rows[#rows + 1] = { label = 'LEAVE BASE', action = cb.exitBase }
    else
      rows[#rows + 1] = { label = 'OWNED GOODS', action = UI.goods }
    end
    UI.list('Goods and Secret Base.', rows, UI.kit)
  end

  function UI.goods()
    local rows = {}
    for key, n in pairs(U.s.goods) do
      local gid = tonumber(key)
      if n > 0 and U.goods[gid] then
        rows[#rows + 1] = { label = ('%s x%d'):format(U.goods[gid].name:upper(), n), action = function()
          if not U.s.inBase then UI.say('Go into your Secret Base to decorate.', UI.base); return end
          cb.place(gid)
        end }
      end
    end
    table.sort(rows, function(a, b) return a.label < b.label end)
    UI.list('Your decorations.', rows, UI.base)
  end

  function UI.regions()
    local rows = {}
    for i, r in ipairs(U.regions) do
      rows[#rows + 1] = { label = ('REGION %d%s'):format(i, i == U.s.region and '  HERE' or ''), action = function()
        if U.s.inBase then U:exitBase() end
        U.s.region = i
        local x, y = U:nearest(r.x, r.y)
        U.s.x, U.s.y = x, y
        U:seedSpots()
        cb.warp(U.MAP, x, y, 'down')
      end }
    end
    UI.list('The Underground has separate regions.\\nWhich one?', rows, UI.kit)
  end

  -- ---------------------------------------------------------- traders
  function UI.trader(v)
    if v.kind == 'fossils' then
      UI.say('Hiker: Fossils! 25 Spheres each. Take your pick.', cb.fossilShop)
    elseif v.kind == 'treasures' then
      UI.treasures(v)
    else
      UI.shop(v)
    end
  end

  -- Selling goods back for Spheres
  function UI.sell(v)
    local function again() UI.sell(v) end
    local rows = {}
    for key, count in pairs(U.s.goods) do
      if count > 0 then
        local id = key
        local good = U.goods[tonumber(id)]
        local name = good and good.name or id
        local color = good and good.sphere or 'red'
        if color == 'none' or color == 'random' then color = 'red' end
        local size = math.max(1, math.floor((good and good.minSize or 10) / 2))
        rows[#rows + 1] = { label = ('%s  %s %d'):format(name:upper(), pretty(color):upper(), size), action = function()
          local ok, msg = U:addSphere(color, size)
          if ok then U.s.goods[id] = U.s.goods[id] - 1; msg = 'Trade complete!' end
          UI.say(msg, again)
        end }
      end
    end
    table.sort(rows, function(a, b) return a.label < b.label end)
    UI.list('Hiker: Which will you sell?', rows, function() UI.shop(v) end)
  end

  -- a goods trader: today's nine goods for Spheres, Digger Drills, selling
  function UI.shop(v)
    local function again() UI.shop(v) end
    local day = math.floor(os.time() / 86400)
    local rows = {}
    for j = 1, 9 do
      local id = 7 + ((day + v.x * 7 + v.y + j * 13) % (#U.goods - 6))
      local good = U.goods[id]
      local price = math.max(1, good.minSize or 10)
      local color = good.sphere ~= 'none' and good.sphere or 'red'
      rows[#rows + 1] = { label = ('%s  %s %d'):format(good.name:upper(), pretty(color):upper(), price),
        action = function()
          if U:pay(color, price) then
            local k = tostring(id); U.s.goods[k] = (U.s.goods[k] or 0) + 1
            sound('found')
            UI.say(('Thank you! %s was added to your goods.'):format(good.name), again)
          else
            UI.say(('Bring a %s Sphere of size %d or larger.'):format(pretty(color), price), again)
          end
        end }
    end
    rows[#rows + 1] = { label = 'DIGGER DRILL  RED 10', action = function()
      if U:pay('red', 10) then
        U.s.drills = U.s.drills + 1
        UI.say('One Digger Drill. Find a suitable wall!', again)
      else
        UI.say('Bring a Red Sphere of size 10 or larger.', again)
      end
    end }
    rows[#rows + 1] = { label = 'SELL GOODS', action = function() UI.sell(v) end }
    UI.list('Hiker: Welcome! Today I have these.', rows)
  end

  -- ---------------------------------------------------------- the world
  function UI.cynthia()
    if U.s.cynthiaDefeated then
      if champion.rematch then
        UI.ask(champion.rematch, cb.cynthiaBattle, function() UI.say(champion.later) end)
        return
      end
      UI.say(champion.defeated)
      return
    end
    UI.ask(champion.challenge, cb.cynthiaBattle, function() UI.say(champion.later) end)
  end

  -- The A button facing a tile of ours.  True when it was ours.
  function UI.interact()
    local s = U.s
    local x, y = U:front()
    if s.inBase then
      return false
    end
    if s.base and s.base.x == x and s.base.y == y then
      UI.ask('Go into your Secret Base?', function()
        local bx, by, f = U:enterBase()
        cb.warp(U.BASE, bx, by, f)
      end)
      return true
    end
    local here = U:key(s.x, s.y)
    local key = U:key(x, y)
    local buried = s.buried[here] and here or s.buried[key] and key
    if buried then
      local _, msg = U:unbury(buried)
      sound('found')
      UI.say(msg)
      return true
    end
    if s.spots[key] then
      UI.ask('The wall is shining! Dig for treasure?', function()
        s.spots[key] = nil
        s.depleted[key] = s.steps
        cb.mine()
      end)
      return true
    end
    return false
  end

  return UI
end
