-- Gold, Silver and Crystal: the same Underground, in Gen 2's own field.
--
-- Shared with the other games: the rules (lib/core.lua), the menus
-- (lib/ui.lua), the mining board (lib/mining.lua), the radar (lib/hud.lua),
-- what stands where (lib/marks.lua), Kanto Gear (lib/gear.lua), the cave
-- learner (lib/g1/cave.lua) and the Game Boy field objects
-- (lib/g1/field.lua).  What is Gen 2's own lives here:
--
--   * Gen 2 bakes each map into one picture, so the 480x480 Underground is
--     cut into the same 15x15 grid of 32x32-cell pieces Platinum stores it
--     in, joined by the game's own map connections; walking across a seam
--     is a seamless connection crossing, exactly like a route into a town.
--     Pieces that are solid rock are left out.  The rules keep using one
--     Underground of 480x480 cells; only the field sees the pieces.
--   * the cave tiles are TILESET_CAVE's (Union Cave, Mt. Moon, Victory Road,
--     Silver Cave), with each cell's collision byte;
--   * the Mining Tools are a key item sold at every standard Poke Mart
--     whenever the Pack doesn't hold them;
--   * your rival takes Cynthia's place, as in Red, Blue and Yellow.
return function(U, A, mod, need)
  local G = {}
  U.MAP, U.BASE = 'DIAMOND_UNDERGROUND', 'DIAMOND_SECRET_BASE'
  local ITEM = 'MINING_TOOLS'
  local CHUNK = 32 -- cells a piece of the Underground is wide and tall
  local TILESET = 'DIAMOND_DIGGING_CAVE'
  local BASE_W = 32
  local BASE_DOOR = { { 15, 22 }, { 16, 22 } }

  local World = require('src.world.gen2.World')
  local Permissions = require('src.world.gen2.Permissions')
  local TextBox = require('src.render.TextBox')
  local ListMenu = require('src.ui.ListMenu')
  local Font = require('src.render.Font')
  local Theme = require('src.ui.Theme')
  local Bag = require('src.inventory.Bag')
  local Viewport = require('src.render.GameViewport')

  local liveWorld -- the field, once it has run a frame
  local function world() return liveWorld end
  local function game() return liveWorld and liveWorld.game end

  local function option(key, default)
    local ok, v = pcall(function() return mod.options:get(key) end)
    if not ok or v == nil then return default end
    return v
  end
  local function log(fmt, ...)
    local msg = fmt:format(...)
    if mod.log then pcall(function() mod.log:warn('%s', msg) end) end
    print('[diamond_digging] ' .. msg)
  end

  -- ------------------------------------------------------------- the pieces
  local function chunkId(cx, cy) return ('DIAMOND_UNDERGROUND_%d_%d'):format(cx, cy) end
  local function chunkOf(id)
    local cx, cy = tostring(id):match('^DIAMOND_UNDERGROUND_(%d+)_(%d+)$')
    if cx then return tonumber(cx), tonumber(cy) end
  end
  local function isChunk(id) return chunkOf(id) ~= nil end
  local function ours(id) return isChunk(id) or id == U.BASE end
  local chunks = {} -- piece map id -> true, once built

  -- the Underground's cell -> the piece and its cell there (nil in rock)
  local function place(mapId, x, y)
    if mapId ~= U.MAP then return mapId, x, y end
    local cx, cy = math.floor(x / CHUNK), math.floor(y / CHUNK)
    local id = chunkId(cx, cy)
    if not chunks[id] then return nil end
    return id, x - cx * CHUNK, y - cy * CHUNK
  end
  -- a piece's cell -> the Underground's
  local function globalOf(mapId, x, y)
    local cx, cy = chunkOf(mapId)
    if cx then return U.MAP, cx * CHUNK + x, cy * CHUNK + y end
    return mapId, x, y
  end
  local function currentMap()
    local w = world()
    local id = w and w.map and w.map.id
    if isChunk(id) then return U.MAP end
    return id
  end
  -- is the player on one of our maps
  local function onOurs()
    local w = world()
    return w and w.map and ours(w.map.id) or false
  end

  -- ------------------------------------------------------------- save
  local function bucket(g)
    local save = g and g.save
    if not save then return nil end
    save.modData = save.modData or {}
    save.modData[mod.id] = save.modData[mod.id] or {}
    return save.modData[mod.id]
  end
  local function session(g)
    local b = bucket(g)
    return b and { meta = b } or nil
  end

  -- ------------------------------------------------------------- words
  local function words(text)
    text = tostring(text):gsub('\\p', '\f'):gsub('Pokémon', 'POKéMON'):gsub('Pokemon', 'POKéMON')
    return text
  end
  local SFX = { pick = 'Sfx_Peck', hammer = 'Sfx_Pound', rock = 'Sfx_Bump', found = 'Sfx_Item',
    radar = 'Sfx_Shine', menu = 'Sfx_ReadText2', alert = 'Sfx_Bump' }
  local function sound(kind)
    local w = world()
    if w and SFX[kind] and w.playSfxNamed then pcall(w.playSfxNamed, w, SFX[kind]) end
  end

  local widgets = {}
  function widgets.say(text, done)
    local w = world()
    if not w then return end
    w:showText(words(text), done)
  end
  function widgets.ask(text, onYes, onNo)
    local w = world()
    if not w then return end
    w:showText(words(text), function()
      w:askYesNo(function(yes)
        if yes then if onYes then onYes() end
        elseif onNo then onNo() end
      end)
    end, true)
  end
  function widgets.list(prompt, rows, back)
    local g = game()
    if not g then return end
    if #rows == 0 then
      widgets.say('There is nothing here yet.', back)
      return
    end
    local items = {}
    for i, r in ipairs(rows) do items[i] = { label = r.label, row = r } end
    local list
    list = ListMenu.new(g, nil, items, {
      dialogue = true,
      itemBox = true,
      footer = prompt and words(prompt) or nil,
      onCancel = function() if back then back() end end,
      onChoose = function(item)
        list:close()
        if item.row and item.row.action then item.row.action() end
      end,
    })
    g.stack:push(list)
  end

  local function warp(map, x, y, facing)
    local w = world()
    if not w then return end
    local id, lx, ly = place(map, x, y)
    if not id then
      widgets.say('The way is blocked.')
      return
    end
    w:warpToMapId(id, lx, ly, facing or 'down')
  end

  -- a find is in the PACK when the game has the item; a mod that adds items
  -- to the game makes more of them
  U.itemExists = function(key)
    local g = game()
    return g ~= nil and g.data.items[key] ~= nil
  end

  -- where the Mining Tools were used, checked against Gen 2's own maps
  function G.returnLocation()
    local w, g = world(), game()
    if not (w and g and U.s) then return nil end
    return U:returnLocation({ data = { maps = w.maps }, save = g.save })
  end

  -- ------------------------------------------------------------- the rival
  local function rival()
    local g = game()
    local save = g and g.save
    local name = save and save.rival and save.rival.name
    if not name or name == '' or name == '???' then name = 'SILVER' end
    return name
  end
  local champion = setmetatable({}, { __index = function(_, k)
    local r = rival()
    local lines = {
      defeated = r .. ': ...Hmph. You are tougher than I thought.\\pDon\'t get used to it.',
      challenge = r .. ': ...You again. I came down here to get stronger.\\pI dug up POKéMON from rock older than you. Battle me!',
      later = r .. ': Hah. Scared? Then get out of my way.',
    }
    return lines[k]
  end })

  -- ------------------------------------------------------------- the shared parts
  local Cave = need('g1/cave')()
  local F = need('g1/field')(U, mod, {
    sprites = function() local w = world() return (w and w.sprites) or game().data.gen2Sprites end,
    maps = function() local w = world() return w and w.maps or {} end,
    tilesets = function() local w = world() return w and w.tilesets or {} end,
    world = world,
    current = currentMap,
    place = place,
    caveTilesets = { TILESET_CAVE = true },
    outdoorTilesets = { TILESET_JOHTO = true, TILESET_JOHTO_MODERN = true },
    objDef = function(sprite, x, y, kind)
      return { sprite = sprite, x = x, y = y, onTalk = function(_, npc) return G.talk(npc, kind) end }
    end,
    mapIds = function()
      local ids = { U.BASE }
      for id in pairs(chunks) do ids[#ids + 1] = id end
      return ids
    end,
  })
  local Marks = need('marks')(U, A, mod, F.backend)
  local Hud = need('hud')(U, A)

  local placement, placementNote
  local UI, Mining, Gear
  UI = need('ui')(U, {
    widgets = widgets,
    champion = champion,
    sound = sound,
    warp = warp,
    leave = function()
      local dest = G.returnLocation()
      if not dest then
        UI.say('This save has no recorded way back. Load your surface save and use the MINING TOOLS again.')
        return
      end
      local w = world()
      if w then w:warpToMapId(dest.map, dest.x, dest.y, dest.facing or 'down') end
    end,
    exitBase = function()
      local x, y, f = U:exitBase()
      warp(U.MAP, x, y, f)
    end,
    baseChanged = function() if G.door then G.door() end Marks.sync(true) end,
    fossilShop = function() G.fossilShop() end,
    cynthiaBattle = function() G.rivalBattle() end,
    mine = function() G.mine() end,
    place = function(id)
      placement = { id = id, x = math.max(10, math.min(21, U.s.bx or 15)), y = math.max(10, math.min(21, (U.s.by or 20) - 2)) }
      placementNote = nil
      Marks.cursor = placement
      G.placing()
    end,
    transfer = function(id)
      local key = U:bagId(id)
      if not key then
        return false, ('There is no %s here. Keep it, or trade it Underground.'):format(UI.pretty(id))
      end
      local g = game()
      if Bag.add(g.save, key, 1, g.data) then return true, 'It was sent to your PACK.' end
      return false, 'Your PACK is full.'
    end,
  })

  -- the A button on one of our objects
  local people = {} -- object id -> { kind = 'vendor' | 'rival', vendor = v }
  function G.talk(npc, kind)
    if not U.s then return false end
    local person = npc and people[npc.id]
    if person then
      if person.kind == 'vendor' then UI.trader(person.vendor) else UI.cynthia() end
      return true
    end
    if kind then return UI.interact() and true or false end
    return false
  end

  -- ------------------------------------------------------------- mining
  local skin = {
    box = function(text)
      Font.drawBox(0, 10, 20, 8)
      love.graphics.setColor(0, 0, 0, 1)
      local lines = {}
      for _, page in ipairs(TextBox.paginate(words(text))) do
        for _, l in ipairs(page) do lines[#lines + 1] = l end
      end
      for i = 1, math.min(3, #lines) do Font.draw(lines[i], 8, (10 + i * 2) * 8) end
      love.graphics.setColor(1, 1, 1, 1)
    end,
    yesNo = function(cursor)
      Font.drawBox(14, 4, 6, 5)
      love.graphics.setColor(0, 0, 0, 1)
      Font.draw('YES', 16 * 8, 5 * 8)
      Font.draw('NO', 16 * 8, 7 * 8)
      Font.drawCode(Theme.cursor, 15 * 8, (cursor == 1 and 5 or 7) * 8)
      love.graphics.setColor(1, 1, 1, 1)
    end,
    yesNoRect = { x = 14 * 8, y = 4 * 8, w = 48, h = 40 },
  }
  Mining = need('mining')(U, A, { pretty = UI.pretty, sound = sound, skin = skin })

  Gear = need('gear')(mod, {
    enabled = function() return option('gear_screen', true) ~= false end,
    underground = function() return onOurs() and U.collision ~= nil end,
    drawRadar = function(x, y, w, h) Hud.radar(x, y, w, h, 4, true) end,
  })
  Gear.register()

  local MiningScreen = { isOpaque = true }
  MiningScreen.__index = MiningScreen
  function MiningScreen:update(dt)
    local g = game()
    local ok, err = pcall(Mining.update, dt or 1 / 60, g.input)
    if not ok then
      mod.log:warn('mining stopped: %s', tostring(err))
      Mining.abort()
    end
    Gear.pump(g, Mining)
    -- the field shows through while the board is on Kanto Gear's other display
    self.isOpaque = not Gear.owning
    if not Mining.active() and g.stack:top() == self then g.stack:pop() end
  end
  function MiningScreen:draw()
    if Gear.owning then return end
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle('fill', 0, 0, 160, 144)
    love.graphics.setColor(1, 1, 1, 1)
  end
  function G.mine()
    Mining.start()
    game().stack:push(setmetatable({}, MiningScreen))
  end

  -- ------------------------------------------------------------- decorating
  local PlaceScreen = {}
  PlaceScreen.__index = PlaceScreen
  function PlaceScreen:update()
    local g = game()
    local input = g.input
    if not placement then
      if g.stack:top() == self then g.stack:pop() end
      return
    end
    for dir, d in pairs(U.dirs) do
      if input:wasPressed(dir) then
        placement.x = math.max(10, math.min(21, placement.x + d[1]))
        placement.y = math.max(10, math.min(21, placement.y + d[2]))
      end
    end
    if input:wasPressed('b') then
      placement, Marks.cursor = nil, nil
    elseif input:wasPressed('a') then
      local ok, msg = U:placeGood(placement.id, placement.x, placement.y)
      if ok then
        placement, Marks.cursor = nil, nil
        sound('found')
        Marks.sync(true)
        if g.stack:top() == self then g.stack:pop() end
        UI.say(msg)
        return
      end
      placementNote = msg
      sound('rock')
    end
    Marks.sync(true)
    if not placement and g.stack:top() == self then g.stack:pop() end
  end
  function PlaceScreen:draw() end
  function G.placing()
    game().stack:push(setmetatable({}, PlaceScreen))
    Marks.sync(true)
  end

  -- ------------------------------------------------------------- the traders' goods
  -- what the fossil Hiker trades for 25 Spheres: Gen 2 has no fossils to
  -- give, so the stones and rocks a cave would hold
  local DIGS = { 'HELIX_FOSSIL', 'DOME_FOSSIL', 'OLD_AMBER', 'MOON_STONE', 'SUN_STONE', 'FIRE_STONE',
    'WATER_STONE', 'THUNDERSTONE', 'LEAF_STONE', 'EVERSTONE', 'HARD_STONE', 'STAR_PIECE' }
  function G.fossilShop()
    local g = game()
    local rows = {}
    for _, id in ipairs(DIGS) do
      local def = g.data.items[id]
      if def and #rows < 6 then
        rows[#rows + 1] = { label = def.name, action = function()
          if #U.s.spheres < 25 then
            UI.say('Hiker: You need 25 Spheres for that.', G.fossilShop)
            return
          end
          UI.ask(('Trade 25 Spheres for the %s?'):format(def.name), function()
            if not Bag.add(g.save, id, 1, g.data) then
              UI.say('Your PACK is full.', G.fossilShop)
              return
            end
            for _ = 1, 25 do
              local smallest = 1
              for i, p in ipairs(U.s.spheres) do if p.size < U.s.spheres[smallest].size then smallest = i end end
              table.remove(U.s.spheres, smallest)
            end
            sound('found')
            UI.say(('Hiker: Here you go! One %s.'):format(def.name), G.fossilShop)
          end, G.fossilShop)
        end }
      end
    end
    UI.list(('Hiker: 25 Spheres a find. You have %d.'):format(#U.s.spheres), rows)
  end

  -- ------------------------------------------------------------- the rival's battle
  -- His own class (his name, his picture, his music) with a team he dug up:
  -- Kanto's fossils and Johto's rock.
  local TEAM = {
    { species = 'AERODACTYL', level = 70 }, { species = 'KABUTOPS', level = 70 },
    { species = 'OMASTAR', level = 71 }, { species = 'STEELIX', level = 72 },
    { species = 'DONPHAN', level = 72 }, { species = 'TYRANITAR', level = 75 },
  }
  function G.rivalBattle()
    local w, g = world(), game()
    if not (w and g) then return end
    local Trainers = require('src.world.gen2.Trainers')
    local data = g.data
    local roster = {}
    for _, m in ipairs(TEAM) do if data.pokemon[m.species] then roster[#roster + 1] = m end end
    local record
    local classes = (w.trainers and w.trainers.classes) or {}
    local cls = classes.RIVAL2 or classes.RIVAL1
    if cls then record = Trainers.lookup(w.trainers, cls.index, 1) end
    local party = Trainers.party(data, { roster = roster })
    if #party == 0 then
      UI.say(rival() .. ' cannot battle right now.')
      return
    end
    local name = rival()
    local ok, err = pcall(w.startBattle, w, {
      battleType = 1, -- BATTLETYPE_CANLOSE: losing here sends no one to a Pokemon Center
      trainer = {
        class = record and record.class or (cls and cls.index),
        classId = record and record.classId or 'RIVAL2',
        memberId = record and record.id,
        name = name, trainerName = name,
        className = record and record.className or 'RIVAL',
        party = party,
        baseMoney = record and record.baseMoney or 25,
        attributes = record and record.attributes,
        items = record and record.items or {},
        winText = name .. ': ...I lost again.',
        lossText = name .. ': Hah! Weak.',
      },
    }, function(outcome)
      if outcome == 'lose' then
        local okM, Mon = pcall(require, 'src.battle.gen2.Mon')
        for _, mon in ipairs(g.save.party or {}) do
          if okM and Mon.heal then pcall(Mon.heal, mon) else
            mon.hp = (mon.stats and mon.stats.hp) or mon.maxHp or mon.hp
            mon.status = nil
          end
        end
        UI.say(name .. ': Hah! Too easy.\\pI patched up your POKéMON. Come back when you are worth my time.')
      else
        U.s.cynthiaDefeated = true
        UI.say(name .. ': ...Hmph. You got lucky.\\pI will be back down here, stronger.')
      end
    end)
    if not ok then
      log('the rival cannot battle: %s', tostring(err))
      UI.say(name .. ' cannot battle right now.')
    end
  end

  -- ------------------------------------------------------------- building the maps
  local built = false
  local TEMPLATES = { 'UNION_CAVE', 'MOUNT_MOON', 'VICTORY_ROAD', 'SILVER_CAVE', 'SLOWPOKE_WELL', 'DIGLETTS_CAVE' }

  local function mapDef(id, cw, ch, blocks, tpl, landmark)
    return {
      id = id, generation = 2, width = cw / 2, height = ch / 2, blocks = blocks, borderBlock = 0,
      tileset = TILESET, palette = tpl.palette, music = tpl.music, environment = 'CAVE',
      environmentId = tpl.environmentId, landmark = landmark or tpl.landmark, group = tpl.group, map = tpl.map,
      warps = {}, objects = {}, connections = {}, bgEvents = {}, coordEvents = {}, callbacks = {},
      scripts = {}, sceneScripts = {}, events = {}, blockdata = {}, phoneService = false,
    }
  end

  -- Both maps (the Underground's pieces and the base), once a session.
  local plain = {} -- piece id -> its blocks as dressed

  -- Your base's door is the way out the game's own caves draw from inside
  -- (Union Cave's mouths: an opening in the rock), learned with the rest of
  -- the cave and drawn into the wall where the base is.
  local doorAt -- { id, index, key } where it is drawn now
  local function redraw(w, id)
    local ok, err = pcall(function()
      if w.map and w.map.id == id then
        w:refreshMapImages()
      else
        w:dropMapImages(id)
        if w.rebuildNeighbors then w:rebuildNeighbors() end
      end
    end)
    if not ok then log('door: %s', tostring(err)) end
  end
  function G.door()
    local w = world()
    if not (built and w and U.s) then return end
    local b = U.s.base
    local id, x, y
    if b then id, x, y = place(U.MAP, b.x, b.y) end
    local key = id and (id .. '@' .. x .. ',' .. y) or nil
    if key == (doorAt and doorAt.key) then return end
    local per = CHUNK / 2
    if doorAt and w.maps[doorAt.id] and plain[doorAt.id] then
      w.maps[doorAt.id].blocks[doorAt.index] = plain[doorAt.id][doorAt.index]
      redraw(w, doorAt.id)
    end
    doorAt = nil
    if id and plain[id] and w.maps[id] then
      local index = math.floor(y / 2) * per + math.floor(x / 2) + 1
      local block = Cave.doorBlock(plain[id][index], (y % 2) * 2 + x % 2)
      if block then
        w.maps[id].blocks[index] = block
        doorAt = { id = id, index = index, key = key }
        redraw(w, id)
      end
    end
  end

  function G.build(w)
    w = w or world()
    if built then return true end
    if not w then return nil, 'The field is not ready.' end
    if A.state ~= 'ready' then
      A.check()
      while A.state == 'building' do A.pump(1) end
    end
    if A.state ~= 'ready' then return nil, A.reason() end
    -- Game Boy people are a cell tall: halls three cells across, not five,
    -- and the layout a whole number of pieces
    U.narrow = U.narrow or { pad = CHUNK }
    local okWorld, why = U:world(A)
    if not okWorld then return nil, why end
    local okCave, caveWhy = Cave.learn(w.game.data, { tilesets = w.tilesets, maps = w.maps, tileset = 'TILESET_CAVE',
      templates = TEMPLATES, walkable = Permissions.isWalkable })
    if not okCave then return nil, caveWhy end
    local tpl = w.maps.UNION_CAVE_1F
    if not tpl then
      for _, def in pairs(w.maps) do if type(def) == 'table' and def.tileset == 'TILESET_CAVE' then tpl = def break end end
    end
    if not tpl then return nil, 'This game has no cave to copy.' end
    -- the map name sign says UNDERGROUND, the game's own word for it
    local landmark = tpl.landmark
    local lm = w.landmarks and w.landmarks.landmarks
    local row = type(lm) == 'table' and lm.LANDMARK_UNDERGROUND_PATH
    if type(row) == 'table' and tonumber(row.index) then landmark = tonumber(row.index) end
    w.tilesets[TILESET] = Cave.tileset()
    local W, H, col = U.map.width, U.map.height, U.collision
    local byte = string.byte
    local function open(x, y) return byte(col, y * W + x + 1) == 1 end
    local grid = Cave.dress(W, H, open)
    local bw = W / 2
    local per = CHUNK / 2
    local n = 0
    for cy = 0, H / CHUNK - 1 do
      for cx = 0, W / CHUNK - 1 do
        local any = false
        for y = cy * CHUNK, cy * CHUNK + CHUNK - 1 do
          for x = cx * CHUNK, cx * CHUNK + CHUNK - 1 do
            if open(x, y) then any = true break end
          end
          if any then break end
        end
        if any then
          local blocks = {}
          for by = 0, per - 1 do
            for bx = 0, per - 1 do
              blocks[by * per + bx + 1] = grid[(cy * per + by) * bw + cx * per + bx + 1]
            end
          end
          local id = chunkId(cx, cy)
          local def = w.maps[id] or mapDef(id, CHUNK, CHUNK, blocks, tpl, landmark)
          def.blocks = blocks
          plain[id] = { unpack(blocks) }
          w.maps[id] = def
          chunks[id] = true
          n = n + 1
        end
      end
    end
    -- the seams: each piece connects to the pieces beside it
    for id in pairs(chunks) do
      local cx, cy = chunkOf(id)
      local conns = {}
      for dir, d in pairs({ north = { 0, -1 }, south = { 0, 1 }, west = { -1, 0 }, east = { 1, 0 } }) do
        local nid = chunkId(cx + d[1], cy + d[2])
        if chunks[nid] then
          conns[dir] = { mapId = nid, map = nid, offset = 0, xOffset = 0, yOffset = 0, stripLength = per, width = per }
        end
      end
      w.maps[id].connections = conns
    end
    -- the base
    local function baseOpen(x, y)
      local o = x >= 10 and x <= 21 and y >= 10 and y <= 21
      for _, d in ipairs(BASE_DOOR) do if d[1] == x and d[2] == y then o = true end end
      return o
    end
    w.maps[U.BASE] = w.maps[U.BASE] or mapDef(U.BASE, BASE_W, BASE_W, nil, tpl, landmark)
    w.maps[U.BASE].blocks = Cave.dress(BASE_W, BASE_W, baseOpen)
    built = true
    if mod.log then pcall(function() mod.log:info('the Underground is %d pieces of %dx%d cells', n, CHUNK, CHUNK) end) end
    return true
  end

  -- ------------------------------------------------------------- people
  local spawned = false
  local function spawnPeople()
    if spawned or not U.vendors then return end
    spawned = true
    for _, v in ipairs(U.vendors) do
      local id, x, y = place(U.MAP, v.x, v.y)
      if id then
        local npcId = mod.world:spawnNpc(id, { sprite = 'SPRITE_POKEFAN_M', x = x, y = y,
          onTalk = function(_, npc) return G.talk(npc) end })
        if npcId then people[npcId] = { kind = 'vendor', vendor = v } end
      end
    end
    if U.cynthia then
      local id, x, y = place(U.MAP, U.cynthia.x, U.cynthia.y)
      if id then
        local npcId = mod.world:spawnNpc(id, { sprite = 'SPRITE_RIVAL', x = x, y = y,
          onTalk = function(_, npc) return G.talk(npc) end })
        if npcId then people[npcId] = { kind = 'rival' } end
      end
    end
  end

  local function arrive(g)
    U:state(session(g))
    G.door()
    spawnPeople()
    Marks.sync(true)
  end

  -- a piece is built before the field loads it (a save continued down here,
  -- a warp, a seam crossing)
  local setMap = World.setMap
  World.setMap = function(self, mapId, ...)
    liveWorld = self
    if ours(mapId) and not built then
      local ok, why = G.build(self)
      if not ok then
        log('cannot build the Underground: %s', tostring(why))
        local s = U.s or (self.game and U.regions and U:state(session(self.game)))
        local dest = s and G.returnLocation()
        if dest then return setMap(self, dest.map, dest.x, dest.y, dest.facing) end
      end
    end
    local result = setMap(self, mapId, ...)
    if ours(mapId) and built then arrive(self.game) end
    return result
  end

  -- the A button facing a wall or the floor: shining walls, Spheres, the
  -- base's door
  local interactTile = World.interactTile
  World.interactTile = function(self, fx, fy, ...)
    if self.map and ours(self.map.id) and U.s and UI.interact() then return true end
    return interactTile(self, fx, fy, ...)
  end

  -- SELECT down here: the radar, instead of a registered item
  local useSelect = World.useSelectItem
  World.useSelectItem = function(self, ...)
    if self.map and isChunk(self.map.id) and U.s and not self:busy() then
      UI.scan()
      return 'claimed'
    end
    return useSelect(self, ...)
  end

  -- decorations and boulders fill their whole footprint
  mod.hooks:wrap('movement.collision', function(next, allowed, ctx)
    allowed = next(allowed, ctx)
    if allowed and ctx and ctx.map and ctx.map.id == U.BASE and U.s and U.s.base then
      local x, y = ctx.toX, ctx.toY
      -- the PC stands on the floor at the back of the room
      if y == 12 and (x == 15 or x == 16) then return false end
      for _, p in ipairs(U.s.base.boulders or {}) do
        if x >= p.x and x < p.x + 2 and y >= p.y and y < p.y + 2 then return false end
      end
      for _, p in ipairs(U.s.base.decorations or {}) do
        local gd = U.goods[p.id]
        if gd and x >= p.x and y >= p.y and x < p.x + gd.width and y < p.y + gd.depth then return false end
      end
    end
    return allowed
  end)

  mod.hooks:wrap('ui.start_menu.items', function(next, g, items)
    items = next(g, items)
    if onOurs() and type(items) == 'table' and U.s then
      table.insert(items, 1, { label = 'MINING', onSelect = function() UI.kit() end })
    end
    return items
  end)

  -- ------------------------------------------------------------- the key item
  mod.content.items:register(ITEM, { id = ITEM, name = 'MINING TOOLS', price = 500, keyItem = true, tossable = false,
    pocket = 'KEY_ITEM', pocketId = 2, canToss = false, canSelect = false, fieldMenu = 'ITEMMENU_CLOSE',
    battleMenu = 'ITEMMENU_NOUSE', heldEffect = 'HELD_NONE', heldParameter = 0,
    description = 'Tools for digging<NEXT>the Underground.' })

  local function owns(g)
    local inv = g and g.save and g.save.inventory
    return inv and (inv[ITEM] or 0) > 0
  end

  function G.prompt()
    local w = world()
    if not (w and w.map and w.player) then return end
    if ours(w.map.id) then UI.kit() return end
    local ok, why = G.build(w)
    if not ok then widgets.say(tostring(why)) return end
    widgets.ask('Are you ready to go down to the Underground?', function()
      local g = w.game
      local state = U:state(session(g))
      local old = state.returnLocation
      local p = w.player
      state.returnLocation = { map = w.map.id, x = p.cellX, y = p.cellY, facing = p.facing or 'down' }
      local saved = pcall(g.writeSave, g)
      if not saved then
        state.returnLocation = old
        widgets.say('The game could not be saved. You have not gone down.')
        return
      end
      local x, y = state.x, state.y
      if not U:open(x, y) then x, y = U:nearest(x, y) end
      state.inBase = false
      warp(U.MAP, x, y, state.facing or 'down')
    end)
  end

  mod.hooks:wrap('item.use', function(next, g, battle, id, target, pack, ...)
    if id ~= ITEM then return next(g, battle, id, target, pack, ...) end
    if battle then return next(g, battle, id, target, pack, ...) end
    -- the PACK and the START menu close, as for any field item
    -- (the question waits for the field to fade back in)
    if pack and pack.exitToField then pcall(pack.exitToField, pack) end
    G.pendingPrompt = true
  end)

  -- every standard Poke Mart sells the Mining Tools whenever the PACK
  -- doesn't hold them, whatever the reason; one at a time
  local okM, MartMenu = pcall(require, 'src.ui.gen2.MartMenu')
  if okM and MartMenu then
    local buildEntries = MartMenu.buildEntries
    MartMenu.buildEntries = function(self, ...)
      local r = buildEntries(self, ...)
      local g = self.game or game()
      if self.martType ~= 'BARGAIN' and type(self.entries) == 'table' and not owns(g or { save = self.save }) then
        local have = false
        for _, e in ipairs(self.entries) do if e.id == ITEM then have = true end end
        if not have then
          local def = self.items and self.items[ITEM]
          self.entries[#self.entries + 1] = { id = ITEM, name = (def and def.name) or 'MINING TOOLS',
            price = (def and def.price) or 500 }
        end
      end
      return r
    end
    local offer = MartMenu.offerToBuy
    MartMenu.offerToBuy = function(self, ...)
      local entry = self.selected and self:selected()
      if entry and entry.id == ITEM then
        self.qtyItem, self.qty, self.qtyMax = entry, 1, 1
        return self:confirmPurchase()
      end
      return offer(self, ...)
    end
    local complete = MartMenu.completePurchase
    MartMenu.completePurchase = function(self, ...)
      local entry = self.qtyItem
      local r = complete(self, ...)
      if entry and entry.id == ITEM and owns({ save = self.save }) then
        for i = #self.entries, 1, -1 do if self.entries[i].id == ITEM then table.remove(self.entries, i) end end
        if self.index then self.index = math.max(1, math.min(self.index, #self.entries + 1)) end
      end
      return r
    end
  end
  -- never a second copy
  local bagAdd = Bag.add
  Bag.add = function(save, id, qty, ...)
    if id == ITEM then
      local inv = save and save.inventory
      if inv and (inv[ITEM] or 0) > 0 then return false end
      return bagAdd(save, id, 1, ...)
    end
    return bagAdd(save, id, qty, ...)
  end

  -- ------------------------------------------------------------- every frame
  local lastSave, leaving
  local function newSession(g)
    if g.save == lastSave then return end
    lastSave = g.save
    F.clear()
    Marks.reset()
    people, spawned = {}, false
    placement, Marks.cursor = nil, nil
    Mining.mine = nil
    U.s = nil
  end

  local step = World.step
  World.step = function(self, ...)
    liveWorld = self
    local g = self.game
    if A.state == 'building' then A.pump() end
    if g then newSession(g) end
    local id = self.map and self.map.id
    if G.pendingPrompt and not self.fade and not self.mapSetup and g and g.stack and g.stack:top() == nil then
      G.pendingPrompt = nil
      G.prompt()
    end
    if ours(id) and built and not U.s and g then arrive(g) end
    if ours(id) and U.s and self.player then
      local p = self.player
      local mapId, gx, gy = globalOf(id, p.cellX, p.cellY)
      U:sync(mapId, gx, gy, p.facing)
      Marks.tick(love.timer.getTime())
      G.door()
      Marks.sync(false)
      Gear.pump(g, Mining)
      UI.radar = math.max(0, (UI.radar or 0) - 1 / 60)
      -- the base's doorway takes you back out
      if id == U.BASE and p.cellY >= 22 and not p.moving and not self:busy() then
        if not leaving then
          leaving = true
          local x, y, f = U:exitBase()
          warp(U.MAP, x, y, f)
        end
      else
        leaving = false
      end
    end
    return step(self, ...)
  end

  -- ------------------------------------------------------------- drawn over the frame
  local function screen(vp)
    local s = math.min(vp.gameWidth / 160, vp.gameHeight / 144)
    return s, vp.gameX + (vp.gameWidth - 160 * s) / 2, vp.gameY + (vp.gameHeight - 144 * s) / 2
  end
  local function help(vp, text)
    local s, ox, oy = screen(vp)
    love.graphics.push('all')
    love.graphics.translate(ox, oy)
    love.graphics.scale(s, s)
    Font.drawBox(0, 0, 20, 5)
    love.graphics.setColor(0, 0, 0, 1)
    local lines = {}
    for _, page in ipairs(TextBox.paginate(text)) do for _, l in ipairs(page) do lines[#lines + 1] = l end end
    for i = 1, math.min(2, #lines) do Font.draw(lines[i], 8, (i * 2 - 1) * 8) end
    love.graphics.pop()
  end

  mod.hooks:wrap('render.hud', function(next, g, vp)
    local r = next(g, vp)
    if not (vp and U.s and ours((liveWorld and liveWorld.map and liveWorld.map.id) or '')) then return r end
    if Mining.active() then
      local s, ox, oy = screen(vp)
      love.graphics.push('all')
      if Gear.owning then
        love.graphics.translate(ox, oy)
        love.graphics.scale(s, s)
        Mining.drawText(true)
      else
        love.graphics.translate(vp.gameX, vp.gameY)
        Mining.draw(vp.gameWidth, vp.gameHeight, s, ox - vp.gameX, oy - vp.gameY)
      end
      love.graphics.pop()
      return r
    end
    local w = world()
    local fieldUp = w and g and g.stack and #g.stack.states == 0
    if currentMap() == U.MAP and (fieldUp or (g and g.stack and g.stack:top() == nil))
        and option('minimap', true) ~= false then
      local s = screen(vp)
      local size = 48 * s
      Hud.radar(vp.gameX + vp.gameWidth - size - 4 * s, vp.gameY + 4 * s, size, size, UI.radar, false)
    end
    if placement then help(vp, placementNote and words(placementNote) or 'Arrows: move\nA: place  B: stop') end
    return r
  end)

  mod.hooks:wrap('input.pointer', function(next, g, ev)
    if not (Mining.active() and not Gear.owning) then return next(g, ev) end
    if ev.phase ~= 'pressed' then return true end
    local lx, ly, inside = Viewport.toLocal(ev.x, ev.y)
    if not inside then return true end
    local bx, by = Mining.toBoard(lx, ly)
    if bx then Mining.tap(bx, by) end
    return true
  end)

  mod.exports = { assets = A, mining = Mining, ui = UI, g2 = G, underground = U, gear = Gear }
  return G
end
