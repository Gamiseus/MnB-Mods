-- Decal baking. The game draws every entry of player.deco every frame: blood, craters,
-- casings, rubble, thousands of draw calls late in a battle. Here each decal is drawn once
-- into a baked layer, and the layer is drawn instead. The baking runs the game's own decal
-- loop (QuarterMaster hands it over through QM.Draw) over the decals of each chunk, so what
-- another mod changed in that loop is in the baked picture too.
--
-- The game stays in charge of player.deco: it adds, removes and caps decals exactly as in
-- vanilla. This module only watches the list. QuarterMaster's own list of decals, those of mods
-- (QM.Decals), gets a layer of its own the same way.
--   * A decal it has not seen is stamped onto the layer.
--   * A decal that disappeared marks its chunk dirty; the chunk is redrawn shortly after.
-- Decals are compared by identity, so a decal added and another removed in the same frame
-- (which is what the game does at the decal limit) are both noticed.

local Layer = require "includes/perfkit_layer"

-- A decal's picture: the game's Pionier body for a Pionier's corpse, QuarterMaster's own
-- image for a map object it placed or a mod gave a variant (__qm_map_img, which the game's
-- loop asks once QuarterMaster hooks it), else the game's image of that name.
local pionier = package.loaded["includes/pionierVisual"]
local function gameImage(d)
  if d.pionier == 1 and d.name == "axis_dead" and pionier and pionier.frames and pionier.frames.dead then
    return pionier.frames.dead
  end
  local qm = rawget(_G, "__qm_map_img")
  if type(qm) == "function" then
    local ok, img = pcall(qm, d)
    if ok and img ~= nil then return img end
  end
  return _G[d.name]
end
-- One baked layer of decals. `name` is QM.Draw's layer; `imageOf(d)` a decal's picture;
-- `alwaysLive(d)` says one can't be baked.
local function new(name, imageOf, alwaysLive)
  local Decals = {}

  -- How long a chunk may show a removed decal before it is redrawn, in seconds. Batches the
  -- redraws when the game removes one old decal for every new one.
  Decals.REBAKE_DELAY = 0.2

  local layer = Layer.new()
  local seen = setmetatable({}, { __mode = "k" }) -- decal -> the column it is counted in
  local expected = {}                              -- column -> decals counted there
  local present = {}                               -- scratch: column -> decals found this frame
  local dirty = {}                                 -- column -> time left before its redraw
  local lastList = nil
  local lastCount = 0
  local pendingFirst = nil                         -- scratch list of unseen decal indexes
  local pending = {}
  local drawList = nil                             -- the game's loop, while a frame is drawn
  local liveList = {}                              -- decals drawn every frame, never baked
  local lastVersion = nil
  local nearby = {}                                -- scratch: the decals a redraw looks at

  local function isLive(d)
    local QD = QM and QM.Decals
    return QD and QD.isLive and QD.isLive(d) or alwaysLive(d)
  end
  local function pad()
    return QM and QM.Draw and QM.Draw.pad and QM.Draw.pad[name] or 0
  end

  local function describe(d)
    local img = d and d.name and imageOf(d)
    if type(img) ~= "userdata" then return nil end
    local w, h = img:getDimensions()
    local s = (d.size or 10) / 10
    return img, d.x, d.y, d.rotation or 0, s, s, w / 2, h / 2, 1
  end

  local function forget()
    for k in pairs(seen) do seen[k] = nil end
    for k in pairs(expected) do expected[k] = nil end
    for k in pairs(dirty) do dirty[k] = nil end
    lastCount = 0
  end

  --- Throws the baked layer away; everything is drawn again on the next frame. Call it
  --- after changing decals in place (moving one, or swapping its image).
  function Decals.invalidate()
    layer:reset()
    forget()
    lastList = nil
  end

  local function markDirty(col, now)
    -- Its own chunk and those round it, which it may hang into.
    for row = -Layer.ROW, Layer.ROW, Layer.ROW do
      for c = col + row - 1, col + row + 1 do
        if layer.chunks[c] and (dirty[c] == nil or now) then
          dirty[c] = now and 0 or Decals.REBAKE_DELAY
        end
      end
    end
  end

  -- Redraws the dirty chunks whose delay ran out, from the decals that touch them.
  local function rebake(deco, n, dt)
    local due, any = nil, false
    for col, left in pairs(dirty) do
      left = left - dt
      if left <= 0 then
        due = due or {}
        due[col] = true
        dirty[col] = nil
        any = true
      else
        dirty[col] = left
      end
    end
    if not any then return end
    for col in pairs(due) do layer:clear(col) end
    -- Only the decals filed in those chunks or beside them, in the list's order.
    local near, m = {}, 0
    for col in pairs(due) do
      for row = -Layer.ROW, Layer.ROW, Layer.ROW do
        for c = col + row - 1, col + row + 1 do near[c] = true end
      end
    end
    for i = 1, n do
      local d = deco[i]
      if near[seen[d]] then
        m = m + 1
        nearby[m] = d
      end
    end
    layer:bake(nearby, 1, m, describe, due, drawList, pad())
    for i = m, 1, -1 do nearby[i] = nil end
  end

  -- One pass over the list: stamp the new decals, find the chunks that lost one.
  local function sync(deco, dt)
    if deco ~= lastList then
      -- A new battle or a loaded save: start over. A mod that puts the same decals in a new
      -- table changed nothing.
      local n = #deco
      if not (n > 0 and (seen[deco[1]] or seen[deco[math.ceil(n / 2)]])) then
        layer:reset()
        forget()
      end
      lastList = deco
    end
    local n = #deco

    for k in pairs(present) do present[k] = nil end
    local np = 0
    local nl = 0
    for i = 1, n do
      local d = deco[i]
      local col = seen[d]
      if col then
        present[col] = (present[col] or 0) + 1
      elseif isLive(d) then
        nl = nl + 1
        liveList[nl] = d
      else
        np = np + 1
        pending[np] = d
      end
    end
    for i = #liveList, nl + 1, -1 do liveList[i] = nil end

    for col, want in pairs(expected) do
      local have = present[col] or 0
      if have < want then
        expected[col] = have
        markDirty(col)
      end
    end

    if np > 0 then
      layer:bake(pending, 1, np, describe, nil, drawList, pad())
      for i = 1, np do
        local d = pending[i]
        pending[i] = nil
        if type(d) == "table" then
          local col = Layer.key(d.x or 0, d.y or 0)
          seen[d] = col
          expected[col] = (expected[col] or 0) + 1
        end
      end
    end

    for key in pairs(layer:missing() or {}) do dirty[key] = 0 end
    rebake(deco, n, dt)
    lastCount = n
  end

  --- Draws the decal layer: `list` is the game's (or QuarterMaster's), `draw` runs its loop over a
  --- list, `pass` hands one to the next mod that took the layer. Off, they get them all.
  function Decals.draw(list, draw, enabled, pass)
    if not list then return end
    pass = pass or draw
    if not enabled then
      if lastList then Decals.invalidate() end
      return pass(list)
    end
    local v = QM and QM.Draw and QM.Draw.version and QM.Draw.version.decals
    if v ~= lastVersion then
      -- A mod said a decal looks different now.
      if lastVersion ~= nil then Decals.invalidate() end
      lastVersion = v
    end
    drawList = draw
    sync(list, love.timer.getDelta())
    drawList = nil
    layer:draw(player.screenx or 0, player.screeny or 0)
    if #liveList > 0 or pass ~= draw then pass(liveList) end
  end

  --- The broom removed decals: redraw without the delay.
  function Decals.onBroom()
    for col in pairs(expected) do markDirty(col, true) end
  end

  --- Numbers for the debug overlay and tests.
  function Decals.stats()
    local chunks = 0
    for _ in pairs(layer.chunks) do chunks = chunks + 1 end
    return { decals = lastCount, chunks = chunks }
  end

  Decals._layer = layer -- for tests

  return Decals
end

local Decals = new("decals", gameImage, function() return false end)
Decals.imageOf = gameImage

--- QuarterMaster's own decals. One a mod draws itself has no picture to measure: drawn live.
local function modImage(d) return QM and QM.Decals and QM.Decals.image and QM.Decals.image(d) or nil end
Decals.mods = new("mod_decals", modImage, function(d) return modImage(d) == nil end)

-- Both layers: the broom, a moved world and PerfKit.Decals.invalidate() reach them together.
for _, what in ipairs({ "invalidate", "onBroom" }) do
  local own = Decals[what]
  Decals[what] = function() own() Decals.mods[what]() end
end

return Decals
