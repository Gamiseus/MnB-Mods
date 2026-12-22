-- Sight checks that cost what is on the line, not what is on the map.
--
-- The game walks a sight line in steps of 10 pixels (los, los2, los3) and at every step looks at
-- every ground area, tree, rock, smoke cloud and placed object there is. On a long or tall map
-- that is thousands of looks for one line, and each soldier asks for several. Here the game's own
-- function runs, whatever other mods changed in it, over lists that hold only what the line comes
-- near; the lists are the game's again when it returns. The order is kept, so the answers are the
-- game's.
--
-- slowedDown (is he in water, mud or going uphill?) looks at every ground area for every soldier
-- each frame. It gets the areas of his column of the map.

local Sight = {}

local abs, max, min, floor, sqrt = math.abs, math.max, math.min, math.floor, math.sqrt

Sight.on = true
-- How far beside the line something still counts: what may have moved since the frame began.
Sight.MARGIN = 40
-- Shorter lines than this are left to the game: there is little to save.
Sight.SHORT = 120
-- Width of a column for slowedDown, in pixels.
Sight.COLUMN = 512
Sight.MAX_AGE = 0.25

local function circle(e, by) local r = e.radius return e.x, e.y, r and r * (by or 1), r and r * (by or 1) end
local LISTS = {
  -- A ground area is a circle, or a box from its top left corner.
  { name = "groundType", box = function(e)
    local x, y, r = e.x, e.y, e.radius
    if r and r ~= 0 then return x, y, r, r end
    local w, h = e.width, e.length
    if not (x and y and w and h) then return nil end
    return x + w / 2, y + h / 2, abs(w) / 2, abs(h) / 2
  end },
  { name = "forest", tree = true, box = circle },
  { name = "rocks", tree = true, box = function(e) local s = e.size and 5 * e.size return e.x, e.y, s, s end },
  { name = "losBlockers", box = circle },
  { name = "placeables", box = circle },
}

local frameNo, frameAt = 0, 0
--- Once per frame: positions are read again.
function Sight.newFrame()
  frameNo, frameAt = frameNo + 1, love.timer.getTime()
end

-- With map groups QuarterMaster looks trees and rocks up on a grid of its own, built from the lists
-- as they are: those stay the game's.
local grid
local function has_grid()
  if grid == nil then
    local ok, qm = pcall(require, "qm")
    grid = ok and type(qm) == "table" and type(qm.features) == "string" and qm.features:find(",map_groups,", 1, true) ~= nil
  end
  return grid
end

-- Where each entry of a list is, as plain numbers. An entry without a place or size always counts.
local function read(l, list)
  local n = #list
  if l.list == list and l.n == n and l.frame == frameNo and love.timer.getTime() - (l.at or 0) < Sight.MAX_AGE then return n end
  l.list, l.n, l.frame, l.at = list, n, frameNo, love.timer.getTime()
  l.cx, l.cy, l.hx, l.hy = l.cx or {}, l.cy or {}, l.hx or {}, l.hy or {}
  local cx, cy, hx, hy = l.cx, l.cy, l.hx, l.hy
  for i = 1, n do
    local x, y, w, h = l.box(list[i])
    if x and y and w and h then cx[i], cy[i], hx[i], hy[i] = x, y, w + Sight.MARGIN, h + Sight.MARGIN
    else cx[i], cy[i], hx[i], hy[i] = 0, 0, math.huge, math.huge end
  end
  l.columns, l.anywhere = nil, nil
  return n
end

-- The entries the line from x0, y0 to x1, y1 comes near, in the list's order.
local function near_line(l, list, x0, y0, x1, y1)
  local n = read(l, list)
  local out, had = l.out or {}, l.had or 0
  l.out = out
  local mx, my, lx, ly = (x0 + x1) / 2, (y0 + y1) / 2, abs(x1 - x0) / 2, abs(y1 - y0) / 2
  local len = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  local nx, ny = -(y1 - y0) / len, (x1 - x0) / len
  local ax, ay, at = abs(nx), abs(ny), nx * x0 + ny * y0
  local cx, cy, hx, hy, k = l.cx, l.cy, l.hx, l.hy, 0
  for i = 1, n do
    local x, y, w, h = cx[i], cy[i], hx[i], hy[i]
    if w == math.huge or abs(x - mx) <= w + lx and abs(y - my) <= h + ly and abs(nx * x + ny * y - at) <= w * ax + h * ay then
      k = k + 1
      out[k] = list[i]
    end
  end
  for i = k + 1, had do out[i] = nil end
  l.had = k
  return out
end

local busy = false
local kept = {}
-- Runs the game's function with the lists cut down; they are put back whatever happens in it.
local function run(game, x0, y0, x1, y1, ...)
  local p = player
  busy = true
  for i = 1, #LISTS do
    local l = LISTS[i]
    local list = p[l.name]
    kept[i] = false
    if type(list) == "table" and #list > 0 and not (l.tree and has_grid()) then
      kept[i] = list
      p[l.name] = near_line(l, list, x0, y0, x1, y1)
    end
  end
  local ok, a, b = pcall(game, ...)
  for i = 1, #LISTS do if kept[i] then p[LISTS[i].name] = kept[i] end end
  busy = false
  if not ok then error(a, 0) end
  return a, b
end

local function worth(x0, y0, x1, y1)
  if busy or not Sight.on or not (x0 and y0 and x1 and y1) then return false end
  return (x1 - x0) ^ 2 + (y1 - y0) ^ 2 > Sight.SHORT * Sight.SHORT
end

-- One soldier's (or vehicle's) column of the ground list. Never empty while the game's isn't: the
-- game asks about his buffs once there is any area at all.
local function column(l, list, x)
  read(l, list)
  local columns = l.columns
  if not columns then
    columns = {}
    l.columns = columns
    for i = 1, #list do
      local w = l.hx[i]
      if w ~= math.huge then
        for c = floor((l.cx[i] - w) / Sight.COLUMN), floor((l.cx[i] + w) / Sight.COLUMN) do
          local at = columns[c]
          if not at then
            at = {}
            columns[c] = at
          end
          at[#at + 1] = list[i]
        end
      else l.anywhere = true end
    end
  end
  if l.anywhere then return list end
  local c = floor(x / Sight.COLUMN)
  if not columns[c] then columns[c] = { list[1] } end
  return columns[c]
end

--- Wraps the game's functions; once, after its files are loaded.
function Sight.install()
  if Sight.installed or type(los2) ~= "function" then return end
  Sight.installed = true
  local game1, game2, game3, slowed = los, los2, los3, slowedDown
  if type(game1) == "function" then
    -- The game gives it both x first, then both y.
    function los(x0, x1, y0, y1, ...)
      if worth(x0, y0, x1, y1) then return run(game1, x0, y0, x1, y1, x0, x1, y0, y1, ...) end
      return game1(x0, x1, y0, y1, ...)
    end
  end
  local function between(game)
    return function(a, b, ...)
      if a and b and worth(a.x, a.y, b.x, b.y) then return run(game, a.x, a.y, b.x, b.y, a, b, ...) end
      return game(a, b, ...)
    end
  end
  los2 = between(game2)
  if type(game3) == "function" then los3 = between(game3) end
  if type(slowed) == "function" then
    function slowedDown(dude, ...)
      local p = player
      local list = p.groundType
      if busy or not Sight.on or not dude or not dude.x or #list < 40 then return slowed(dude, ...) end
      p.groundType = column(LISTS[1], list, dude.x)
      local ok, r = pcall(slowed, dude, ...)
      p.groundType = list
      if not ok then error(r, 0) end
      return r
    end
  end
end

return Sight
