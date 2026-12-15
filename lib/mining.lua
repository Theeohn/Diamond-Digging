-- The mining minigame: Platinum's wall, dirt, treasure and tools, played
-- with the D-pad and A/B, with a mouse, or by touch (as on the DS's bottom
-- screen).  Its words appear in FireRed's own text box and font.
--
-- With Kanto Gear on a second display (lib/gear.lua), the board goes to that
-- display and takes its touches; the game window keeps the text box.
--
-- Board space is the DS bottom screen, 256x192: the crack meter across the
-- top 32 rows, the 13x10 wall of 16-pixel cells from (0, 32), the hammer and
-- pick buttons in the 48-pixel column on the right.
return function(U, A, opts)
  local Mi = {}
  local g = love.graphics
  -- opts.skin draws the words in another game's own window and font:
  -- { box(text), yesNo(cursor), yesNoRect = { x, y, w, h } } in its screen
  -- space.  Without one, FireRed's dialogue window and font are used.
  local skin = opts.skin
  local BW, BH = 256, 192
  local COLS, ROWS = 13, 10
  local TOOL_X = 208
  local TOOL_SPLIT = 112 -- hammer above, pick below (board y)

  local function pretty(s) return opts.pretty(s) end
  local function sound(k) if opts.sound then opts.sound(k) end end

  -- ---------------------------------------------------------- state
  function Mi.active() return Mi.mine ~= nil end

  function Mi.start()
    local mine = U:newMine()
    Mi.mine, Mi.time, Mi.swing, Mi.found = mine, 0, nil, {}
    mine.tool = mine.tool or 'pick'
    U.s.mining = mine
    Mi.dirty = true
    Mi.pages = { ('Something pinged in the wall!\n%d confirmed!'):format(mine.total) }
    Mi.ending = false
    Mi.confirm = nil
    sound('radar')
  end

  local function finish()
    Mi.mine = nil
    U.s.mining = nil
    U:seedSpots()
    Mi.pages, Mi.confirm, Mi.ending = nil, nil, false
    if opts.finished then opts.finished() end
  end

  -- leave the board without a result (something went wrong): finds so far stay found
  function Mi.abort()
    if Mi.mine then finish() end
  end

  local function endMessages()
    local m = Mi.mine
    Mi.ending = true
    local pages = { m.integrity <= 0 and 'The wall collapsed!' or 'Everything was dug up!' }
    if #Mi.found == 0 then
      pages[#pages + 1] = 'Nothing was recovered this time.'
    else
      for _, item in ipairs(Mi.found) do pages[#pages + 1] = ('You obtained a %s!'):format(pretty(item)) end
    end
    Mi.pages = pages
  end

  function Mi.dig(x, y)
    local m = Mi.mine
    if not m or m.complete or Mi.pages or Mi.confirm then return end
    m.x, m.y = x, y
    local found, rock = U:hit(m, x, y)
    Mi.swing = { x = x, y = y, start = Mi.time, tool = m.tool, rock = rock }
    sound(rock and 'rock' or m.tool)
    if found and #found > 0 then
      sound('found')
      for _, item in ipairs(found) do Mi.found[#Mi.found + 1] = item end
    end
    Mi.dirty = true
    if m.complete then Mi.after = 0.6 end
  end

  function Mi.tool(which)
    if not Mi.mine then return end
    Mi.mine.tool = which or (Mi.mine.tool == 'pick' and 'hammer' or 'pick')
    sound('menu')
    Mi.dirty = true
  end

  -- one press of A / B / START on the message or the stop question
  local function advance()
    if Mi.confirm then return end
    table.remove(Mi.pages, 1)
    if #Mi.pages == 0 then
      Mi.pages = nil
      if Mi.ending then finish() end
    end
    Mi.dirty = true
  end

  local function ask()
    Mi.confirm = { cursor = 1 }
    Mi.dirty = true
  end

  local function answer(yes)
    Mi.confirm = nil
    Mi.dirty = true
    if yes then
      if #Mi.found > 0 or Mi.mine.found > 0 then endMessages() else finish() end
    end
  end

  -- ---------------------------------------------------------- input
  function Mi.update(dt, input)
    if not Mi.mine then return end
    Mi.time = Mi.time + dt
    if Mi.swing and Mi.time - Mi.swing.start < 0.35 then Mi.dirty = true end
    if Mi.after then
      Mi.after = Mi.after - dt
      if Mi.after <= 0 then Mi.after = nil; endMessages() end
      return
    end
    local function pressed(k) return input:wasPressed(k) end
    if Mi.confirm then
      if pressed('up') or pressed('down') then Mi.confirm.cursor = 3 - Mi.confirm.cursor; Mi.dirty = true; sound('menu') end
      if pressed('a') then answer(Mi.confirm.cursor == 1)
      elseif pressed('b') then answer(false) end
      return
    end
    if Mi.pages then
      if pressed('a') or pressed('b') then advance() end
      return
    end
    local m = Mi.mine
    if pressed('start') then ask(); return end
    if pressed('b') or pressed('select') then Mi.tool() end
    for dir, d in pairs(U.dirs) do
      if pressed(dir) then
        m.x = math.max(0, math.min(COLS - 1, m.x + d[1]))
        m.y = math.max(0, math.min(ROWS - 1, m.y + d[2]))
        Mi.dirty = true
      end
    end
    if pressed('a') then Mi.dig(m.x, m.y) end
  end

  -- A press at board coordinates (mouse, touch or the second screen)
  function Mi.tap(bx, by)
    if not Mi.mine or Mi.after then return end
    if Mi.confirm then
      -- the YES/NO box: its rows, else outside it means no
      local r = Mi.confirmRect
      if r and bx >= r.x and bx < r.x + r.w and by >= r.y and by < r.y + r.h then
        answer(by < r.y + r.h / 2)
      else
        answer(false)
      end
      return
    end
    if Mi.pages then advance(); return end
    if bx >= TOOL_X then
      Mi.tool(by < TOOL_SPLIT and 'hammer' or 'pick')
    elseif by >= 32 and bx >= 0 then
      Mi.dig(math.floor(bx / 16), math.floor((by - 32) / 16))
    else
      ask()
    end
  end

  -- ---------------------------------------------------------- drawing
  -- art in board units whatever its stored scale
  local function art(path, x, y, alpha)
    local im = A.image(path, true)
    if not im then return end
    local k = A.scaleOf(path)
    g.setColor(1, 1, 1, alpha or 1)
    g.draw(im, x, y, 0, 1 / k, 1 / k)
  end
  local quads = {}
  local DIRT_OFFSETS = { [0] = 112, 80, 64, 48, 32, 16, 0 }

  -- The board in board units, into whatever transform is current.
  -- `px` is one screen pixel in board units, for crisp lines.
  function Mi.drawBoard(px)
    local m = Mi.mine
    art('mining/board.img', 0, 0)
    for _, o in ipairs(m.objects) do
      local d = U.mining_objects[o.id]
      art(('mining/%d_%d.img'):format(d.char, d.palette), o.x * 16, 32 + o.y * 16, o.recovered and 0.6 or 1)
    end
    local dirt = A.image('mining/dirt.img', true)
    if dirt then
      local k = A.scaleOf('mining/dirt.img')
      g.setColor(1, 1, 1)
      for y = 0, ROWS - 1 do
        for x = 0, COLS - 1 do
          local layer = m.layers[y * COLS + x + 1]
          if layer > 0 then
            local q = quads[layer .. '@' .. k]
            if not q then
              q = g.newQuad(DIRT_OFFSETS[layer] * k, 0, 16 * k, 16 * k, dirt:getDimensions())
              quads[layer .. '@' .. k] = q
            end
            g.draw(dirt, q, x * 16, 32 + y * 16, 0, 1 / k, 1 / k)
          end
        end
      end
    end
    -- the selected tool: a frame round its button
    local ty = m.tool == 'hammer' and 36 or TOOL_SPLIT + 4
    local t = math.max(px * 2, 1)
    g.setColor(1, 0.95, 0.55, 0.9)
    g.rectangle('fill', TOOL_X + 4, ty, 40, t)
    g.rectangle('fill', TOOL_X + 4, ty + 72 - t, 40, t)
    g.rectangle('fill', TOOL_X + 4, ty, t, 72)
    g.rectangle('fill', TOOL_X + 44 - t, ty, t, 72)
    -- the cursor: four solid sides, at least 1.5 board pixels and two
    -- screen pixels thick with a dark rim, so no side can fall between
    -- pixels at any scale or vanish against light dirt
    if not m.complete then
      local cx, cy = m.x * 16, 32 + m.y * 16
      local w = math.max(px * 2, 1.5)
      local function frame(inset, thick)
        g.rectangle('fill', cx + inset, cy + inset, 16 - inset * 2, thick)
        g.rectangle('fill', cx + inset, cy + 16 - inset - thick, 16 - inset * 2, thick)
        g.rectangle('fill', cx + inset, cy + inset, thick, 16 - inset * 2)
        g.rectangle('fill', cx + 16 - inset - thick, cy + inset, thick, 16 - inset * 2)
      end
      g.setColor(0.1, 0.08, 0.06, 0.85)
      frame(-px, w + px * 2)
      local pulse = 0.8 + 0.2 * math.sin(Mi.time * 8)
      g.setColor(1, 0.97, 0.7, pulse)
      frame(0, w)
    end
    -- the strike
    if Mi.swing and Mi.time - Mi.swing.start < 0.3 then
      local frame = (Mi.swing.tool == 'hammer' and 2 or 6) + math.min(3, math.floor((Mi.time - Mi.swing.start) * 14))
      local n = (A.index and A.index.fxFrames) or 23
      local fx = A.image(('fx/dig_%d.img'):format((frame - 1) % n + 1))
      if fx then g.setColor(1, 1, 1); g.draw(fx, Mi.swing.x * 16 + 8 - 64, 32 + Mi.swing.y * 16 + 8 - 64) end
    end
    -- the crack: grows with every strike across the top band
    local len = (196 - m.integrity) / 196 * (BW - 8)
    local lw = math.max(px * 2, 1.5)
    g.setColor(0.16, 0.1, 0.06, 0.95)
    g.setLineWidth(lw)
    local pts = {}
    for x = 0, len, 6 do
      pts[#pts + 1] = 4 + x
      pts[#pts + 1] = 16 + ((math.floor(x / 6) % 3) - 1) * 5
    end
    if #pts >= 4 then g.line(pts) end
    g.setLineWidth(1)
    g.setColor(1, 1, 1)
  end

  -- one page in the field's own dialogue window, where Message prints it
  if not skin then
    local Window = require('src.ui.game3.window')
    local FrlgFont = require('src.ui.game3.frlg_font')
    local Chrome = require('src.ui.game3.chrome')
    skin = {
      box = function(text)
        Window.dialogueFrame()
        local L, T, W = Chrome.dialogueWindow()
        FrlgFont.draw(text, L * 8, T * 8 + 1, { maxWidth = W * 8 })
      end,
      yesNo = function(cursor)
        Window.stdFrame(Window.template(21, 8, 6, 4))
        Window.printPx('YES', 21 * 8 + 8, 8 * 8 + 1)
        Window.printPx('NO', 21 * 8 + 8, 8 * 8 + 17)
        Window.cursorPx(21 * 8, 8 * 8 + 1 + (cursor - 1) * 16)
      end,
      yesNoRect = { x = 21 * 8, y = 8 * 8, w = 48, h = 32 },
    }
  end
  local function boxText(text) skin.box(text) end
  local function yesNo(cursor) skin.yesNo(cursor) end

  -- The text box, the stop question and the finds count, in GBA space
  -- (240x160) with the game's own window art and font.
  function Mi.drawText(onSecond)
    if Mi.confirm then
      boxText('Stop digging?')
      yesNo(Mi.confirm.cursor)
      return
    end
    local text = Mi.pages and Mi.pages[1]
    if not text and onSecond and Mi.mine then
      text = ('Dig on your second screen!\nFinds: %d of %d'):format(Mi.mine.found, Mi.mine.total)
    end
    if text then boxText(text) end
  end

  -- Where the board sits in a w x h area: board-unit scale and offset
  function Mi.fit(w, h)
    local k = math.min(w / BW, h / BH)
    return k, math.floor((w - BW * k) / 2), math.floor((h - BH * k) / 2)
  end

  -- Single screen: the board fitted to the game view, the text box over it.
  -- w, h: the view in window pixels; `gba` the GBA-to-window transform.
  function Mi.draw(w, h, gbaScale, gbaX, gbaY)
    local k, ox, oy = Mi.fit(w, h)
    Mi.layout = { k = k, ox = ox, oy = oy }
    g.push('all')
    g.setColor(0.03, 0.03, 0.05)
    g.rectangle('fill', 0, 0, w, h)
    g.translate(ox, oy)
    g.scale(k, k)
    Mi.drawBoard(1 / k)
    g.pop()
    if Mi.pages or Mi.confirm then
      g.push('all')
      g.translate(gbaX, gbaY)
      g.scale(gbaScale, gbaScale)
      Mi.drawText(false)
      g.pop()
    end
    -- board rect of the YES/NO box, for taps
    local r = skin.yesNoRect
    Mi.confirmRect = Mi.confirm and Mi.toBoardRect(r.x, r.y, r.w, r.h, gbaScale, gbaX, gbaY) or nil
    Mi.dirty = false
  end

  -- a GBA-space rectangle converted to board units (single screen)
  function Mi.toBoardRect(x, y, ww, hh, s, gx, gy)
    local L = Mi.layout
    if not L then return nil end
    local bx = (gx + x * s - L.ox) / L.k
    local by = (gy + y * s - L.oy) / L.k
    return { x = bx, y = by, w = ww * s / L.k, h = hh * s / L.k }
  end

  -- a window-space point (inside the game view) to board units
  function Mi.toBoard(x, y)
    local L = Mi.layout
    if not L then return nil end
    return (x - L.ox) / L.k, (y - L.oy) / L.k
  end

  -- The board alone at `scale`, for a second display: returns ImageData
  local boardCanvas
  function Mi.renderBoard(scale)
    local w, h = BW * scale, BH * scale
    if not boardCanvas or boardCanvas:getWidth() ~= w then
      if boardCanvas then boardCanvas:release() end
      boardCanvas = g.newCanvas(w, h, { dpiscale = 1 })
    end
    g.push('all')
    g.setCanvas(boardCanvas)
    g.clear(0, 0, 0, 1)
    g.origin()
    g.scale(scale, scale)
    Mi.drawBoard(1 / scale)
    if Mi.confirm then
      -- the stop question also shows on the touch screen, centred
      g.setColor(0, 0, 0, 0.55); g.rectangle('fill', 0, 0, BW, BH)
      g.push(); g.translate(8, 16)
      boxText('Stop digging?')
      yesNo(Mi.confirm.cursor)
      g.pop()
      local r = skin.yesNoRect
      Mi.confirmRect = { x = 8 + r.x, y = 16 + r.y, w = r.w, h = r.h }
    end
    g.setCanvas()
    g.pop()
    Mi.dirty = false
    return boardCanvas:newImageData(), w, h
  end

  return Mi
end
