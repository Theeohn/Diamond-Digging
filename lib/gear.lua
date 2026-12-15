-- Kanto Gear (AverageConsumer/kanto-gear), if it is installed: never needed.
--
-- When Gear runs on a second display (its SEPARATE SCREENS mode: a
-- dual-screen handheld's other screen, or Gear's own desktop window), the
-- mining board moves there and is played by touch, as on the DS; the game
-- window keeps the text box.  In Gear's combined, fullscreen or phone modes
-- nothing changes.
--
-- This uses Gear's documented third-party store module interface
-- (DEVELOPMENT.md, "Third-party store modules"): while our surface is up,
-- `shown()` says so and Gear stands down from the display; frames go out
-- through the engine's SecondScreen bridge, touches come back through it.
-- The Store tile opens an Underground radar on the Gear screen.
return function(mod, opts)
  local Gm = { owning = false, page = nil }
  local SecondScreen
  local registered = false
  local lastPush, pushed = 0, false

  local function bridge()
    if SecondScreen == nil then
      local ok, S = pcall(require, 'src.render.SecondScreen')
      SecondScreen = ok and S or false
    end
    return SecondScreen or nil
  end

  -- Gear's display mode, as Gear itself resolves it (core/theme.lua)
  local function gearMode(game)
    local loader = game and game.mods
    local o = loader and loader.modOptions and loader.modOptions.kanto_gear
    if not o then return nil end
    local mode = o.display_mode
    if mode == nil then
      local legacy = o.window_layout
      mode = legacy == 'off' and 'separate' or 'combined'
    end
    return mode
  end

  function Gm.present()
    return mod.find and mod.find('kanto_gear') ~= nil
  end

  -- Should the board go to the second display right now?
  function Gm.secondScreen(game)
    if Gm.broken or not Gm.present() or not opts.enabled() then return false end
    if gearMode(game) ~= 'separate' then return false end
    local S = bridge()
    if not (S and S.available) then return false end
    local ok, avail = pcall(S.available)
    return ok and avail == true
  end

  -- ---------------------------------------------------------- the module
  local ICON = {
    pal = { a = '8a5a2b', b = 'c9c9d6', c = 'f2e27a' },
    rows = {
      '........................',
      '........................',
      '.....oooooooo...........',
      '....obbbbbbbbo..........',
      '...obbbbbbbbbbo.........',
      '..obboooooooobbo........',
      '..obo.......oobo........',
      '..oo.......oaoo.........',
      '..........oaao..........',
      '.........oaao...........',
      '........oaao............',
      '.......oaao.............',
      '......oaao......o.......',
      '.....oaao......oco......',
      '....oaao......occco.....',
      '...oaao........oco......',
      '..oaao..........o.......',
      '..oao.....o.............',
      '...o.....oco............',
      '..........o.............',
      '........................',
      '........................',
      '........................',
      '........................',
    },
  }

  function Gm.register()
    if registered then return true end
    local gear = mod.find and mod.find('kanto_gear')
    local modules = gear and gear.exports and gear.exports.modules
    if not (modules and modules.api == 1 and modules.register) then return false end
    local ok, why = modules.register({
      id = 'diamond_digging',
      label = 'DIAMOND DIGGING',
      category = 'TOOLS',
      description = { 'THE SINNOH UNDERGROUND.', 'MINE ON THIS SCREEN AND', 'SEE THE UNDERGROUND RADAR.' },
      icon = ICON,
      accent = 'amber',
      available = function(ctx) return ctx.generation == 1 or ctx.generation == 2 or ctx.generation == 3 end,
      shown = function() return Gm.owning end,
      open = function()
        if not opts.underground() then return false end
        Gm.page = 'radar'
        Gm.owning, pushed = true, false
        return true
      end,
    })
    registered = ok == true
    if not registered and mod.log then mod.log:warn('Kanto Gear refused the Diamond Digging app: %s', tostring(why)) end
    return registered
  end

  -- ---------------------------------------------------------- frames
  local radarCanvas
  local function radarFrame()
    local g = love.graphics
    local w, h = 512, 384
    if not radarCanvas then radarCanvas = g.newCanvas(w, h, { dpiscale = 1 }) end
    g.push('all')
    g.setCanvas(radarCanvas)
    g.origin()
    g.clear(0.02, 0.03, 0.04, 1)
    if opts.drawRadar then opts.drawRadar(0, 0, w, h) end
    g.setCanvas()
    g.pop()
    return radarCanvas:newImageData(), w, h
  end

  -- Every frame: own the display while mining there or showing the radar,
  -- push a frame when something changed, and hand back taps.
  local function pump(game, mining)
    local S = bridge()
    local now = love.timer.getTime()
    local wantMining = mining.active() and Gm.secondScreen(game)
    if Gm.page == 'radar' and not opts.underground() then Gm.page = nil end
    local want = wantMining or Gm.page ~= nil
    if want ~= Gm.owning then Gm.owning, pushed = want, false end
    if not (Gm.owning and S) then return end
    -- touches, in pushed-frame pixels
    for _ = 1, 64 do
      local okE, ev = pcall(S.pollTouch)
      if not okE or not ev then break end
      local action, x, y = ev:match('^(%a+),([%-%d%.]+),([%-%d%.]+)')
      x, y = tonumber(x), tonumber(y)
      if (action == 'down' or action == 'tap') and x then
        if wantMining then
          mining.tap(x / 2, y / 2)
        elseif Gm.page == 'radar' then
          Gm.page = nil
        end
      end
    end
    local busy = wantMining and (mining.dirty or (mining.swing and mining.time - mining.swing.start < 0.35))
    if Gm.page == 'radar' then busy = now - lastPush > 0.25 end
    if not pushed or (busy and now - lastPush > 1 / 30) then
      local data, w, h
      if wantMining then data, w, h = mining.renderBoard(2)
      elseif Gm.page == 'radar' then data, w, h = radarFrame() end
      if data then
        local pref
        if S.scalingAvailable and S.scalingAvailable() then
          pref = 'secondary:fit' .. ((S.filteringAvailable and S.filteringAvailable()) and ':auto' or '')
        end
        pcall(S.push, data, w, h, 0x000000, pref)
        data:release()
        pushed, lastPush = true, now
      end
    end
  end

  -- A failure on the second display never takes the game down: it is logged,
  -- the board comes back to the game screen, and the second display is left
  -- alone until the game restarts.
  function Gm.pump(game, mining)
    local ok, err = pcall(pump, game, mining)
    if ok then return end
    Gm.broken, Gm.owning, Gm.page = true, false, nil
    if mod.log then mod.log:warn('Kanto Gear screen stopped: %s', tostring(err)) end
  end

  return Gm
end
