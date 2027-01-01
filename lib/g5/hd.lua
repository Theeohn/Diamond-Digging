-- A sharper Underground in Black and White, for lib/g4/hd.lua's large textures:
-- the picture at twice the window's own resolution and the field's program with
-- whole colors.  Only on our two maps, and the people keep their 32 levels.
return function(patch, state, HD)
  local g = love.graphics
  local FieldLayer = require('src.core.ds.FieldLayer')
  local GameViewport = require('src.render.GameViewport')
  local Scene = require('src.core.game5.field.Scene')

  local function on() return state.here() and state.detail() > 0 end
  local function sharper(options) return setmetatable({ highResModels = true }, { __index = options }) end

  patch(FieldLayer, 'detail', function(original, w, h, pixels, sharp)
    return original(w, h, on() and pixels * 2 or pixels, sharp)
  end)
  patch(FieldLayer, 'draw', function(original, game, zoom, options, ...)
    return original(game, zoom, on() and sharper(options) or options, ...)
  end)

  -- ------------------------------------------------------------ whole colors
  local swaps = {
    { 'sum = min(floor(sum+0.001), 31.0);', 'sum = min(sum, 31.0);' },
    { 'vec3 t = floor(c.rgb*31.0+0.5);', [[vec3 t = c.rgb*31.0;
      if (!actor) {
        t = clamp((2.0*t+min(t,1.0)+1.0)*(shine+1.0)/64.0-0.5, 0.0, 31.0);
        c.rgb = (4.0*t+t/16.0)/255.0;
      } else {
      t = floor(t+0.5);]] },
    { 'c.rgb = (4.0*t+floor(t/16.0))/255.0;', 'c.rgb = (4.0*t+floor(t/16.0))/255.0; }' },
  }
  local function whole(code)
    for _, s in ipairs(swaps) do
      local a, b = code:find(s[1], 1, true)
      if not a then return nil end
      code = code:sub(1, a - 1) .. s[2] .. code:sub(b + 1)
    end
    return code
  end
  -- The scene makes its program when the field is first drawn.  Ours is made
  -- beside it from the same words.
  local programs = setmetatable({}, { __mode = 'k' })
  patch(Scene, 'new', function(original, ...)
    local make, made = g.newShader, nil
    g.newShader = function(code, ...)
      local code2 = type(code) == 'string' and not made and whole(code)
      if code2 then
        local ok, program = pcall(make, code2, ...)
        if ok then made = program else state.warn('whole colors', program) end
      end
      return make(code, ...)
    end
    local out = { pcall(original, ...) }
    g.newShader = make
    if not out[1] then error(out[2], 0) end
    if made then programs[out[2]] = { plain = out[2].shader, ours = made } end
    return out[2]
  end)

  -- ------------------------------------------------------------ resolution
  -- The game's own picture is put aside while ours is the larger one.
  local own, stash
  local function finest()
    local w = GameViewport.dimensions()
    local pw = GameViewport.pixelDimensions()
    local dpi = math.max(1, (HD.scale or 2) * (w > 0 and pw / w or 1)) * 2
    return math.max(2, math.min(dpi, g.getSystemLimits().texturesize / 512, math.sqrt(HD.PIXELS / (512 * 384))))
  end
  local function drop(set)
    for _, key in ipairs({ 'canvas', 'depth' }) do if set and set[key] then set[key]:release() end end
  end
  local function restore(game)
    if not own then return end
    if game.canvas == own.canvas then
      if game.bottom then game.bottom:release() end
      game.canvas, game.depth, game.bottom, game.modelDpi = stash.canvas, stash.depth, stash.bottom, stash.dpi
      drop(own)
    else -- the game made itself a new one, and threw ours away
      drop(stash)
      if stash.bottom then stash.bottom:release() end
    end
    own, stash = nil, nil
  end
  local function enlargeScreens(game)
    local dpi = finest()
    if own and game.canvas == own.canvas and math.abs(own.dpi - dpi) < 0.02 then return end
    restore(game)
    if (game.modelDpi or 1) >= dpi then return end
    local made = { dpi = dpi, canvas = g.newCanvas(512, 384, { dpiscale = dpi }) }
    made.canvas:setFilter('linear', 'linear')
    made.depth = g.newCanvas(512, 384, { format = 'depth24stencil8', readable = false, dpiscale = dpi })
    stash = { canvas = game.canvas, depth = game.depth, bottom = game.bottom, dpi = game.modelDpi }
    own = made
    game.canvas, game.depth, game.bottom, game.modelDpi = made.canvas, made.depth, nil, dpi
  end

  function HD.draw(original, game)
    local ours = on() and game.canvas ~= nil
    local ok, err = pcall(ours and enlargeScreens or restore, game)
    if not ok then state.warn('resolution', err) end
    local scene = game.field and game.field.scene
    local set = scene and programs[scene]
    if set then scene.shader = ours and set.ours or set.plain end
    ok, err = pcall(original, game)
    if set then scene.shader = set.plain end
    if not ok then error(err, 0) end
  end

  local forget = HD.release
  function HD.release()
    local game = state.game()
    if game then pcall(restore, game) end
    for _, set in pairs(programs) do pcall(set.ours.release, set.ours) end
    programs = setmetatable({}, { __mode = 'k' })
    forget()
  end
  return HD
end
