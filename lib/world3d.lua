-- The Underground's 3D tunnels, drawn as the game's own world.
--
-- A render pipeline (the engine's render_pipelines registry) that claims
-- the field only on the Underground and the Secret Base.  The engine still
-- runs the field: camera, zoom, movement and every character (the player,
-- follower Pokemon, traders, Cynthia, other mods' actors).  This pipeline
-- draws Platinum's models at full window resolution, then has the engine
-- draw its characters into the same picture with the depth buffer on, so a
-- wall in front of a character hides it.
--
-- Projection: the ground plane maps 1:1 onto the field's pixels, so the
-- characters stand exactly on their cells at any zoom.  Height rises up the
-- screen by HEIGHT (an oblique view), and the depth buffer sorts walls.
--
-- Depth of a character: the engine asks Tilt.groundPoint for each actor's
-- foot just before it draws it.  The pipeline answers with the unchanged
-- point and, in the same breath, sets a transform that gives every vertex
-- the depth of a standing board at that foot, so the sprite is depth-tested
-- against the walls (and writes none, the engine's own draw order sorts
-- characters among themselves).  BIAS pulls a character towards the viewer,
-- so a wall right beside it can't swallow the character standing in the
-- open cell; only a wall clearly in front of it hides it.
return function(U, A, mod)
  local W3 = { HEIGHT = 0.5, BIAS = 6 }
  local g = love.graphics
  local Map = require('src.core.game3.map')
  local shader, canvas, depth
  local START = love.timer and love.timer.getTime() or 0

  local VERT = [[
    uniform vec3 offset;
    uniform vec2 camera;
    uniform vec2 scale;
    uniform float height;
    uniform float range;
    vec4 position(mat4 transform_projection, vec4 vertex_position) {
      vec3 p = vertex_position.xyz + offset;
      vec2 screen = vec2((p.x - camera.x) * scale.x, (p.z - camera.y - p.y * height) * scale.y);
      vec4 result = transform_projection * vec4(screen, 0.0, 1.0);
      // nearer = further south and higher; 'less' keeps the nearest
      result.z = clamp(-((p.z - camera.y) + p.y * 0.9) / range, -0.999, 0.999);
      return result;
    }
  ]]

  -- the matrix that gives a sprite drawn at flat field coordinates, with its
  -- foot at local y `lf`, the depth of a board standing there.  LÖVE's 2D
  -- projection maps z to clip depth as -z / 10, so z = 10 * depth term / range.
  local function actorTransform(ctx, lf)
    local sx, sy = ctx.width / ctx.vw, ctx.height / ctx.vh
    local range = ctx.vh + 4096
    local k = 0.9 / W3.HEIGHT
    local a = -10 * k / range
    local b = 10 * (lf + W3.BIAS + lf * k) / range
    return love.math.newTransform():setMatrix('row',
      sx, 0, 0, 0,
      0, sy, 0, 0,
      0, a, 0, b,
      0, 0, 0, 1)
  end
  W3.actorTransform = actorTransform

  local function ours()
    return Map.current == U.MAP or Map.current == U.BASE
  end

  function W3.available()
    return ours() and A.state == 'ready' and U.collision ~= nil
  end

  local function targets(w, h)
    if canvas and canvas:getWidth() == w and canvas:getHeight() == h then return end
    if canvas then canvas:release(); depth:release() end
    canvas = g.newCanvas(w, h, { dpiscale = 1 })
    depth = g.newCanvas(w, h, { format = 'depth24', readable = false, dpiscale = 1 })
  end

  local function model(path, x, z)
    local parts = A.model(path)
    if not parts then return end
    shader:send('offset', { x, 0, z })
    for _, p in ipairs(parts) do g.draw(p.mesh) end
  end

  local function landPath(id) return ('map/land_%d.mesh'):format(id) end
  local function goodPath(id) return ('goods/prop_%d.mesh'):format(A.index.goods[id] or 0) end

  -- a screen point for a world position (pixels) and height
  local function project(ctx, x, z, h)
    local sx, sy = ctx.width / ctx.vw, ctx.height / ctx.vh
    return (x - ctx.cam.x) * sx, (z - ctx.cam.y - (h or 0) * W3.HEIGHT) * sy, sx
  end
  W3.project = project

  local function sparkle(x, y, size, t)
    local a = 0.55 + 0.45 * math.sin(t)
    local s = size * (0.7 + 0.3 * math.sin(t * 1.7))
    g.setColor(1, 0.95, 0.6, a)
    g.polygon('fill', x, y - s, x + s * 0.22, y - s * 0.22, x + s, y, x + s * 0.22, y + s * 0.22,
      x, y + s, x - s * 0.22, y + s * 0.22, x - s, y, x - s * 0.22, y - s * 0.22)
    g.setColor(1, 1, 1, a)
    g.circle('fill', x, y, s * 0.18)
  end

  local function drawUnderground(ctx)
    local cam, vw, vh = ctx.cam, ctx.vw, ctx.vh
    local cw, ch = U.map.chunksWide, U.map.chunksHigh
    local x0 = math.max(0, math.floor((cam.x - 64) / 512))
    local x1 = math.min(cw - 1, math.floor((cam.x + vw + 64) / 512))
    local y0 = math.max(0, math.floor((cam.y - 64) / 512))
    local y1 = math.min(ch - 1, math.floor((cam.y + vh + 128) / 512))
    for cy = y0, y1 do
      for cx = x0, x1 do
        model(landPath(U.map.land[cy * cw + cx + 1]), cx * 512 + 256, cy * 512 + 256)
      end
    end
  end

  local function drawBase(ctx, placement)
    model(landPath(U.map.base), 256, 256)
    local base = U.s.base
    model(goodPath(1), 15 * 16 + 16, 12 * 16 + 8)
    for _, p in ipairs(base and base.boulders or {}) do model(goodPath(6), p.x * 16 + 16, p.y * 16 + 16) end
    for _, p in ipairs(base and base.decorations or {}) do
      local good = U.goods[p.id]
      model(goodPath(p.id), p.x * 16 + good.width * 8, p.y * 16 + good.depth * 8)
    end
    if placement then
      local good = U.goods[placement.id]
      g.setColor(1, 1, 1, 0.6)
      model(goodPath(placement.id), placement.x * 16 + good.width * 8, placement.y * 16 + good.depth * 8)
      g.setColor(1, 1, 1, 1)
    end
    -- a hint of the way out, below the room
    local x, y, k = project(ctx, 15 * 16, 22 * 16 + 8, 0)
    g.setShader()
    g.setDepthMode('always', false)
    g.setColor(0, 0, 0, 0.35)
    g.rectangle('fill', x, y, 32 * k, 8 * k)
    g.setShader(shader)
    g.setDepthMode('less', true)
  end

  -- marks laid over the tunnels: shining walls, buried Spheres, your base
  local function drawMarks(ctx)
    local s = U.s
    local t = (love.timer and love.timer.getTime() or 0) - START
    local vx0, vy0 = ctx.cam.x - 32, ctx.cam.y - 32
    local vx1, vy1 = ctx.cam.x + ctx.vw + 32, ctx.cam.y + ctx.vh + 64
    local function inView(x, y) local px, py = x * 16, y * 16; return px >= vx0 and px <= vx1 and py >= vy0 and py <= vy1 end
    for _, p in pairs(s.spots) do
      if inView(p.x, p.y) then
        local x, y, k = project(ctx, p.x * 16 + 8, p.y * 16 + 14, 14)
        sparkle(x, y, 5 * k, t * 5 + p.x + p.y * 3)
      end
    end
    for _, p in pairs(s.buried) do
      if inView(p.x, p.y) then
        local x, y, k = project(ctx, p.x * 16 + 8, p.y * 16 + 10, 0)
        g.setColor(0.35, 0.8, 1, 0.55 + 0.25 * math.sin(t * 3))
        g.ellipse('line', x, y, 5 * k, 2.5 * k)
      end
    end
    if s.base and inView(s.base.x, s.base.y) then
      local x, y, k = project(ctx, s.base.x * 16 + 8, s.base.y * 16 + 16, 0)
      g.setColor(0.05, 0.03, 0.02, 0.92)
      g.rectangle('fill', x - 6 * k, y - 22 * k, 12 * k, 22 * k, 5 * k, 5 * k)
      g.setColor(0.95, 0.78, 0.35, 0.9)
      g.setLineWidth(math.max(1, k))
      g.rectangle('line', x - 7 * k, y - 23 * k, 14 * k, 24 * k, 5 * k, 5 * k)
      g.setLineWidth(1)
    end
    g.setColor(1, 1, 1, 1)
  end

  -- The engine's actors, drawn by the field itself (actorsOnly) into our
  -- canvas.  If anything in that fails, the frame goes on and the next
  -- ones draw the characters flat, over the walls, as 0.4.1 did.
  local depthActors = true
  function W3.drawActors(ctx, w, h)
    local okF, FieldView = pcall(require, 'src.core.game3.field_view')
    local okT, Tilt = pcall(require, 'src.render.Tilt')
    local okP, PaletteFX = pcall(require, 'src.render.PaletteFX')
    if not (okF and okT and (ctx.game or ctx.drawActorsFn)) then return end
    g.push('all')
    g.setCanvas({ canvas, depthstencil = depth })
    g.origin()
    g.setShader()
    g.setColor(1, 1, 1, 1)
    g.setBlendMode('alpha')
    g.setDepthMode('always', false)
    local flat = love.math.newTransform():setMatrix('row',
      w / ctx.vw, 0, 0, 0, 0, h / ctx.vh, 0, 0, 0, 0, 0, 9.9, 0, 0, 0, 1)
    g.replaceTransform(flat)
    local original = Tilt.groundPoint
    if depthActors then
      g.setDepthMode('less', false)
      Tilt.groundPoint = function(fx, fy)
        g.replaceTransform(actorTransform(ctx, fy))
        return fx, fy, 1
      end
    else
      g.replaceTransform(love.math.newTransform(0, 0, 0, w / ctx.vw, h / ctx.vh))
    end
    if okP and PaletteFX.setPass then PaletteFX.setPass(nil) end
    local ok, err
    if ctx.drawActorsFn then -- the render test stands in for the field
      ok, err = pcall(ctx.drawActorsFn, Tilt.groundPoint)
    else
      ok, err = pcall(FieldView.draw, ctx.game, ctx.vw, ctx.vh, { actorsOnly = true, billboard = true })
    end
    Tilt.groundPoint = original
    if okP and PaletteFX.setPass then PaletteFX.setPass('world') end
    g.pop()
    if not ok then
      if depthActors then
        depthActors = false
        mod.log:warn('depth-sorted characters failed (%s); drawing them flat', tostring(err))
      end
    end
  end

  -- the pipeline's drawWorld: our canvas for the frame, or nil
  function W3.drawWorld(ctx)
    if not W3.available() or not ctx.cam or not ctx.vw then return nil end
    local w, h = math.floor(ctx.width), math.floor(ctx.height)
    if w < 1 or h < 1 then return nil end
    targets(w, h)
    if not shader then shader = g.newShader(VERT) end
    g.push('all')
    g.setCanvas({ canvas, depthstencil = depth })
    g.origin()
    g.clear(0.03, 0.025, 0.035, 1, true, 1)
    g.setDepthMode('less', true)
    g.setMeshCullMode('none')
    g.setShader(shader)
    shader:send('camera', { ctx.cam.x, ctx.cam.y })
    shader:send('scale', { w / ctx.vw, h / ctx.vh })
    shader:send('height', W3.HEIGHT)
    shader:send('range', ctx.vh + 4096)
    g.setColor(1, 1, 1, 1)
    if Map.current == U.BASE then drawBase(ctx, W3.placement) else drawUnderground(ctx) end
    g.setShader()
    g.setDepthMode('always', false)
    g.setCanvas(canvas)
    if Map.current == U.MAP then drawMarks(ctx) end
    -- the engine's characters, depth-tested against the walls
    if ctx.actorMode == 'mod' then W3.drawActors(ctx, w, h) end
    -- then its world-layer effects and wipes
    local world = ctx.worldCanvas
    if world then
      g.setBlendMode('alpha', 'premultiplied')
      g.draw(world, 0, 0, 0, w / world:getWidth(), h / world:getHeight())
      g.setBlendMode('alpha')
    end
    g.pop()
    return canvas
  end

  -- the engine's record: claims only our two maps, leaves Tilt alone, and
  -- stays OFF until the player is down here (lib/main switches it)
  W3.ID = 'underground'
  function W3.register()
    mod.content.render_pipelines:register(W3.ID, {
      label = 'UNDERGROUND', gen3 = true, keepTilt = true, defaultLevel = 0, priority = 50,
      actors = 'mod',
      available = W3.available,
      drawWorld = W3.drawWorld,
      invalidate = function()
        if canvas then canvas:release(); depth:release(); canvas, depth = nil, nil end
      end,
    })
  end

  -- On while the player is on our maps; other world pipelines get their
  -- level back afterwards.
  local saved
  function W3.engage(on)
    local ok, Pipelines = pcall(require, 'src.render.Pipelines')
    if not ok then return end
    local id
    for _, e in ipairs(Pipelines.list()) do
      if e.def.drawWorld == W3.drawWorld then id = e.id end
    end
    if not id then return end
    if on and Pipelines.level(id) < 1 then
      saved = {}
      for _, e in ipairs(Pipelines.list()) do
        if e.id ~= id then saved[e.id] = Pipelines.level(e.id) end
      end
      Pipelines.setLevel(id, 1)
    elseif not on and Pipelines.level(id) > 0 then
      Pipelines.setLevel(id, 0)
      for other, level in pairs(saved or {}) do
        if level > 0 then Pipelines.setLevel(other, level) end
      end
      saved = nil
    end
  end

  return W3
end
