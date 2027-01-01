-- A sharper Underground in the DS games: the tunnels, the Secret Base and its
-- decorations.  Only on our two maps, and never the characters:
-- the player, the Pokemon behind, the Hikers and Cynthia keep every pixel.
--
--   1. The field is drawn at the window's own resolution, and twice that
--      brought back down, which smooths the edges of every model.
--   2. With SMOOTH each texture of the cave is enlarged once, on the graphics
--      chip, by a filter that follows its edges (the xBR family of pixel-art
--      filters, written for this mod), then drawn with mipmaps.  With SHARP
--      the textures keep their pixels.
--   3. The engine's field shader cuts each color to the DS's 32 levels.  On an
--      enlarged texture that shows as bands, so here it keeps them whole.
--
-- It hooks the engine through `patch` (see lib/g4/main.lua), so all of it goes
-- away with the session.  Black and White use 2 from here and have their own 1
-- and 3 (lib/g5/hd.lua), as their engine draws the field another way.
return function(patch, state)
  local g = love.graphics
  local HD = {}
  local FACTOR, LARGEST = 8, 1024
  local PIXELS = 12e6 -- the largest picture worth drawing

  -- ------------------------------------------------------------ the filter
  local source = [[
    uniform highp vec2 size;     // the picture, in its own pixels
    uniform bool clear;          // keep soft alpha (glass, shadows)

    const vec3 weight = vec3(0.299, 0.587, 0.114);

    vec4 at(Image tex, vec2 p) { // color times alpha, so clear pixels have none
      vec4 c = Texel(tex, (p + 0.5) / size);
      return vec4(c.rgb * c.a, c.a);
    }
    float far(vec4 a, vec4 b) {
      vec4 d = a - b;
      float y = dot(d.rgb, weight);
      return abs(y) * 1.5 + 0.35 * (abs(d.r - y) + abs(d.b - y)) + abs(d.a) * 1.5;
    }

    // One corner of a pixel.  x and y point at it; q is the place in the pixel
    // as seen from there, 0 to 1.  Returns the color with the neighbor's share.
    vec4 corner(Image tex, vec2 p, vec2 x, vec2 y, vec2 q, vec4 E, vec4 now, float soft) {
      vec4 F = at(tex, p + x), H = at(tex, p + y), I = at(tex, p + x + y);
      vec4 B = at(tex, p - y), D = at(tex, p - x);
      vec4 C = at(tex, p + x - y), G = at(tex, p - x + y);
      vec4 F4 = at(tex, p + 2.0 * x), H5 = at(tex, p + 2.0 * y);
      vec4 I4 = at(tex, p + 2.0 * x + y), I5 = at(tex, p + x + 2.0 * y);
      float along = far(E, C) + far(E, G) + far(I, F4) + far(I, H5) + 4.0 * far(H, F);
      float across = far(H, D) + far(H, I5) + far(F, I4) + far(F, B) + 4.0 * far(E, I);
      if (along >= across || (far(E, F) < 0.004 && far(E, H) < 0.004)) return now;
      vec4 paint = far(E, F) <= far(E, H) ? F : H;
      float fg = far(F, G), hc = far(H, C);
      float cover = smoothstep(-soft, soft, q.x + q.y - 1.5);               // a diagonal
      if (2.0 * fg <= hc && far(E, G) > 0.004 && far(D, G) > 0.004)
        cover = max(cover, smoothstep(-soft, soft, q.y + 0.5 * q.x - 1.0)); // a flat slope
      if (fg >= 2.0 * hc && far(E, C) > 0.004 && far(B, C) > 0.004)
        cover = max(cover, smoothstep(-soft, soft, q.x + 0.5 * q.y - 1.0)); // a steep one
      return mix(now, paint, cover);
    }

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
      highp vec2 where = uv * size;
      vec2 p = floor(where), q = where - p;
      vec4 E = at(tex, p);
      vec4 c = E;
      vec2 r = vec2(1.0, 0.0), d = vec2(0.0, 1.0);
      const float soft = 0.12;
      c = corner(tex, p,  r,  d, q, E, c, soft);
      c = corner(tex, p, -r,  d, vec2(1.0 - q.x, q.y), E, c, soft);
      c = corner(tex, p,  r, -d, vec2(q.x, 1.0 - q.y), E, c, soft);
      c = corner(tex, p, -r, -d, vec2(1.0) - q, E, c, soft);
      if (c.a <= 0.001) return vec4(0.0);
      float a = clear ? c.a : smoothstep(0.35, 0.65, c.a);
      return vec4(c.rgb / c.a, a);
    }
  ]]
  local filter
  local done = {} -- picture -> its large copy, or false

  local function enlarge(image, soft)
    if done[image] ~= nil then return done[image] or image end
    done[image] = false
    local ok, large = pcall(function()
      filter = filter or g.newShader(source)
      local w, h = image:getDimensions()
      local k = FACTOR
      while k > 1 and math.max(w, h) * k > math.min(LARGEST, g.getSystemLimits().texturesize) do k = k / 2 end
      if k <= 1 then return false end
      local canvas = g.newCanvas(w * k, h * k, { format = 'rgba8', mipmaps = 'manual', dpiscale = 1 })
      g.push('all')
      g.reset()
      g.setCanvas(canvas)
      g.clear(0, 0, 0, 0)
      g.setShader(filter)
      filter:send('size', { w, h })
      filter:send('clear', soft == true)
      g.setBlendMode('replace', 'premultiplied')
      g.draw(image, 0, 0, 0, k, k)
      g.pop()
      canvas:generateMipmaps()
      canvas:setFilter('linear', 'linear', 16)
      canvas:setMipmapFilter('linear', 0.5)
      canvas:setWrap(image:getWrap())
      return canvas
    end)
    if ok and large then
      done[image] = large
      return large
    end
    if not ok then state.warn('smooth textures', large) end
    return image
  end

  -- The parts of one of the engine's models get large textures, or theirs back
  function HD.dress(parts)
    local smooth = state.detail() == 2
    if parts.diamondSmooth == smooth or (not smooth and parts.diamondSmooth == nil) then return parts end
    parts.diamondSmooth = smooth
    for _, part in ipairs(parts) do
      part.image = part.image or part.mesh:getTexture()
      if part.image then
        part.mesh:setTexture(smooth and enlarge(part.image, (part.blended or part.mixed) and true or false) or part.image)
      end
    end
    return parts
  end

  local function forget()
    for _, large in pairs(done) do if large then large:release() end end
    done = {}
    if filter then filter:release(); filter = nil end
  end
  if state.unova then
    HD.release, HD.PIXELS = forget, PIXELS
    return HD
  end

  -- ------------------------------------------------------------ resolution
  -- state.detail(): 0 as the game is set, 1 sharp, 2 smooth
  local function on() return state.here() and state.detail() > 0 end
  local function sharper(options) return setmetatable({ highResModels = true }, { __index = options }) end

  local Preferences = require('src.core.game4.Preferences')
  local FieldLayer = require('src.core.ds.FieldLayer')
  local Shading = require('src.core.game4.field.Shading')

  patch(Preferences, 'modelDpi', function(original, ...)
    local dpi = original(...)
    if not dpi or not on() then return dpi end
    return math.max(dpi, math.min(dpi * 2, g.getSystemLimits().texturesize / 512, math.sqrt(PIXELS / (512 * 384))))
  end)
  patch(FieldLayer, 'detail', function(original, w, h, pixels, sharp)
    return original(w, h, on() and pixels * 2 or pixels, sharp)
  end)
  patch(FieldLayer, 'draw', function(original, game, zoom, options, ...)
    return original(game, zoom, on() and sharper(options) or options, ...)
  end)

  -- ------------------------------------------------------------ whole colors
  local swaps = {
    { 'highp vec3 texel = floor(pixel.rgb * 31.0 + 0.5);', 'highp vec3 texel = pixel.rgb * 31.0;' },
    { 'highp vec3 tint = floor((illumination - 1.0) * color.rgb * 2.0 + 1.875) + 1.0;',
      'highp vec3 tint = (illumination - 1.0) * color.rgb * 2.0 + 2.375;' },
    { 'pixel.rgb = max(vec3(0.0),floor(((texel+1.0)*tint-0.5)/64.0)) * (8.0 / 255.0);',
      'pixel.rgb = clamp((texel+1.0)*min(tint, vec3(64.0))/64.0 - 0.5, 0.0, 31.0) * (8.0 / 255.0);' },
    { 'pixel.a = (floor(pixel.a * 31.0 + 0.5) + 1.0) / 32.0;', 'pixel.a = min(pixel.a * 1.004, 1.0);' },
    { 'if (quantize) result.rgb = floor(', 'if (quantize && mist) result.rgb = floor(' },
  }
  local function whole(code)
    for _, s in ipairs(swaps) do
      local a, b = code:find(s[1], 1, true)
      if a then code = code:sub(1, a - 1) .. s[2] .. code:sub(b + 1) end
    end
    return code
  end
  local making = false
  patch(Shading, 'new', function(original, graphics, ...)
    if not making then return original(graphics, ...) end
    return original(setmetatable({ newShader = function(code, ...)
      local ok, shader = pcall(graphics.newShader, whole(code), ...)
      if ok then return shader end
      state.warn('whole colors', shader)
      return graphics.newShader(code, ...)
    end }, { __index = graphics }), ...)
  end)

  -- The field's programs and targets exist once for the game and once for us.
  local keys = { 'shader', 'edges', 'targets', 'foggy', 'layer', 'depth', 'modelDpi', 'spanX', 'spanY' }
  local kept = setmetatable({}, { __mode = 'k' })
  local function swap(scene, ours)
    if (scene.diamondHD or false) == ours then return end
    local other, mine = kept[scene] or {}, {}
    for _, key in ipairs(keys) do mine[key], scene[key] = scene[key], other[key] end
    kept[scene] = mine
    scene.diamondHD = ours
  end

  -- Before the game draws a frame: the right programs at the right size
  local raised = false
  local function before(game)
    local scene = game.scene
    if not (scene and game.canvas) then return end
    local ours = on()
    swap(scene, ours)
    if not (ours or raised) then return end
    raised = ours
    Preferences.configureScreens(game, ours and sharper(game.options) or game.options)
    scene:prepareScreen(game)
  end
  function HD.draw(original, game)
    making = on()
    local ok, err = pcall(before, game)
    if not ok then state.warn('resolution', err) end
    ok, err = pcall(original, game)
    making = false
    if not ok then error(err, 0) end
  end

  function HD.release()
    for scene in pairs(kept) do
      if scene.diamondHD then swap(scene, false) end
      if kept[scene].shader then pcall(Shading.release, kept[scene]) end
    end
    kept = setmetatable({}, { __mode = 'k' })
    forget()
  end

  return HD
end
