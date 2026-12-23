-- A baked layer: static sprites are drawn once into canvases ("chunks") that tile the map,
-- and the chunks are drawn each frame instead of the sprites. The game's map is one row of
-- them; a taller one has more. A chunk is known by its key, row * ROW + column, so the ones
-- beside it are key + 1, key - 1, key + ROW and so on.
--
-- Used by the decal baker and the settled-debris baker. Neither knows about canvases; they
-- hand the layer a list of items and a function that describes how to draw one.

local floor, max, abs = math.floor, math.max, math.abs

local Layer = {}
Layer.__index = Layer

-- Chunk size. The game's map is 720 high; the margin keeps sprites that hang over the top or
-- the bottom edge whole, and leaves the first row holding all of it.
Layer.CHUNK_W = 1280
Layer.MARGIN_Y = 128
Layer.CHUNK_H = 720 + 2 * Layer.MARGIN_Y
Layer.ROW = 65536
-- At most this many canvases a layer (5 MB each; the game's longest map needs 32). Past it the
-- farthest from the camera go, and are drawn again when it comes back.
Layer.MAX_CHUNKS = 48

function Layer.new()
  return setmetatable({ chunks = {}, buckets = {}, used = {}, dropped = {}, count = 0, view = { 0, 0, 1280, 720 } }, Layer)
end

local function rowOf(y) return floor((y + Layer.MARGIN_Y) / Layer.CHUNK_H) end
local function split(key)
  local row = floor((key + Layer.ROW / 2) / Layer.ROW)
  return key - row * Layer.ROW, row
end

--- The chunk a point is in.
function Layer.key(x, y) return rowOf(y) * Layer.ROW + floor(x / Layer.CHUNK_W) end

--- What the camera shows, in map coordinates: read from the transform the map is drawn with, so
--- a mod that zooms or scrolls down is followed.
function Layer.viewRect(camX, camY)
  local g = love.graphics
  if g.inverseTransformPoint and g.getDimensions then
    local x0, y0 = g.inverseTransformPoint(0, 0)
    local x1, y1 = g.inverseTransformPoint(g.getDimensions())
    if x1 > x0 and y1 > y0 then return x0, y0, x1, y1 end
  end
  return camX, camY or 0, camX + 1280, (camY or 0) + 720
end

--- How far a sprite can reach from its position, whatever its rotation and origin.
function Layer.reach(w, h, sx, sy, ox, oy)
  local rx = max(abs(ox), abs(w - ox)) * abs(sx)
  local ry = max(abs(oy), abs(h - oy)) * abs(sy)
  return math.sqrt(rx * rx + ry * ry) + 1
end

-- How far a chunk's middle is from the camera's, in chunks.
function Layer:away(key)
  local col, row = split(key)
  local v = self.view
  return abs(col + 0.5 - (v[1] + v[3]) / 2 / Layer.CHUNK_W)
    + abs(row + 0.5 - ((v[2] + v[4]) / 2 + Layer.MARGIN_Y) / Layer.CHUNK_H)
end

--- The canvas of a chunk, made when there is none; nil for one too far away to keep.
function Layer:chunk(key)
  local c = self.chunks[key]
  if c then return c end
  if self.count >= Layer.MAX_CHUNKS then
    local far, most = nil, self:away(key)
    for k in pairs(self.chunks) do
      local d = self:away(k)
      if d > most then far, most = k, d end
    end
    self.dropped[far or key] = true
    if not far then return nil end
    self:release(far)
  end
  self.dropped[key] = nil
  c = love.graphics.newCanvas(Layer.CHUNK_W, Layer.CHUNK_H)
  self.chunks[key] = c
  self.count = self.count + 1
  return c
end

function Layer:release(key)
  local c = self.chunks[key]
  if not c then return end
  if c.release then c:release() end
  self.chunks[key] = nil
  self.count = self.count - 1
end

--- The chunks in view that were let go and must be drawn again; nil when there are none.
function Layer:missing()
  if next(self.dropped) == nil then return nil end
  local v, out = self.view, nil
  for row = rowOf(v[2]), rowOf(v[4]) do
    for col = floor(v[1] / Layer.CHUNK_W), floor(v[3] / Layer.CHUNK_W) do
      local key = row * Layer.ROW + col
      if self.dropped[key] then
        self.dropped[key] = nil
        out = out or {}
        out[key] = true
      end
    end
  end
  return out
end

function Layer:clear(col)
  local c = self.chunks[col]
  if not c then return end
  local prev = love.graphics.getCanvas()
  love.graphics.setCanvas(c)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setCanvas(prev)
end

--- Drops every canvas. The next bake creates the ones it needs.
function Layer:reset()
  for key in pairs(self.chunks) do self:release(key) end
  self.dropped = {}
end

--- Draws items[first..last] into the chunks they touch.
-- describe(item) returns: image, x, y, rotation, sx, sy, ox, oy, alpha (0..1)
-- or nil to skip the item. With `only`, a table of keys, other chunks are left alone.
-- With `drawList`, each chunk's items are drawn by drawList(items_of_the_chunk) (the game's
-- own loop, through QM.Draw) and describe only says where an item reaches; `pad` widens that.
-- Returns the number of items drawn.
function Layer:bake(items, first, last, describe, only, drawList, pad)
  if last < first then return 0 end
  local buckets, used = self.buckets, self.used
  local nused = 0

  -- Pass 1: sort item indexes by chunk, so each canvas is bound once.
  for i = first, last do
    local img, x, y, _, sx, sy, ox, oy = describe(items[i])
    if img then
      local w, h = img:getDimensions()
      local reach = Layer.reach(w, h, sx, sy, ox, oy) + (pad or 0)
      local r0, r1 = rowOf(y - reach), rowOf(y + reach)
      -- Over the top or the bottom edge of the game's map there is nothing to see.
      if r0 == -1 and r1 >= 0 then r0 = 0 end
      if r1 == 1 and r0 <= 0 and y <= 720 + Layer.MARGIN_Y then r1 = 0 end
      for row = r0, r1 do for c = floor((x - reach) / Layer.CHUNK_W), floor((x + reach) / Layer.CHUNK_W) do
        local col = row * Layer.ROW + c
        if (not only or only[col]) and not self.dropped[col] then
          local b = buckets[col]
          if not b then
            b = { n = 0 }
            buckets[col] = b
          end
          if b.n == 0 then
            nused = nused + 1
            used[nused] = col
          end
          b.n = b.n + 1
          b[b.n] = i
        end
      end end
    end
  end
  if nused == 0 then return 0 end
  if self.count + nused > Layer.MAX_CHUNKS then
    -- Nearest first, so no canvas is made only to be let go again.
    for u = #used, nused + 1, -1 do used[u] = nil end
    table.sort(used, function(a, b) return self:away(a) < self:away(b) end)
  end

  -- Pass 2: draw. Every piece of graphics state touched is put back afterwards.
  local g = love.graphics
  local depth = g.getStackDepth and g.getStackDepth()
  local prevCanvas = g.getCanvas()
  local prevShader = g.getShader()
  local pr, pg, pb, pa = g.getColor()
  local pBlend, pAlphaMode = g.getBlendMode()
  local sx0, sy0, sw0, sh0 = g.getScissor()
  g.push()
  g.origin()
  g.setScissor()
  g.setShader()
  g.setBlendMode("alpha")

  local drawn = 0
  local lastAlpha = -1
  local ok, err = pcall(function()
    for u = 1, nused do
      local col = used[u]
      local b = buckets[col]
      local canvas = self:chunk(col)
      local offx, row = split(col)
      offx = offx * Layer.CHUNK_W
      local offy = Layer.MARGIN_Y - row * Layer.CHUNK_H
      if canvas then g.setCanvas(canvas) else
        -- Too far from the camera to keep: drawn when it gets there.
        for j = 1, b.n do b[j] = nil end
        b.n = 0
      end
      if canvas and drawList then
        local sub = self.sub or {}
        self.sub = sub
        for j = 1, b.n do sub[j] = items[b[j]] b[j] = nil end
        g.push()
        g.translate(-offx, offy)
        g.setColor(1, 1, 1, 1)
        drawList(sub)
        g.pop()
        g.setBlendMode("alpha")
        lastAlpha = -1
        drawn = drawn + b.n
        for j = b.n, 1, -1 do sub[j] = nil end
        b.n = 0
      end
      for j = 1, b.n do
        local img, x, y, r, sx, sy, ox, oy, a = describe(items[b[j]])
        if img then
          a = a or 1
          if a ~= lastAlpha then
            g.setColor(1, 1, 1, a)
            lastAlpha = a
          end
          g.draw(img, x - offx, y + offy, r, sx, sy, ox, oy)
          drawn = drawn + 1
        end
        b[j] = nil
      end
      b.n = 0
      used[u] = nil
    end
  end)
  if not ok then
    -- An item that can't be drawn. The error goes on to the caller, but not with this canvas still
    -- on: the game can't show a frame then, and stops even where the error itself is caught.
    for u = 1, nused do
      if used[u] then buckets[used[u]], used[u] = nil, nil end
    end
    self.sub = nil
    if depth then while g.getStackDepth() > depth + 1 do g.pop() end end
  end

  g.setCanvas(prevCanvas)
  g.pop()
  g.setShader(prevShader)
  g.setBlendMode(pBlend, pAlphaMode)
  g.setColor(pr, pg, pb, pa)
  if sx0 then g.setScissor(sx0, sy0, sw0, sh0) end
  if not ok then error(err, 0) end
  return drawn
end

--- Draws the chunks in view. Call it where the game draws in map coordinates.
function Layer:draw(camX, camY)
  local g = love.graphics
  local v = self.view
  v[1], v[2], v[3], v[4] = Layer.viewRect(camX, camY)
  local pr, pg, pb, pa = g.getColor()
  local pBlend, pAlphaMode = g.getBlendMode()
  -- A canvas holds premultiplied colour.
  g.setBlendMode("alpha", "premultiplied")
  g.setColor(1, 1, 1, 1)
  for row = rowOf(v[2]), rowOf(v[4]) do
    for col = floor(v[1] / Layer.CHUNK_W), floor(v[3] / Layer.CHUNK_W) do
      local c = self.chunks[row * Layer.ROW + col]
      if c then g.draw(c, col * Layer.CHUNK_W, row * Layer.CHUNK_H - Layer.MARGIN_Y) end
    end
  end
  g.setBlendMode(pBlend, pAlphaMode)
  g.setColor(pr, pg, pb, pa)
end

return Layer
