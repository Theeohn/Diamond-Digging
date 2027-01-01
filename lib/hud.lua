-- Drawn over the finished frame (the render.hud hook): the radar minimap in
-- the corner, the radar's pulse, and the placement help while decorating.
-- Text uses the game's own window frame and font.
return function(U, A)
  local H = {}
  local g = love.graphics
  local Window -- FireRed's window art, for the Gen 3 help line

  -- The Underground radar into x, y, w, h: Platinum's radar backdrop, the
  -- explorer, and (while `radar` > 0, or on `full`) the shining walls.
  function H.radar(x, y, w, h, radar, full)
    local s = U.s
    if not (s and U.map) then return end
    local im = A.image('ui/radar.img')
    if not im then return end
    H.quad = H.quad or g.newQuad(56, 0, 144, 140, im:getDimensions())
    local k = math.min(w / 144, h / 140)
    local ox, oy = x + (w - 144 * k) / 2, y + (h - 140 * k) / 2
    g.setColor(1, 1, 1, full and 1 or 0.55)
    g.draw(im, H.quad, ox, oy, 0, k, k)
    -- the picture is Platinum's layout: a cell goes back to its place there
    local pw, ph = U:platinumSize()
    local function at(px, py)
      px, py = U:toPlatinum(px, py)
      return ox + (2 + px / pw * 140) * k, oy + (6 + py / ph * 130) * k
    end
    local dot = math.max(1, k)
    if radar and radar > 0 or full then
      g.setColor(1, 0.9, 0.2, 0.95)
      for _, p in pairs(s.spots) do local sx, sy = at(p.x, p.y); g.rectangle('fill', sx, sy, dot, dot) end
    end
    if full or H.showBase then
      if s.base then local bx, by = at(s.base.x, s.base.y); g.setColor(0.95, 0.78, 0.35); g.rectangle('fill', bx - dot, by - dot, dot * 3, dot * 3) end
    end
    if full then
      g.setColor(0.55, 0.85, 1)
      for _, p in pairs(s.buried) do local bx, by = at(p.x, p.y); g.rectangle('fill', bx, by, dot * 2, dot * 2) end
    end
    local rx, ry = s.x, s.y
    if s.inBase and s.base then rx, ry = s.base.entranceX, s.base.entranceY end
    local px, py = at(rx, ry)
    if radar and radar > 0 then
      g.setColor(1, 0.8, 0.2, radar / 4)
      g.setLineWidth(math.max(1, k))
      g.circle('line', px, py, (4 - radar) * 7 * k)
      g.setLineWidth(1)
    end
    g.setColor(0.15, 0.06, 0.02, 0.9)
    g.circle('fill', px, py, 2 * dot)
    g.setColor(1, 0.35, 0.15, 1)
    g.rectangle('fill', math.floor(px - dot / 2), math.floor(py - dot / 2), dot * 2, dot * 2)
    g.setColor(1, 1, 1, 1)
  end

  -- the GBA-pixel transform inside the game's viewport
  local function gba(vp)
    local Display = require('src.core.game3.display')
    local s, ox, oy = Display.fit(vp.gameWidth, vp.gameHeight)
    return s, vp.gameX + (ox or 0), vp.gameY + (oy or 0)
  end
  H.gba = gba

  -- a line of help in the game's own small window at the top
  function H.help(vp, text)
    Window = Window or require('src.ui.game3.window')
    local s, ox, oy = gba(vp)
    g.push('all')
    g.translate(ox, oy)
    g.scale(s, s)
    Window.stdFrame(Window.template(1, 1, 28, 2))
    Window.printPx(text, 10, 9, { maxWidth = 220 })
    g.pop()
  end

  function H.draw(vp, state)
    if not vp then return end
    if state.minimap then
      local s = gba(vp)
      local size = 64 * s
      H.radar(vp.gameX + vp.gameWidth - size - 4 * s, vp.gameY + 4 * s, size, size, state.radar, false)
    end
    if state.help then H.help(vp, state.help) end
  end

  return H
end
