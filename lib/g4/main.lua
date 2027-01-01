-- HeartGold and SoulSilver: Platinum's own Underground.
--
-- These two games and Platinum share their field engine, so nothing is redrawn
-- here: the tunnels, the Secret Base and its decorations are Platinum's 3D
-- models under Platinum's light and camera, the Hikers and Cynthia are its
-- people, the theme is its theme (lib/g4/ground.lua, sound.lua, cynthia.lua).
-- lib/g4/hd.lua sharpens the cave.  The player and everyone else look as they
-- always do, and every word is in the game's own message box, list and font.
--
-- Shared with the other games: the rules (lib/core.lua), the menus
-- (lib/ui.lua), the mining board (lib/mining.lua) and the radar (lib/hud.lua).
-- This file is what is HeartGold's own: its windows, Bag, Poke Marts, saves
-- and two screens.
return function(U, A, mod, need)
  local G = {}
  U.MAP, U.BASE = 'DIAMOND_UNDERGROUND', 'DIAMOND_SECRET_BASE'
  U.pcY = 10 -- the PC stands at the back wall of Platinum's room
  local ITEM, ITEM_NUMBER = 'MINING_TOOLS', 4211
  local ROOM_Y = 2 -- the rules' row 10 of the room is row 12 of Platinum's

  local Game4 = require('src.core.Game4')
  local World = require('src.core.game4.World')
  local Input = require('src.core.Input')
  local Inventory = require('src.core.game4.Inventory')
  local Mart = require('src.core.game4.Mart')
  local Events = require('src.core.game4.field.Events')
  local Banks = require('src.core.game4.field.Banks')
  local Preferences = require('src.core.game4.Preferences')
  local Ids = require('src.mods.gen4.Ids')

  -- ------------------------------------------------------------ the engine
  -- Every change to the engine goes through here.  It stops working the moment
  -- the session ends, and is taken out again if nobody put one on top.
  local alive, undo = true, {}
  local function patch(owner, key, fn)
    local original = owner[key]
    if type(original) ~= 'function' then error('diamond_digging: the engine has no ' .. key, 0) end
    local own = function(...)
      if not alive then return original(...) end
      return fn(original, ...)
    end
    owner[key] = own
    undo[#undo + 1] = function() if owner[key] == own then owner[key] = original end end
  end

  local live -- the running game
  local warned = {}
  local function warn(what, err)
    if warned[what] then return end
    warned[what] = true
    if mod.log then mod.log:warn('%s: %s', what, tostring(err)) end
  end
  local function option(key, default)
    local ok, v = pcall(function() return mod.options:get(key) end)
    if not ok or v == nil then return default end
    return v
  end

  local state = { warn = warn, props = {}, covered = nil }
  local Ground
  function state.game() return live end
  function state.here() return live and live.player and not live.title and Ground.ours(live.player.map) or false end
  function state.detail() return ({ off = 0, sharp = 1, smooth = 2 })[option('hd', 'smooth')] or 2 end

  local HD = need('g4/hd')(patch, state)
  Ground = need('g4/ground')(U, A, patch, state, HD)
  local Sound = need('g4/sound')(U, A, patch, state, Ground)
  local M, B = Ground.UNDERGROUND, Ground.BASE
  local sound = Sound.play

  -- ------------------------------------------------------------ art
  -- The mining wall is Platinum's pictures as they are, never the enlarged
  -- copies that the other games draw it with.  The radar is drawn smaller than
  -- its picture, over the finished frame: from a large copy, so its lines stay
  -- even at every window size.
  local art = setmetatable({}, { __index = A })
  local radar
  function art.image(path)
    if path ~= 'ui/radar.img' then return A.image(path) end
    if radar == nil then
      local data, plain = A.data('hd/' .. path), A.image(path)
      radar = false
      if data and plain then
        radar = love.graphics.newImage(data, { dpiscale = data:getWidth() / plain:getWidth(), mipmaps = true })
        radar:setFilter('linear', 'linear')
      end
    end
    return radar or A.image(path)
  end
  function art.scaleOf() return 1 end

  -- ------------------------------------------------------------ the save
  local function session()
    local p = live and live.player
    if not p then return nil end
    p.modData = p.modData or {}
    p.modData[mod.id] = p.modData[mod.id] or {}
    return { meta = p.modData[mod.id] }
  end
  local function bucket() local s = session() return s and s.meta end

  -- the rules' place of an engine's tile, and back
  local function toRules(map, x, z)
    if map == B then return U.BASE, x, z - ROOM_Y end
    return U.MAP, x, z
  end
  local function toEngine(id, x, y)
    if id == U.BASE then return B, x, y + ROOM_Y end
    if id == U.MAP then return M, x, y end
    return nil
  end

  -- ------------------------------------------------------------ windows
  local function words(text)
    return (tostring(text):gsub('\\p', '\r'):gsub('\\n', '\n'):gsub('Pokemon', 'Pokémon'))
  end
  local widgets, jobs = {}, {}
  -- runs as soon as the field is free
  function state.later(fn) jobs[#jobs + 1] = fn end
  local function say(text, done)
    if not live then return end
    live:say(words(text), done and function() done() end or nil)
  end
  state.say = say
  widgets.say = say
  function widgets.ask(text, yes, no)
    if not live then return end
    live:say(words(text), function(answer)
      if answer then if yes then yes() end elseif no then no() end
    end, true)
  end
  function widgets.list(prompt, rows, back)
    if not live then return end
    if #rows == 0 then say('There is nothing here yet.', back) return end
    local font, width = live.hud.regular, 0
    local items = {}
    for i, r in ipairs(rows) do
      items[i] = { text = r.label, value = i }
      width = math.max(width, font:width(r.label))
    end
    live.list = { items = items, cursor = 1, top = math.max(8, 136 - 16 * math.min(8, #rows)),
      -- the game's window is made of whole tiles
      left = math.max(8, 248 - 8 * math.ceil((width + 16) / 8)), question = prompt and words(prompt):gsub('\r.*', '') or nil,
      done = function(value)
        local row = rows[value]
        if row then if row.action then row.action() end
        elseif back then back() end
      end }
  end

  -- ------------------------------------------------------------ going places
  local trip -- where a fade is taking the player
  local function travel(map, x, z, facing, done)
    if not live then return end
    trip = true
    local ok, why = mod.world:warpTo(Ids.map(map), x, z, facing or 'down', { onDone = function()
      trip = nil
      if done then done() end
    end })
    if not ok then
      trip = nil
      warn('warp', why)
      say('The way is blocked.')
    end
    return ok
  end
  local function warp(id, x, y, facing)
    local map, ex, ez = toEngine(id, x, y)
    if map then return travel(map, ex, ez, facing) end
  end

  -- where the Mining Tools were used
  local function surface()
    local b = bucket()
    local r = b and b.diamondUnderground and b.diamondUnderground.returnLocation
    if type(r) == 'table' and type(r.number) == 'number' and not Ground.ours(r.number) then return r end
  end
  local function leave()
    local r = surface()
    if not r then
      say('This save has no recorded way back. Load your surface save and use the Mining Tools again.')
      return
    end
    sound('up')
    local before = live.player.previousMap
    travel(r.number, r.x, r.y, r.facing, function()
      if live.player.previousMap == nil or Ground.ours(live.player.previousMap) then live.player.previousMap = r.previous or before end
      if Ground.ours(live.player.previousMap) then live.player.previousMap = nil end
    end)
  end

  U.itemExists = function(key)
    return live ~= nil and Ids.of(live.cart):id('item', key) ~= nil
  end

  -- ------------------------------------------------------------ the shared parts
  local champion = {
    challenge = 'Cynthia: I am visiting from Sinnoh. The Underground there is just like this one.'
      .. '\\pWould you like to take on the team I led as Champion?',
    rematch = 'Cynthia: You again! I have been training since we met.\\pShall we have another battle?',
    later = 'Cynthia: Come back whenever you are ready.',
  }
  local Hud = need('hud')(U, art)
  Hud.showBase = true -- the mouth of a base in a south wall faces away from the camera
  local UI, Mining, K
  local placement, placementNote

  UI = need('ui')(U, {
    widgets = widgets, champion = champion, sound = sound, warp = warp, leave = leave,
    exitBase = function() sound('door') warp(U.MAP, U:exitBase()) end,
    baseChanged = function() G.arrange() end,
    fossilShop = function() G.fossilShop() end,
    cynthiaBattle = function() K.battle() end,
    mine = function() G.mine() end,
    place = function(id)
      placement = { id = id, x = math.max(10, math.min(21, U.s.bx or 15)), y = math.max(10, math.min(21, (U.s.by or 20) - 2)) }
      placementNote = nil
      G.placing()
    end,
    transfer = function(id)
      local key = U:bagId(id)
      if not key then
        return false, ('There is no %s here. Keep it, or trade it Underground.'):format(UI.pretty(id))
      end
      if Inventory.add(live.player, Ids.of(live.cart):id('item', key), 1) then return true, 'It was put in your Bag.' end
      return false, 'Your Bag is full.'
    end,
  })
  K = need('g4/cynthia')(U, A, patch, state, Ground, Sound)

  -- every fossil of Kanto, Hoenn and Sinnoh: Pewter's museum revives them all
  local Fossils = need('fossils')
  Fossils.install(U)
  function G.fossilShop()
    local rows, ids = {}, Ids.of(live.cart)
    for _, key in ipairs(Fossils.ALL) do
      local number = ids:id('item', key)
      if number then
        local name = UI.pretty(key)
        rows[#rows + 1] = { label = name:upper(), action = function()
          if #U.s.spheres < 25 then say('Hiker: You need 25 Spheres for that.', G.fossilShop) return end
          widgets.ask(('Trade 25 Spheres for the %s? The smallest go first.'):format(name), function()
            if not Inventory.add(live.player, number, 1) then say('Your Bag is full.', G.fossilShop) return end
            for _ = 1, 25 do
              local smallest = 1
              for i, s in ipairs(U.s.spheres) do if s.size < U.s.spheres[smallest].size then smallest = i end end
              table.remove(U.s.spheres, smallest)
            end
            sound('trade')
            say(('Hiker: Here you go! One %s.'):format(name), G.fossilShop)
          end, G.fossilShop)
        end }
      end
    end
    UI.list(('Hiker: 25 Spheres a fossil. You have %d.'):format(#U.s.spheres), rows)
  end

  -- ------------------------------------------------------------ mining
  Mining = need('mining')(U, art, {
    pretty = UI.pretty, sound = sound, native = true,
    px = function() return 0.5 end, -- the game's picture has two pixels for one of the DS
    skin = {
      box = function(text) live.hud:message(words(text)) end,
      yesNo = function(cursor) live.hud:yesNo(cursor == 2) end,
      yesNoRect = { x = 208, y = 80, w = 48, h = 64 },
    },
  })

  -- A screen of the engine's own mod API: it holds the field still and gets
  -- the buttons.  With two screens the wall is on the lower one, as on the DS,
  -- and its words on the upper one.
  local MiningScreen = { dsCanvas = true, isOpaque = true, diamond = true }
  MiningScreen.__index = MiningScreen
  function MiningScreen:update(dt)
    local ok, err = pcall(Mining.update, dt, live.input)
    if not ok then
      warn('mining stopped', err)
      Mining.abort()
    end
    if not Mining.active() and live.stack:top() == self then live.stack:pop() end
  end
  function MiningScreen:draw()
    if not Mining.active() then return end
    local g = love.graphics
    if not live.dualScreen then
      self.isOpaque = true
      Mining.draw(256, 192, 1, 0, 0)
      return
    end
    self.isOpaque = false
    g.push('all')
    live:screen(2)
    g.origin()
    g.scale(2)
    local pages, confirm = Mining.pages, Mining.confirm
    Mining.pages = nil
    Mining.draw(256, 192, 1, 0, 0) -- with YES and NO when it asks, for the stylus
    Mining.pages = pages
    g.pop()
    live:screen(1)
    if not confirm then Mining.drawText(true) end
  end
  function G.mine()
    Mining.start()
    live.stack:push(setmetatable({ isOpaque = not live.dualScreen }, MiningScreen))
  end

  -- ------------------------------------------------------------ decorating
  local PlaceScreen = { dsCanvas = true, diamond = true }
  PlaceScreen.__index = PlaceScreen
  function PlaceScreen:close() if live.stack:top() == self then live.stack:pop() end end
  function PlaceScreen:update()
    if not placement then self:close() return end
    local input = live.input
    for dir, d in pairs(U.dirs) do
      if input:wasPressed(dir) then
        placement.x = math.max(10, math.min(21, placement.x + d[1]))
        placement.y = math.max(10, math.min(21, placement.y + d[2]))
        placementNote = nil
        sound('menu')
      end
    end
    if input:wasPressed('b') then
      placement = nil
      self:close()
    elseif input:wasPressed('a') then
      local ok, msg = U:placeGood(placement.id, placement.x, placement.y)
      if ok then
        placement = nil
        sound('place')
        self:close()
        say(msg)
      else
        placementNote = msg
        sound('alert')
      end
    end
    G.arrange()
  end
  function PlaceScreen:draw()
    if placement then live.hud:message(placementNote or 'Move with the arrows.\nA: put it here   B: cancel') end
  end
  function G.placing() live.stack:push(setmetatable({}, PlaceScreen)) end

  -- ------------------------------------------------------------ what stands where
  local WALLS = { { 0, 1, 1001 }, { 0, -1, 1000 }, { 1, 0, 1003 }, { -1, 0, 1002 } }
  local arranged
  -- the decorations and the base's mouth, as props of the 3D field
  function G.arrange()
    local s = U.s
    if not s then return end
    local b = s.base
    local key = { b and (b.x .. ',' .. b.y) or '-' }
    for _, p in ipairs(b and b.decorations or {}) do key[#key + 1] = p.id .. '@' .. p.x .. ',' .. p.y end
    local blink = placement and math.floor(love.timer.getTime() * 3) % 4 ~= 3
    if blink then key[#key + 1] = 'c' .. placement.id .. '@' .. placement.x .. ',' .. placement.y end
    key[#key + 1] = b and tostring(b.created) or ''
    key = table.concat(key, ';')
    if key == arranged then return end
    arranged = key
    local props = { [M] = {}, [B] = {} }
    if b then
      -- the opening looks at the side it was drilled from
      for _, w in ipairs(WALLS) do
        if b.entranceX == b.x + w[1] and b.entranceY == b.y + w[2] then
          props[M][1] = { id = w[3], x = b.x + 0.5, z = b.y + 0.5 }
        end
      end
    end
    local room, covered = props[B], {}
    local function put(id, x, y)
      local good = U.goods[id]
      room[#room + 1] = { id = id, x = x + good.width / 2, z = y + ROOM_Y + good.depth / 2 }
    end
    put(1, 15, U.pcY)
    for _, p in ipairs(b and b.boulders or {}) do put(6, p.x, p.y) end
    for _, p in ipairs(b and b.decorations or {}) do put(p.id, p.x, p.y) end
    if blink then put(placement.id, placement.x, placement.y) end
    -- what fills a tile can't be walked through
    local inBase = s.inBase
    s.inBase = true
    if b then
      for y = 10, 21 do for x = 10, 21 do if U:blocked(x, y) then covered[x + (y + ROOM_Y) * 32] = 0x8000 end end end
    end
    s.inBase = inBase
    state.props, state.covered = props, covered
  end

  local function object(id, x, z, fields)
    local o = { id = id, sprite = 20, x = x, z = z, dir = 'down', movement = 0, type = 0, flag = 0, script = 0,
      floor = 0, range = 0, param0 = 0, param1 = 0, param2 = 0, hidden = false, runtime = true, diamond = true }
    for k, v in pairs(fields) do o[k] = v end
    o.home = { x = x, z = z, dir = o.dir, rangeX = 0, rangeZ = 0 }
    return o
  end

  -- a four-pointed glint in DS pixels, growing and fading
  local glints = {}
  local function sparkle(o)
    local size = ({ 2, 4, 6, 4, 2, 0 })[math.floor(love.timer.getTime() * 7 + o.glint) % 6 + 1]
    if not glints[size] then
      local data = love.image.newImageData(16, 16)
      if size > 0 then
        for i = -size, size do
          local near = 1 - math.abs(i) / (size + 1)
          data:setPixel(8 + i, 8, 1, 1, 0.55 + 0.45 * near, near > 0.25 and 1 or 0.7)
          data:setPixel(8, 8 + i, 1, 1, 0.55 + 0.45 * near, near > 0.25 and 1 or 0.7)
        end
        if size > 3 then
          for _, c in ipairs({ { 7, 7 }, { 9, 7 }, { 7, 9 }, { 9, 9 } }) do data:setPixel(c[1], c[2], 1, 0.95, 0.6, 1) end
        end
      end
      local image = love.graphics.newImage(data)
      image:setFilter('nearest', 'nearest')
      glints[size] = { image = image, width = 16, height = 16 }
    end
    return glints[size]
  end
  local spherePoses = {}
  local function spherePose(color)
    local pose = spherePoses[color]
    if pose == nil then
      pose = false
      for _, d in ipairs(U.mining_objects) do
        if d.item:find(color:upper() .. '_SPHERE') and not d.item:find('LARGE') then
          local image = art.image(('mining/%d_%d.img'):format(d.char, d.palette))
          if image then pose = { image = image, width = image:getWidth(), height = image:getHeight() } end
          break
        end
      end
      spherePoses[color] = pose
    end
    return pose or nil
  end

  local people, spots, spotsKey = nil, {}, nil
  local function talkTo(fn) return function(game, o)
    o.dir = ({ up = 'down', down = 'up', left = 'right', right = 'left' })[game.player.dir]
    fn()
    return true
  end end
  function state.people(map)
    if map ~= M or not U.vendors then return {} end
    if not people then
      people = {}
      for i, v in ipairs(U.vendors) do
        people[i] = object(i, v.x, v.y, { picture = Ground.person('hiker'), onTalk = talkTo(function() UI.trader(v) end) })
      end
      if U.cynthia then
        people[#people + 1] = object(#people + 1, U.cynthia.x, U.cynthia.y,
          { picture = Ground.person('cynthia'), onTalk = talkTo(function() UI.cynthia() end) })
      end
      spotsKey = nil
    end
    local s, p = U.s, live.player
    if not s then return people end
    -- what shines or lies buried near the player, looked up a few times a second
    local key = p.x .. ',' .. p.z .. ',' .. math.floor(love.timer.getTime() * 4)
    if key ~= spotsKey then
      spotsKey = key
      spots = {}
      for i, o in ipairs(people) do spots[i] = o end
      local id = 100
      for _, q in pairs(s.spots) do
        if math.abs(q.x - p.x) <= 22 and math.abs(q.y - p.z) <= 22 then
          for _, w in ipairs(WALLS) do
            if U:open(q.x + w[1], q.y + w[2]) then
              -- on the face of the rock, not in it
              spots[#spots + 1] = object(id, q.x + w[1] * 0.3, q.y + w[2] * 0.3,
                { passable = true, picture = sparkle, glint = q.x * 3 + q.y * 5, y = w[2] == 1 and 8 or 3 })
              id = id + 1
              break
            end
          end
        end
      end
      for _, q in pairs(s.buried) do
        local pose = spherePose(q.color)
        if pose and math.abs(q.x - p.x) <= 22 and math.abs(q.y - p.z) <= 22 then
          spots[#spots + 1] = object(id, q.x, q.y, { passable = true, scale = 0.5, picture = function() return pose end })
          id = id + 1
        end
      end
    end
    return spots
  end
  patch(Events, 'mapData', function(original, events, map)
    -- nobody's signs, hidden items or triggers
    if Ground.ours(map) then
      G.empty = G.empty or { init = {}, conditions = {}, background = {}, tiles = {} }
      return G.empty
    end
    return original(events, map)
  end)

  -- ------------------------------------------------------------ building
  -- true, or nil and why the Underground can't open
  function G.build()
    if A.state ~= 'ready' then
      A.check()
      while A.state == 'building' do A.pump(1) end
    end
    if A.state ~= 'ready' then return nil, A.reason() end
    local ok, why = U:world(A)
    if not ok then return nil, why end
    return true
  end
  local function arrive()
    U:state(session())
    G.arrange()
  end

  -- ------------------------------------------------------------ the key item
  mod.content.items:register(ITEM, {
    base = 'COIN_CASE', index = ITEM_NUMBER, name = 'Mining Tools', price = 500,
    description = 'A pick, a hammer and a radar.\nThey take you down to the\nUnderground of Sinnoh.',
  })
  local function owns(p) return p and Inventory.count(p, ITEM_NUMBER) > 0 end

  function G.prompt()
    local p = live and live.player
    if not p then return end
    if Ground.ours(p.map) then UI.kit() return end
    local ok, why = G.build()
    if not ok then say(why) return end
    if p.travel then say('Get off first. The way down is narrow.') return end
    widgets.ask('Are you ready to go down to the Underground? Your progress will be saved.', function()
      local s = U:state(session())
      local old, resume = s.returnLocation, bucket().resume
      s.returnLocation = { map = Ids.map(p.map) or '', number = p.map, x = p.x, y = p.z, facing = p.dir, previous = p.previousMap }
      bucket().resume = nil
      local saved, reason = live:write()
      if not saved then
        s.returnLocation, bucket().resume = old, resume
        say('The game could not be saved. You have not gone down.' .. (reason and '\r' .. tostring(reason) or ''))
        return
      end
      local x, y = s.x, s.y
      if not U:open(x, y) then x, y = U:nearest(x, y) end
      s.inBase = false
      sound('down')
      warp(U.MAP, x, y, s.facing or 'down')
    end)
  end

  mod.hooks:wrap('item.use', function(next, game, battle, id, ...)
    if id ~= ITEM and id ~= ITEM_NUMBER then return next(game, battle, id, ...) end
    if battle then return end
    G.pending = true
  end)

  -- every ordinary Poke Mart counter sells them while the Bag has none
  patch(Mart, 'stock', function(original, p, clerk)
    local list = original(p, clerk)
    if clerk ~= nil or owns(p) or not p.bag then return list end
    local own = {}
    for i, id in ipairs(list) do own[i] = id end
    own[#own + 1] = ITEM_NUMBER
    return own
  end)

  -- a key item has no price of its own, and can't be sold
  patch(Inventory, 'price', function(original, cart, id)
    if id == ITEM_NUMBER then return owns(live and live.player) and 0 or 500 end
    return original(cart, id)
  end)

  -- its picture: the same as in the other games, in the size of the game's own
  local icon
  patch(Inventory, 'icon', function(original, cart, id, ...)
    if id ~= ITEM_NUMBER then return original(cart, id, ...) end
    if icon == nil then
      local ok, made = pcall(function()
        -- on the 32 by 32 of the game's own icons, clear of the name beside it
        local data = love.image.newImageData(love.filesystem.newFileData(mod:read('assets/mining_tools.png'), 'mining_tools.png'))
        local whole = love.image.newImageData(32, 32)
        whole:paste(data, 2, 4, 0, 0, 24, 24)
        local image = love.graphics.newImage(whole)
        image:setFilter('nearest', 'nearest')
        return image
      end)
      icon = ok and made or false
      if not ok then warn('the picture of the Mining Tools', made) end
    end
    return icon or original(cart, id, ...)
  end)

  -- ------------------------------------------------------------ menus and buttons
  -- There is no Pokegear signal this deep: its button opens the Mining Tools
  mod.hooks:wrap('ui.start_menu.items', function(next, game, items)
    items = next(game, items)
    if not (state.here() and U.s and type(items) == 'table') then return items end
    for _, item in ipairs(items) do
      if item.id == 'gear' then
        item.label, item.onSelect = 'TOOLS', function() UI.kit() end
        return items
      end
    end
    table.insert(items, 1, { label = 'MINING TOOLS', onSelect = function() UI.kit() end })
    return items
  end)

  local function free() return live and live.roaming and live:roaming() and not live.motion end
  patch(Game4, 'talk', function(original, game)
    if state.here() and U.s and free() then
      if game.player.map == M then
        if UI.interact() then return end
      elseif U.s.inBase then
        local x, y = U:front()
        if y == U.pcY and (x == 15 or x == 16) then
          sound('log')
          UI.base()
          return
        end
      end
    end
    return original(game)
  end)
  patch(Game4, 'action', function(original, game, key)
    if key == 'select' and state.here() and U.s and free() then
      if game.player.map == M then UI.scan() else UI.kit() end
      return
    end
    return original(game, key)
  end)

  -- ------------------------------------------------------------ saving
  -- A save never names our maps, so it opens without this mod as well.  Down
  -- here it holds the spot where the Mining Tools were used, and beside it, in
  -- the mod's own part, where to go on.
  patch(Game4, 'write', function(original, game)
    local p = game.player
    local r = p and Ground.ours(p.map) and surface()
    if not r then return original(game) end
    local was = { map = p.map, x = p.x, z = p.z, y = p.y, dir = p.dir, previousMap = p.previousMap }
    bucket().resume = { base = p.map == B, x = p.x, z = p.z, dir = p.dir }
    p.map, p.x, p.z, p.y, p.dir, p.previousMap = r.number, r.x, r.y, nil, r.facing, r.previous
    local out = { pcall(original, game) }
    for _, key in ipairs({ 'map', 'x', 'z', 'y', 'dir', 'previousMap' }) do p[key] = was[key] end
    bucket().resume = nil
    if not out[1] then error(out[2], 0) end
    return out[2], out[3], out[4]
  end)
  mod.events:on('save.loaded', function() G.loaded = true end)

  local function continue()
    G.loaded = nil
    local b = bucket()
    local r = b and b.resume
    if b then b.resume = nil end
    if type(r) ~= 'table' or type(r.x) ~= 'number' or type(r.z) ~= 'number' then return end
    local ok, why = G.build()
    if not ok then say(why) return end
    arrive()
    U.s.inBase = r.base == true
    if r.base then U.s.bx, U.s.by = r.x, r.z - ROOM_Y end
    travel(r.base and B or M, r.x, r.z, r.dir)
  end

  -- ------------------------------------------------------------ every step
  local lastPlayer, leaving
  local function newSession(game)
    if game.player == lastPlayer then return end
    lastPlayer = game.player
    U.s, people, spotsKey, arranged, placement, trip = nil, nil, nil, nil, nil, nil
    state.props, state.covered = {}, nil
    Mining.mine, jobs, G.pending = nil, {}, nil
  end

  patch(Game4, 'step', function(original, game, dt)
    live = game
    newSession(game)
    if A.state == 'building' then A.pump() end
    if G.pending and game.player and not game.battle then
      -- put the Bag and the menu away, as for any item of the field
      game.menu, game.fieldPanel = nil, nil
    end
    local result = original(game, dt)
    local p = game.player
    if not p or game.title or game.battle then return result end
    if free() and not trip then
      if G.loaded then continue()
      elseif G.pending then G.pending = nil; G.prompt()
      elseif jobs[1] then table.remove(jobs, 1)() end
    end
    if not Ground.ours(p.map) then
      return result
    end
    if not U.s then
      if G.build() then arrive() else return result end
    end
    local id, x, y = toRules(p.map, p.x, p.z)
    U:sync(id, x, y, p.dir)
    UI.radar = math.max(0, (UI.radar or 0) - dt)
    G.arrange()
    -- through the room's mouth, back to the tunnel
    if p.map == B and y >= 22 and free() then
      if not leaving then
        leaving = true
        sound('door')
        warp(U.MAP, U:exitBase())
      end
    else leaving = false end
    return result
  end)

  -- ------------------------------------------------------------ drawing
  patch(Game4, 'draw', function(original, game)
    live = game
    return HD.draw(original, game)
  end)

  mod.hooks:wrap('render.hud', function(next, game, vp)
    local r = next(game, vp)
    if not (vp and state.here() and U.s and game.player.map == M) then return r end
    if game.menu or game.battle or game.list or game.namingScreen or game.pc or Mining.active() or (game.stack and game.stack:top())
        or option('minimap', true) == false then return r end
    local s = vp.gameWidth / 256
    local size = 62 * s
    Hud.radar(vp.gameX + vp.gameWidth - size - 4 * s, vp.gameY + 4 * s, size, size, UI.radar, false)
    return r
  end)

  -- the stylus, a finger or the mouse on the wall
  mod.hooks:wrap('input.pointer', function(next, game, ev)
    if not (Mining.active() and live) then return next(game, ev) end
    if ev.phase ~= 'pressed' then return end
    local x, y = Preferences.touch(ev.x, ev.y, live.dualScreen)
    if x then
      local bx, by = Mining.toBoard(x / 2, y / 2)
      if bx then Mining.tap(bx, by) end
    end
  end)

  -- ------------------------------------------------------------ the end
  Banks[M], Banks[B] = Banks[99], Banks[99]
  Ground.install()
  mod.events:on('session.ending', function()
    if not alive then return end
    alive = false
    for i = #undo, 1, -1 do undo[i]() end
    Ground.uninstall()
    Banks[M], Banks[B] = nil, nil
    pcall(HD.release)
    A.release()
    Sound.reset()
    live = nil
  end)

  mod.exports = { assets = A, mining = Mining, ui = UI, g4 = G, underground = U, ground = Ground, hd = HD }
  return G
end
