-- Particles, without replacing the game's particle file.
--
-- Four things live here:
--   1. Drawing. The game's two particle loops draw every particle, on screen or not.
--      QuarterMaster hands them over (QM.Draw); draw() runs the game's own loop over the
--      particles on screen only, so the result on screen is the game's, with what other mods
--      changed in the loop.
--   2. Settled debris. A casing or a piece of rubble that has stopped moving looks the
--      same every frame until it expires, yet it is still updated and drawn each frame.
--      Settled debris is moved off the game's list onto a baked layer (see perfkit_layer),
--      drawn there by the game's own loop, and removed from the layer when its lifespan runs
--      out or the broom is used.
--   3. A registry: QuarterMaster's (QM.Particles) under PerfKit's old names.
--   4. Removal. Before Mud and Blood 1.0 the game took an expired particle out with
--      table.remove, which moves every particle behind it down one place. A patch turned
--      those removals into kill(); the expired ones were then taken out together, in one
--      pass, when the game's update returned (see runSwept). 1.0 does that itself
--      (includes/particleLifecycle.lua), so kill() is the game's removal there.
--
-- The game's addParticle, particleUpdate and topParticleUpdate still run for every live
-- particle; they are wrapped, never rewritten.

local Layer = require "includes/perfkit_layer"

local Particles = {}

-- Seconds between two looks for settled debris.
Particles.SETTLE_INTERVAL = 0.25
-- Debris with less than this many seconds left is not worth baking.
Particles.MIN_BAKE_LIFE = 3
-- A chunk is redrawn at most this often when debris in it expires.
Particles.EXPIRE_DELAY = 1.0
-- At most this many chunks are redrawn in one frame.
Particles.MAX_REDRAWS = 1

-- ---------------------------------------------------------------------------
-- Registry
-- ---------------------------------------------------------------------------

local defs = {}          -- PerfKit's own list of the types it was asked to register

-- Particles the game looks for by type after they have come to rest (a soldier picks
-- them up), or that do something when their lifespan ends. Never baked.
local keepLive = {
  intelPaper = true, intelMap = true, pamphletSmall = true,
  fragGrenade = true, contactGrenade = true, rifleGrenade = true, rocketGrenade = true,
  leuchtGrenade = true, stielgranate = true, flarePart = true, redFlarePart = true,
  muzzleFlash = true, bazookaFlash = true,
  -- The game draws these its own way: a cannon's casing with its outline and shadow, the
  -- landing's sea foam faint, and the flashes hidden at night.
  cannonCasing = true, seaFoam = true, tankFlash1 = true, tankFlash2 = true,
  bazookaFlash1 = true, bazookaFlash2 = true,
}
-- Sprites whose particle does something when its lifespan ends.
local keepLiveSprite = { flarePart = true, redFlarePart = true, kitchenSinkPart = true }

local function QP() return QM and QM.Particles end

--- Adds a particle type: QM.Particles.register (QuarterMaster's list, moved and drawn by it).
function Particles.register(typez, def)
  assert(type(typez) == "string" and typez ~= "", "Particles.register: a type name is needed")
  assert(type(def) == "table" and type(def.setup) == "function",
    "Particles.register: def.setup must be a function")
  defs[typez] = def
  local q = QP()
  if q and q.register then return q.register(typez, def) end
  return false
end

--- Whether a mod registered this type.
function Particles.isRegistered(typez)
  local q = QP()
  return (q and q.isRegistered and q.isRegistered(typez)) or defs[typez] ~= nil
end

--- Stops a type from being baked as settled debris.
function Particles.keepLive(typez)
  keepLive[typez] = true
  local q = QP()
  if q and q.live then q.live(typez) end
end

--- Creates a particle: QM.Particles.spawn.
function Particles.spawn(typez, x, y, rotation, top)
  local q = QP()
  if q and q.spawn then return q.spawn(typez, x, y, rotation, top) end
end

local origUpdate, origTopUpdate

-- ---------------------------------------------------------------------------
-- Settled debris
-- ---------------------------------------------------------------------------

local layer = Layer.new()
local debris = {}        -- column -> array of settled particles
local nextExpiry = {}    -- column -> earliest expiry among its debris
local dirty = {}         -- column -> time left before its redraw
local clock = 0          -- particle time: advances only while the game updates particles
local settleTimer = 0
local lastList = nil
local debrisCount = 0
local batch = {}

local function describe(p)
  local img = _G[p.sprite]
  if type(img) ~= "userdata" then return nil end
  local s = p.scale or 1
  return img, p.x, p.y, p.innerRotation, s, s, p.xoffset, p.yoffset, p.alpha / 255
end
local pendingBake = {}   -- settled since the last frame, baked when it is drawn
local due = nil          -- chunks to redraw at the next frame
local function pad()
  return QM and QM.Draw and QM.Draw.pad and QM.Draw.pad.particles or 0
end

-- Settled: nothing about it changes any more except its lifespan. One the game counts as
-- part of play (1.0's particlePersistence: the broom leaves it, the save keeps it) stays live.
local persistence = package.loaded["includes/particlePersistence"]
local function settled(p)
  return p.velocity == 0 and p.spin == 0 and p.drift == 0
    and p.fade <= 0 and p.expand <= 0 and p.shrink == 0
    and p.immunity ~= 1 and p.targetx == nil
    -- The game ties some particles to a soldier through `faction` and removes them later.
    and (p.faction == "" or p.faction == 0)
    and p.lifeSpan > Particles.MIN_BAKE_LIFE
    and p.alpha > 0 and p.alpha <= 255
    and not keepLive[p.typez] and not keepLiveSprite[p.sprite]
    and type(_G[p.sprite]) == "userdata"
    and not (QM and QM.Particles and QM.Particles.isLive and QM.Particles.isLive(p))
    -- Last: it walks the particle's fields.
    and not (persistence and persistence.hasGameplayEffect and persistence.hasGameplayEffect(p))
end

local function dropDebris()
  for k in pairs(debris) do debris[k] = nil end
  for k in pairs(nextExpiry) do nextExpiry[k] = nil end
  for k in pairs(dirty) do dirty[k] = nil end
  for k in pairs(pendingBake) do pendingBake[k] = nil end
  due = nil
  debrisCount = 0
  layer:reset()
end

-- Moves settled particles from the game's list to the baked layer, keeping the order of
-- the ones that stay.
local function settle(list)
  local n = #list
  local keep, nb = 0, 0
  for i = 1, n do
    local p = list[i]
    if settled(p) then
      nb = nb + 1
      batch[nb] = p
    else
      keep = keep + 1
      if keep ~= i then list[keep] = p end
    end
  end
  if nb == 0 then return end
  for i = keep + 1, n do list[i] = nil end

  for i = 1, nb do
    local p = batch[i]
    batch[i] = nil
    -- The game lists some debris twice (a Stuart's, a Sherman's): the same table, baked once.
    if not p._pkExpire then
      pendingBake[#pendingBake + 1] = p
      local col = Layer.key(p.x, p.y)
      local d = debris[col]
      if not d then
        d = {}
        debris[col] = d
      end
      p._pkExpire = clock + p.lifeSpan
      d[#d + 1] = p
      if not nextExpiry[col] or p._pkExpire < nextExpiry[col] then
        nextExpiry[col] = p._pkExpire
      end
      debrisCount = debrisCount + 1
    end
  end
end

-- Drops expired debris and redraws the chunks it was on.
local function expire(dt)
  for col, at in pairs(nextExpiry) do
    if clock >= at then
      local d = debris[col]
      local keep, soonest = 0, nil
      for i = 1, #d do
        local p = d[i]
        if p._pkExpire > clock then
          keep = keep + 1
          d[keep] = p
          if not soonest or p._pkExpire < soonest then soonest = p._pkExpire end
        end
      end
      debrisCount = debrisCount - (#d - keep)
      for i = keep + 1, #d do d[i] = nil end
      nextExpiry[col] = soonest
      for row = -Layer.ROW, Layer.ROW, Layer.ROW do
        for c = col + row - 1, col + row + 1 do
          if layer.chunks[c] and dirty[c] == nil then dirty[c] = Particles.EXPIRE_DELAY end
        end
      end
    end
  end

  -- Redrawing a chunk means drawing all the debris on it again. After a barrage many
  -- chunks come due together; they are redrawn a few per frame, longest waiting first, when
  -- the frame is drawn (the game's loop draws them).
  for col, left in pairs(dirty) do dirty[col] = left - dt end
  for _ = 1, Particles.MAX_REDRAWS do
    local pick, least = nil, 0
    for col, left in pairs(dirty) do
      if left <= least then pick, least = col, left end
    end
    if pick == nil then break end
    due = due or {}
    due[pick] = true
    dirty[pick] = nil
  end
end

-- At draw time: what settled since the last frame onto the layer, and the chunks due.
local function bakeNow(drawList)
  if #pendingBake > 0 then
    layer:bake(pendingBake, 1, #pendingBake, describe, nil, drawList, pad())
    for i = #pendingBake, 1, -1 do pendingBake[i] = nil end
  end
  if not due then return end
  local now = due
  due = nil
  for col in pairs(now) do layer:clear(col) end
  -- Debris is filed under one column but may hang over into the next: redraw from the
  -- neighbours too.
  local done = {}
  for col in pairs(now) do
    for row = -Layer.ROW, Layer.ROW, Layer.ROW do
      for c = col + row - 1, col + row + 1 do
        local d = debris[c]
        if d and not done[c] then
          done[c] = true
          layer:bake(d, 1, #d, describe, now, drawList, pad())
        end
      end
    end
  end
end

--- Puts all baked debris back on the game's list, with the lifespan it has left.
function Particles.flush()
  if debrisCount == 0 then
    dropDebris()
    return
  end
  local list = player and player.particles
  for _, d in pairs(debris) do
    for i = 1, #d do
      local p = d[i]
      local left = p._pkExpire - clock
      p._pkExpire = nil
      if list and left > 0 then
        p.lifeSpan = left
        list[#list + 1] = p
      end
    end
  end
  dropDebris()
end

--- The broom removes every particle that is not immune; baked debris never is.
function Particles.onBroom()
  dropDebris()
end

-- ---------------------------------------------------------------------------
-- Removal in one pass
-- ---------------------------------------------------------------------------

local sweeping = nil   -- the list whose update is running under runSwept
local dead = {}        -- particle -> true, killed during that update
local deadCount = 0

--- Replaces the game's `table.remove(list, i)` inside its particle updates.
--- During an update run by runSwept the particle is only marked; anywhere else this is
--- the game's own removal.
function Particles.kill(list, i, p)
  if list == sweeping and p ~= nil then
    if not dead[p] then
      dead[p] = true
      deadCount = deadCount + 1
    end
  else
    table.remove(list, i)
  end
end

-- Takes the marked particles out, keeping the order of the rest.
local function sweep(list)
  local n = #list
  local keep, found = 0, 0
  for i = 1, n do
    local p = list[i]
    if dead[p] then
      dead[p] = nil
      found = found + 1
    else
      keep = keep + 1
      if keep ~= i then list[keep] = p end
    end
  end
  for i = keep + 1, n do list[i] = nil end
  if found < deadCount then
    -- Something else already took a marked particle off the list.
    for p in pairs(dead) do dead[p] = nil end
  end
  deadCount = 0
end

--- Runs `fn(dt)`, an update of `list`, and takes out what it killed afterwards.
function Particles.runSwept(list, fn, dt)
  sweeping = list
  deadCount = 0
  fn(dt)
  sweeping = nil
  if deadCount > 0 then sweep(list) end
end

local bakeEnabled = true

local function update(dt)
  -- Through the table, so the profiler can time the game's part on its own.
  Particles.runSwept(player.particles, Particles.gameUpdate, dt)

  local list = player.particles
  if list ~= lastList then
    -- A new battle or a loaded save: the old debris belongs to the old list.
    dropDebris()
    lastList = list
  end
  clock = clock + dt
  if not bakeEnabled then
    if debrisCount > 0 then Particles.flush() end
    return
  end
  settleTimer = settleTimer + dt
  if settleTimer >= Particles.SETTLE_INTERVAL then
    settleTimer = 0
    Particles.settle(list)
  end
  Particles.expire(dt)
end

local function topUpdate(dt)
  Particles.runSwept(player.topParticles, Particles.gameTopUpdate, dt)
end

--- Turns the baking of settled debris on or off. Off puts the debris back.
function Particles.setBaking(on)
  bakeEnabled = on and true or false
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------

local visible = {}

--- Draws a particle layer (QM.Draw's, by name): `list` is the game's or QuarterMaster's, `draw`
--- runs its loop over a list, `pass` hands one to the next mod that took the layer. cull: only
--- what is on screen.
function Particles.draw(list, isTop, cull, draw, pass, name)
  if not list then return end
  pass = pass or draw
  if not isTop and (debrisCount > 0 or #pendingBake > 0 or due) then
    for key in pairs(layer:missing() or {}) do
      due = due or {}
      due[key] = true
    end
    bakeNow(draw)
    layer:draw(player.screenx or 0, player.screeny or 0)
  end
  if not cull then return pass(list) end
  local x0, y0, x1, y1 = Layer.viewRect(player.screenx or 0, player.screeny or 0)
  local n, k = #list, 0
  local extra = name and QM.Draw.pad and QM.Draw.pad[name] or pad()
  for i = 1, n do
    local p = list[i]
    -- Off screen: further away than its own size could reach. Flares are kept:
    -- the game rolls dice for them every frame, and skipping them would shift its random
    -- numbers.
    local reach = 200 + 300 * (p.scale or 1) + extra
    if (p.x > x0 - reach and p.x < x1 + reach and p.y > y0 - reach and p.y < y1 + reach)
      or p.typez == "flarePart" or p.typez == "redFlarePart" then
      k = k + 1
      visible[k] = p
    end
  end
  for i = #visible, k + 1, -1 do visible[i] = nil end
  if k == n then return pass(list) end
  pass(visible)
end

-- ---------------------------------------------------------------------------

--- Wraps the game's particle functions. Called once, when the game has loaded its files.
function Particles.install()
  if origUpdate then return end
  origUpdate = _G.particleUpdate
  origTopUpdate = _G.topParticleUpdate
  -- The steps of an update, reachable by name so the profiler lists them separately.
  Particles.gameUpdate = origUpdate
  Particles.gameTopUpdate = origTopUpdate
  Particles.settle = settle
  Particles.expire = expire
  _G.particleUpdate = update
  _G.topParticleUpdate = topUpdate
  -- From Mud and Blood 1.0 the game keeps lasting particles in its saves
  -- (includes/particlePersistence.lua): baked debris goes into the save as if it were live,
  -- with the lifespan it has left, and stays baked.
  local persistence = package.loaded["includes/particlePersistence"]
  if type(persistence) == "table" and type(persistence.snapshot) == "function" then
    local snapshot = persistence.snapshot
    persistence.snapshot = function(profile, ...)
      local list = type(profile) == "table" and profile.particles
      if debrisCount == 0 or list ~= lastList then return snapshot(profile, ...) end
      local n, added = #list, {}
      -- Settled but not yet drawn into the layer: still in the debris lists.
      for _, d in pairs(debris) do
        for i = 1, #d do
          local p = d[i]
          local left = p._pkExpire - clock
          if left > 0 then
            added[#added + 1] = { p, p.lifeSpan, p._pkExpire }
            p.lifeSpan, p._pkExpire = left, nil
            list[#list + 1] = p
          end
        end
      end
      local r = { pcall(snapshot, profile, ...) }
      for i = #list, n + 1, -1 do list[i] = nil end
      for _, a in ipairs(added) do a[1].lifeSpan, a[1]._pkExpire = a[2], a[3] end
      if not r[1] then error(r[2], 0) end
      return (table.unpack or unpack)(r, 2)
    end
  end
end

function Particles.stats()
  local chunks = 0
  for _ in pairs(layer.chunks) do chunks = chunks + 1 end
  return {
    live = player and player.particles and #player.particles or 0,
    top = player and player.topParticles and #player.topParticles or 0,
    baked = debrisCount,
    chunks = chunks,
  }
end

Particles._layer = layer -- for tests

return Particles
