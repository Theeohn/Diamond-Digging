-- Red, Blue and Yellow: the same Underground, in Gen 1's own field.
--
-- The rules (lib/core.lua), the menus (lib/ui.lua), the mining board
-- (lib/mining.lua), the radar (lib/hud.lua), what stands where
-- (lib/marks.lua) and Kanto Gear's screen (lib/gear.lua) are shared with
-- Gen 3.  What is Gen 1's own lives here and in lib/g1/:
--
--   * the Underground and the Secret Base are maps of the game's own kind,
--     built from Platinum's layout in the game's own cave tiles
--     (lib/g1/cave.lua);
--   * the Mining Tools are a key item in the Bag, sold at every Poke Mart
--     until bought;
--   * text, YES/NO and lists are the game's own text box and list menu;
--   * Cynthia's place is taken by your rival, who came down to dig too.
return function(U, A, mod, need)
  local G = {}
  U.MAP, U.BASE = 'DIAMOND_UNDERGROUND', 'DIAMOND_SECRET_BASE'
  local ITEM = 'MINING_TOOLS'
  local BASE_W = 32
  local BASE_DOOR = { { 15, 22 }, { 16, 22 } }

  local Game = require('src.core.Game')
  local TextBox = require('src.render.TextBox')
  local ListMenu = require('src.ui.ListMenu')
  local Font = require('src.render.Font')
  local Theme = require('src.ui.Theme')
  local Bag = require('src.inventory.Bag')
  local MapLoader = require('src.world.MapLoader')
  local Viewport = require('src.render.GameViewport')
  local Assets = require('src.render.Assets')

  local Cave = need('g1/cave')()
  local F = need('g1/field')(U, mod)
  local Marks = need('marks')(U, A, mod, F.backend)
  local Hud = need('hud')(U, A)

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

  local function ours(id) return id == U.MAP or id == U.BASE end
  local function ow() return F.overworld() end
  local function currentMap() local o = ow() return o and o.map and o.map.id end

  -- ------------------------------------------------------------- save
  -- this mod's part of the save: save.modData.diamond_digging
  local function bucket(game)
    local save = (game or Game).save
    if not save then return nil end
    save.modData = save.modData or {}
    save.modData[mod.id] = save.modData[mod.id] or {}
    return save.modData[mod.id]
  end
  -- core.lua keeps its state in session.meta.diamondUnderground
  local function session(game)
    local b = bucket(game)
    return b and { meta = b } or nil
  end

  -- ------------------------------------------------------------- the game's words
  -- Gen 3's lines, as the Game Boy prints them: pages break where Gen 3's
  -- \p does, and POKéMON is spelled the way this game spells it
  local function words(text)
    text = tostring(text):gsub('\\p', '\f'):gsub('Pokémon', 'POKéMON'):gsub('Pokemon', 'POKéMON')
    return text
  end
  local function push(state) Game.stack:push(state) return state end
  local function sound(kind)
    local Sound = require('src.core.Sound')
    local names = { pick = 'Peck', hammer = 'Pound', rock = 'Collision', found = 'Get_Item1',
      radar = 'Shooting_Star', menu = 'Press_AB', alert = 'Denied' }
    if names[kind] then pcall(Sound.play, Game.data, names[kind]) end
  end

  local widgets = {}
  function widgets.say(text, done)
    push(TextBox.new(Game, words(text), done))
  end
  function widgets.ask(text, onYes, onNo)
    push(TextBox.new(Game, words(text), nil, { choice = function(yes)
      if yes then if onYes then onYes() end
      elseif onNo then onNo() end
    end }))
  end
  function widgets.list(prompt, rows, back)
    if #rows == 0 then
      widgets.say('There is nothing here yet.', back)
      return
    end
    local items = {}
    for i, r in ipairs(rows) do items[i] = { label = r.label, row = r } end
    local list
    list = ListMenu.new(Game, nil, items, {
      dialogue = true,
      itemBox = true,
      footer = prompt and words(prompt) or nil,
      onCancel = function() if back then back() end end,
      onChoose = function(item)
        list:close()
        if item.row and item.row.action then item.row.action() end
      end,
    })
    push(list)
  end

  -- ------------------------------------------------------------- moving
  local function warp(map, x, y, facing)
    local ok, err = mod.world:warpTo(map, x, y, facing or 'down')
    if not ok then widgets.say('The way is blocked: ' .. tostring(err)) end
  end

  -- a find is in this game's Bag when the game has the item (Gen 1 has no
  -- Heart Scale, say); a mod that adds items to the game makes more of them
  U.itemExists = function(key) return Game.data.items[key] ~= nil end

  -- the rival in Cynthia's place: a name, and lines in the game's own voice
  local function rival()
    local p = Game.save and Game.save.player
    return (p and p.rival) or 'BLUE'
  end
  local champion = setmetatable({}, { __index = function(_, k)
    local r = rival()
    local lines = {
      defeated = r .. ': Smell ya later!\\pThe Underground is mine next time!',
      challenge = r .. ': What? You came down here too?\\pI dug up some tough POKéMON. Want to see?',
      later = r .. ': Scared? Come back when you are ready.',
    }
    return lines[k]
  end })

  local placement, placementNote
  local UI, Mining, Gear
  local function finishPlacement()
    placement, Marks.cursor = nil, nil
  end

  UI = need('ui')(U, {
    widgets = widgets,
    champion = champion,
    sound = sound,
    warp = warp,
    leave = function()
      local dest = U:returnLocation(Game)
      if not dest then
        UI.say('This save has no recorded way back. Load your surface save and use the MINING TOOLS again.')
        return
      end
      warp(dest.map, dest.x, dest.y, dest.facing)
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
      if Bag.add(Game.save, key, 1, Game.data) then return true, 'It was sent to your Bag.' end
      return false, 'Your Bag is full.'
    end,
  })

  -- ------------------------------------------------------------- mining
  -- the words below the board, in the game's own text box and font, drawn
  -- in its 160x144 screen space; the box is a line taller than the
  -- field's, so a find and its count fit on one page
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
    underground = function() return ours(currentMap()) and U.collision ~= nil end,
    drawRadar = function(x, y, w, h) Hud.radar(x, y, w, h, 4, true) end,
  })
  Gear.register()

  -- The board is a screen of its own over the field: it takes the buttons
  -- while it is up; the board itself is drawn at the window's resolution
  -- (render.hud below), so the Game Boy screen only shows black under it.
  local MiningScreen = { isOpaque = true }
  MiningScreen.__index = MiningScreen
  function MiningScreen:update(dt)
    local ok, err = pcall(Mining.update, dt or 1 / 60, Game.input)
    if not ok then
      mod.log:warn('mining stopped: %s', tostring(err))
      Mining.abort()
    end
    Gear.pump(Game, Mining)
    -- the field shows through while the board is on Kanto Gear's other display
    self.isOpaque = not Gear.owning
    if not Mining.active() then
      if Game.stack:top() == self then Game.stack:pop() end
    end
  end
  function MiningScreen:draw()
    if Gear.owning then return end
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle('fill', 0, 0, 160, 144)
    love.graphics.setColor(1, 1, 1, 1)
  end
  function G.mine()
    Mining.start()
    push(setmetatable({}, MiningScreen))
  end

  -- ------------------------------------------------------------- decorating
  -- placing a decoration: arrows move it, A places, B stops; the field
  -- shows the decoration where it would go
  local PlaceScreen = {}
  PlaceScreen.__index = PlaceScreen
  function PlaceScreen:update()
    local input = Game.input
    if not placement then
      if Game.stack:top() == self then Game.stack:pop() end
      return
    end
    for dir, d in pairs(U.dirs) do
      if input:wasPressed(dir) then
        placement.x = math.max(10, math.min(21, placement.x + d[1]))
        placement.y = math.max(10, math.min(21, placement.y + d[2]))
      end
    end
    if input:wasPressed('b') then
      finishPlacement()
    elseif input:wasPressed('a') then
      local ok, msg = U:placeGood(placement.id, placement.x, placement.y)
      if ok then
        finishPlacement()
        sound('found')
        Marks.sync(true)
        if Game.stack:top() == self then Game.stack:pop() end
        UI.say(msg)
        return
      end
      placementNote = msg
      sound('rock')
    end
    Marks.sync(true)
    if not placement and Game.stack:top() == self then Game.stack:pop() end
  end
  function PlaceScreen:draw()
    -- the field stays in view underneath (it draws first: not opaque)
  end
  function G.placing()
    push(setmetatable({}, PlaceScreen))
    Marks.sync(true)
  end

  -- ------------------------------------------------------------- fossils
  -- the fossil Hiker: a fossil for 25 Spheres, smallest Spheres first
  local FOSSILS = { 'HELIX_FOSSIL', 'DOME_FOSSIL', 'OLD_AMBER' }
  function G.fossilShop()
    local rows = {}
    for _, id in ipairs(FOSSILS) do
      local def = Game.data.items[id]
      if def then
        rows[#rows + 1] = { label = def.name, action = function()
          if #U.s.spheres < 25 then
            UI.say('Hiker: You need 25 Spheres for that.', G.fossilShop)
            return
          end
          UI.ask(('Trade 25 Spheres for the %s?'):format(def.name), function()
            if not Bag.add(Game.save, id, 1, Game.data) then
              UI.say('Your Bag is full.', G.fossilShop)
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
    UI.list(('Hiker: 25 Spheres a fossil. You have %d.'):format(#U.s.spheres), rows)
  end

  -- ------------------------------------------------------------- the rival
  -- Your rival's Champion class (his name, his picture, the final battle's
  -- music) with a team he dug up: Kanto's fossils and rock.
  local TEAM = {
    { species = 'AERODACTYL', level = 70 }, { species = 'OMASTAR', level = 70 },
    { species = 'KABUTOPS', level = 71 }, { species = 'GOLEM', level = 72 },
    { species = 'RHYDON', level = 73 }, { species = 'DRAGONITE', level = 75 },
  }
  local fighting = false
  mod.hooks:wrap('trainer.party', function(next, class, index, party)
    if fighting and class == 'OPP_RIVAL3' then
      local out = {}
      for i, m in ipairs(TEAM) do
        if Game.data.pokemon[m.species] then out[#out + 1] = { species = m.species, level = m.level } end
        if i == #TEAM and #out == 0 then return next(class, index, party) end
      end
      return out
    end
    return next(class, index, party)
  end)

  function G.rivalBattle()
    local o = ow()
    if not o then return end
    local BattleState = require('src.battle.BattleState')
    fighting = true
    local ok, battle = pcall(BattleState.newTrainer, Game, 'OPP_RIVAL3', 1)
    fighting = false
    if not ok then
      log('the rival cannot battle: %s', tostring(battle))
      UI.say(rival() .. ' cannot battle right now.')
      return
    end
    battle.endBattleText = words(rival() .. ': What? Unbelievable!\nYou dig deep!')
    battle.onFinish = function(result)
      if result == 'win' then
        U.s.cynthiaDefeated = true
        UI.say(rival() .. ': Hmph. You beat me down here too.\\pI will be back to dig some more!')
      else
        local Pokemon = require('src.pokemon.Pokemon')
        for _, mon in ipairs(Game.save.party or {}) do pcall(Pokemon.heal, mon) end
        UI.say(rival() .. ': Ha! Too easy!\\pI fixed up your POKéMON. Come back when you are tougher!')
      end
    end
    o:pushBattle(battle, G.rivalNpc and G.rivalNpc())
  end

  -- ------------------------------------------------------------- the maps
  -- Placeholders now, so a save made down there still names a real map;
  -- the real ones are built from the Platinum cache the first time either
  -- loads (MapLoader below).
  -- (any tileset the game has will do for a placeholder: the build swaps
  -- in its own; the game's cave one when it is there)
  local holderTileset = 'CAVERN'
  if not (mod.content.tilesets.get and mod.content.tilesets:get('CAVERN')) then
    local ids = {}
    for id in mod.content.tilesets:each() do ids[#ids + 1] = id end
    table.sort(ids)
    holderTileset = ids[1]
  end
  local function placeholder(id, label)
    if not holderTileset then log('this game has no tilesets; the Underground cannot be placed') return end
    mod.content.maps:register(id, {
      id = id, label = label, tileset = holderTileset, width = 2, height = 2,
      blocks = { 1, 1, 1, 1 }, borderBlock = 0, outdoor = false,
      warps = {}, objects = {}, signs = {},
    })
  end
  placeholder(U.MAP, 'DiamondUnderground')
  placeholder(U.BASE, 'DiamondSecretBase')

  local built = {}

  -- ------------------------------------------------------------- the door
  -- Your base's door is the cave mouth the played game draws on its own
  -- overworld (Route 4's way into Mt. Moon in Red and Blue): the cell under
  -- the first outdoor warp into a cave, its four tiles added to the cave's
  -- tileset picture and drawn into the Underground's wall where the base is.
  local MOUTH = 'diamond_digging/g1/cave_mouth.png'
  local function caveMouth(data)
    local ts = data.tilesets
    local cave = ts.CAVERN
    if not (cave and cave.image and cave.tilesPerRow) then return nil end
    for _, def in pairs(data.maps) do
      local own = type(def) == 'table' and def.tileset and ts[def.tileset]
      if own and own ~= cave and def.outdoor ~= false and own.image and def.blocks then
        for _, wp in ipairs(def.warps or {}) do
          local dest = data.maps[wp.destMap or '']
          if type(dest) == 'table' and dest.tileset == 'CAVERN' and wp.x and wp.y then
            local tiles = {}
            for i = 0, 3 do
              local gx, gy = wp.x * 2 + i % 2, wp.y * 2 + math.floor(i / 2)
              local b = def.blocks[math.floor(gy / 4) * def.width + math.floor(gx / 4) + 1]
              tiles[#tiles + 1] = b and own.blocks[b + 1] and own.blocks[b + 1][(gy % 4) * 4 + gx % 4 + 1]
            end
            if tiles[4] and not (tiles[1] == tiles[2] and tiles[2] == tiles[3] and tiles[3] == tiles[4]) then
              return tiles, own, def.tileset
            end
          end
        end
      end
    end
    return nil
  end
  local function useMouth(data)
    local tiles, own, ownName = caveMouth(data)
    if not tiles then log('no cave mouth found for the base door') return end
    local cave = data.tilesets.CAVERN
    local perRow = cave.tilesPerRow
    local first = (cave.imageWidth / 8) * (cave.imageHeight / 8)
    local height = cave.imageHeight + 8
    local caveImage, ownImage, ownPerRow = cave.image, own.image, own.tilesPerRow
    Assets.compose(MOUTH, function()
      local base, src = Assets.imageData(caveImage), Assets.imageData(ownImage)
      local w, h = base:getDimensions()
      local out = love.image.newImageData(w, h + 8)
      out:paste(base, 0, 0, 0, 0, w, h)
      for i, t in ipairs(tiles) do
        local d = first + i - 1
        out:paste(src, (d % perRow) * 8, math.floor(d / perRow) * 8,
          (t % ownPerRow) * 8, math.floor(t / ownPerRow) * 8, 8, 8)
      end
      return out
    end)
    local sources = {}
    for k, v in pairs(cave.tileSources or {}) do sources[k] = v end
    local ids = {}
    for i, t in ipairs(tiles) do
      ids[i] = first + i - 1
      sources[first + i - 1] = { tileset = ownName, tile = t }
    end
    Cave.useExit(ids, MOUTH, height, sources)
  end

  -- the Underground's blocks as dressed, and where the door is drawn now
  local plain, doorAt = nil, nil
  local function blockAt(x, y)
    return math.floor(x / 2), math.floor(y / 2), (y % 2) * 2 + x % 2
  end
  function G.door()
    local def = Game.data and Game.data.maps[U.MAP]
    if not (plain and def and U.s) then return end
    local b = U.s.base
    local key = b and (b.x .. ',' .. b.y) or nil
    if key == doorAt then return end
    local o = ow()
    local here = o and o.map and o.map.id == U.MAP
    local bw = def.width
    local function put(bx, by, id)
      def.blocks[by * bw + bx + 1] = id
      if here then
        local ok, err = pcall(o.replaceBlock, o, bx, by, id)
        if not ok then log('door: %s', tostring(err)) end
      end
    end
    if doorAt then
      local ox, oy = doorAt:match('(%d+),(%d+)')
      local bx, by = blockAt(tonumber(ox), tonumber(oy))
      put(bx, by, plain[by * bw + bx + 1])
    end
    doorAt = nil
    if b then
      local bx, by, ci = blockAt(b.x, b.y)
      local id = Cave.doorBlock(plain[by * bw + bx + 1], ci)
      if id then put(bx, by, id); doorAt = key end
    end
  end

  local function paletteName(data)
    local FieldDefaults = require('src.world.FieldDefaults')
    local ok, palettes = pcall(FieldDefaults.field, data, 'palettes')
    if not ok or type(palettes) ~= 'table' then return nil end
    local name = palettes.byMap and palettes.byMap.MT_MOON_1F
    if not name and palettes.byTileset then name = palettes.byTileset.CAVERN end
    if not name then
      for _, row in ipairs(palettes.byPrefix or {}) do
        local p = row.pattern or row.prefix
        if p and ('MT_MOON_1F'):find(p, 1, not row.pattern) then name = row.palette break end
      end
    end
    return name
  end

  local function fill(def, w, h, blocks, data)
    def.tileset = 'DIAMOND_DIGGING_CAVE'
    def.width, def.height = w / 2, h / 2
    def.blocks = blocks
    def.borderBlock = 0
    def.palette = def.palette or paletteName(data)
    def.outdoor = false
    def.objects = def.objects or {}
    data.tilesets.DIAMOND_DIGGING_CAVE = Cave.tileset()
    if data.audio and data.audio.mapSongs and data.audio.mapSongs.MT_MOON_1F then
      data.audio.mapSongs[def.id] = data.audio.mapSongs.MT_MOON_1F
    end
  end

  -- both maps, built once a session from the Platinum cache.  nil, why
  -- when they cannot be.
  function G.build()
    local data = Game.data
    if built[U.MAP] and built[U.BASE] then return true end
    if A.state ~= 'ready' then
      A.check()
      while A.state == 'building' do A.pump(1) end
    end
    if A.state ~= 'ready' then return nil, A.reason() end
    -- Game Boy people are a cell tall: halls three cells across, not five
    U.narrow = U.narrow or { pad = 2 }
    local okWorld, why = U:world(A)
    if not okWorld then return nil, why end
    local okCave, caveWhy = Cave.learn(data)
    if not okCave then return nil, caveWhy end
    if Cave.image ~= MOUTH then useMouth(data) end
    if not built[U.MAP] then
      local w, h, col = U.map.width, U.map.height, U.collision
      local byte = string.byte
      local blocks = Cave.dress(w, h, function(x, y) return byte(col, y * w + x + 1) == 1 end)
      fill(data.maps[U.MAP], w, h, blocks, data)
      plain, doorAt = {}, nil
      for i, v in ipairs(blocks) do plain[i] = v end
      built[U.MAP] = true
    end
    if not built[U.BASE] then
      local function open(x, y)
        local o = x >= 10 and x <= 21 and y >= 10 and y <= 21
        for _, d in ipairs(BASE_DOOR) do if d[1] == x and d[2] == y then o = true end end
        return o
      end
      fill(data.maps[U.BASE], BASE_W, BASE_W, Cave.dress(BASE_W, BASE_W, open), data)
      built[U.BASE] = true
    end
    MapLoader.invalidate(U.MAP)
    MapLoader.invalidate(U.BASE)
    return true
  end

  local load = MapLoader.load
  MapLoader.load = function(data, mapId, ...)
    if ours(mapId) and not built[mapId] then
      local ok, why = G.build()
      if not ok then
        log('cannot build the Underground: %s', tostring(why))
        G.stranded = why
      end
    end
    return load(data, mapId, ...)
  end

  -- ------------------------------------------------------------- people
  local people = {} -- object id -> { kind = 'vendor' | 'rival', vendor = v }
  local spawned = false
  local function spawnPeople()
    if spawned or not U.vendors then return end
    spawned = true
    for _, v in ipairs(U.vendors) do
      local id = mod.world:spawnNpc(U.MAP, { sprite = 'SPRITE_HIKER', x = v.x, y = v.y, movement = 'STAY', range = 'DOWN' })
      if id then people[id] = { kind = 'vendor', vendor = v } end
    end
    if U.cynthia then
      local id = mod.world:spawnNpc(U.MAP, { sprite = 'SPRITE_BLUE', x = U.cynthia.x, y = U.cynthia.y,
        movement = 'STAY', range = 'DOWN' })
      if id then people[id] = { kind = 'rival' }; G.rivalId = id end
    end
  end
  function G.rivalNpc()
    local o = ow()
    for _, npc in ipairs((o and o.npcs) or {}) do if npc.id == G.rivalId then return npc end end
    return nil
  end

  -- ------------------------------------------------------------- on the maps
  local function arrive()
    local game = Game
    if G.stranded then
      local why = G.stranded
      G.stranded = nil
      local dest = U.s and U:returnLocation(game)
      widgets.say(words('The Underground could not be built: ' .. tostring(why)), function()
        if dest then warp(dest.map, dest.x, dest.y, dest.facing) end
      end)
      return
    end
    U:state(session(game))
    G.door()
    spawnPeople()
    Marks.sync(true)
  end

  mod.content.map_scripts:register(U.MAP, {
    onEnter = function() arrive() end,
    -- the A button facing a wall or the floor: shining walls, Spheres, the
    -- base's door (when it is not one of the objects below)
    onInteract = function()
      if not U.s then return false end
      return UI.interact() and true or false
    end,
  })
  mod.content.map_scripts:register(U.BASE, {
    onEnter = function() arrive() end,
    -- the doorway at the bottom of the room takes you back out
    onStep = function(_, _, _, y)
      if U.s and y >= 22 then
        local x, yy, f = U:exitBase()
        warp(U.MAP, x, yy, f)
        return true
      end
      return false
    end,
  })

  -- the people and our things answer the A button
  mod.hooks:wrap('world.talk', function(next, o, npc)
    local id = npc and npc.id
    local person = id and people[id]
    if person and U.s then
      if o and o.makeNpcFacePlayer then pcall(o.makeNpcFacePlayer, o, npc) end
      if person.kind == 'vendor' then UI.trader(person.vendor) else UI.cynthia() end
      return
    end
    if id and F.kindOf(id) and U.s then
      if not UI.interact() then return next(o, npc) end
      return
    end
    return next(o, npc)
  end)

  -- decorations and boulders fill their whole footprint
  mod.hooks:wrap('movement.collision', function(next, allowed, ctx)
    allowed = next(allowed, ctx)
    if allowed and ctx and ctx.map and ctx.map.id == U.BASE and U.s and U.s.base then
      local x, y = ctx.toX, ctx.toY
      local base = U.s.base
      -- the PC stands on the floor at the back of the room
      if y == 12 and (x == 15 or x == 16) then ctx.reason = 'decoration' return false end
      for _, p in ipairs(base.boulders or {}) do
        if x >= p.x and x < p.x + 2 and y >= p.y and y < p.y + 2 then ctx.reason = 'decoration' return false end
      end
      for _, p in ipairs(base.decorations or {}) do
        local g = U.goods[p.id]
        if g and x >= p.x and y >= p.y and x < p.x + g.width and y < p.y + g.depth then
          ctx.reason = 'decoration'
          return false
        end
      end
    end
    return allowed
  end)

  -- START: the Mining Tools' menu joins the game's own, down here
  mod.hooks:wrap('ui.start_menu.items', function(next, game, items)
    items = next(game, items)
    if ours(currentMap()) and type(items) == 'table' and U.s then
      table.insert(items, 1, { label = 'MINING', onSelect = function() UI.kit() end })
    end
    return items
  end)

  -- ------------------------------------------------------------- the key item
  mod.content.items:register(ITEM, { id = ITEM, name = 'MINING TOOLS', price = 500, keyItem = true, tossable = false })

  local function owns(game)
    local inv = game.save and game.save.inventory
    return inv and (inv[ITEM] or 0) > 0
  end

  -- On the surface: save, and go down where you last stood
  function G.prompt()
    local o = ow()
    if not (o and o.map and o.player) then return end
    if ours(o.map.id) then UI.kit() return end
    local ok, why = G.build()
    if not ok then widgets.say(tostring(why)) return end
    widgets.ask('Are you ready to go down to the Underground?', function()
      local state = U:state(session(Game))
      local old = state.returnLocation
      local p = o.player
      state.returnLocation = { map = o.map.id, x = p.cellX, y = p.cellY, facing = p.facing or 'down' }
      local saved = pcall(Game.writeSave, Game)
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

  mod.hooks:wrap('item.use', function(next, game, battle, id, target, list, ...)
    if id ~= ITEM then return next(game, battle, id, target, list, ...) end
    if battle then return next(game, battle, id, target, list, ...) end
    -- the Bag and the START menu behind it close, as for any field item
    if list then
      pcall(list.close, list)
      if list.closeStartMenu then pcall(list.closeStartMenu) end
    end
    G.prompt()
  end)

  -- every Poke Mart sells the Mining Tools whenever the Bag doesn't hold
  -- them, whatever the reason
  local ShopMenu = require('src.ui.ShopMenu')
  local shopNew = ShopMenu.new
  ShopMenu.new = function(game, stock, ...)
    if type(stock) == 'table' and game and game.save and not owns(game) then
      local copy = {}
      for _, id in ipairs(stock) do if id ~= ITEM then copy[#copy + 1] = id end end
      copy[#copy + 1] = ITEM
      stock = copy
    end
    return shopNew(game, stock, ...)
  end
  -- one at a time: the quantity box for them stops at one
  local QuantityBox = require('src.ui.QuantityBox')
  local qtyNew = QuantityBox.new
  QuantityBox.new = function(game, opts, ...)
    local top = game and game.stack and game.stack:top()
    local item = top and top.items and top.index and top.items[top.index]
    if item and item.value == ITEM and type(opts) == 'table' then opts.max = 1 end
    return qtyNew(game, opts, ...)
  end
  -- and never a second copy
  local bagAdd = Bag.add
  Bag.add = function(save, id, qty, ...)
    if id == ITEM then
      local inv = save and save.inventory
      if inv and (inv[ITEM] or 0) > 0 then return false end
      local ok = bagAdd(save, id, 1, ...)
      if ok then
        save.modData = save.modData or {}
        save.modData[mod.id] = save.modData[mod.id] or {}
        save.modData[mod.id].purchased = true
        -- bought: off the shelf of the Mart that is open
        for _, state in ipairs((Game.stack and Game.stack.states) or {}) do
          local items = type(state) == 'table' and rawget(state, 'items')
          if type(items) == 'table' then
            for i = #items, 1, -1 do
              if type(items[i]) == 'table' and items[i].value == ITEM then
                table.remove(items, i)
                state.index = math.max(1, math.min(state.index or 1, #items))
              end
            end
          end
        end
      end
      return ok
    end
    return bagAdd(save, id, qty, ...)
  end

  -- ------------------------------------------------------------- every step
  local lastSave
  local function newSession(game)
    if game.save == lastSave then return end
    lastSave = game.save
    F.clear()
    Marks.reset()
    people, spawned, G.rivalId = {}, false, nil
    placement, Marks.cursor = nil, nil
    Mining.mine = nil
    U.s = nil
  end

  local OverworldState = require('src.world.OverworldController')

  -- The decorations, the PC and the Spheres keep their own colours.  RED++
  -- already leaves full-colour sprites out of the palette pass; the other
  -- colour modes tint the whole map picture, so on our two maps the painted
  -- parts of those sprites are handed back untinted, and a person drawn over
  -- one of them afterwards is tinted again, as the game would have it.
  local PaletteFX = require('src.render.PaletteFX')
  local SpriteRenderer = require('src.render.SpriteRenderer')
  local drawn, drawing = {}, nil
  local spriteDraw = SpriteRenderer.draw
  SpriteRenderer.draw = function(self, px, py, camX, camY, ...)
    local o = ow()
    if not (o and o.map and ours(o.map.id)) or PaletteFX.honorsTrueColor() then
      return spriteDraw(self, px, py, camX, camY, ...)
    end
    if #drawn > 400 then drawn = {} end
    local mask = self.def and F.mask(self.def.id)
    if mask then
      drawing = mask
    else
      local okXY, x, y = pcall(self.getScreenOrigin, self, px, py, camX, camY)
      if okXY and x then drawn[#drawn + 1] = { x = x, y = y, w = self.frameWidth or 16, h = self.frameHeight or 16 } end
    end
    local ok, err = pcall(spriteDraw, self, px, py, camX, camY, ...)
    drawing = nil
    if not ok then error(err, 0) end
  end
  local markTrueColor = PaletteFX.markTrueColor
  PaletteFX.markTrueColor = function(x, y, w, h, ...)
    if drawing then drawn[#drawn + 1] = { mask = drawing, x = x, y = y, w = w, h = h } end
    return markTrueColor(x, y, w, h, ...)
  end
  local function overlaps(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
  end
  local worldZones = OverworldState.sgbWorldZones
  if worldZones then
    OverworldState.sgbWorldZones = function(self, ...)
      local zones = worldZones(self, ...)
      local list = drawn
      drawn = {}
      if not (zones and zones[1] and zones[1].colors and self.map and ours(self.map.id))
          or PaletteFX.honorsTrueColor() or not list[1] then
        return zones
      end
      local out, mine = {}, {}
      for i = 1, #zones do out[i] = zones[i] end
      for _, d in ipairs(list) do
        if d.mask then
          mine[#mine + 1] = d
          for _, r in ipairs(d.mask) do
            local y0, y1 = math.max(d.y, d.y + r.y), math.min(d.y + d.h, d.y + r.y + r.h)
            if y1 > y0 then out[#out + 1] = { colors = false, x = d.x + r.x, y = y0, w = r.w, h = y1 - y0 } end
          end
        else
          for _, m in ipairs(mine) do
            if overlaps(d, m) then
              out[#out + 1] = { colors = zones[1].colors, x = d.x, y = d.y, w = d.w, h = d.h }
              break
            end
          end
        end
      end
      return out
    end
  end
  local update = OverworldState.update
  OverworldState.update = function(self, dt, ...)
    -- the Platinum cache builds a few milliseconds a frame in the background
    if A.state == 'building' then A.pump() end
    newSession(Game)
    local id = self.map and self.map.id
    -- a save continued down here: the state follows the save
    if ours(id) and not U.s and built[id] and self.player then arrive() end
    if ours(id) and U.s and self.player then
      local p = self.player
      U:sync(id, p.cellX, p.cellY, p.facing)
      Marks.tick(love.timer.getTime())
      G.door()
      Marks.sync(false)
      Gear.pump(Game, Mining)
      UI.radar = math.max(0, (UI.radar or 0) - (dt or 1 / 60))
      -- SELECT: the radar
      local input = Game.input
      if id == U.MAP and input and input:wasPressed('select') and Game.stack:top() == self
          and not p.moving and not self.transitioning then
        UI.scan()
      end
    end
    return update(self, dt, ...)
  end

  -- ------------------------------------------------------------- drawn over the frame
  -- the Game Boy screen's transform inside the window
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
    for i = 1, math.min(2, #lines) do Font.draw(lines[i], 8, (i * 2 - 1) * 8 + 0) end
    love.graphics.pop()
  end

  mod.hooks:wrap('render.hud', function(next, game, vp)
    local r = next(game, vp)
    if not (vp and U.s and ours(currentMap())) then return r end
    if Mining.active() then
      local s, ox, oy = screen(vp)
      if Gear.owning then
        love.graphics.push('all')
        love.graphics.translate(ox, oy)
        love.graphics.scale(s, s)
        Mining.drawText(true)
        love.graphics.pop()
      else
        love.graphics.push('all')
        love.graphics.translate(vp.gameX, vp.gameY)
        Mining.draw(vp.gameWidth, vp.gameHeight, s, ox - vp.gameX, oy - vp.gameY)
        love.graphics.pop()
      end
      return r
    end
    local top = Game.stack:top()
    local fieldUp = top == ow()
    if currentMap() == U.MAP and fieldUp and option('minimap', true) ~= false then
      local s = screen(vp)
      local size = 48 * s
      Hud.radar(vp.gameX + vp.gameWidth - size - 4 * s, vp.gameY + 4 * s, size, size, UI.radar, false)
    end
    if placement then
      help(vp, placementNote and words(placementNote) or 'Arrows: move\nA: place  B: stop')
    end
    return r
  end)

  -- mouse and touch: the mining board
  mod.hooks:wrap('input.pointer', function(next, game, ev)
    if not (Mining.active() and not Gear.owning) then return next(game, ev) end
    if ev.phase ~= 'pressed' then return true end
    local lx, ly, inside = Viewport.toLocal(ev.x, ev.y)
    if not inside then return true end
    local bx, by = Mining.toBoard(lx, ly)
    if bx then Mining.tap(bx, by) end
    return true
  end)

  mod.exports = { assets = A, mining = Mining, ui = UI, g1 = G, underground = U, gear = Gear }
  return G
end
