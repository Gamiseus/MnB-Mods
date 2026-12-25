-- TURBO on the battlefield: the run's numbers on each enemy the game (or a mod) makes, after the
-- game has made him with its own difficulty; copies and removals; vehicles; the time between
-- Classic's waves; the squad's XP, TP and damage taken; and the random extras.
local TURBO = _G.TURBO
local B = {}
TURBO.Battle = B

local function roll(n)
  if type(rawget(_G, "randNbr")) == "function" then return randNbr(n) end
  return math.random(1, n)
end
local function chance(pct) return pct > 0 and roll(100) <= pct end

local function inBattle()
  local p = rawget(_G, "player")
  return type(p) == "table" and p.gameState == 0
end

-- CBT is multiplied more when it is low: the "at 10 and under" number up to 10, the "at 60 and
-- over" number from 60, a straight line between. Held to 0 to 100, as a promotion holds it.
function B.cbt(skill, values)
  local s = tonumber(skill) or 0
  local lo, hi = values.cbt_low / 100, values.cbt_high / 100
  local m
  if s <= 10 then m = lo elseif s >= 60 then m = hi else m = lo + (hi - lo) * (s - 10) / 50 end
  return math.max(0, math.min(100, math.floor(s * m + 0.5)))
end

local function times(n, pct)
  return math.floor((tonumber(n) or 0) * pct / 100 + 0.5)
end

-- A soldier's numbers, on top of the game's.
function B.stats(s, v)
  if v.health ~= 100 then
    s.maxHealth = math.max(1, times(s.maxHealth, v.health))
    s.health = math.max(1, times(s.health, v.health))
  end
  if v.cbt_low ~= 100 or v.cbt_high ~= 100 then s.skill = B.cbt(s.skill, v) end
  if v.xp ~= 100 then s.xp = times(s.xp, v.xp) end
  if v.pin ~= 0 then s.pinResist = (tonumber(s.pinResist) or 0) + v.pin end
end

-- Extras: a chance in 100, or -1 for a random chance that is rolled again each time it fires.
B.rolled = {}
local function anyChance() return 2 + roll(28) end   -- 3 to 30 in 100
function B.extra(id, v)
  local c = v[id] or 0
  if c == 0 then return false end
  if c > 0 then return chance(c) end
  B.rolled[id] = B.rolled[id] or anyChance()
  if chance(B.rolled[id]) then
    B.rolled[id] = anyChance()
    return true
  end
  return false
end

-- A copy of a soldier beside him: his own tables copied, links to other soldiers or vehicles kept.
local function copyValue(x, depth)
  if type(x) ~= "table" then return x end
  if depth > 6 or (x.faction ~= nil and x.x ~= nil and depth > 0) then return x end
  local out = {}
  for k, val in pairs(x) do out[k] = copyValue(val, depth + 1) end
  return out
end

function B.copy(s)
  local c = copyValue(s, 0)
  local dx, dy = roll(41) - 21, roll(41) - 21
  c.x, c.y = (s.x or 0) + dx, math.max(15, math.min(705, (s.y or 0) + dy))
  c.targetx, c.targety = (s.targetx or s.x or 0) + dx, (s.targety or s.y or 0) + dy
  c.id = roll(999999999)
  c.qmSpawned, c.turboCopy = nil, true
  local p = rawget(_G, "player")
  p.deployedTroops[#p.deployedTroops + 1] = c
  return c
end

local function removeSoldier(s)
  local list = rawget(_G, "player").deployedTroops
  for i = #list, 1, -1 do
    if list[i] == s then table.remove(list, i) return true end
  end
  return false
end

-- How many more (or, below 0, whether he goes): 150% is one copy half the time.
function B.extraCount(pct)
  local more = pct / 100 - 1
  if more >= 0 then
    local n = math.floor(more)
    if chance(math.floor((more - n) * 100 + 0.5)) then n = n + 1 end
    return n
  end
  return chance(math.floor(-more * 100 + 0.5)) and -1 or 0
end

B.HEAVY = { "mp40", "stg44", "mg42" }

-- One enemy soldier, once: the run's numbers, his weapon, his place, his copies. Without a run
-- he waits for one (catchUp). waiting: made before the battle, so never sent to a flank.
function B.soldier(s, kind, waiting)
  if type(s) ~= "table" or s.faction ~= "axis" or kind == "corpse" or s.state == "dead" then return end
  if s.turboCopy or s.turboDone then return end   -- a copy has his original's numbers already
  local v = TURBO.active()
  if not v then return end
  s.turboDone = 1
  B.stats(s, v)
  if kind ~= "soldier" then return end
  if B.extra("heavy", v) and type(s.weapon) == "table" and s.weapon.tag == "k98"
    and type(rawget(_G, "weaponCreator")) == "function" then
    local tag = B.HEAVY[roll(#B.HEAVY)]
    pcall(weaponCreator, s.weapon, tag)
    if tag == "mg42" then s.spec = "gunner" end
  end
  -- From the flanks: only those sent in during a battle, not a Campaign map's defenders.
  if not waiting and inBattle() and B.extra("flanks", v) and type(rawget(_G, "alliedFrontLine")) == "function" then
    local p = rawget(_G, "player")
    local ok, front = pcall(alliedFrontLine)
    if ok and tonumber(front) then
      s.x = math.min(tonumber(p.endLine) or 12600, front + 150 + roll(350))
      s.y = roll(2) == 1 and 20 or 700
      s.targetx, s.targety = s.x, s.y
    end
  end
  local n = B.extraCount(v.count)
  if n < 0 then
    removeSoldier(s)
  else
    for _ = 1, n do B.copy(s) end
  end
end

function B.soldierSpawned(s, kind) B.soldier(s, kind, false) end

local function kindOf(s)
  if s.qmCrew or s.tag == "crew" or s.spec == "crew" then return "crew" end
  return "soldier"
end

-- Vehicles: numbers as they arrive; copies and removals the next frame, once the game's code that
-- sent the vehicle has finished with it.
local copying = false
function B.vehicleSpawned(veh)
  if type(veh) ~= "table" or veh.faction ~= "axis" or veh.turboDone then return end
  local v = TURBO.active()
  if not v then return end
  veh.turboDone = 1
  if v.vhealth ~= 100 then
    veh.maxHealth = math.max(1, times(veh.maxHealth, v.vhealth))
    veh.health = math.max(1, times(veh.health, v.vhealth))
  end
  if veh.skill and (v.cbt_low ~= 100 or v.cbt_high ~= 100) then veh.skill = B.cbt(veh.skill, v) end
  local V = _G.QM and _G.QM.Vehicles
  if copying or not V or (V.fixed and V.fixed(veh)) then return end
  local n = B.extraCount(v.vcount)
  if n == 0 then return end
  local E = _G.QM.Events
  E.after(0, function()
    local p = rawget(_G, "player")
    if n < 0 then
      for i = #p.deployedVehicles, 1, -1 do
        if p.deployedVehicles[i] == veh then table.remove(p.deployedVehicles, i) end
      end
      return
    end
    copying = true
    for i = 1, n do pcall(V.spawn, veh.tag, (veh.x or 0) + 60 * i, veh.y) end
    copying = false
  end, TURBO.ID)
end

-- The enemies made before the run started (a Campaign map is built before its battle): the
-- run's numbers now.
function B.catchUp()
  local p = rawget(_G, "player")
  if type(p) ~= "table" or not TURBO.active() then return end
  local waiting = {}
  for _, s in ipairs(p.deployedTroops or {}) do
    if type(s) == "table" and s.faction == "axis" and not s.turboDone and not s.turboCopy then waiting[#waiting + 1] = s end
  end
  for _, s in ipairs(waiting) do B.soldier(s, kindOf(s), true) end
  local vehicles = {}
  for _, veh in ipairs(p.deployedVehicles or {}) do
    if type(veh) == "table" and veh.faction == "axis" and not veh.turboDone then vehicles[#vehicles + 1] = veh end
  end
  for _, veh in ipairs(vehicles) do B.vehicleSpawned(veh) end
end

-- Classic's waves come when its deploy timer passes a mark; the timer runs faster or slower.
B.lastTimer = nil
function B.pace()
  local v = TURBO.active()
  local p = rawget(_G, "player")
  if not v or type(p) ~= "table" or p.gameType ~= 1 or p.mnb2SubGame == 8 then return end
  local t = tonumber(p.deployTimer)
  if not t then return end
  if B.lastTimer and t > B.lastTimer and v.wave_time ~= 100 then
    t = t + (t - B.lastTimer) * (100 / v.wave_time - 1)
    p.deployTimer = t
  end
  B.lastTimer = t
end

-- Every frame of a battle (QM.Events.after counts the battle's clock, so it waits while paused).
local function frame()
  if not inBattle() then return end
  pcall(B.pace)
  _G.QM.Events.after(0, frame, TURBO.ID)
end

-- Armour and artillery extras: with each Classic wave, and every three minutes in the Campaign.
-- Light vehicles only at first: a green squad has nothing against a tank.
B.LIGHT = { "sdkfz222", "sdkfz" }
B.ARMOUR = { "panzer4", "stug", "puma", "sdkfz222", "sdkfz" }
function B.armour()
  local p = rawget(_G, "player")
  local early
  if p.gameType == 0 then early = (tonumber(p.gainz) or 1) < 15 else early = (tonumber(p.currentWave) or 0) < 20 end
  local list = early and B.LIGHT or B.ARMOUR
  return list[roll(#list)]
end
function B.reinforce()
  local v = TURBO.active()
  if not v or not inBattle() then return end
  local V = _G.QM and _G.QM.Vehicles
  if V and B.extra("armour", v) then pcall(V.spawn, B.armour()) end
  if B.extra("artillery", v) and type(rawget(_G, "germanArtyPrefire")) == "function"
    and type(rawget(_G, "alliedFrontLine")) == "function" then
    pcall(function() germanArtyPrefire(alliedFrontLine(), roll(500) + 120) end)
  end
end

-- The Urb medal's rewards ----------------------------------------------------------------------
-- Old Hands: a man new to the player's squad arrives with the medal's XP, through the game's own
-- giveXp, so his promotions come with it.
function B.oldHand(s, kind)
  local p = rawget(_G, "player")
  if type(s) ~= "table" or kind ~= "soldier" or s.faction ~= "allied" or s.playerControlled ~= 1 or p.gameType ~= 0 then return end
  local d = TURBO.medal()
  if d and B.giveXp then pcall(B.giveXp, s, TURBO.OLD_HANDS[d]) end
end

-- Urb's Favour: help of a random kind, by the medal's chance.
local function front() return math.max(300, tonumber(alliedFrontLine()) or 300) end
B.HELP = {
  { "a supply drop", function() ribSupplies() end },
  { "reinforcements", function()
    local x, y = math.max(50, front() - 300), roll(2) == 1 and 20 or 700
    for i = 1, 3 do createGrunt(x - i * 40, y, "") end
  end },
  { "a tank", function()
    if roll(2) == 1 then spawnSherman() else spawnStuart() end
    local p = rawget(_G, "player")
    local tank = p.deployedVehicles[#p.deployedVehicles]
    -- It serves four minutes: near the squad, not at the map's start.
    tank.x = math.max(300, front() - 700)
  end },
  -- Far enough ahead that its spread doesn't reach the squad.
  { "a barrage on the Germans", function() alliedArtyPrefire(front() + 1200 + roll(600), 120 + roll(480)) end },
}
function B.favour()
  local d = TURBO.medal()
  if not d or not chance(TURBO.FAVOUR[d]) then return false end
  local help = B.HELP[roll(#B.HELP)]
  if pcall(help[2]) then TURBO.say("Urb's Favour: " .. help[1]) end
  return true
end

B.CLOCK = 180
local function campaignClock()
  local p = rawget(_G, "player")
  if not inBattle() or p.gameType ~= 0 then return end
  B.reinforce()
  B.favour()
  _G.QM.Events.after(B.CLOCK, campaignClock, TURBO.ID)
end

-- The squad: damage taken, as a lasting buff every Allied soldier holds.
function B.squadBuff()
  local v = TURBO.active()
  local Bf = _G.QM and _G.QM.Buffs
  if not Bf then return end
  Bf.define("turbo:hardship", { name = "TURBO", time = "lasting", damage_resist = 100 - (v and v.damage_taken or 100),
    held_by = { side = "allied" } })
end

-- The squad's XP and TP, by the run's numbers.
local function wrap(name, make)
  local orig = rawget(_G, name)
  if type(orig) == "function" then _G[name] = make(orig) end
end

function B.install()
  local E = _G.QM and _G.QM.Events
  if not E then return end
  E.on("soldier_spawned", B.soldierSpawned, TURBO.ID)
  E.on("soldier_spawned", B.oldHand, TURBO.ID)
  E.on("vehicle_spawned", B.vehicleSpawned, TURBO.ID)
  E.on("battle_start", function()
    pcall(B.catchUp)
    B.lastTimer = nil
    B.squadBuff()
    E.after(0, frame, TURBO.ID)
    E.after(B.CLOCK, campaignClock, TURBO.ID)
  end, TURBO.ID)
  E.on("wave_start", function() B.reinforce() end, TURBO.ID)

  wrap("giveXp", function(orig)
    B.giveXp = orig   -- without the run's XP percentage
    return function(dude, xp, ...)
      local v = type(dude) == "table" and dude.faction == "allied" and TURBO.active()
      if v and v.xp_earned ~= 100 and tonumber(xp) then xp = xp * v.xp_earned / 100 end
      return orig(dude, xp, ...)
    end
  end)
  -- Classic's XP comes at the end of a game, in one sum.
  wrap("postMNB2Mission", function(orig)
    return function(...)
      local p = rawget(_G, "player")
      local v = TURBO.active()
      local before = type(p) == "table" and tonumber(p.mnb2Experience)
      local out = { orig(...) }
      local after = type(p) == "table" and tonumber(p.mnb2Experience)
      if v and before and after and after > before and v.xp_earned ~= 100 then
        p.mnb2Experience = after + math.floor((after - before) * (v.xp_earned - 100) / 100 + 0.5)
      end
      return (table.unpack or unpack)(out)
    end
  end)
  local carry = 0
  wrap("giveTp", function(orig)
    return function(n, ...)
      local v = TURBO.active()
      if v and v.tp_earned ~= 100 and tonumber(n) and n > 0 then
        local want = n * v.tp_earned / 100 + carry
        n = math.floor(want + 1e-9)   -- 0.2 five times is a whole point, not 0.9999
        carry = math.max(0, want - n)
      end
      return orig(n, ...)
    end
  end)
end

return B
