-- A* pathfinding for infantry and vehicles on a grid of the map: 8 directions, waypoints
-- joined by straight lines where the line is clear, paths solved on a worker thread. Infantry
-- walk a path with the game's own steering (includes/infantryHazards.lua), a waypoint at a time;
-- solid objects and known mines are on QuarterMaster's list of obstacles for it (QM.Obstacles).

local pathfinding = {}

pathfinding.CELL_SIZE = 16          -- px per grid cell
pathfinding.BODY_RADIUS = 8         -- a soldier's half-width: the margin kept around solid things
pathfinding.VEHICLE_RADIUS = 16     -- and the margin vehicles keep
pathfinding.MARGIN_COST = 12        -- cost of a cell in that margin: avoided, but a way out of a tight spot
pathfinding.CORRIDOR_MAX_COST = 4.0 -- a straight line between waypoints avoids cells costing this or more
pathfinding.MAX_EXPANSIONS = 16000  -- A* cells looked at per path before the best partial path is used
pathfinding.NEAREST_SEARCH = 24     -- cells searched outward for a free cell when start or goal is blocked
pathfinding.UNSTICK_REPLAN = 0.5    -- s held back before the path is solved again
pathfinding.UNSTICK_PASS = 2.0      -- s held back before the unit is let through, as the game would
-- How far along his way a soldier looks for what to go round: half of it, 260 px (the game's) to 1200.
pathfinding.LOOKAHEAD = { share = 0.5, min = 260, max = 1200 }
pathfinding.debugOverlay = false

local SQRT2 = 1.4142135623730951
local DIRS = {
  {  1,  0, 1.0   },
  { -1,  0, 1.0   },
  {  0,  1, 1.0   },
  {  0, -1, 1.0   },
  {  1,  1, SQRT2 },
  { -1,  1, SQRT2 },
  {  1, -1, SQRT2 },
  { -1, -1, SQRT2 }
}

local OVERHEAD_ONLY_BUILDINGS = {
  camNet = true,
  bofor = true,
  tent = true,
  antena = true
}

-- Placeables a soldier cannot walk through, by the game's own names, each with a few boxes that
-- follow its sprite's solid pixels: { x1, y1, x2, y2 } from the sprite's centre at the game's
-- scale 1 (size 10). The game draws a placeable centred on x, y, scaled by size / 10 and turned
-- by its rotation; solidBoxes does the same. Written by tools/sprite_footprints.py --write.
-- Infantry can walk over anything in the game itself; these are what Wayfinder routes around.
local SOLID_PLACEABLES = {
  dragonTooth = { { -29.5, -26.5, 29.5, 25.5 } },
  obstacle = { { -20, -46, 20, 46 } },
  hogBale1 = { { -21.5, -19, 18.5, 19 } },
  hogBale2 = { { -28.5, -29.5, 23.5, 33.5 } },
  hogBale3 = { { -5, -38.5, 11, 21.5 }, { -1, -38.5, 11, 41.5 }, { -9, -34.5, -5, 9.5 } },
  barricade = { { -55, -16, 57, 16 }, { -35, -20, 53, -16 }, { -59, -12, -3, 20 } },
  cartBarricade = { { -16.5, -102.5, 43.5, 129.5 }, { -32.5, -150.5, 23.5, -42.5 }, { -48.5, 45.5, -16.5, 97.5 }, { 7.5, 121.5, 51.5, 165.5 } },
  barrelWall1 = { { -30.5, -72, 30.5, 73 } },
  barrelWall2 = { { -38.5, -60.5, 40.5, 59.5 } },
  brestWall = { { -20.5, -100, 20.5, 100 } },
  achWall = { { -7, -50, 7, 50 } },
  fence1 = { { -3.5, -49, 7.5, 47 } },
  fence2 = { { -9, -50.5, 9, 50.5 } },
  fence3 = { { -13, -50, 13, 49 } },
  palisade = { { -16.5, -28.5, 16.5, 28.5 } },
  car = { { -63.5, -36, 63.5, 36 } },
  tanker = { { -52, -69, 52, 69 } },
  civilianTruck1 = { { -120.5, -317, 120.5, 317 } },
  tractor = { { -55.5, -57.5, -3.5, 61.5 }, { -55.5, -17.5, 72.5, 14.5 }, { 36.5, -33.5, 68.5, 34.5 }, { -71.5, -61.5, -7.5, -25.5 } },
  cart = { { -45.5, -18.5, 6.5, 17.5 }, { -45.5, -10.5, 42.5, 9.5 }, { -37.5, -26.5, -5.5, 25.5 } },
  bigCart = { { -63, -29.5, 1, 29.5 }, { -63, -13.5, 17, 14.5 } },
  cisternWagon = { { -58, -174.5, 57, 173.5 } },
  trainArmored = { { -51, -188.5, 49, 188.5 } },
  cannon = { { -31, -111, 29, 33 }, { -99, -67, 97, -43 }, { -15, -183, 17, -111 }, { 69, -127, 85, 21 }, { 21, 45, 33, 191 }, { -83, -127, -71, 25 }, { -35, 137, -7, 185 } },
  radarBase = { { 41, 1, 61, 65 }, { -19, -15, 17, 17 }, { -63, -31, -35, 1 }, { 13, 5, 65, 29 }, { -39, 17, -23, 37 } },
  radarBase2 = { { 41, 1, 61, 65 }, { -19, -15, 17, 17 }, { -63, -31, -35, 1 }, { 13, 5, 65, 29 }, { -39, 17, -23, 37 } },
  brickStack = { { -42, -56, 41, 64 } },
  woodPile1 = { { -81, -24.5, 81, 24.5 } },
  plankPile = { { -83, -14, 85, 18 } },
  hayStack = { { -38, -16.5, 40, 16.5 } },
  hayBale = { { -13.5, -14, 14.5, 14 } },
  crate1 = { { -16.5, -17.5, 16.5, 16.5 } },
  crate2 = { { -14, -12.5, 13, 12.5 } },
  crate3 = { { -24, -10, 24, 10 } },
  crate4 = { { -25.5, -13.5, 24.5, 12.5 } },
  crate5 = { { -15.5, -24, 15.5, 24 } },
  crate6 = { { -17.5, -16.5, 17.5, 16.5 } },
  barrel1 = { { -10, -13.5, 10, 13.5 } },
  barrel2 = { { -10, -11.5, 10, 11.5 } },
  wheelBarrow = { { -29.5, -11, 28.5, 10 } },
  tomb1 = { { -8, -19.5, 8, 19.5 } },
  tomb2 = { { -10.5, -26.5, 10.5, 26.5 } },
  tomb3 = { { -26, -26, 26, 26 } },
  tomb4 = { { -61.5, -27, 61.5, 27 } },
  tomb7 = { { -31, -15.5, 45, 16.5 }, { -47, -11.5, 51, 12.5 }, { -11, -19.5, 33, 20.5 } },
  tomb8 = { { -48, -17, 48, 17 } },
}
pathfinding.SOLID_PLACEABLES = SOLID_PLACEABLES

-- Kinds of solid object, each with its own collision switch (config.toml, under Fine Tuned
-- Collisions). A kind that does not stop soldiers is still something paths prefer to go
-- round (VAULT_COST), and vehicles still go round it. Low walls and fences are off by
-- default: the game lays them in lines across the map, as cover to climb over.
pathfinding.COLLISION_KINDS = {
  { alias = "collideDragonTeethEnabled", default = true, names = { "dragonTooth" } },
  { alias = "collideHedgehogsEnabled", default = true, names = { "obstacle", "hogBale1", "hogBale2", "hogBale3" } },
  { alias = "collideBarricadesEnabled", default = true, names = { "barricade", "cartBarricade" } },
  { alias = "collideLowWallsEnabled", default = false, names = { "brestWall", "achWall", "barrelWall1", "barrelWall2" } },
  { alias = "collideFencesEnabled", default = false, names = { "fence1", "fence2", "fence3" } },
  { alias = "collidePalisadesEnabled", default = true, names = { "palisade" } },
  { alias = "collideVehiclesEnabled", default = true, names = { "car", "tanker", "civilianTruck1", "tractor", "cart", "bigCart", "cisternWagon", "trainArmored" } },
  { alias = "collideCannonsEnabled", default = true, names = { "cannon" } },
  { alias = "collideRadarEnabled", default = true, names = { "radarBase", "radarBase2" } },
  { alias = "collideStacksEnabled", default = true, names = { "brickStack", "woodPile1", "plankPile" } },
  { alias = "collideHayEnabled", default = true, names = { "hayStack", "hayBale" } },
  { alias = "collideCratesEnabled", default = true, names = { "crate1", "crate2", "crate3", "crate4", "crate5", "crate6", "barrel1", "barrel2", "wheelBarrow" } },
  { alias = "collideTombsEnabled", default = true, names = { "tomb1", "tomb2", "tomb3", "tomb4", "tomb7", "tomb8" } },
}
local KIND_OF = {}
for _, kind in ipairs(pathfinding.COLLISION_KINDS) do
  for _, name in ipairs(kind.names) do KIND_OF[name] = kind end
end
pathfinding.VAULT_COST = 6.0          -- an object soldiers may cross: crossed when going round costs more
pathfinding.BUILDING_COST = 0.85      -- a building's floor on a path through it: as cover, a little less than
                                      -- open ground, since the game walks soldiers through buildings

local navGrid = {
  originX = -256,
  originY = 0,
  cols = 60,
  rows = 23,
  cellSize = 16,
  baseCosts = {},       -- flat array [1 .. cols*rows], <0 = impassable, MARGIN_COST = next to it
  buildingIds = {},     -- flat array [1 .. cols*rows], >0 = building index
  treeIds = {},         -- flat array [1 .. cols*rows], >0 = forest tree index
  treeTrunkIds = {},    -- flat array [1 .. cols*rows], >0 = solid trunk center
  vehicleBlocked = {},  -- flat array [1 .. cols*rows], true = blocked for vehicles
  alliedMineCost = {},  -- flat array [1 .. cols*rows], penalty for detected/allied mines
  axisMineCost = {},    -- flat array [1 .. cols*rows], penalty for detected/axis mines
  lastSyncTime = -999,
  dirty = true
}

local workerThread = nil
local reqChannel = nil
local resChannel = nil
local nextAsyncReqId = 1
-- The grid version the worker thread holds. A path request carries only the unit's own
-- details; the grid is sent again only after it was rebuilt.
local sentGridVersion = -1
local pendingUnitsByReqId = {}
-- unit -> request id it is waiting for. Kept beside the unit, not on it, so it is never saved.
local pendingReqByUnit = setmetatable({}, { __mode = "k" })
-- unit -> { x, y } of the last destination checked by findSafeDestination.
local checkedGoal = setmetatable({}, { __mode = "k" })
-- unit -> true when its path ends short of the destination (none goes all the way).
local partialPath = setmetatable({}, { __mode = "k" })
-- unit -> { x, y }: the destination it walks straight to across what is in the way, as the
-- game lets it, after a path that ends short.
local crossing = setmetatable({}, { __mode = "k" })

local function settingOn(alias)
  -- Mod Settings mirror a checkbox to player.option_<alias> as 1 or 0. Unset means on.
  return not (player and player["option_" .. alias] == 0)
end

-- A checkbox with its own default when unset.
local function setting(alias, default)
  local v = player and player["option_" .. alias]
  if v == nil then return default end
  return v == 1 or v == true
end

--- Whether solid objects of this placeable name stop infantry, by the collision options.
function pathfinding.collides(name)
  local kind = KIND_OF[name]
  if not kind or not setting("infantryCollisionEnabled", true) then return false end
  return setting(kind.alias, kind.default)
end

-- ----------------------------------------------------------------------------
-- The player's own soldiers
-- ----------------------------------------------------------------------------
-- unit -> true when the player's last move order to the soldier was a Direct Move (the key
-- held): straight to the spot, no detours. Kept beside the unit, never saved.
local directOrder = setmetatable({}, { __mode = "k" })

-- The keybind held while giving a Direct Move order (config.toml).
pathfinding.DIRECT_MOVE_ACTION = "wayfinder_direct_move"

local function isPlayerSoldier(unit)
  return unit.faction == "allied" and unit.playerControlled == 1
    and unit.turret == nil and unit.pivotSpeed == nil
end

--- Whether the unit walks its order straight, as in the game, with no detour and no
--- shifted destination: a player's soldier when "Pathfinding For Your Soldiers" is off, or
--- one whose last order was a Direct Move. The enemy and allied AI always use pathfinding.
function pathfinding.movesDirect(unit)
  if not unit or not isPlayerSoldier(unit) then return false end
  return directOrder[unit] == true or not settingOn("playerPathfindingEnabled")
end

--- Whether Wayfinder leads this soldier along a path this frame.
function pathfinding.steers(unit)
  return (unit.onFire or 0) == 0 and (player.landed == nil or player.landed == 1)
    and settingOn("pathfindingEnabled") and not pathfinding.movesDirect(unit)
end

-- Inside a fire, by the game's own reach (size times 75 px, plus its 10 px margin).
local function standsInFire(p, unit)
  for _, f in ipairs(p.fire or {}) do
    if (f.size or 0) > 0 and (not f.burnTime or f.burnTime > 0) then
      local r = f.size * 75 + 10
      if (unit.x - f.x) ^ 2 + (unit.y - f.y) ^ 2 < r * r then return true end
    end
  end
  return false
end

local function directKeyHeld()
  local input = QM and QM.Input
  return input ~= nil and input.isDown ~= nil and input.isDown(pathfinding.DIRECT_MOVE_ACTION) == true
end

--- Just before the game hands out a move order: the soldiers about to get it, and whether
--- the Direct Move key is held.
function pathfinding.captureOrder()
  local order = { direct = directKeyHeld() }
  local troops = player and player.deployedTroops
  if troops then
    for i = 1, #troops do
      local t = troops[i]
      if t.selected and (t.onFire or 0) <= 0 then order[#order + 1] = t end
    end
  end
  return order
end

--- Just after: every soldier the order went to (the game deselects them) walks it straight
--- or by path, by whether the key was held.
function pathfinding.afterOrder(order)
  if not order or (altMove or 0) ~= 0 then return end
  for i = 1, #order do
    local t = order[i]
    if not t.selected then
      directOrder[t] = order.direct or nil
    end
  end
end

-- How far from a fire a unit is kept: the game burns a soldier within size * 75 px of a
-- fire (fires grow to size 2, 150 px); a margin keeps paths between grid cells clear too.
function pathfinding.fireRadius(f)
  return math.max(34, (f.size or 0.5) * 75 + 16)
end

pathfinding.stats = {
  syncCount = 0,
  pathsComputed = 0,
  directPaths = 0,
  asyncJobsSent = 0,
  asyncJobsCompleted = 0,
  lastRebuildMs = 0
}

function pathfinding.worldToGrid(wx, wy)
  local cs = navGrid.cellSize
  local c = math.floor(((wx or 0) - navGrid.originX) / cs) + 1
  local r = math.floor(((wy or 0) - navGrid.originY) / cs) + 1
  if c < 1 then c = 1 elseif c > navGrid.cols then c = navGrid.cols end
  if r < 1 then r = 1 elseif r > navGrid.rows then r = navGrid.rows end
  return c, r
end

function pathfinding.gridToWorld(c, r)
  local cs = navGrid.cellSize
  return navGrid.originX + (c - 0.5) * cs, navGrid.originY + (r - 0.5) * cs
end

local function cellIndex(c, r)
  return (r - 1) * navGrid.cols + c
end

local function canCutWire(unit)
  if not unit then return false end
  if (unit.wireCutter or 0) > 0 or (unit.toolBox or 0) > 0 then
    return true
  end
  if unit.spec == "engy" or unit.spec == "sapper" then
    return true
  end
  return false
end

-- The map's height: the game's 720, or a taller map type's.
local function mapHeight()
  return math.max(720, player and tonumber(player.qmMapHeight or player.mapHeight) or 720)
end

-- A building's box on the map (x1, y1, x2, y2), or nil when it is destroyed or only
-- overhead (OVERHEAD_ONLY_BUILDINGS).
local function getBuildingFootprint(b, bIndex)
  if not b or OVERHEAD_ONLY_BUILDINGS[b.name or ""] then
    return nil
  end
  if (b.destroyed or 0) >= 1 then
    return nil
  end

  -- The ground area with the same cheeseID is the building's floor.
  if player and player.groundType and b.cheeseID then
    for u = 1, #player.groundType do
      local g = player.groundType[u]
      if g and g.cheeseID == b.cheeseID then
        if (g.width or 0) > 0 and (g.length or 0) > 0 then
          return g.x, g.y, g.x + g.width, g.y + g.length
        elseif (g.radius or 0) > 0 then
          local rad = g.radius * 0.65
          return g.x - rad, g.y - rad, g.x + rad, g.y + rad
        end
      end
    end
  end

  -- Otherwise the building's own size: width and length, else its radius.
  local bx = b.x or 0
  local by = b.y or 0
  local bw = b.width or 0
  local bl = b.length or b.height or 0
  if bw > 0 and bl > 0 then
    -- x, y is the centre unless centered is false.
    if b.centered == false then
      return bx, by, bx + bw, by + bl
    else
      return bx - bw * 0.5, by - bl * 0.5, bx + bw * 0.5, by + bl * 0.5
    end
  end

  local rad = (b.radius or 90) * 0.45
  if rad < 28 then rad = 28 end
  if rad > 140 then rad = 140 end
  return bx - rad, by - rad, bx + rad, by + rad
end

-- A box w by h centred on cx, cy and turned by rot, as upright boxes { x1, y1, x2, y2 } added to
-- out: the game's steering knows only those. A long one that lies at an angle is cut along its
-- length, so its boxes keep close to it.
local function uprightBoxes(cx, cy, w, h, rot, out)
  local cosR, sinR = math.cos(rot), math.sin(rot)
  local n = 1
  if math.abs(math.sin(2 * rot)) > 0.1 then
    n = math.min(8, math.ceil(math.max(w, h) / math.max(math.min(w, h), 20)))
  end
  local along = w >= h
  local pw, ph = along and w / n or w, along and h or h / n
  local hx = (pw * math.abs(cosR) + ph * math.abs(sinR)) / 2
  local hy = (pw * math.abs(sinR) + ph * math.abs(cosR)) / 2
  for k = 1, n do
    local d = (k - (n + 1) / 2) * (along and pw or ph)
    local x = cx + d * (along and cosR or -sinR)
    local y = cy + d * (along and sinR or cosR)
    out[#out + 1] = { x - hx, y - hy, x + hx, y + hy }
  end
  return out
end

--- What is solid of a placeable, as upright boxes on the map; none for one that is not solid.
function pathfinding.solidBoxes(p, out)
  out = out or {}
  local scale, rot = (tonumber(p.size) or 10) / 10, p.rotation or 0
  local cosR, sinR = math.cos(rot), math.sin(rot)
  for _, b in ipairs(SOLID_PLACEABLES[p.name or ""] or {}) do
    local x, y = (b[1] + b[3]) / 2 * scale, (b[2] + b[4]) / 2 * scale
    uprightBoxes(p.x + x * cosR - y * sinR, p.y + x * sinR + y * cosR, (b[3] - b[1]) * scale, (b[4] - b[2]) * scale, rot, out)
  end
  return out
end

-- The game parks what it takes off the map at 10000, 10000.
local function onMap(p)
  return p.x and p.y and not (p.x == 10000 and p.y == 10000)
end

-- A structure zone (QM.Structures) as upright boxes.
local function zoneBoxes(z, out)
  local q = z.pts
  if q and #q == 4 then
    local w = math.sqrt((q[2][1] - q[1][1]) ^ 2 + (q[2][2] - q[1][2]) ^ 2)
    local h = math.sqrt((q[3][1] - q[2][1]) ^ 2 + (q[3][2] - q[2][2]) ^ 2)
    return uprightBoxes((q[1][1] + q[3][1]) / 2, (q[1][2] + q[3][2]) / 2, w, h, math.atan2(q[2][2] - q[1][2], q[2][1] - q[1][1]), out)
  end
  out[#out + 1] = { z.minx, z.miny, z.maxx, z.maxy }
  return out
end

--- The walls of buildings, bunkers and ruins, and the furniture in them, while Building Walls
--- And Cover is on. Profiles draw a wall whole and its doors over it: the doors are cut out.
function pathfinding.wallBoxes()
  local S = QM and QM.Structures
  if not (S and S.zones) or not setting("structuresEnabled", false) then return {} end
  local out, doors = {}, {}
  for _, z in ipairs(S.zones()) do
    if z.move and (z.kind == "door" or z.kind == "opening" or z.kind == "closed_door") then
      doors[z.object] = doors[z.object] or {}
      zoneBoxes(z, doors[z.object])
    end
  end
  for _, z in ipairs(S.zones({ blocks = "move" })) do
    local boxes = zoneBoxes(z, {})
    if z.kind == "wall" then
      for _, d in ipairs(doors[z.object] or {}) do
        local left = {}
        for _, b in ipairs(boxes) do
          if d[3] <= b[1] or d[1] >= b[3] or d[4] <= b[2] or d[2] >= b[4] then
            left[#left + 1] = b
          elseif d[3] - d[1] >= d[4] - d[2] then
            if d[1] - b[1] > 1 then left[#left + 1] = { b[1], b[2], d[1], b[4] } end
            if b[3] - d[3] > 1 then left[#left + 1] = { d[3], b[2], b[3], b[4] } end
          else
            if d[2] - b[2] > 1 then left[#left + 1] = { b[1], b[2], b[3], d[2] } end
            if b[4] - d[4] > 1 then left[#left + 1] = { b[1], d[4], b[3], b[4] } end
          end
        end
        boxes = left
      end
    end
    for _, b in ipairs(boxes) do out[#out + 1] = b end
  end
  return out
end

-- How far from a mine a soldier who knows of it keeps.
local function mineRadius(m) return math.max(35, (m.radius or 25) + 10) end

-- Builds the grid from the map as it is now.
function pathfinding.rebuildGrid()
  if not player then return end
  local t0 = love.timer and love.timer.getTime() or 0

  local cs = pathfinding.CELL_SIZE
  local minX = -256
  local maxX = math.max(1600, (player.endLine or 1280) + 640)
  if player.mapWidth and player.mapWidth > maxX then
    maxX = player.mapWidth + 256
  end
  local minY = 0
  -- Mazocore builds its map ahead of the squad.
  if type(player.mazocore) == "table" and tonumber(player.mazocore.generated) then
    maxX = math.max(maxX, player.mazocore.generated + 256)
  end
  local maxY = mapHeight()

  local cols = math.max(10, math.ceil((maxX - minX) / cs))
  local rows = math.max(10, math.ceil((maxY - minY) / cs))

  navGrid.originX = minX
  navGrid.originY = minY
  -- What a building cell costs on a path through it; false when paths may only enter the
  -- building they start or end in.
  navGrid.throughBuildingCost = setting("pathThroughBuildingsEnabled", true) and pathfinding.BUILDING_COST or false
  navGrid.cols = cols
  navGrid.rows = rows
  navGrid.cellSize = cs

  local baseCosts = navGrid.baseCosts
  local buildingIds = navGrid.buildingIds
  local treeIds = navGrid.treeIds
  local treeTrunkIds = navGrid.treeTrunkIds
  local vehicleBlocked = navGrid.vehicleBlocked
  local alliedMineCost = navGrid.alliedMineCost
  local axisMineCost = navGrid.axisMineCost
  local totalCells = cols * rows

  for i = 1, totalCells do
    baseCosts[i] = 1.0
    buildingIds[i] = 0
    treeIds[i] = 0
    treeTrunkIds[i] = 0
    vehicleBlocked[i] = false
    alliedMineCost[i] = 0
    axisMineCost[i] = 0
  end

  -- Every cell in a box, in map coordinates.
  local function markRect(x1, y1, x2, y2, fn)
    local c1 = math.max(1, math.floor((x1 - minX) / cs) + 1)
    local c2 = math.min(cols, math.floor((x2 - minX) / cs) + 1)
    local r1 = math.max(1, math.floor((y1 - minY) / cs) + 1)
    local r2 = math.min(rows, math.floor((y2 - minY) / cs) + 1)
    for r = r1, r2 do
      local rowOffset = (r - 1) * cols
      for c = c1, c2 do
        fn(rowOffset + c, c, r)
      end
    end
  end

  -- Every cell whose centre is in a circle.
  local function markCircle(cx, cy, radius, fn)
    if not cx or not cy or not radius or radius <= 0 then return end
    local r2 = radius * radius
    local c1 = math.max(1, math.floor((cx - radius - minX) / cs) + 1)
    local c2 = math.min(cols, math.floor((cx + radius - minX) / cs) + 1)
    local row1 = math.max(1, math.floor((cy - radius - minY) / cs) + 1)
    local row2 = math.min(rows, math.floor((cy + radius - minY) / cs) + 1)
    for r = row1, row2 do
      local wy = minY + (r - 0.5) * cs
      local dy2 = (wy - cy) * (wy - cy)
      local rowOffset = (r - 1) * cols
      for c = c1, c2 do
        local wx = minX + (c - 0.5) * cs
        if (wx - cx) * (wx - cx) + dy2 <= r2 then
          fn(rowOffset + c, c, r)
        end
      end
    end
  end

  -- Every cell whose centre is in an upright box widened by pad. A cell's share decides, not its
  -- edge, so a way a soldier fits through stays open; a wall thinner than a cell counts as one
  -- cell thick, so it has no holes.
  local function markBox(b, pad, fn)
    local half = cs * 0.5
    local cx, cy = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
    local x1, x2 = math.min(b[1], cx - half) - pad, math.max(b[3], cx + half) + pad
    local y1, y2 = math.min(b[2], cy - half) - pad, math.max(b[4], cy + half) + pad
    local c1 = math.max(1, math.ceil((x1 - minX) / cs + 0.5))
    local c2 = math.min(cols, math.floor((x2 - minX) / cs + 0.5))
    local r1 = math.max(1, math.ceil((y1 - minY) / cs + 0.5))
    local r2 = math.min(rows, math.floor((y2 - minY) / cs + 0.5))
    for r = r1, r2 do
      local rowOffset = (r - 1) * cols
      for c = c1, c2 do fn(rowOffset + c, c, r) end
    end
  end

  -- Trees: the canopy costs a little more, the trunk more again and stops vehicles.
  if player.forest then
    for i = 1, #player.forest do
      local f = player.forest[i]
      if f and f.x and f.y then
        local canopyRad = (f.radius or 50) * 0.80
        local trunkRad = (f.type == 8 and (f.radius or 50) * 0.25 or (f.radius or 50) * 0.35)
        markCircle(f.x, f.y, canopyRad, function(idx)
          treeIds[idx] = i
          if baseCosts[idx] > 0 and baseCosts[idx] < 2.5 then
            baseCosts[idx] = 2.5
          end
        end)
        markCircle(f.x, f.y, trunkRad, function(idx)
          treeTrunkIds[idx] = i
          vehicleBlocked[idx] = true
          if baseCosts[idx] > 0 and baseCosts[idx] < 4.8 then
            baseCosts[idx] = 4.8
          end
        end)
      end
    end
  end

  -- Ground areas: wire, kill zones, water, mud, slopes, cover and building floors.
  if player.groundType then
    for u = 1, #player.groundType do
      local g = player.groundType[u]
      if g and g.x and g.y then
        local gname = g.name or ""
        local gcov = g.cover or 0
        local gslow = (g.slowy == "yes") or ((g.incline or 0) ~= 0)

        local applyCell = function(idx)
          if baseCosts[idx] < 0 then return end

          if gname == "wire" or gname == "entanglement" then
            if baseCosts[idx] < 6.5 then baseCosts[idx] = 6.5 end
          elseif gname == "killZone" then
            if baseCosts[idx] < 3.5 then baseCosts[idx] = 3.5 end
          elseif gname == "water" then
            -- Water: slower for infantry, closed to vehicles.
            if baseCosts[idx] < 2.2 then baseCosts[idx] = 2.2 end
            vehicleBlocked[idx] = true
          elseif gslow or gname == "mud" then
            if baseCosts[idx] < 2.0 then baseCosts[idx] = 2.0 end
          elseif gcov > 0 then
            -- Trenches, craters, sandbags, bunkers
            if gname == "concrete" and gcov > 40 then
              -- A concrete bunker is a building.
              vehicleBlocked[idx] = true
              if buildingIds[idx] == 0 then
                buildingIds[idx] = 10000 + u
              end
            elseif gname == "wood" and (g.width or 0) ~= 89 then
              -- So is a wooden building floor.
              vehicleBlocked[idx] = true
              if buildingIds[idx] == 0 then
                buildingIds[idx] = 20000 + u
              end
            else
              -- Field cover (trench, crater, foxhole, sandbag) costs less than open ground.
              if baseCosts[idx] == 1.0 or baseCosts[idx] == 1.30 then
                baseCosts[idx] = 0.85
              end
            end
          end
        end

        if (g.radius or 0) > 0 then
          markCircle(g.x, g.y, g.radius, applyCell)
        elseif (g.width or 0) > 0 and (g.length or 0) > 0 then
          markRect(g.x, g.y, g.x + g.width, g.y + g.length, applyCell)
        end
      end
    end
  end

  -- Buildings, with 6 px round each.
  if player.buildings then
    for i = 1, #player.buildings do
      local b = player.buildings[i]
      local x1, y1, x2, y2 = getBuildingFootprint(b, i)
      if x1 then
        markRect(x1 - 6, y1 - 6, x2 + 6, y2 + 6, function(idx)
          vehicleBlocked[idx] = true
          buildingIds[idx] = i
        end)
      end
    end
  end

  -- Rocks: the game lets soldiers stand on them (stepOnRock), so only vehicles go around,
  -- within the game's own rock radius.
  if player.rocks then
    for i = 1, #player.rocks do
      local r = player.rocks[i]
      if r and r.x and r.y then
        markCircle(r.x, r.y, (50 * (r.size or 10)) / 10, function(idx)
          vehicleBlocked[idx] = true
        end)
      end
    end
  end

  -- Placeables: solid objects by their sprites, and wire. An object that stops soldiers is
  -- impassable, with a costly margin round it; one they may cross costs VAULT_COST. What stops
  -- them is kept as boxes too, for the game's steering (syncObstacles).
  local blocking = {}
  navGrid.blocking = blocking
  local pad = pathfinding.BODY_RADIUS
  local marginCost = pathfinding.MARGIN_COST
  local vaultCost = pathfinding.VAULT_COST
  local function vehicleOnly(idx) vehicleBlocked[idx] = true end
  local function margin(idx)
    if baseCosts[idx] > 0 and baseCosts[idx] < marginCost then baseCosts[idx] = marginCost end
  end
  local function core(idx) baseCosts[idx] = -1 end
  local function vault(idx)
    if baseCosts[idx] > 0 and baseCosts[idx] < vaultCost then baseCosts[idx] = vaultCost end
  end
  local function block(b)
    blocking[#blocking + 1] = b
    markBox(b, pathfinding.VEHICLE_RADIUS, vehicleOnly)
    markBox(b, pad, margin)
    markBox(b, 0, core)
  end
  if player.placeables then
    local collides = {}
    for name in pairs(SOLID_PLACEABLES) do collides[name] = pathfinding.collides(name) end
    for i = 1, #player.placeables do
      local p = player.placeables[i]
      if p and onMap(p) then
        local pname = p.name or ""
        if SOLID_PLACEABLES[pname] then
          for _, b in ipairs(pathfinding.solidBoxes(p)) do
            if collides[pname] then
              block(b)
            else
              markBox(b, pathfinding.VEHICLE_RADIUS, vehicleOnly)
              markBox(b, 0, vault)
            end
          end
        elseif pname == "barbWire" or pname == "entanglement" then
          markCircle(p.x, p.y, p.radius or 36, function(idx)
            if baseCosts[idx] > 0 and baseCosts[idx] < 6.5 then
              baseCosts[idx] = 6.5
            end
          end)
        end
      end
    end
  end
  for _, b in ipairs(pathfinding.wallBoxes()) do block(b) end

  -- Burning fires.
  if player.fire then
    for i = 1, #player.fire do
      local f = player.fire[i]
      if f and f.x and f.y and (f.burnTime == nil or f.burnTime > 0) then
        markCircle(f.x, f.y, pathfinding.fireRadius(f), function(idx)
          if baseCosts[idx] > 0 and baseCosts[idx] < 18.0 then
            baseCosts[idx] = 18.0
          end
        end)
      end
    end
  end

  -- Mines: each side's own mines, and every spotted (flagged) mine, are costly for that side.
  if player.mineField then
    for i = 1, #player.mineField do
      local m = player.mineField[i]
      if m and onMap(m) then
        local isFlagged = (m.flagged or 0) > 0
        local isAllied = (m.faction == "allied")
        local isAxis = (m.faction == "axis")
        local mrad = mineRadius(m)

        if isFlagged or isAllied then
          markCircle(m.x, m.y, mrad, function(idx)
            if alliedMineCost[idx] < 28.0 then
              alliedMineCost[idx] = 28.0
            end
          end)
        end

        if isFlagged or isAxis then
          markCircle(m.x, m.y, mrad, function(idx)
            if axisMineCost[idx] < 28.0 then
              axisMineCost[idx] = 28.0
            end
          end)
        end
      end
    end
  end

  navGrid.dirty = false
  navGrid.version = (navGrid.version or 0) + 1 -- the worker thread is sent the grid once per version
  navGrid.lastSyncTime = (player and player.missionTime) or 0
  pathfinding.stats.syncCount = pathfinding.stats.syncCount + 1
  if love.timer then
    pathfinding.stats.lastRebuildMs = (love.timer.getTime() - t0) * 1000
  end
end


local OWNER = "wayfinder"
local listedFor, listedAs -- the battle and what is on QM.Obstacles for it

--- Puts what stops soldiers on QuarterMaster's list of obstacles, and the mines each side knows
--- of, so the game's own steering goes round them. Does nothing while they are the same.
function pathfinding.syncObstacles()
  local O = QM and QM.Obstacles
  if not (O and player) then return end
  local on = settingOn("pathfindingEnabled")
  local want, key = {}, { on and 1 or 0 }
  if on then
    for _, b in ipairs(navGrid.blocking or {}) do
      want[#want + 1] = { box = b, tag = "wayfinder:object" }
      key[#key + 1] = math.floor(b[1]) .. "," .. math.floor(b[2]) .. "," .. math.floor(b[3])
    end
    for _, m in ipairs(player.mineField or {}) do
      if onMap(m) then
        local side = nil
        if (m.flagged or 0) <= 0 then side = m.faction end
        want[#want + 1] = { x = m.x, y = m.y, r = mineRadius(m), side = side, tag = "wayfinder:mine" }
        key[#key + 1] = math.floor(m.x) .. "," .. math.floor(m.y) .. tostring(side)
      end
    end
  end
  key = table.concat(key, ";")
  if listedFor == player and listedAs == key then return end
  listedFor, listedAs = player, key
  O.clear(OWNER)
  for _, e in ipairs(want) do O.add(e, OWNER) end
  O.configure({ player_soldiers = on, lookahead = on and pathfinding.LOOKAHEAD or false })
end

-- The nearest point to (wx, wy), up to 96 px away, that is on the map, out of fire and
-- walkable at low cost; (wx, wy) itself when there is none.
function pathfinding.findSafeDestination(wx, wy, unit)
  if not wx or not wy then return wx, wy end
  pathfinding.ensureSynced(false)

  local maxX = (player and player.endLine) and (player.endLine + 200) or 2000
  local maxY = mapHeight()

  local function isPointSafe(x, y)
    if x < 16 or x > maxX or y < 18 or y > (maxY - 18) then
      return false
    end

    if player and player.fire then
      for i = 1, #player.fire do
        local f = player.fire[i]
        if f and f.x and f.y and (f.burnTime == nil or f.burnTime > 0) then
          local rad = pathfinding.fireRadius(f)
          if (x - f.x)^2 + (y - f.y)^2 < (rad * rad) then
            return false
          end
        end
      end
    end

    -- A cost under 5 rules out wire, fire, mines and solid objects.
    local walkable, cost = pathfinding.isWalkableWorld(x, y, unit)
    return walkable and cost and cost < 5.0
  end

  if isPointSafe(wx, wy) then
    return wx, wy
  end

  -- Rings 16 px apart, out to 96 px.
  for rad = 16, 96, 16 do
    local steps = math.max(8, math.floor((2 * math.pi * rad) / 16))
    for i = 0, steps - 1 do
      local ang = (i / steps) * 2 * math.pi
      local candX = wx + math.cos(ang) * rad
      local candY = wy + math.sin(ang) * rad
      if isPointSafe(candX, candY) then
        return candX, candY
      end
    end
  end

  return wx, wy
end

-- A cheap summary of what the grid is built from that changes during a battle. The grid is
-- rebuilt, and sent to the worker again, only when it differs: at 16 px a grid is large.
local function worldSignature()
  local h = 0
  local function mix(v) h = (h * 31 + v) % 2147483647 end
  mix(player.placeables and #player.placeables or 0)
  mix(player.buildings and #player.buildings or 0)
  mix(player.groundType and #player.groundType or 0)
  mix(player.forest and #player.forest or 0)
  mix(player.rocks and #player.rocks or 0)
  for _, p in ipairs(player.placeables or {}) do
    if SOLID_PLACEABLES[p.name or ""] and p.x and p.y then mix(math.floor(p.x * 7 + p.y + (tonumber(p.size) or 10))) end
  end
  if setting("structuresEnabled", false) then
    local walls = pathfinding.wallBoxes()
    mix(#walls)
    for _, b in ipairs(walls) do mix(math.floor(b[1] * 7 + b[2])) end
  end
  mix(settingOn("pathfindingEnabled") and 1 or 0)
  mix(math.floor(type(player.mazocore) == "table" and tonumber(player.mazocore.generated) or 0))
  mix(math.floor(player.endLine or 0))
  mix(setting("infantryCollisionEnabled", true) and 1 or 0)
  mix(setting("pathThroughBuildingsEnabled", true) and 1 or 0)
  for _, kind in ipairs(pathfinding.COLLISION_KINDS) do mix(setting(kind.alias, kind.default) and 1 or 0) end
  local fires = player.fire
  if fires then
    for i = 1, #fires do
      local f = fires[i]
      if f.burnTime == nil or f.burnTime > 0 then
        mix(math.floor((f.x or 0) + (f.y or 0) * 7 + (f.size or 0) * 1000))
      end
    end
  end
  local mines = player.mineField
  if mines then
    for i = 1, #mines do
      local m = mines[i]
      if (m.flagged or 0) > 0 then mix(math.floor((m.x or 0) + (m.y or 0) * 7)) end
    end
  end
  local buildings = player.buildings
  if buildings then
    for i = 1, #buildings do
      if (buildings[i].destroyed or 0) >= 1 then mix(i) end
    end
  end
  return h
end

function pathfinding.ensureSynced(force)
  if not player then return end
  local now = player.missionTime or 0
  if force or navGrid.dirty or navGrid.player ~= player then
    navGrid.player = player
    navGrid.signature = worldSignature()
    pathfinding.rebuildGrid()
  elseif math.abs(now - navGrid.lastSyncTime) >= 0.75 then
    local sig = worldSignature()
    if sig ~= navGrid.signature then
      navGrid.signature = sig
      pathfinding.rebuildGrid()
    else
      navGrid.lastSyncTime = now
    end
  end
end

function pathfinding.markDirty()
  navGrid.dirty = true
end

function pathfinding.invalidateHazards()
  navGrid.dirty = true
  if player then
    if player.deployedTroops then
      for i = 1, #player.deployedTroops do
        local u = player.deployedTroops[i]
        if u then
          u._pfRecheckTimer = 0
          u.pathQueue = nil
        end
      end
    end
    if player.deployedVehicles then
      for i = 1, #player.deployedVehicles do
        local v = player.deployedVehicles[i]
        if v then
          v._pfRecheckTimer = 0
          v.pathQueue = nil
        end
      end
    end
  end
end

-- What a cell costs this unit; -1 when it cannot enter. The building the unit starts or
-- ends in is cheap, and with the goal among trees, trees are too.
-- The worker thread has its own copy of these rules (unitCellCost in _THREAD_CODE); keep
-- the two alike. tests/wayfinder_test.lua compares them.
local function getEffectiveCellCost(idx, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
  local base = navGrid.baseCosts[idx] or 1.0
  if base < 0 then
    return -1
  end
  if isVehicle and navGrid.vehicleBlocked[idx] then
    return -1
  end

  local bId = navGrid.buildingIds[idx] or 0
  if bId > 0 then
    if isVehicle then
      return -1
    end
    -- The building the soldier starts in or is sent to costs as cover does.
    if bId == startBldId or bId == goalBldId then
      if base < 6.0 then
        return 0.85
      end
    elseif navGrid.throughBuildingCost then
      -- Through another building: its floor is cover on the way; wire, fire and mines in it
      -- keep their own cost.
      if base <= 1.0 then base = navGrid.throughBuildingCost end
    else
      return -1
    end
  end

  if goalInTree and navGrid.treeIds[idx] and navGrid.treeIds[idx] > 0 then
    if not isVehicle then
      if navGrid.treeTrunkIds[idx] and navGrid.treeTrunkIds[idx] > 0 then
        return 1.8
      else
        return 0.95
      end
    end
  end

  if base == 6.5 and wireCutter then
    base = 1.05
  end

  local faction = (unit and unit.faction) or "allied"
  local minePen = (faction == "axis") and (navGrid.axisMineCost and navGrid.axisMineCost[idx])
                                      or  (navGrid.alliedMineCost and navGrid.alliedMineCost[idx])
  if minePen and minePen > 0 then
    base = base + minePen
  end

  return base
end

-- Whether this unit can walk on a point, and the cell's cost. allowBuildingId is a building
-- the unit may enter; by default the one the point is in.
function pathfinding.isWalkableWorld(wx, wy, unit, allowBuildingId)
  pathfinding.ensureSynced(false)
  local c, r = pathfinding.worldToGrid(wx, wy)
  local idx = cellIndex(c, r)
  local isVehicle = unit and (unit.turret ~= nil or unit.pivotSpeed ~= nil) or false
  local bId = allowBuildingId or (navGrid.buildingIds[idx] or 0)
  local cost = getEffectiveCellCost(idx, unit, isVehicle, bId, bId, canCutWire(unit))
  return cost > 0 and cost < 15.0, cost
end

-- Whether a straight line between two cells stays clear of blocked cells and of cells
-- costing CORRIDOR_MAX_COST or more.
local function isCorridorClear(c1, r1, c2, r2, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
  local dc = c2 - c1
  local dr = r2 - r1
  -- Four looks per cell crossed, so a line does not slip past a blocked cell's corner.
  local steps = math.max(math.abs(dc), math.abs(dr)) * 4
  if steps <= 1 then return true end
  local cols = navGrid.cols
  local rows = navGrid.rows
  local maxCost = pathfinding.CORRIDOR_MAX_COST
  for s = 1, steps - 1 do
    local t = s / steps
    local cc = math.floor(c1 + dc * t + 0.5)
    local rr = math.floor(r1 + dr * t + 0.5)
    if cc < 1 or cc > cols or rr < 1 or rr > rows then
      return false
    end
    local idx = (rr - 1) * cols + cc
    local cost = getEffectiveCellCost(idx, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
    if cost < 0 or cost >= maxCost then
      return false
    end
  end
  return true
end

-- Whether a straight line between two world points stays clear, for this unit: looked at
-- every quarter cell, so the unit's exact position counts, not its cell's centre.
local function isLineClear(x1, y1, x2, y2, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
  local cs = navGrid.cellSize
  local dx, dy = x2 - x1, y2 - y1
  local steps = math.ceil(math.sqrt(dx * dx + dy * dy) / (cs * 0.25))
  local maxCost = pathfinding.CORRIDOR_MAX_COST
  for s = 0, steps do
    local t = steps > 0 and s / steps or 0
    local c, r = pathfinding.worldToGrid(x1 + dx * t, y1 + dy * t)
    local cost = getEffectiveCellCost(cellIndex(c, r), unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
    if cost < 0 or cost >= maxCost then return false end
  end
  return true
end

function pathfinding.needsDetour(x1, y1, x2, y2, unit)
  pathfinding.ensureSynced(false)
  local dx = x2 - x1
  local dy = y2 - y1
  if (dx * dx + dy * dy) < (24 * 24) then
    return false
  end
  local c1, r1 = pathfinding.worldToGrid(x1, y1)
  local c2, r2 = pathfinding.worldToGrid(x2, y2)
  local startIdx = cellIndex(c1, r1)
  local goalIdx = cellIndex(c2, r2)
  local startBldId = navGrid.buildingIds[startIdx] or 0
  local goalBldId = navGrid.buildingIds[goalIdx] or 0
  local isVehicle = unit and (unit.turret ~= nil or unit.pivotSpeed ~= nil) or false
  local wireCutter = canCutWire(unit)

  return not isCorridorClear(c1, r1, c2, r2, unit, isVehicle, startBldId, goalBldId, wireCutter)
end

local function octileHeuristic(cx, cy, gx, gy)
  local dx = math.abs(cx - gx)
  local dy = math.abs(cy - gy)
  if dx > dy then
    return (dx - dy) + SQRT2 * dy
  else
    return (dy - dx) + SQRT2 * dx
  end
end

-- The nearest cell, within NEAREST_SEARCH rings, that costs less than 5; the cell itself
-- when it already does or none is found.
local function findNearestWalkableCell(c, r, unit, isVehicle, startBldId, goalBldId, wireCutter)
  local cols = navGrid.cols
  local rows = navGrid.rows
  local idx = (r - 1) * cols + c
  local c0 = getEffectiveCellCost(idx, unit, isVehicle, startBldId, goalBldId, wireCutter)
  if c0 > 0 and c0 < 5.0 then
    return c, r
  end

  for rad = 1, pathfinding.NEAREST_SEARCH do
    local bestC, bestR, bestDist = nil, nil, math.huge
    for dr = -rad, rad do
      for dc = -rad, rad do
        if math.abs(dc) == rad or math.abs(dr) == rad then
          local nc, nr = c + dc, r + dr
          if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows then
            local nIdx = (nr - 1) * cols + nc
            local nCost = getEffectiveCellCost(nIdx, unit, isVehicle, startBldId, goalBldId, wireCutter)
            if nCost > 0 and nCost < 5.0 then
              local d2 = dc * dc + dr * dr
              if d2 < bestDist then
                bestDist = d2
                bestC, bestR = nc, nr
              end
            end
          end
        end
      end
    end
    if bestC then
      return bestC, bestR
    end
  end
  return c, r
end

-- Solves a path on the game's thread. Returns the waypoints ({ { x =, y = }, ... }) and
-- whether the path reaches the goal.
function pathfinding.computePath(startX, startY, goalX, goalY, unit)
  pathfinding.ensureSynced(false)
  pathfinding.stats.pathsComputed = pathfinding.stats.pathsComputed + 1

  goalX, goalY = pathfinding.findSafeDestination(goalX, goalY, unit)

  local cols = navGrid.cols
  local rows = navGrid.rows
  local sc, sr = pathfinding.worldToGrid(startX, startY)
  local gc, gr = pathfinding.worldToGrid(goalX, goalY)

  local rawStartIdx = cellIndex(sc, sr)
  local rawGoalIdx = cellIndex(gc, gr)
  local startBldId = navGrid.buildingIds[rawStartIdx] or 0
  local goalBldId = navGrid.buildingIds[rawGoalIdx] or 0
  local isVehicle = unit and (unit.turret ~= nil or unit.pivotSpeed ~= nil) or false
  local wireCutter = canCutWire(unit)

  local goalInTree = false
  if navGrid.treeIds[rawGoalIdx] and navGrid.treeIds[rawGoalIdx] > 0 then
    goalInTree = true
  elseif player and player.forest then
    for fi = 1, #player.forest do
      local f = player.forest[fi]
      if f and f.x and f.y then
        local dx = goalX - f.x
        local dy = goalY - f.y
        local rad = (f.radius or 50) * 0.85
        if (dx * dx + dy * dy) <= (rad * rad) then
          goalInTree = true
          break
        end
      end
    end
  end

  -- A clear straight line needs no search.
  if isCorridorClear(sc, sr, gc, gr, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree)
    and isLineClear(startX, startY, goalX, goalY, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree) then
    pathfinding.stats.directPaths = pathfinding.stats.directPaths + 1
    return { { x = goalX, y = goalY } }, true
  end

  local origGc, origGr = gc, gr
  local origSc, origSr = sc, sr
  sc, sr = findNearestWalkableCell(sc, sr, unit, isVehicle, startBldId, goalBldId, wireCutter)
  gc, gr = findNearestWalkableCell(gc, gr, unit, isVehicle, startBldId, goalBldId, wireCutter)
  local goalAdjusted = (gc ~= origGc or gr ~= origGr)

  if sc == gc and sr == gr then
    local wx, wy = goalX, goalY
    if goalAdjusted then
      wx, wy = pathfinding.gridToWorld(gc, gr)
    end
    return { { x = wx, y = wy } }, true
  end

  local startIdx = (sr - 1) * cols + sc
  local goalIdx = (gr - 1) * cols + gc

  -- Binary min-heap open set
  local heapNodes = { startIdx }
  local heapF = { octileHeuristic(sc, sr, gc, gr) }
  local heapSize = 1

  local gScore = { [startIdx] = 0 }
  local cameFrom = {}
  local closed = {}

  local function pushHeap(nodeIdx, fVal)
    heapSize = heapSize + 1
    local i = heapSize
    heapNodes[i] = nodeIdx
    heapF[i] = fVal
    while i > 1 do
      local parent = math.floor(i / 2)
      if heapF[i] < heapF[parent] then
        heapNodes[i], heapNodes[parent] = heapNodes[parent], heapNodes[i]
        heapF[i], heapF[parent] = heapF[parent], heapF[i]
        i = parent
      else
        break
      end
    end
  end

  local function popHeap()
    if heapSize == 0 then return nil end
    local topNode = heapNodes[1]
    heapNodes[1] = heapNodes[heapSize]
    heapF[1] = heapF[heapSize]
    heapNodes[heapSize] = nil
    heapF[heapSize] = nil
    heapSize = heapSize - 1
    local i = 1
    while true do
      local left = i * 2
      local right = left + 1
      local smallest = i
      if left <= heapSize and heapF[left] < heapF[smallest] then
        smallest = left
      end
      if right <= heapSize and heapF[right] < heapF[smallest] then
        smallest = right
      end
      if smallest ~= i then
        heapNodes[i], heapNodes[smallest] = heapNodes[smallest], heapNodes[i]
        heapF[i], heapF[smallest] = heapF[smallest], heapF[i]
        i = smallest
      else
        break
      end
    end
    return topNode
  end

  local maxExpansions = pathfinding.MAX_EXPANSIONS
  local expansions = 0
  local bestFallbackIdx = startIdx
  local bestFallbackH = heapF[1]

  while heapSize > 0 and expansions < maxExpansions do
    local currIdx = popHeap()
    if currIdx == goalIdx then
      bestFallbackIdx = goalIdx
      break
    end

    if not closed[currIdx] then
      closed[currIdx] = true
      expansions = expansions + 1

      local cr = math.floor((currIdx - 1) / cols) + 1
      local cc = currIdx - (cr - 1) * cols
      local currG = gScore[currIdx]

      local hNow = octileHeuristic(cc, cr, gc, gr)
      if hNow < bestFallbackH then
        bestFallbackH = hNow
        bestFallbackIdx = currIdx
      end

      for d = 1, 8 do
        local dir = DIRS[d]
        local nc = cc + dir[1]
        local nr = cr + dir[2]
        if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows then
          local nIdx = (nr - 1) * cols + nc
          if not closed[nIdx] then
            local cellCost = getEffectiveCellCost(nIdx, unit, isVehicle, startBldId, goalBldId, wireCutter)
            if cellCost > 0 then
              -- No diagonal step past the corner of a blocked cell.
              local cornerBlocked = false
              if dir[1] ~= 0 and dir[2] ~= 0 then
                local c1Cost = getEffectiveCellCost((cr - 1) * cols + nc, unit, isVehicle, startBldId, goalBldId, wireCutter)
                local c2Cost = getEffectiveCellCost((nr - 1) * cols + cc, unit, isVehicle, startBldId, goalBldId, wireCutter)
                if c1Cost < 0 or c2Cost < 0 then
                  cornerBlocked = true
                end
              end
              if not cornerBlocked then
                local tentativeG = currG + dir[3] * cellCost
                local prevG = gScore[nIdx]
                if not prevG or tentativeG < prevG then
                  gScore[nIdx] = tentativeG
                  cameFrom[nIdx] = currIdx
                  local f = tentativeG + octileHeuristic(nc, nr, gc, gr) * 0.98
                  pushHeap(nIdx, f)
                end
              end
            end
          end
        end
      end
    end
  end

  local targetIdx = cameFrom[goalIdx] and goalIdx or bestFallbackIdx
  if targetIdx == startIdx then
    return { { x = goalX, y = goalY } }, false
  end

  -- The cells from the goal, or from the cell nearest it that was reached, back to the start.
  local rawCells = {}
  local trace = targetIdx
  while trace and trace ~= startIdx do
    local tr = math.floor((trace - 1) / cols) + 1
    local tc = trace - (tr - 1) * cols
    rawCells[#rawCells + 1] = { c = tc, r = tr }
    trace = cameFrom[trace]
  end
  rawCells[#rawCells + 1] = { c = sc, r = sr }

  local ordered = {}
  for i = #rawCells, 1, -1 do
    ordered[#ordered + 1] = rawCells[i]
  end

  -- From each waypoint, on to the farthest cell a clear straight line reaches.
  local simplified = { ordered[1] }
  local anchor = 1
  local n = #ordered
  while anchor < n do
    local furthest = anchor + 1
    for probe = n, anchor + 2, -1 do
      if isCorridorClear(
        ordered[anchor].c, ordered[anchor].r,
        ordered[probe].c, ordered[probe].r,
        unit, isVehicle, startBldId, goalBldId, wireCutter
      ) then
        furthest = probe
        break
      end
    end
    simplified[#simplified + 1] = ordered[furthest]
    anchor = furthest
  end

  local waypoints = {}
  for i = 2, #simplified do
    if i == #simplified and targetIdx == goalIdx and not goalAdjusted then
      waypoints[#waypoints + 1] = { x = goalX, y = goalY }
    else
      local wx, wy = pathfinding.gridToWorld(simplified[i].c, simplified[i].r)
      waypoints[#waypoints + 1] = { x = wx, y = wy }
    end
  end

  if #waypoints == 0 then
    local wx, wy = goalX, goalY
    if goalAdjusted then
      wx, wy = pathfinding.gridToWorld(gc, gr)
    end
    waypoints[1] = { x = wx, y = wy }
  end

  -- The path runs from the start cell's centre. When the unit stands in an obstacle's margin,
  -- or the first leg from where it really stands is not clear, it steps to that centre first.
  local first = waypoints[1]
  if sc ~= origSc or sr ~= origSr
    or not isLineClear(startX, startY, first.x, first.y, unit, isVehicle, startBldId, goalBldId, wireCutter, goalInTree) then
    local wx, wy = pathfinding.gridToWorld(sc, sr)
    table.insert(waypoints, 1, { x = wx, y = wy })
  end

  return waypoints, (targetIdx == goalIdx)
end

-- ----------------------------------------------------------------------------
-- The worker thread
-- ----------------------------------------------------------------------------
-- The worker code's line n is this file's line WORKER_AT + n (the line of the [=[ below).
local WORKER_AT = (debug and debug.getinfo and debug.getinfo(1, "l").currentline or 0) + 1
pathfinding._THREAD_CODE = [=[
-- Wayfinder's worker thread: solves paths with the same rules as computePath, on its own
-- copy of the grid.
-- Listens on channel "pf_requests" for:
--   { cmd = "grid", version, cols, rows, cellSize, originX, originY,
--     baseCosts, buildingIds, treeIds, treeTrunkIds, vehicleBlocked,
--     alliedMineCost, axisMineCost }      the grid, sent after each rebuild
--   { cmd = "path", reqId, unitId, gridVersion, startX, startY, goalX, goalY,
--     isVehicle, startBldId, goalBldId, wireCutter, goalInTree, axis }
--   { cmd = "quit" }
-- Pushes results to channel "pf_results":
--   {
--     reqId = <number>,
--     unitId = <number>,
--     goalX = <number>, goalY = <number>,
--     found = <boolean>,
--     waypoints = { {x=..., y=...}, ... },
--     error = <string>                     only when solving failed
--   }

local reqChannel = love.thread.getChannel("pf_requests")
local resChannel = love.thread.getChannel("pf_results")

local SQRT2 = 1.4142135623730951
local DIRS = {
  {  1,  0, 1.0   },
  { -1,  0, 1.0   },
  {  0,  1, 1.0   },
  {  0, -1, 1.0   },
  {  1,  1, SQRT2 },
  { -1,  1, SQRT2 },
  {  1, -1, SQRT2 },
  { -1, -1, SQRT2 }
}

local function octileHeuristic(cx, cy, gx, gy)
  local dx = math.abs(cx - gx)
  local dy = math.abs(cy - gy)
  if dx > dy then
    return (dx - dy) + SQRT2 * dy
  else
    return (dy - dx) + SQRT2 * dx
  end
end

local function isCorridorClear(costs, cols, rows, c1, r1, c2, r2, maxCost)
  local dc = c2 - c1
  local dr = r2 - r1
  -- Four looks per cell crossed, so a line does not slip past a blocked cell's corner.
  local steps = math.max(math.abs(dc), math.abs(dr)) * 4
  if steps <= 1 then return true end
  for s = 1, steps - 1 do
    local t = s / steps
    local cc = math.floor(c1 + dc * t + 0.5)
    local rr = math.floor(r1 + dr * t + 0.5)
    if cc < 1 or cc > cols or rr < 1 or rr > rows then
      return false
    end
    local cost = costs[(rr - 1) * cols + cc] or 1.0
    if cost < 0 or cost >= maxCost then
      return false
    end
  end
  return true
end

-- Whether a straight line between two world points stays clear, looked at every quarter cell.
local function isLineClear(costs, g, x1, y1, x2, y2)
  local cs, cols, rows = g.cellSize or 16, g.cols, g.rows
  local ox, oy = g.originX or 0, g.originY or 0
  local maxCost = g.corridorMaxCost or 4.0
  local dx, dy = x2 - x1, y2 - y1
  local steps = math.ceil(math.sqrt(dx * dx + dy * dy) / (cs * 0.25))
  for s = 0, steps do
    local t = steps > 0 and s / steps or 0
    local c = math.floor((x1 + dx * t - ox) / cs) + 1
    local r = math.floor((y1 + dy * t - oy) / cs) + 1
    if c < 1 or c > cols or r < 1 or r > rows then return false end
    local cost = costs[(r - 1) * cols + c] or 1.0
    if cost < 0 or cost >= maxCost then return false end
  end
  return true
end

-- The grid the main thread sent last ({ cmd = "grid", ... }).
local grid = nil

-- What a cell costs this unit. The same rules as getEffectiveCellCost on the main thread;
-- keep the two alike.
local function unitCellCost(g, job, idx)
  local base = g.baseCosts[idx] or 1.0
  if base < 0 then return -1 end
  local isVehicle = job.isVehicle
  if isVehicle and g.vehicleBlocked[idx] then return -1 end

  local bId = g.buildingIds[idx] or 0
  if bId > 0 then
    if isVehicle then return -1 end
    if bId == job.startBldId or bId == job.goalBldId then
      if base < 6.0 then return 0.85 end
    elseif g.throughBuildingCost then
      if base <= 1.0 then base = g.throughBuildingCost end
    else
      return -1
    end
  end

  if job.goalInTree and g.treeIds[idx] and g.treeIds[idx] > 0 then
    if not isVehicle then
      if g.treeTrunkIds[idx] and g.treeTrunkIds[idx] > 0 then
        return 1.8
      else
        return 0.95
      end
    end
  end

  if base == 6.5 and job.wireCutter then base = 1.05 end

  local minePen
  if job.axis then minePen = g.axisMineCost[idx] else minePen = g.alliedMineCost[idx] end
  if minePen and minePen > 0 then base = base + minePen end
  return base
end

local function solveAStar(job)
  local g = grid
  if not g or g.version ~= job.gridVersion then
    error("no grid for this request")
  end
  local cols = g.cols
  local rows = g.rows
  local cellSize = g.cellSize or 16
  local originX = g.originX or 0
  local originY = g.originY or 0
  -- Costs are worked out when first asked for and kept for the rest of this request.
  local costs = setmetatable({}, { __index = function(t, idx)
    local v = unitCellCost(g, job, idx)
    rawset(t, idx, v)
    return v
  end })

  local function worldToGrid(wx, wy)
    local c = math.floor((wx - originX) / cellSize) + 1
    local r = math.floor((wy - originY) / cellSize) + 1
    if c < 1 then c = 1 elseif c > cols then c = cols end
    if r < 1 then r = 1 elseif r > rows then r = rows end
    return c, r
  end

  local function gridToWorld(c, r)
    return originX + (c - 0.5) * cellSize, originY + (r - 0.5) * cellSize
  end

  local sc, sr = worldToGrid(job.startX, job.startY)
  local gc, gr = worldToGrid(job.goalX, job.goalY)

  -- The nearest cell costing less than 15, ring by ring, when this one is blocked.
  local function findNearestWalkable(c, r)
    local idx = (r - 1) * cols + c
    if (costs[idx] or 1.0) > 0 then return c, r end
    for rad = 1, g.nearestSearch or 24 do
      local bestC, bestR, bestDist = nil, nil, math.huge
      for dr = -rad, rad do
        for dc = -rad, rad do
          if math.abs(dc) == rad or math.abs(dr) == rad then
            local nc, nr = c + dc, r + dr
            if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows then
              local ncost = costs[(nr - 1) * cols + nc] or 1.0
              if ncost > 0 and ncost < 15.0 then
                local d2 = dc * dc + dr * dr
                if d2 < bestDist then
                  bestDist = d2
                  bestC, bestR = nc, nr
                end
              end
            end
          end
        end
      end
      if bestC then return bestC, bestR end
    end
    return c, r
  end

  local origSc, origSr = sc, sr
  sc, sr = findNearestWalkable(sc, sr)
  gc, gr = findNearestWalkable(gc, gr)

  if sc == gc and sr == gr then
    return true, { { x = job.goalX, y = job.goalY } }
  end

  local startIdx = (sr - 1) * cols + sc
  local goalIdx = (gr - 1) * cols + gc

  -- Binary min-heap open set
  local heapNodes = { startIdx }
  local heapF = { octileHeuristic(sc, sr, gc, gr) }
  local heapSize = 1

  local gScore = { [startIdx] = 0 }
  local cameFrom = {}
  local closed = {}

  local function pushHeap(nodeIdx, fVal)
    heapSize = heapSize + 1
    local i = heapSize
    heapNodes[i] = nodeIdx
    heapF[i] = fVal
    while i > 1 do
      local parent = math.floor(i / 2)
      if heapF[i] < heapF[parent] then
        heapNodes[i], heapNodes[parent] = heapNodes[parent], heapNodes[i]
        heapF[i], heapF[parent] = heapF[parent], heapF[i]
        i = parent
      else
        break
      end
    end
  end

  local function popHeap()
    if heapSize == 0 then return nil end
    local topNode = heapNodes[1]
    heapNodes[1] = heapNodes[heapSize]
    heapF[1] = heapF[heapSize]
    heapNodes[heapSize] = nil
    heapF[heapSize] = nil
    heapSize = heapSize - 1
    local i = 1
    while true do
      local left = i * 2
      local right = left + 1
      local smallest = i
      if left <= heapSize and heapF[left] < heapF[smallest] then
        smallest = left
      end
      if right <= heapSize and heapF[right] < heapF[smallest] then
        smallest = right
      end
      if smallest ~= i then
        heapNodes[i], heapNodes[smallest] = heapNodes[smallest], heapNodes[i]
        heapF[i], heapF[smallest] = heapF[smallest], heapF[i]
        i = smallest
      else
        break
      end
    end
    return topNode
  end

  local maxExpansions = g.maxExpansions or 16000
  local expansions = 0
  local bestFallbackIdx = startIdx
  local bestFallbackH = heapF[1]

  while heapSize > 0 and expansions < maxExpansions do
    local currIdx = popHeap()
    if currIdx == goalIdx then
      bestFallbackIdx = goalIdx
      break
    end

    if not closed[currIdx] then
      closed[currIdx] = true
      expansions = expansions + 1

      local cr = math.floor((currIdx - 1) / cols) + 1
      local cc = currIdx - (cr - 1) * cols
      local currG = gScore[currIdx]

      local hNow = octileHeuristic(cc, cr, gc, gr)
      if hNow < bestFallbackH then
        bestFallbackH = hNow
        bestFallbackIdx = currIdx
      end

      for d = 1, 8 do
        local dir = DIRS[d]
        local nc = cc + dir[1]
        local nr = cr + dir[2]
        if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows then
          local nIdx = (nr - 1) * cols + nc
          if not closed[nIdx] then
            local cellCost = costs[nIdx] or 1.0
            if cellCost > 0 then
              -- No diagonal step past the corner of a blocked cell.
              local cornerBlocked = false
              if dir[1] ~= 0 and dir[2] ~= 0 then
                local c1Cost = costs[(cr - 1) * cols + nc] or 1.0
                local c2Cost = costs[(nr - 1) * cols + cc] or 1.0
                if c1Cost < 0 or c2Cost < 0 then
                  cornerBlocked = true
                end
              end
              if not cornerBlocked then
                local tentativeG = currG + dir[3] * cellCost
                local prevG = gScore[nIdx]
                if not prevG or tentativeG < prevG then
                  gScore[nIdx] = tentativeG
                  cameFrom[nIdx] = currIdx
                  local f = tentativeG + octileHeuristic(nc, nr, gc, gr) * 0.98
                  pushHeap(nIdx, f)
                end
              end
            end
          end
        end
      end
    end
  end

  local targetIdx = cameFrom[goalIdx] and goalIdx or bestFallbackIdx
  if targetIdx == startIdx then
    return false, { { x = job.goalX, y = job.goalY } }
  end

  -- The cells from the goal, or from the cell nearest it that was reached, back to the start.
  local rawCells = {}
  local trace = targetIdx
  while trace and trace ~= startIdx do
    local tr = math.floor((trace - 1) / cols) + 1
    local tc = trace - (tr - 1) * cols
    rawCells[#rawCells + 1] = { c = tc, r = tr }
    trace = cameFrom[trace]
  end
  rawCells[#rawCells + 1] = { c = sc, r = sr }

  local ordered = {}
  for i = #rawCells, 1, -1 do
    ordered[#ordered + 1] = rawCells[i]
  end

  -- From each waypoint, on to the farthest cell a clear straight line reaches.
  local simplified = { ordered[1] }
  local anchor = 1
  local n = #ordered
  while anchor < n do
    local furthest = anchor + 1
    for probe = n, anchor + 2, -1 do
      if isCorridorClear(costs, cols, rows, ordered[anchor].c, ordered[anchor].r, ordered[probe].c, ordered[probe].r, g.corridorMaxCost or 4.0) then
        furthest = probe
        break
      end
    end
    simplified[#simplified + 1] = ordered[furthest]
    anchor = furthest
  end

  local waypoints = {}
  for i = 2, #simplified do
    if i == #simplified and targetIdx == goalIdx then
      waypoints[#waypoints + 1] = { x = job.goalX, y = job.goalY }
    else
      local wx, wy = gridToWorld(simplified[i].c, simplified[i].r)
      waypoints[#waypoints + 1] = { x = wx, y = wy }
    end
  end

  if #waypoints == 0 then
    waypoints[1] = { x = job.goalX, y = job.goalY }
  end

  -- The path runs from the start cell's centre. When the unit stands in an obstacle's margin,
  -- or the first leg from where it really stands is not clear, it steps to that centre first.
  local first = waypoints[1]
  if sc ~= origSc or sr ~= origSr or not isLineClear(costs, g, job.startX, job.startY, first.x, first.y) then
    local wx, wy = gridToWorld(sc, sr)
    table.insert(waypoints, 1, { x = wx, y = wy })
  end

  return (targetIdx == goalIdx), waypoints
end

while true do
  local job = reqChannel:demand()
  if not job or job.cmd == "quit" then
    break
  elseif job.cmd == "grid" then
    grid = job
  elseif job.cmd == "cost" then
    -- For tests: what one cell costs under a request's details.
    resChannel:push({ reqId = job.reqId, cost = grid and unitCellCost(grid, job, job.idx) })
  elseif job.cmd == "path" then
    local ok, found, waypoints = pcall(solveAStar, job)
    if ok then
      resChannel:push({
        reqId = job.reqId,
        unitId = job.unitId,
        goalX = job.goalX,
        goalY = job.goalY,
        found = found,
        waypoints = waypoints
      })
    else
      resChannel:push({
        reqId = job.reqId,
        unitId = job.unitId,
        goalX = job.goalX,
        goalY = job.goalY,
        found = false,
        error = tostring(found),
        waypoints = { { x = job.goalX, y = job.goalY } }
      })
    end
  end
end

]=]

function pathfinding.initThreadWorker()
  if workerThread then return true end
  if not (love and love.thread and love.thread.newThread) then
    return false
  end

  local ok, th = pcall(love.thread.newThread, pathfinding._THREAD_CODE)
  if not ok or not th then
    return false
  end

  reqChannel = love.thread.getChannel("pf_requests")
  resChannel = love.thread.getChannel("pf_results")
  sentGridVersion = -1 -- a new worker holds no grid yet
  th:start()
  workerThread = th
  return true
end

--- Stops the worker thread. Called from love.quit: a thread left waiting on its channel
--- can keep the game from closing.
function pathfinding.shutdown()
  if workerThread and reqChannel then
    reqChannel:push({ cmd = "quit" })
    workerThread = nil
  end
end

function pathfinding.requestPathAsync(unit, startX, startY, goalX, goalY)
  if not pathfinding.initThreadWorker() then
    local wps, found = pathfinding.computePath(startX, startY, goalX, goalY, unit)
    if unit then
      unit.pathQueue = wps
      unit._pfGoalX = goalX
      unit._pfGoalY = goalY
    end
    return nil
  end

  pathfinding.ensureSynced(false)
  local cols = navGrid.cols
  local rows = navGrid.rows
  local sc, sr = pathfinding.worldToGrid(startX, startY)
  local gc, gr = pathfinding.worldToGrid(goalX, goalY)
  local startBldId = navGrid.buildingIds[cellIndex(sc, sr)] or 0
  local goalBldId = navGrid.buildingIds[cellIndex(gc, gr)] or 0
  local isVehicle = unit and (unit.turret ~= nil or unit.pivotSpeed ~= nil) or false
  local wireCutter = canCutWire(unit)

  local goalInTree = false
  if navGrid.treeIds[cellIndex(gc, gr)] and navGrid.treeIds[cellIndex(gc, gr)] > 0 then
    goalInTree = true
  end

  -- The worker works out each cell's cost for this unit itself, from the grid it holds.
  -- Sending the grid copies it, so that happens once per rebuild, not once per request.
  if sentGridVersion ~= navGrid.version then
    sentGridVersion = navGrid.version
    pathfinding.stats.gridsSent = (pathfinding.stats.gridsSent or 0) + 1
    reqChannel:push({
      cmd = "grid",
      version = navGrid.version,
      cols = cols,
      rows = rows,
      cellSize = navGrid.cellSize,
      maxExpansions = pathfinding.MAX_EXPANSIONS,
      nearestSearch = pathfinding.NEAREST_SEARCH,
      corridorMaxCost = pathfinding.CORRIDOR_MAX_COST,
      throughBuildingCost = navGrid.throughBuildingCost,
      originX = navGrid.originX,
      originY = navGrid.originY,
      baseCosts = navGrid.baseCosts,
      buildingIds = navGrid.buildingIds,
      treeIds = navGrid.treeIds,
      treeTrunkIds = navGrid.treeTrunkIds,
      vehicleBlocked = navGrid.vehicleBlocked,
      alliedMineCost = navGrid.alliedMineCost,
      axisMineCost = navGrid.axisMineCost
    })
  end

  local reqId = nextAsyncReqId
  nextAsyncReqId = nextAsyncReqId + 1
  pendingUnitsByReqId[reqId] = unit
  if unit then pendingReqByUnit[unit] = reqId end
  pathfinding.stats.asyncJobsSent = pathfinding.stats.asyncJobsSent + 1

  reqChannel:push({
    cmd = "path",
    reqId = reqId,
    unitId = unit and unit.id or 0,
    gridVersion = navGrid.version,
    startX = startX,
    startY = startY,
    goalX = goalX,
    goalY = goalY,
    isVehicle = isVehicle and true or false,
    startBldId = startBldId,
    goalBldId = goalBldId,
    wireCutter = wireCutter and true or false,
    goalInTree = goalInTree,
    axis = (unit and unit.faction) == "axis"
  })

  return reqId
end

--- A path the worker could not solve because its code failed: said once per distinct error,
--- in the game log and to the launcher (QM.Log), with this file's line. The soldier is sent
--- straight to his destination instead, so without this the failure would go unnoticed.
local workerErrorsSeen = {}
function pathfinding.reportWorkerError(err)
  err = tostring(err)
  local n, rest = string.match(err, "^.-:(%d+): (.*)$")
  if n then err = "pathfinding.lua:" .. (WORKER_AT + tonumber(n)) .. ": " .. rest end
  if workerErrorsSeen[err] then return end
  workerErrorsSeen[err] = true
  local text = "the path solver failed, so soldiers go straight to their destination: " .. err
  local L = QM and QM.Log
  if L and L.error then L.error("Wayfinder", text, "wayfinder") else print("[Wayfinder] " .. text) end
end

function pathfinding.pollAsyncResults()
  if not resChannel then return 0 end
  local count = 0
  while true do
    local msg = resChannel:pop()
    if not msg then break end
    count = count + 1
    if msg.error then pathfinding.reportWorkerError(msg.error) end
    pathfinding.stats.asyncJobsCompleted = pathfinding.stats.asyncJobsCompleted + 1
    local unit = pendingUnitsByReqId[msg.reqId]
    pendingUnitsByReqId[msg.reqId] = nil
    if unit then
      -- Only the newest request counts: an older answer is for a destination the unit
      -- no longer has.
      local newest = pendingReqByUnit[unit] == msg.reqId
      if newest then pendingReqByUnit[unit] = nil end
      local tx, ty = unit.targetx, unit.targety
      local current = tx and ty
        and (tx - msg.goalX) * (tx - msg.goalX) + (ty - msg.goalY) * (ty - msg.goalY) <= 256
      if newest and current and msg.waypoints then
        unit.pathQueue = msg.waypoints
        partialPath[unit] = (msg.found == false) or nil
        unit._pfGoalX = msg.goalX
        unit._pfGoalY = msg.goalY
      end
    end
  end
  return count
end

--- The point the unit heads for this frame: its next waypoint, or its destination. True after it
--- when the unit crosses whatever lies on the way there.
function pathfinding.getSteeringTarget(unit, dt)
  if not unit or not unit.targetx or not unit.targety then
    return unit and unit.x or 0, unit and unit.y or 0, false
  end

  -- The player's soldier goes exactly where he was sent.
  if pathfinding.movesDirect(unit) then
    unit.pathQueue = nil
    unit._pfGoalX, unit._pfGoalY = nil, nil
    return unit.targetx, unit.targety, false
  end

  -- Shift the destination if it is on a hazard or an unwalkable tile. Checked once per
  -- destination, not every frame.
  if settingOn("safeDestinationEnabled") then
    local seen = checkedGoal[unit]
    if not seen or seen.x ~= unit.targetx or seen.y ~= unit.targety then
      local safeX, safeY = pathfinding.findSafeDestination(unit.targetx, unit.targety, unit)
      unit.targetx = safeX
      unit.targety = safeY
      if not seen then
        seen = {}
        checkedGoal[unit] = seen
      end
      seen.x, seen.y = safeX, safeY
    end
  end

  if not settingOn("pathfindingEnabled") then
    unit.pathQueue = nil
    return unit.targetx, unit.targety, false
  end

  local tx, ty = unit.targetx, unit.targety
  local ux, uy = unit.x, unit.y

  -- Crossing to a destination no path reaches: straight on.
  local cross = crossing[unit]
  if cross then
    if cross.x == tx and cross.y == ty then
      unit.pathQueue = nil
      return tx, ty, true
    end
    crossing[unit] = nil
  end

  -- A new destination, or the periodic re-solve (every 1.2 to 1.8 s) of a path in use.
  local goalChanged = (not unit._pfGoalX) or (not unit._pfGoalY)
    or ((tx - unit._pfGoalX) * (tx - unit._pfGoalX) + (ty - unit._pfGoalY) * (ty - unit._pfGoalY) > 256)

  unit._pfRecheckTimer = (unit._pfRecheckTimer or 0) - (dt or pathfinding.frame or 0.016)

  if goalChanged or (unit._pfRecheckTimer <= 0 and unit.pathQueue and #unit.pathQueue > 0) then
    unit._pfGoalX = tx
    unit._pfGoalY = ty
    unit._pfRecheckTimer = 1.2 + ((unit.id or 0) % 7) * 0.1
    if settingOn("asyncPathsEnabled") and pathfinding.initThreadWorker() then
      -- Solved on the worker thread. Until the answer arrives the unit keeps its old
      -- path, or heads straight for the destination when it has none.
      if goalChanged then unit.pathQueue = nil end
      pathfinding.requestPathAsync(unit, ux, uy, tx, ty)
    else
      local found
      unit.pathQueue, found = pathfinding.computePath(ux, uy, tx, ty, unit)
      partialPath[unit] = (found == false) or nil
    end
  end

  local q = unit.pathQueue
  if not q or #q == 0 then
    return tx, ty, false
  end

  local wp = q[1]
  -- Infantry turn close to a waypoint: cutting the corner early would clip what it goes round.
  local reachRadius = (unit.turret ~= nil or unit.pivotSpeed ~= nil) and 38 or 6

  while wp and #q > 1 do
    local dx = wp.x - ux
    local dy = wp.y - uy
    if (dx * dx + dy * dy) <= (reachRadius * reachRadius) then
      table.remove(q, 1)
      wp = q[1]
    else
      break
    end
  end

  if not wp then
    return tx, ty, false
  end

  -- At the end of a path that stops short: no way round, so the unit crosses what is in the
  -- way, as the game itself lets it, instead of standing there.
  if #q == 1 and partialPath[unit] then
    local dx, dy = wp.x - ux, wp.y - uy
    if dx * dx + dy * dy <= reachRadius * reachRadius then
      crossing[unit] = { x = tx, y = ty }
      unit.pathQueue = nil
      return tx, ty, true
    end
  end

  return wp.x, wp.y, false
end

-- ----------------------------------------------------------------------------
-- Infantry: the game's steering, a waypoint at a time
-- ----------------------------------------------------------------------------
-- unit -> { x, y, at, held, through, replanned }: where he was at the last look, and how long he
-- has been held back. Kept beside the unit, never saved.
local progress = setmetatable({}, { __mode = "k" })
local clock = 0 -- s of battle, from pathfinding.update

-- Whether the next step toward a point leads into a fire.
local function fireAhead(p, unit, x, y)
  local dx, dy = x - unit.x, y - unit.y
  local d = math.max(1, math.sqrt(dx * dx + dy * dy))
  local step = math.min(1, 24 / d)
  return standsInFire(p, { x = unit.x + dx * step, y = unit.y + dy * step })
end

-- Looks every half second whether a soldier who should be walking got anywhere. Held back, his
-- path is solved again; still held back after UNSTICK_PASS, he goes through what is in the way
-- for a moment, as the game itself lets him. Nobody stays stuck.
local function goesThrough(unit)
  local st = progress[unit]
  if not st or clock - st.at > 1 then
    progress[unit] = { x = unit.x, y = unit.y, at = clock, held = 0, through = 0 }
    return false
  end
  if clock - st.at >= 0.5 then
    local moved = (unit.x - st.x) ^ 2 + (unit.y - st.y) ^ 2
    st.held = moved < 16 and st.held + (clock - st.at) or 0
    st.x, st.y, st.at = unit.x, unit.y, clock
    if st.held == 0 then st.replanned = nil end
    if st.held >= pathfinding.UNSTICK_PASS then
      st.held, st.replanned, st.through = 0, nil, clock + 1
    elseif st.held >= pathfinding.UNSTICK_REPLAN and not st.replanned then
      st.replanned = true
      unit.pathQueue, unit._pfGoalX, unit._pfGoalY = nil, nil, nil
    end
  end
  return clock < st.through
end

--- The game's InfantryHazards.steer for every soldier: on a path, it is asked the way to his next
--- waypoint instead of his order, so fires, wire, objects and mines on the way are the game's to
--- go round. Returns what the game's does: a point to walk to, false to wait, nil to walk on.
function pathfinding.steerSoldier(steer, p, s)
  local own = p.gameType == 0 and s.playerControlled == 1
  if directOrder[s] and isPlayerSoldier(s) then
    -- Straight there, through anything; only out of a fire he stands in.
    if standsInFire(p, s) then return steer(p, s) end
    return nil
  end
  local O = QM and QM.Obstacles
  local steers = pathfinding.steers(s)
  if O and O.ignore then O.ignore(s, not steers and OWNER) end
  if not steers then
    -- As without Wayfinder: the game lets the player's soldiers walk straight in the Campaign.
    if own then return nil end
    return steer(p, s)
  end
  local tx, ty = s.targetx, s.targety
  if not tx or not ty or (s.pinned or 0) ~= 0 or (s.temporaryStop or 0) > 0
    or (tx - s.x) ^ 2 + (ty - s.y) ^ 2 < 100 then
    progress[s] = nil
    if tx and (tx - s.x) ^ 2 + (ty - s.y) ^ 2 < 100 then
      -- He is there: the next order, to the same spot too, starts a new path.
      s.pathQueue, s._pfGoalX, s._pfGoalY, crossing[s] = nil, nil, nil, nil
    end
    return steer(p, s)
  end
  local wx, wy, across = pathfinding.getSteeringTarget(s, nil)
  tx, ty = s.targetx, s.targety -- it may have moved the order to a safer spot
  if (goesThrough(s) or across) and not fireAhead(p, s, wx, wy) then return wx, wy end
  s.targetx, s.targety = wx, wy
  local x, y = steer(p, s)
  local last = wx == tx and wy == ty
  -- The game cancels or moves some orders itself; on the way to a waypoint the order stays.
  if not last or (s.targetx == wx and s.targety == wy) then s.targetx, s.targety = tx, ty end
  if x == nil and not last then return wx, wy end
  return x, y
end

--- Puts steerSoldier in the game's steering. The game calls it through the module's table.
function pathfinding.install()
  local H = require "includes/infantryHazards"
  if pathfinding.installed or type(H) ~= "table" or type(H.steer) ~= "function" then return end
  pathfinding.installed = true
  local steer = H.steer
  H.steer = function(p, s) return pathfinding.steerSoldier(steer, p, s) end
  local E = QM and QM.Events
  if E and E.on then E.on("world_moved", pathfinding.worldMoved, "wayfinder") end
end

--- Mazocore moved its world back by so many pixels. The game moves what soldiers carry, their
--- waypoints too; the rest goes with them here.
function pathfinding.worldMoved(by)
  navGrid.dirty = true
  for _, list in ipairs({ player.deployedTroops or {}, player.deployedVehicles or {} }) do
    for _, u in ipairs(list) do
      if u._pfGoalX then u._pfGoalX = u._pfGoalX - by end
      if crossing[u] then crossing[u].x = crossing[u].x - by end
      if checkedGoal[u] then checkedGoal[u].x = checkedGoal[u].x - by end
      if progress[u] then progress[u].x = progress[u].x - by end
      pendingReqByUnit[u] = nil
    end
  end
end

function pathfinding.update(dt)
  clock = clock + (dt or 0)
  pathfinding.frame = dt
  pathfinding.pollAsyncResults()
  if player and player.deployedTroops then
    pathfinding.ensureSynced(false)
    if navGrid.version ~= navGrid.listed or listedFor ~= player then
      navGrid.listed = navGrid.version
      pathfinding.syncObstacles()
    end
  end
end

-- The Shift+F9 overlay. Red: solid; orange: fire; yellow: object margins, wire and objects
-- soldiers may cross; purple: buildings; green: cover.
function pathfinding.drawDebug()
  if not pathfinding.debugOverlay or not player then return end
  pathfinding.ensureSynced(false)

  local cs = navGrid.cellSize
  local sx = player.screenx or 0
  local sy = player.screeny or 0
  local cStart = math.max(1, math.floor((sx - navGrid.originX) / cs))
  local cEnd = math.min(navGrid.cols, math.ceil((sx + 1280 - navGrid.originX) / cs) + 1)

  for r = 1, navGrid.rows do
    local wy = navGrid.originY + (r - 1) * cs
    local rowOffset = (r - 1) * navGrid.cols
    for c = cStart, cEnd do
      local wx = navGrid.originX + (c - 1) * cs
      local idx = rowOffset + c
      local cost = navGrid.baseCosts[idx] or 1.0
      local bId = navGrid.buildingIds[idx] or 0
      if cost < 0 then
        love.graphics.setColor(0.95, 0.15, 0.15, 0.35)
        love.graphics.rectangle("fill", wx, wy, cs - 1, cs - 1)
      elseif cost >= 15.0 then
        love.graphics.setColor(1.0, 0.45, 0.0, 0.35)
        love.graphics.rectangle("fill", wx, wy, cs - 1, cs - 1)
      elseif cost >= 5.0 then
        love.graphics.setColor(0.95, 0.85, 0.1, 0.28)
        love.graphics.rectangle("fill", wx, wy, cs - 1, cs - 1)
      elseif bId > 0 then
        love.graphics.setColor(0.65, 0.35, 0.95, 0.22)
        love.graphics.rectangle("fill", wx, wy, cs - 1, cs - 1)
      elseif cost < 0.9 then
        love.graphics.setColor(0.15, 0.85, 0.35, 0.18)
        love.graphics.rectangle("fill", wx, wy, cs - 1, cs - 1)
      end
    end
  end

  -- Soldiers' paths: blue for allies, red for the enemy.
  if player.deployedTroops then
    love.graphics.setLineWidth(2)
    for i = 1, #player.deployedTroops do
      local d = player.deployedTroops[i]
      if d and d.health > 10 and d.pathQueue and #d.pathQueue > 0 then
        if d.faction == "allied" then
          love.graphics.setColor(0.2, 0.9, 1.0, 0.85)
        else
          love.graphics.setColor(1.0, 0.35, 0.35, 0.75)
        end
        local px, py = d.x, d.y
        for w = 1, #d.pathQueue do
          local wp = d.pathQueue[w]
          love.graphics.line(px, py, wp.x, wp.y)
          love.graphics.circle("fill", wp.x, wp.y, 3)
          px, py = wp.x, wp.y
        end
      end
    end
    love.graphics.setLineWidth(1)
  end

  love.graphics.setColor(1, 1, 1, 1)
end

-- For tests.
pathfinding._cellCost = getEffectiveCellCost
function pathfinding._grid() return navGrid end
function pathfinding._cellIndexAt(wx, wy) return cellIndex(pathfinding.worldToGrid(wx, wy)) end

return pathfinding
