-- Black and White: Platinum's own Underground in Unova's 3D field.
--
-- As in HeartGold and SoulSilver nothing is redrawn: the tunnels, the Secret
-- Base and its decorations are Platinum's models under Platinum's light, the
-- Hikers and Cynthia its people, the music and the sounds its own
-- (lib/g5/ground.lua, sound.lua, cynthia.lua).  lib/g4/hd.lua sharpens the cave.
-- The player and everyone else look as they always do, and every word is in the
-- game's own windows: a Hiker speaks in a balloon, as people in Unova do.
--
-- Shared with the other games: the rules (lib/core.lua), the menus
-- (lib/ui.lua), the mining board (lib/mining.lua) and the radar (lib/hud.lua).
-- This file is what is Unova's own: its events, Bag, Poke Marts, saves and two
-- screens.
return function(U, A, mod, need)
  local G = {}
  U.MAP, U.BASE = 'DIAMOND_UNDERGROUND', 'DIAMOND_SECRET_BASE'
  U.pcY = 10 -- the PC stands at the back wall of Platinum's room
  -- The cartridges have no room for a new item.  This is one of their empty
  -- numbers, and a save never holds it: what the player owns is kept in the
  -- mod's own part, so the save opens without the mod too.
  local ITEM = 426
  local ROOM_Y = 2 -- the rules' row 10 of the room is row 12 of Platinum's

  local Game5 = require('src.core.Game5')
  local Lifecycle = require('src.core.game5.Lifecycle')
  local Inventory = require('src.core.game5.Inventory')
  local Shop = require('src.core.game5.menu.Shop')
  local Box = require('src.core.game5.menu.Box')
  local Choices = require('src.core.game5.menu.Services')
  local FieldMenu = require('src.core.game5.Menu')
  local Text = require('src.core.game5.Text')
  local View = require('src.core.game5.View')
  local Records = require('src.world.game5.Records')
  local Graphics = require('src.import.gen5.Graphics')
  local Lz = require('src.import.gen5.Lz')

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
  local function adventure() return live and live.player and Lifecycle.adventure(live) end

  local state = { warn = warn, props = {}, covered = nil, unova = true }
  local Ground
  function state.game() return live end
  function state.here()
    return live and live.player and live.background == 'field' and Ground.ours(live.player.map) or false
  end
  function state.detail() return ({ off = 0, sharp = 1, smooth = 2 })[option('hd', 'smooth')] or 2 end

  local HD = need('g5/hd')(patch, state, need('g4/hd')(patch, state))
  Ground = need('g5/ground')(U, A, patch, state, HD)
  local Sound = need('g5/sound')(U, A, patch, state, Ground)
  local M, B = Ground.UNDERGROUND, Ground.BASE
  local sound = Sound.play

  -- ------------------------------------------------------------ art
  -- as in lib/g4/main.lua: Platinum's pictures as they are, the radar from a
  -- large copy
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
  local function bucket()
    local p = adventure()
    if not p then return nil end
    p.modData[mod.id] = p.modData[mod.id] or {}
    return p.modData[mod.id]
  end
  local function session() local b = bucket() return b and { meta = b } end
  local function owns() local b = bucket() return b ~= nil and b.tools == true end

  -- the rules' place of an engine's tile, and back
  local function toRules(map, x, y)
    if map == B then return U.BASE, x, y - ROOM_Y end
    return U.MAP, x, y
  end
  local function toEngine(id, x, y)
    if id == U.BASE then return B, x, y + ROOM_Y end
    if id == U.MAP then return M, x, y end
    return nil
  end

  -- ------------------------------------------------------------ windows
  -- Talk happens inside an event of the game, which is a coroutine: a list of
  -- things to do that may add to itself, one event for all of them.  A person's
  -- lines are in a balloon, everything else in the dark window of signs.
  local flow, running = {}, false
  local talker
  local function words(text)
    text = tostring(text):gsub('\\p', '\f'):gsub('\\n', '\n'):gsub('Pokemon', 'Pokémon')
    local who, rest = text:match('^(%a+): (.*)$')
    if who == 'Hiker' or who == 'Cynthia' then
      return (rest:gsub('\f' .. who .. ': ', '\f')), talker and '#' .. talker.id or 'system'
    end
    return text, 'system'
  end
  local function loop(g)
    running = true
    while flow[1] do
      table.remove(flow, 1)(g)
    end
    g.speaker, g.balloon, g.balloonTop, g.page = nil, nil, nil, nil
    running, talker = false, nil
  end
  local function start()
    if flow[1] and not running and live and not live.script and live.mode == 'field' then live:event(loop) end
  end
  local function push(fn)
    flow[#flow + 1] = fn
    start()
  end
  local function settle(g, speaker)
    -- a balloon that stays up belongs to whoever spoke last
    if g.balloon and g.balloon ~= speaker then g.balloon = nil end
    g.speaker = speaker
  end

  local widgets, jobs = {}, {}
  -- runs as soon as the field is free
  function state.later(fn) jobs[#jobs + 1] = fn end
  local function say(text, done)
    push(function(g)
      local line, speaker = words(text)
      settle(g, speaker)
      g:say(line)
      if done then done() end
    end)
  end
  state.say = say
  widgets.say = say
  function widgets.ask(text, yes, no)
    push(function(g)
      local line, speaker = words(text)
      settle(g, speaker)
      local answer = g:ask(line)
      g.balloon, g.balloonTop, g.page = nil, nil, nil
      if answer then if yes then yes() end elseif no then no() end
    end)
  end
  function widgets.list(prompt, rows, back)
    if #rows == 0 then say('There is nothing here yet.', back) return end
    push(function(g)
      local labels = {}
      for i, r in ipairs(rows) do labels[i] = r.label end
      local line, speaker = words(prompt or '')
      settle(g, speaker)
      local index
      if prompt then
        index = Choices.ask(g, line:gsub('\f.*', ''), labels)
      else
        index = Choices.choose(g, '', labels, 1, { speech = speaker ~= 'system' })
      end
      g.balloon, g.balloonTop, g.page = nil, nil, nil
      local row = index and rows[index]
      if row then if row.action then row.action() end
      elseif back then back() end
    end)
  end

  -- ------------------------------------------------------------ going places
  local trip -- where a fade is taking the player
  local function free()
    return live and not live.script and live.mode == 'field' and live.background == 'field' and not live.motion
      and not (live.stack and live.stack:top()) and adventure() ~= nil
  end
  local function travel(map, x, y, facing, done)
    trip = true
    state.later(function()
      local ok, why = mod.world:warpTo(Ground.ours(map) and Ground.id(map) or map, x, y, facing or 'down', { onDone = function()
        trip = nil
        if done then done() end
      end })
      if not ok then
        trip = nil
        warn('warp', why)
        say('The way is blocked.')
      end
    end)
  end
  local function warp(id, x, y, facing)
    local map, ex, ey = toEngine(id, x, y)
    if map then travel(map, ex, ey, facing) end
  end

  -- where the Mining Tools were used
  local function surface()
    local b = bucket()
    local r = b and b.diamondUnderground and b.diamondUnderground.returnLocation
    if type(r) == 'table' and type(r.place) == 'string' and not Ground.ours(r.place) then return r end
  end
  local function leave()
    local r = surface()
    if not r then
      say('This save has no recorded way back. Load your surface save and use the Mining Tools again.')
      return
    end
    sound('up')
    travel(r.map, r.x, r.y, r.facing)
  end

  U.itemExists = function(key)
    return live ~= nil and Records.number(live, 'item', key) ~= nil
  end

  -- ------------------------------------------------------------ the shared parts
  local champion = {
    challenge = 'Cynthia: I came from Sinnoh to see this place. The Underground there is just like this one.'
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
    cynthiaBattle = function() push(function(g)
      g.speaker, g.page = nil, nil
      local ok, err = pcall(K.battle, g)
      if not ok then
        warn('Cynthia', err)
        say('Cynthia: Let us battle another time.')
      end
    end) end,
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
      if Inventory.add(live.player, Records.number(live, 'item', key), 1) then return true, 'It was put in your Bag.' end
      return false, 'Your Bag is full.'
    end,
  })
  K = need('g5/cynthia')(U, A, patch, state, Ground, Sound)

  -- Every fossil there is: Nacrene's museum revives them all.  Unova's own two
  -- are buried here as well, with the pictures the game has of them.
  local Fossils = need('fossils')
  local function unburied()
    if U.fairFossils then return end
    local more = {}
    for _, key in ipairs({ 'COVER_FOSSIL', 'PLUME_FOSSIL' }) do
      local ok, made = pcall(function()
        local number = assert(Records.number(live, 'item', key), 'no such item')
        local tile, palette = Inventory.icon(live.cart, number)
        local function member(id) return Lz.decode(live.cart:member('a/0/2/5', id)) end
        local tiles, colors = Graphics.ncgr(member(tile)), Graphics.nclr(member(palette)).colors
        local out = {}
        for y = 0, 31 do
          for x = 0, 31 do
            local index = tiles:getPixel(math.floor(y / 8) * 4 + math.floor(x / 8), x % 8, y % 8)
            local c = index ~= 0 and colors[index + 1]
            out[#out + 1] = c and string.char(c.r, c.g, c.b, 255) or '\0\0\0\0'
          end
        end
        return Fossils.buried(key, table.concat(out))
      end)
      if ok then more[#more + 1] = made else warn(key, made) end
    end
    Fossils.install(U, more)
  end
  function G.fossilShop()
    local rows = {}
    for _, key in ipairs(Fossils.ALL) do
      local number = Records.number(live, 'item', key)
      if number then
        local name = UI.pretty(key)
        rows[#rows + 1] = { label = name:upper(), action = function()
          if #U.s.spheres < 25 then say('Hiker: You need 25 Spheres for that.', G.fossilShop) return end
          widgets.ask(('Hiker: 25 Spheres for the %s? The smallest go first.'):format(name), function()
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
  local function window(text) View.system(live, live.font:wrap((words(text)), 232)) end
  Mining = need('mining')(U, art, {
    pretty = UI.pretty, sound = sound, native = true,
    px = function() return 0.5 end, -- the game's picture has two pixels for one of the DS
    skin = {
      box = window,
      yesNo = function(cursor) Box.yesNo(live, 184, 72, { 'YES', 'NO' }, cursor == 2 and 2 or 1, true) end,
      yesNoRect = { x = 184, y = 72, w = 72, h = 48 },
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
    self.isOpaque = not live.dualScreen
    if not Mining.active() and live.stack:top() == self then live.stack:pop() end
  end
  function MiningScreen:draw()
    if not Mining.active() then return end
    if not live.dualScreen then Mining.draw(256, 192, 1, 0, 0)
    elseif not Mining.confirm then Mining.drawText(true) end
  end
  patch(FieldMenu, 'idle', function(original, menu, ...)
    if not (live and live.dualScreen and live.menu == menu and Mining.active()) then return original(menu, ...) end
    local g = love.graphics
    g.push('all')
    local pages = Mining.pages
    Mining.pages = nil
    Mining.draw(256, 192, 1, 0, 0) -- with YES and NO when it asks, for the stylus
    Mining.pages = pages
    g.pop()
  end)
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
        state.later(function() say(msg) end)
      else
        placementNote = msg
        sound('alert')
      end
    end
    G.arrange()
  end
  function PlaceScreen:draw()
    if placement then window(placementNote or 'Move with the arrows.\nA: put it here   B: cancel') end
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
      for y = 10, 21 do for x = 10, 21 do if U:blocked(x, y) then covered[x + (y + ROOM_Y) * 32] = true end end end
    end
    s.inBase = inBase
    state.props, state.covered = props, covered
  end

  local function actor(id, x, y, fields)
    local o = { id = id, kind = 'actor', x = x, y = y, dir = 'down', lift = 0, texture = 0, movement = 0, sight = 0,
      trainer = 0, flag = 0, script = 0, params = { 0, 0, 0 }, runtime = true, diamond = true }
    for k, v in pairs(fields) do o[k] = v end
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
          if image then pose = { image = image, width = image:getWidth() / 2, height = image:getHeight() / 2 } end
          break
        end
      end
      spherePoses[color] = pose
    end
    return pose or nil
  end

  local people, spots, spotsKey = nil, {}, nil
  local back = { up = 'down', down = 'up', left = 'right', right = 'left' }
  local function talkTo(o, fn)
    o.onTalk = function()
      o.dir = back[live.player.dir] or o.dir
      talker = o
      fn()
    end
    return o
  end
  function state.people(map)
    if map ~= M or not U.vendors then return {} end
    if not people then
      people = {}
      for i, v in ipairs(U.vendors) do
        people[i] = talkTo(actor(i, v.x, v.y, { picture = Ground.person('hiker') }), function() UI.trader(v) end)
      end
      if U.cynthia then
        people[#people + 1] = talkTo(actor(#people + 1, U.cynthia.x, U.cynthia.y,
          { picture = Ground.person('cynthia') }), function() UI.cynthia() end)
      end
      spotsKey = nil
    end
    local s, p = U.s, live.player
    if not s then return people end
    -- what shines or lies buried near the player, looked up a few times a second
    local key = p.x .. ',' .. p.y .. ',' .. math.floor(love.timer.getTime() * 4)
    if key ~= spotsKey then
      spotsKey = key
      spots = {}
      for i, o in ipairs(people) do spots[i] = o end
      local id = 100
      for _, q in pairs(s.spots) do
        if math.abs(q.x - p.x) <= 22 and math.abs(q.y - p.y) <= 22 then
          for _, w in ipairs(WALLS) do
            if U:open(q.x + w[1], q.y + w[2]) then
              -- on the face of the rock, not in it
              spots[#spots + 1] = actor(id, q.x + w[1] * 0.3, q.y + w[2] * 0.3,
                { passable = true, picture = sparkle, glint = q.x * 3 + q.y * 5, lift = w[2] == 1 and 8 or 3 })
              id = id + 1
              break
            end
          end
        end
      end
      for _, q in pairs(s.buried) do
        local pose = spherePose(q.color)
        if pose and math.abs(q.x - p.x) <= 22 and math.abs(q.y - p.y) <= 22 then
          spots[#spots + 1] = actor(id, q.x, q.y, { passable = true, lift = 0.01, picture = function() return pose end })
          id = id + 1
        end
      end
    end
    return spots
  end

  -- ------------------------------------------------------------ building
  -- true, or nil and why the Underground can't open
  function G.build()
    if A.state ~= 'ready' then
      A.check()
      while A.state == 'building' do A.pump(1) end
    end
    if A.state ~= 'ready' then return nil, A.reason() end
    unburied()
    local ok, why = U:world(A)
    if not ok then return nil, why end
    return true
  end
  local function arrive()
    U:state(session())
    G.arrange()
  end

  -- ------------------------------------------------------------ the key item
  local NAME = 'Mining Tools'
  local ABOUT = 'A pick, a hammer and a radar.\nThey take you down to the\nUnderground of Sinnoh.'
  patch(Text, 'get', function(original, text, bank, index, story)
    if index == ITEM and not story then
      if bank == 54 or bank == 280 then return NAME end
      if bank == 53 then return ABOUT end
    end
    return original(text, bank, index, story)
  end)
  local full = false
  patch(Inventory, 'count', function(original, p, id)
    if id ~= ITEM then return original(p, id) end
    return (live and p == live.player and owns()) and (full and 999 or 1) or 0
  end)
  patch(Inventory, 'add', function(original, p, id, n)
    if id ~= ITEM then return original(p, id, n) end
    local b = live and p == live.player and bucket()
    if not b or b.tools then return false, 'No room in the Bag.' end
    b.tools = true
    return true
  end)
  patch(Inventory, 'remove', function(original, p, id, n)
    if id ~= ITEM then return original(p, id, n) end
    return false, 'Required item.'
  end)
  patch(Inventory, 'info', function(original, cart, id)
    if id ~= ITEM then return original(cart, id) end
    G.info = G.info or { price = 500, pocket = 4, kind = 255, battle = 0, use = 0, sort = 255 }
    return G.info
  end)
  patch(Inventory, 'usable', function(original, cart, id)
    if id == ITEM then return true end
    return original(cart, id)
  end)
  patch(Inventory, 'sell', function(original, cart, p, id, n)
    if id == ITEM then return false, 'Cannot sell that.' end
    return original(cart, p, id, n)
  end)
  patch(Inventory, 'buy', function(original, cart, p, id, n, price, points)
    if id ~= ITEM then return original(cart, p, id, n, price, points) end
    if p.money < 500 then return false, 'Not enough money.' end
    local ok, why = Inventory.add(p, id, 1)
    if not ok then return false, why end
    p.money = p.money - 500
    return true, 'Purchased.'
  end)

  -- its picture: the same as in the other games, as the 32 by 32 tiles and the
  -- palette that the game keeps its own in
  local tiles, colors
  local function picture()
    local data = love.image.newImageData(love.filesystem.newFileData(mod:read('assets/mining_tools.png'), 'mining_tools.png'))
    local function u16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
    local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
    local known, list, rows = {}, { 0 }, {}
    for y = 0, 31 do
      for x = 0, 31 do
        local index = 0
        if x >= 4 and x < 28 and y >= 4 and y < 28 then
          local r_, g_, b_, a_ = data:getPixel(x - 4, y - 4)
          if a_ > 0.5 then
            local c = math.floor(r_ * 31 + 0.5) + math.floor(g_ * 31 + 0.5) * 32 + math.floor(b_ * 31 + 0.5) * 1024
            if not known[c] then
              list[#list + 1] = c
              known[c] = #list - 1
            end
            index = known[c]
          end
        end
        rows[y * 32 + x] = index
      end
    end
    assert(#list <= 256, 'too many colors')
    local out = {}
    for tile = 0, 15 do
      for y = 0, 7 do
        for x = 0, 7 do
          out[#out + 1] = string.char(rows[(math.floor(tile / 4) * 8 + y) * 32 + tile % 4 * 8 + x])
        end
      end
    end
    for i = 1, 256 do list[i] = u16(list[i] or 0) end
    local chars, pal = table.concat(out), table.concat(list)
    local function file(magic, section, body)
      return magic .. '\255\254\0\1' .. u32(16 + 8 + #body) .. u16(16) .. u16(1) .. section .. u32(8 + #body) .. body
    end
    return file('RGCN', 'RAHC', u16(4) .. u16(4) .. u32(4) .. u32(0) .. u32(0) .. u32(#chars) .. u32(24) .. chars),
      file('RLCN', 'TTLP', u32(4) .. u32(0) .. u32(#pal) .. u32(16) .. pal)
  end
  patch(Inventory, 'icon', function(original, cart, id)
    if id ~= ITEM then return original(cart, id) end
    if tiles == nil then
      local ok, a, b = pcall(picture)
      tiles, colors = ok and a, ok and b
      if not ok then warn('the picture of the Mining Tools', a) end
    end
    if not tiles then return original(cart, 4) end
    return tiles, colors
  end)

  -- every ordinary Poke Mart counter sells them while the Bag has none
  patch(Shop, 'run', function(original, g, offer)
    local plain = offer and not offer.points and adventure() and not owns()
    for _, id in ipairs(plain and offer.items or {}) do
      if id == 4 or id == 17 then -- a counter with Poke Balls or Potions
        local items = {}
        for i, own in ipairs(offer.items) do items[i] = own end
        items[#items + 1] = ITEM
        local more = {}
        for k, v in pairs(offer) do more[k] = v end
        more.items = items
        return original(g, more)
      end
    end
    return original(g, offer)
  end)
  -- one is enough: no question of how many, and no second
  patch(Shop, 'press', function(original, g, key)
    local s, p = g.service, g.player
    if not (key == 'a' and s and s.stage == 'list' and s.items[s.index] == ITEM) then return original(g, key) end
    local money = p.money
    full = owns()
    p.money = math.min(money, 999)
    local ok, err = pcall(original, g, key)
    p.money, full = money, false
    if not ok then error(err, 0) end
  end)

  function G.prompt()
    local p = live and live.player
    if not p then return end
    if Ground.ours(p.map) then UI.kit() return end
    local ok, why = G.build()
    if not ok then say(why) return end
    if p.cycling or p.rail ~= nil or p.upper or (p.services and (p.services.surf == p.map or p.services.dive)) then
      say('The way down is too narrow here. Try again on foot, on solid ground.')
      return
    end
    widgets.ask('Are you ready to go down to the Underground? Your progress will be saved.', function()
      local s = U:state(session())
      local b = bucket()
      local old, resume = s.returnLocation, b.resume
      s.returnLocation = { map = Lifecycle.mapId(live), place = p.map, x = p.x, y = p.y, facing = p.dir, stage = p.stage }
      b.resume = nil
      local saved, reason = Lifecycle.write(live)
      if not saved then
        s.returnLocation, b.resume = old, resume
        say("The game can't be saved here, so you have not gone down. Try another spot." .. (reason and '\\p(' .. tostring(reason) .. ')' or ''))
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
    -- (the engine calls an item by its name's key)
    if id ~= ITEM and id ~= 'MINING_TOOLS' then return next(game, battle, id, ...) end
    if not battle then state.later(G.prompt) end
  end)

  -- ------------------------------------------------------------ menus and buttons
  -- The Pokedex has nothing to say this deep: its button opens the Mining Tools
  mod.hooks:wrap('ui.start_menu.items', function(next, game, items)
    items = next(game, items)
    if not (state.here() and U.s and type(items) == 'table') then return items end
    for _, item in ipairs(items) do
      if item.id == 'dex' then
        item.label, item.onSelect = 'TOOLS', function()
          live:closeMenu()
          state.later(UI.kit)
        end
        return items
      end
    end
    return items
  end)

  patch(Game5, 'interact', function(original, game)
    if state.here() and U.s and free() and not trip then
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
  patch(Game5, 'press', function(original, game, key)
    if Mining.active() or placement then return end -- their screens have the buttons
    if key == 'select' and state.here() and U.s and free() and not trip then
      if game.player.map == M then UI.scan() else UI.kit() end
      return
    end
    return original(game, key)
  end)

  -- ------------------------------------------------------------ saving
  -- A save never names our maps, so it opens without this mod as well.  Down
  -- here it holds the spot where the Mining Tools were used, and beside it, in
  -- the mod's own part, where to go on.
  patch(Lifecycle, 'write', function(original, game)
    local p = game.player
    local r = p and Ground.ours(p.map) and surface()
    if not r then return original(game) end
    local was = { map = p.map, x = p.x, y = p.y, dir = p.dir, upper = p.upper, rail = p.rail }
    bucket().resume = { base = p.map == B, x = p.x, y = p.y, dir = p.dir }
    p.map, p.x, p.y, p.dir, p.upper, p.rail = r.place, r.x, r.y, r.facing, nil, nil
    local out = { pcall(original, game) }
    for _, key in ipairs({ 'map', 'x', 'y', 'dir', 'upper', 'rail' }) do p[key] = was[key] end
    bucket().resume = nil
    if not out[1] then error(out[2], 0) end
    return out[2], out[3], out[4]
  end)
  -- "you can't save here" asks about the place, which is the one above
  patch(require('src.core.game5.Profile'), 'valid', function(original, p, ...)
    local r = live and p == live.player and Ground.ours(p.map) and surface()
    if not r then return original(p, ...) end
    local probe = setmetatable({ map = r.place, x = r.x, y = r.y, dir = r.facing }, { __index = p })
    return original(probe, ...)
  end)
  mod.events:on('save.loaded', function() G.loaded = true end)

  local function continue()
    G.loaded = nil
    local b = bucket()
    local r = b and b.resume
    if b then b.resume = nil end
    if type(r) ~= 'table' or type(r.x) ~= 'number' or type(r.y) ~= 'number' then return end
    local ok, why = G.build()
    if not ok then say(why) return end
    arrive()
    U.s.inBase = r.base == true
    if r.base then U.s.bx, U.s.by = r.x, r.y - ROOM_Y end
    travel(r.base and B or M, r.x, r.y, r.dir)
  end

  -- ------------------------------------------------------------ every step
  local lastPlayer, leaving, field
  local function newSession(game)
    if game.field and game.field ~= field then
      if field then Ground.uninstall(field) end
      field = game.field
      Ground.install(field)
    end
    if game.player == lastPlayer then return end
    lastPlayer = game.player
    U.s, people, spotsKey, arranged, placement, trip, talker = nil, nil, nil, nil, nil, nil, nil
    state.props, state.covered = {}, nil
    Mining.mine, jobs, flow, running = nil, {}, {}, false
  end

  patch(Game5, 'step', function(original, game, dt)
    live = game
    newSession(game)
    if A.state == 'building' then A.pump() end
    local result = original(game, dt)
    if game.done or not adventure() or game.background ~= 'field' then return result end
    if running and not game.script then running, flow = false, {} end -- (an event that broke)
    if free() then
      if flow[1] then start()
      elseif G.loaded then continue()
      elseif jobs[1] then table.remove(jobs, 1)() end
    end
    local p = game.player
    if not p or not Ground.ours(p.map) then return result end
    if not U.s then
      if G.build() then arrive() else return result end
    end
    local id, x, y = toRules(p.map, p.x, p.y)
    U:sync(id, x, y, p.dir)
    UI.radar = math.max(0, (UI.radar or 0) - dt)
    G.arrange()
    -- through the room's mouth, back to the tunnel
    if p.map == B and y >= 22 and free() and not trip then
      if not leaving then
        leaving = true
        sound('door')
        warp(U.MAP, U:exitBase())
      end
    else leaving = false end
    return result
  end)

  -- ------------------------------------------------------------ drawing
  patch(Game5, 'draw', function(original, game)
    live = game
    return HD.draw(original, game)
  end)

  local view -- where the picture is in the window
  mod.hooks:wrap('render.hud', function(next, game, vp)
    if vp then view, HD.scale = vp, vp.gameWidth / 512 end
    local r = next(game, vp)
    if not (vp and state.here() and U.s and game.player.map == M) then return r end
    if game.mode ~= 'field' or Mining.active() or (game.stack and game.stack:top())
        or option('minimap', true) == false then return r end
    local s = vp.gameWidth / 256
    local size = 62 * s
    Hud.radar(vp.gameX + vp.gameWidth - size - 4 * s, vp.gameY + 4 * s, size, size, UI.radar, false)
    return r
  end)

  -- The stylus, a finger or the mouse on the wall.  Where the lower screen is in
  -- the window is asked of the game, which keeps the touch buttons off it.
  local function lower()
    local pad, x, y, w, h = live.touchControls, nil, nil, nil, nil
    if not pad then return nil end
    local keep = pad.keepClear
    pad.keepClear = function(_, ...) x, y, w, h = ... end
    pcall(live.fitPad, live)
    pad.keepClear = keep
    pcall(live.fitPad, live)
    return x, y, w, h
  end
  mod.hooks:wrap('input.pointer', function(next, game, ev)
    if not (Mining.active() and live) then return next(game, ev) end
    if ev.phase ~= 'pressed' then return end
    local x, y, w, h
    if live.dualScreen then x, y, w, h = lower()
    elseif view then x, y, w, h = view.gameX, view.gameY, view.gameWidth, view.gameWidth * 0.75 end
    if not (w and w > 0) then return end
    local bx, by = (ev.x - x) / w * 256, (ev.y - y) / h * 192
    if bx < 0 or by < 0 or bx >= 256 or by >= 192 then return end
    bx, by = Mining.toBoard(bx, by)
    if bx then Mining.tap(bx, by) end
  end)

  -- ------------------------------------------------------------ the end
  mod.events:on('session.ending', function()
    if not alive then return end
    alive = false
    for i = #undo, 1, -1 do undo[i]() end
    if field then Ground.uninstall(field) end
    pcall(HD.release)
    A.release()
    Sound.reset()
    live, field = nil, nil
  end)

  mod.exports = { assets = A, mining = Mining, ui = UI, g5 = G, underground = U, ground = Ground, hd = HD }
  return G
end
