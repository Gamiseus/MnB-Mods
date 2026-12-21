-- Decal baking. The game draws every entry of player.deco every frame: blood, craters,
-- casings, rubble, thousands of draw calls late in a battle. Here each decal is drawn once
-- into a baked layer, and the layer is drawn instead. The baking runs the game's own decal
-- loop (QuarterMaster hands it over through QM.Draw) over the decals of each chunk, so what
-- another mod changed in that loop is in the baked picture too.
--
-- The game stays in charge of player.deco: it adds, removes and caps decals exactly as in
-- vanilla. This module only watches the list.
--   * A decal it has not seen is stamped onto the layer.
--   * A decal that disappeared marks its chunk dirty; the chunk is redrawn shortly after.
-- Decals are compared by identity, so a decal added and another removed in the same frame
-- (which is what the game does at the decal limit) are both noticed.

local Layer = require "includes/perfkit_layer"

local floor = math.floor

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

local function isLive(d)
  local QD = QM and QM.Decals
  return QD and QD.isLive and QD.isLive(d) or false
end
local function pad()
  return QM and QM.Draw and QM.Draw.pad and QM.Draw.pad.decals or 0
end

-- A decal's picture: the game's Pionier body for a Pionier's corpse, QuarterMaster's own
-- image for a map object it placed or a mod gave a variant (__qm_map_img, which the game's
-- loop asks once QuarterMaster hooks it), else the game's image of that name.
local pionier = package.loaded["includes/pionierVisual"]
local function imageOf(d)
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
Decals.imageOf = imageOf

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
  for c = col - 1, col + 1 do
    if dirty[c] == nil or now then
      dirty[c] = now and 0 or Decals.REBAKE_DELAY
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
  layer:bake(deco, 1, n, describe, due, drawList, pad())
end

-- One pass over the list: stamp the new decals, find the chunks that lost one.
local function sync(dt)
  local deco = player.deco
  if deco ~= lastList then
    -- A new battle or a loaded save: start over.
    layer:reset()
    forget()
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
        local col = floor((d.x or 0) / Layer.CHUNK_W)
        seen[d] = col
        expected[col] = (expected[col] or 0) + 1
      end
    end
  end

  rebake(deco, n, dt)
  lastCount = n
end

--- Draws the decal layer (QM.Draw's "decals"): `list` is the game's, `draw` runs the game's
--- loop over a list. Off, the game's loop draws them all as it does.
function Decals.draw(list, draw, enabled)
  if not list then return end
  if not enabled then
    if lastList then Decals.invalidate() end
    return draw(list)
  end
  local v = QM and QM.Draw and QM.Draw.version and QM.Draw.version.decals
  if v ~= lastVersion then
    -- A mod said a decal looks different now.
    if lastVersion ~= nil then Decals.invalidate() end
    lastVersion = v
  end
  drawList = draw
  sync(love.timer.getDelta())
  drawList = nil
  layer:draw(player.screenx or 0)
  if #liveList > 0 then draw(liveList) end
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
