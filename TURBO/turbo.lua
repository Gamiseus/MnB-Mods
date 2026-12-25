-- TURBO (Tunable Unfair Random Brutality Options): difficulty presets on top of the game's own.
-- This file: the numbers, the presets and Custom, saved presets and share codes, the run each
-- difficulty is locked into, the rewards and the tag in battle. turbo_battle.lua puts the numbers
-- to work on the battlefield.
local TURBO = _G.TURBO or {}
_G.TURBO = TURBO

TURBO.ID = "turbo"
TURBO.NAME = "TURBO"

-- Each number: its option id, its key in a share code, its values. Percent rows multiply what the
-- game made; pin adds points; extras are a chance in 100 (0 off, -1 random, rolled again each
-- time it fires).
local function range(lo, hi, step)
  local t = {}
  for v = lo, hi, step do t[#t + 1] = v end
  return t
end
TURBO.EXTRA_VALUES = { 0, 5, 10, 15, 20, 25, 35, 50, -1 }
TURBO.ROWS = {
  { id = "count", key = "n", values = range(25, 300, 5) },
  { id = "health", key = "h", values = range(50, 300, 5) },
  { id = "cbt_low", key = "cl", values = range(30, 400, 10) },
  { id = "cbt_high", key = "ch", values = range(30, 400, 10) },
  { id = "xp", key = "x", values = range(0, 300, 5) },
  { id = "pin", key = "p", values = range(0, 50, 5) },
  { id = "vcount", key = "vn", values = range(50, 200, 25) },
  { id = "vhealth", key = "vh", values = range(50, 250, 5) },
  { id = "wave_time", key = "w", values = range(50, 200, 5) },
  { id = "damage_taken", key = "d", values = range(50, 150, 5) },
  { id = "xp_earned", key = "e", values = range(50, 200, 5) },
  { id = "tp_earned", key = "t", values = range(50, 150, 5) },
  { id = "flanks", key = "fl", values = TURBO.EXTRA_VALUES, extra = true },
  { id = "heavy", key = "hv", values = TURBO.EXTRA_VALUES, extra = true },
  { id = "armour", key = "ar", values = TURBO.EXTRA_VALUES, extra = true },
  { id = "artillery", key = "at", values = TURBO.EXTRA_VALUES, extra = true },
}

-- The built-in presets, easiest first. Vanilla changes nothing. The numbers multiply each other: twice
-- the men with twice the health who hit three times as often are far more than twice as hard.
TURBO.ORDER = { "Furlough", "Recruit", "Green", "Vanilla", "Hardened", "Grim", "Urb" }
local function preset(t)
  local keys = { "count", "health", "cbt_low", "cbt_high", "xp", "pin", "vcount", "vhealth", "wave_time",
    "damage_taken", "xp_earned", "tp_earned", "flanks", "heavy", "armour", "artillery" }
  local out = {}
  for i, k in ipairs(keys) do out[k] = t[i] end
  return out
end
TURBO.PRESETS = {
  --                   count hp  cbtL cbtH xp  pin vcnt vhp wave dmg xpE tpE  fl  hv  ar  at
  Furlough = preset({ 50, 60, 50, 70, 50, 0, 50, 70, 150, 60, 100, 100, 0, 0, 0, 0 }),
  Recruit = preset({ 75, 75, 70, 80, 75, 0, 75, 80, 125, 75, 100, 100, 0, 0, 0, 0 }),
  Green = preset({ 90, 90, 90, 90, 90, 0, 100, 90, 110, 90, 100, 100, 0, 0, 0, 0 }),
  Vanilla = preset({ 100, 100, 100, 100, 100, 0, 100, 100, 100, 100, 100, 100, 0, 0, 0, 0 }),
  Hardened = preset({ 110, 105, 110, 110, 110, 5, 100, 110, 95, 100, 110, 105, 5, 5, 0, 0 }),
  Grim = preset({ 115, 110, 130, 120, 125, 5, 125, 115, 90, 100, 125, 110, 5, 10, 5, 5 }),
  Urb = preset({ 125, 115, 140, 130, 150, 10, 125, 130, 80, 105, 150, 120, -1, -1, -1, -1 }),
}
TURBO.CUSTOM = "Custom"

-- The game's Campaign difficulty names (modeTell), and the Urb medal's metal for each.
TURBO.GAME_DIFF = { [0] = "Normal", "Hard", "Unfair", "Brutal", "Masters" }
TURBO.METALS = { [0] = "iron", "bronze", "silver", "gold", "platinum" }
-- What the best medal a career holds gives its Campaigns, on every difficulty: XP a replacement
-- arrives with (Old Hands), and the chance in 100 of help every three minutes (Urb's Favour).
TURBO.OLD_HANDS = { [0] = 5, 10, 15, 20, 30 }
TURBO.FAVOUR = { [0] = 5, 8, 12, 16, 20 }

local function S() return _G.QM and _G.QM.settings and _G.QM.settings[TURBO.ID] or {} end
local function menu() return _G.QM and _G.QM.Menu end

function TURBO.rowById(id)
  for _, r in ipairs(TURBO.ROWS) do if r.id == id then return r end end
  return nil
end

local function holds(list, v)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end

-- The numbers the options hold now, each kept to its row's values (Vanilla's where it isn't).
function TURBO.current()
  local s, out = S(), {}
  for _, r in ipairs(TURBO.ROWS) do
    local v = tonumber(s[r.id])
    out[r.id] = (v and holds(r.values, v)) and v or TURBO.PRESETS.Vanilla[r.id]
  end
  return out
end

local function same(a, b)
  for _, r in ipairs(TURBO.ROWS) do
    if a[r.id] ~= b[r.id] then return false end
  end
  return true
end

-- Saved presets: one file each in turbo_presets/ in the save folder, holding its share code; the
-- file's name is the preset's name. Players can pass the files around too.
TURBO.saved = {}      -- { { name, values } }, by name
TURBO.DIR = "turbo_presets"

-- The preset a set of numbers matches: a built-in, then a saved one; else Custom.
function TURBO.match(values)
  for _, name in ipairs(TURBO.ORDER) do
    if same(values, TURBO.PRESETS[name]) then return name end
  end
  for _, p in ipairs(TURBO.saved) do
    if same(values, p.values) then return p.name end
  end
  return TURBO.CUSTOM
end

function TURBO.presetValues(name)
  if TURBO.PRESETS[name] then return TURBO.PRESETS[name] end
  for _, p in ipairs(TURBO.saved) do
    if p.name == name then return p.values end
  end
  return nil
end

-- Share codes: "TURBO1 n150 h150 cl300 ...", every row once, each value one of its row's.
function TURBO.encode(values)
  local parts = { "TURBO1" }
  for _, r in ipairs(TURBO.ROWS) do parts[#parts + 1] = r.key .. tostring(values[r.id]) end
  return table.concat(parts, " ")
end

-- The numbers in a code, or nil and why not.
function TURBO.decode(code)
  if type(code) ~= "string" then return nil, "no code" end
  local words = {}
  for w in code:gmatch("[^%s;,]+") do words[#words + 1] = w end
  if words[1] ~= "TURBO1" then return nil, "not a TURBO code" end
  local byKey = {}
  for _, r in ipairs(TURBO.ROWS) do byKey[r.key] = r end
  local out = {}
  for i = 2, #words do
    local key, num = words[i]:match("^(%a+)(%-?%d+)$")
    local r = key and byKey[key]
    if not r then return nil, "unknown part " .. words[i] end
    local v = tonumber(num)
    if not holds(r.values, v) then return nil, words[i] .. " is out of range" end
    if out[r.id] ~= nil then return nil, words[i] .. " is there twice" end
    out[r.id] = v
  end
  for _, r in ipairs(TURBO.ROWS) do
    if out[r.id] == nil then return nil, "the code has no " .. r.key end
  end
  return out
end

-- A preset name as a file name: letters, digits, spaces, _ and -, at most 24.
function TURBO.cleanName(name)
  name = tostring(name or ""):gsub("[^%w _%-]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return name:sub(1, 24)
end

function TURBO.loadSaved()
  TURBO.saved = {}
  local fs = love and love.filesystem
  if not fs or not fs.getDirectoryItems then return end
  local ok, items = pcall(fs.getDirectoryItems, TURBO.DIR)
  if not ok or type(items) ~= "table" then return end
  table.sort(items)
  for _, file in ipairs(items) do
    local name = file:match("^(.+)%.txt$")
    if name and not TURBO.PRESETS[name] and name ~= TURBO.CUSTOM then
      local okRead, text = pcall(fs.read, TURBO.DIR .. "/" .. file)
      local values = okRead and TURBO.decode(text)
      if values then TURBO.saved[#TURBO.saved + 1] = { name = name, values = values } end
    end
  end
end

local function say(text)
  if type(rawget(_G, "anounceStuff")) == "function" then pcall(anounceStuff, text) end
  print("[TURBO] " .. text)
end
TURBO.say = say

-- Options --------------------------------------------------------------------------------------

TURBO.ready = false     -- set callbacks wait until the saved settings are in
local writing = false  -- while TURBO itself writes rows

local function option(id)
  local M = menu()
  local mod = M and M.optionsByMod and M.optionsByMod[TURBO.ID]
  for _, o in ipairs(mod and mod.options or {}) do
    if o.id == id then return o end
  end
  return nil
end

local function setOption(id, value)
  local M, o = menu(), option(id)
  if M and o then M.setOptionValue(TURBO.ID, o, value) end
end

-- The Difficulty list: the built-ins, the saved presets, Custom.
function TURBO.refreshList()
  local o = option("difficulty")
  if not o then return end
  local list = {}
  for _, n in ipairs(TURBO.ORDER) do list[#list + 1] = n end
  for _, p in ipairs(TURBO.saved) do list[#list + 1] = p.name end
  list[#list + 1] = TURBO.CUSTOM
  o.options, o.labels = list, nil
end

function TURBO.applyPreset(name)
  local values = TURBO.presetValues(name)
  if not values then return false end
  writing = true
  for _, r in ipairs(TURBO.ROWS) do
    if S()[r.id] ~= values[r.id] then setOption(r.id, values[r.id]) end
  end
  writing = false
  return true
end

-- After a row changes: the preset its numbers match, or Custom.
function TURBO.rematch()
  local name = TURBO.match(TURBO.current())
  if S().difficulty ~= name then
    writing = true
    setOption("difficulty", name)
    writing = false
  end
end

function TURBO.onDifficulty(value)
  if not TURBO.ready or writing then return end
  if value ~= TURBO.CUSTOM then TURBO.applyPreset(value) end
end

function TURBO.onRow()
  if not TURBO.ready or writing then return end
  TURBO.rematch()
end

-- The options from config.toml get TURBO's set functions (QuarterMaster keeps them when the
-- file's copy arrives).
function TURBO.registerOptions()
  local M = menu()
  if not M or not M.registerOption then return end
  local function hook(id, fn)
    local o = option(id)
    if o then
      o.set = fn   -- config.toml's copy is in already
    else
      M.registerOption(TURBO.ID, TURBO.NAME, { id = id, label = id, option_type = "cycle", set = fn })
    end
  end
  hook("difficulty", function(v) TURBO.onDifficulty(v) end)
  for _, r in ipairs(TURBO.ROWS) do hook(r.id, function() TURBO.onRow() end) end
end

-- The submenus of numbers: config.toml shows them only under Custom, for the launcher, which
-- can't fill a preset's numbers in. In the game they show for every preset.
TURBO.SUBMENUS = { "enemy_soldiers", "enemy_vehicles", "waves_squad", "extras" }

-- Once the saved settings are in: the saved presets listed, the numbers shown, and a preset
-- picked in the launcher filled in.
function TURBO.start()
  if TURBO.ready then return end
  TURBO.loadSaved()
  TURBO.refreshList()
  for _, id in ipairs(TURBO.SUBMENUS) do
    local o = option(id)
    if o then o.show_if = nil end
  end
  TURBO.ready = true
  local d = S().difficulty
  if d and d ~= TURBO.CUSTOM and TURBO.presetValues(d) then TURBO.applyPreset(d) else TURBO.rematch() end
  TURBO.showRun()
end

-- Buttons (config.toml on_click).
function TURBO.savePreset()
  local name = TURBO.cleanName(S().preset_name)
  if name == "" then
    local i = 1
    while TURBO.presetValues("Custom " .. i) do i = i + 1 end
    name = "Custom " .. i
  end
  if TURBO.PRESETS[name] or name == TURBO.CUSTOM then
    say("TURBO: " .. name .. " is a built-in name; pick another")
    return false
  end
  local fs = love and love.filesystem
  if not fs then return false end
  pcall(fs.createDirectory, TURBO.DIR)
  local ok, wrote = pcall(fs.write, TURBO.DIR .. "/" .. name .. ".txt", TURBO.encode(TURBO.current()))
  if not (ok and wrote) then
    say("TURBO: could not save " .. name)
    return false
  end
  TURBO.loadSaved()
  TURBO.refreshList()
  writing = true
  setOption("difficulty", TURBO.match(TURBO.current()))
  writing = false
  say("TURBO: saved " .. name)
  return true
end

function TURBO.deletePreset()
  local name = S().difficulty
  if not name or TURBO.PRESETS[name] or name == TURBO.CUSTOM then
    say("TURBO: pick a saved preset under Difficulty to delete it")
    return false
  end
  local fs = love and love.filesystem
  local ok, removed = false, false
  if fs and fs.remove then ok, removed = pcall(fs.remove, TURBO.DIR .. "/" .. name .. ".txt") end
  if not (ok and removed) then
    say("TURBO: could not delete " .. name)
    return false
  end
  TURBO.loadSaved()
  TURBO.refreshList()
  writing = true
  setOption("difficulty", TURBO.match(TURBO.current()))
  writing = false
  say("TURBO: deleted " .. name)
  return true
end

function TURBO.copyCode()
  local code = TURBO.encode(TURBO.current())
  if love and love.system and love.system.setClipboardText then pcall(love.system.setClipboardText, code) end
  say("TURBO: code copied")
  return code
end

-- Paste: the clipboard's code into the rows, as the preset it matches or Custom.
function TURBO.pasteCode(text)
  if text == nil and love and love.system and love.system.getClipboardText then
    local ok, clip = pcall(love.system.getClipboardText)
    text = ok and clip or nil
  end
  local values, why = TURBO.decode(text)
  if not values then
    say("TURBO: can't use that code (" .. tostring(why) .. ")")
    return false
  end
  writing = true
  for _, r in ipairs(TURBO.ROWS) do setOption(r.id, values[r.id]) end
  setOption("difficulty", TURBO.match(values))
  writing = false
  say("TURBO: code loaded as " .. TURBO.match(values))
  return true
end

-- Runs ----------------------------------------------------------------------------------------
-- The difficulty is locked into a run: a Campaign from its first battle to its win, loss or
-- reset, a Classic game from its start to its end. The run's numbers are kept in the save.

local function save() return _G.QM and _G.QM.Save end

-- The run of the save in play (kept here too, so the tag drawn each frame doesn't copy it).
local cache = { player = nil, run = nil }
function TURBO.run()
  local p = rawget(_G, "player")
  if cache.player ~= p then
    local Sv = save()
    cache.player, cache.run = p, Sv and Sv.get(TURBO.ID, "run") or nil
  end
  return cache.run
end

local function setRun(run)
  local Sv = save()
  if Sv then Sv.set(TURBO.ID, "run", run) end
  cache.player, cache.run = rawget(_G, "player"), run
  TURBO.showRun()
end

function TURBO.forgetRun() cache.player = nil end

function TURBO.startRun(mode)
  local values = TURBO.current()
  local p = rawget(_G, "player") or {}
  local run = { mode = mode, preset = TURBO.match(values), values = values, diff = tonumber(p.diff) or 0,
    step = tonumber(p.gainz) or 1, started = true }
  setRun(run)
  return run
end

-- A Campaign already under way when TURBO first sees it plays on as Vanilla, with no medal.
function TURBO.startLateRun()
  local p = rawget(_G, "player") or {}
  setRun({ mode = "campaign", preset = "Vanilla", values = TURBO.PRESETS.Vanilla, late = true,
    diff = tonumber(p.diff) or 0, step = tonumber(p.gainz) or 1, started = true })
end

-- A new profile, or the game's Campaign reset (newProfile keeps data it doesn't know): no run.
function TURBO.endRun()
  if TURBO.run() then setRun(nil) end
end

-- A run starts with a battle: a Campaign's first, or a Classic game. The game builds a Campaign
-- map and its enemies before the battle (at the profile's load, or after the last battle), so
-- those enemies wait and get the run's numbers when it starts (turbo_battle.lua, catchUp).
function TURBO.battleStart()
  local p = rawget(_G, "player")
  if type(p) ~= "table" then return nil end
  local run = TURBO.run()
  if p.gameType == 0 then
    -- Step 1 is a Campaign's start, whatever the day: a retried landing moves the day on.
    local fresh = (tonumber(p.gainz) or 1) == 1
    if run and run.mode == "campaign" and not run.ended then
      if not run.started then
        run = nil      -- made before any battle (TURBO 1.0.0 did): the options decide again
      elseif fresh and (run.step or 1) > 1 then
        run.ended = true   -- back at the first battle: the last Campaign was lost
      end
    end
    if not run or run.mode ~= "campaign" or run.ended then
      if fresh then return TURBO.startRun("campaign") end
      TURBO.startLateRun()
      return TURBO.run()
    end
    if run.step ~= p.gainz then
      run.step = tonumber(p.gainz) or run.step
      setRun(run)
    end
    return run
  end
  -- Classic: one battle is one game, so each starts a run (one left by a game closed mid-battle
  -- goes).
  return TURBO.startRun("classic")
end

-- The numbers in play now, or nil when no run is on (nothing changes then). A run on a built-in
-- preset has that preset's numbers as they are in this version, not those it was started with.
function TURBO.active()
  local run = TURBO.run()
  if not (run and run.started and not run.ended) then return nil end
  return TURBO.PRESETS[run.preset] or run.values
end

function TURBO.battleEnd()
  local run = TURBO.run()
  if run and run.mode == "classic" then setRun(nil) end
end

-- The Campaign is won (the game's victory day): the Urb medal for a whole run on Urb, of the
-- metal of the game's difficulty it was won on.
function TURBO.campaignWon()
  local run = TURBO.run()
  if not run or run.mode ~= "campaign" or run.ended then return end
  local p = rawget(_G, "player") or {}
  local diff = math.max(0, math.min(4, tonumber(p.diff) or run.diff or 0))
  if not run.late and run.preset == "Urb" and _G.QM and _G.QM.Ribbons then
    _G.QM.Ribbons.give("turbo:urb_" .. TURBO.METALS[diff])
    -- The men who were there: the game's own Campaign Star, so a save without TURBO still draws it.
    for _, s in ipairs(p.deployedTroops or {}) do
      if type(s) == "table" and s.playerControlled == 1 and s.dead ~= 1 and (tonumber(s.health) or 0) > 0
        and type(rawget(_G, "giveAward")) == "function" then
        pcall(giveAward, s, "Campaign Star for participating in the Urb Campaign", 18)
      end
    end
  end
  run.ended = true
  setRun(run)
end

-- "Grim, Campaign on Unfair", for the locked This Run row, the tag and the debrief.
function TURBO.describe(run)
  run = run or TURBO.run()
  if not run or run.ended or not run.started then return nil end
  if run.mode == "campaign" then
    local diff = TURBO.GAME_DIFF[math.max(0, math.min(4, run.diff or 0))]
    return run.preset .. ", Campaign on " .. diff .. (run.late and " (started before TURBO)" or "")
  end
  return run.preset .. ", Classic"
end

function TURBO.showRun()
  if not TURBO.ready then return end
  local text = TURBO.describe() or "None"
  if S().this_run ~= text then setOption("this_run", text) end
end

-- Rewards and the tag -------------------------------------------------------------------------

-- The best Urb medal of this career, 0 (iron) to 4 (platinum), or nil.
function TURBO.medal()
  local R = _G.QM and _G.QM.Ribbons
  for d = 4, 0, -1 do
    if R and R.has("turbo:urb_" .. TURBO.METALS[d]) then return d end
  end
  return nil
end

function TURBO.defineRibbons()
  local R = _G.QM and _G.QM.Ribbons
  if not R then return end
  for d = 0, 4 do
    local metal = TURBO.METALS[d]
    R.define("turbo:urb_" .. metal, {
      name = "Urb Medal, " .. metal:sub(1, 1):upper() .. metal:sub(2),
      text = "Won the Campaign on Urb with the game on " .. TURBO.GAME_DIFF[d] .. ". Replacements arrive with "
        .. TURBO.OLD_HANDS[d] .. " XP, and Urb's Favour may send help.",
      image = "turbo_medal_" .. metal,
    })
  end
end

-- The best medal, top right in a Campaign battle, under the run's name.
local function drawMedal(p)
  local d = p.gameType == 0 and TURBO.medal()
  local img = d and rawget(_G, "turbo_medal_" .. TURBO.METALS[d])
  if img and love.graphics.draw then
    love.graphics.draw(img, 1220 + (p.screenx or 0), 42 + (p.screeny or 0), 0, 0.65, 0.65)
  end
end

-- Top right in battle, under the game's step and attempt lines.
function TURBO.drawTag()
  local run = TURBO.run()
  local p = rawget(_G, "player")
  if type(p) == "table" then drawMedal(p) end
  if not run or run.ended or type(p) ~= "table" or (run.preset == "Vanilla" and not run.late) then return end
  local g = love and love.graphics
  if not (g and g.printf) then return end
  local font = g.getFont and g.getFont()
  if rawget(_G, "daFont") then g.setFont(daFont) end
  -- The Campaign's lines are small (y 5 and 15); Classic's wave and kills lines are larger (y 5 and 25).
  local y = p.gameType == 0 and 25 or 45
  g.printf({ { 1, 0.85, 0.6 }, "TURBO: " .. run.preset }, 1070 + (p.screenx or 0), y + (p.screeny or 0), 200, "right")
  if font then g.setFont(font) end
end

function TURBO.debrief()
  local run = TURBO.run()
  if not run or (run.preset == "Vanilla" and not run.late) then return nil end
  local text = TURBO.describe(run)
  return text and ("DIFFICULTY: " .. text:upper()) or nil
end

-- Wraps -----------------------------------------------------------------------------------------

local function wrap(name, make)
  local orig = rawget(_G, name)
  if type(orig) == "function" then _G[name] = make(orig) end
end

function TURBO.install()
  TURBO.registerOptions()
  TURBO.defineRibbons()
  local E = _G.QM and _G.QM.Events
  if E then
    E.on("game_loaded", function() TURBO.forgetRun() TURBO.start() TURBO.showRun() end, TURBO.ID)
    E.on("battle_start", function() TURBO.start() TURBO.battleStart() end, TURBO.ID)
    E.on("battle_end", function() TURBO.battleEnd() end, TURBO.ID)
  end
  if _G.QM and _G.QM.Debrief then _G.QM.Debrief.add(TURBO.ID, function() return TURBO.debrief() end) end
  wrap("newProfile", function(orig)
    return function(...)
      local out = { orig(...) }
      pcall(TURBO.endRun)
      return (table.unpack or unpack)(out)
    end
  end)
  wrap("steam_victoryDay", function(orig)
    return function(...)
      pcall(TURBO.campaignWon)
      return orig(...)
    end
  end)
end

return TURBO
