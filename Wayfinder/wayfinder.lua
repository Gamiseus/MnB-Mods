-- Keybind actions for Wayfinder, and the Building Walls And Cover switch.

local M = {}

local function cue(text)
  print("[Wayfinder] " .. text)
  if player and player.textCue then
    player.textCue[#player.textCue + 1] = { name = text, x = (player.screenx or 0) + 600, y = 300, alpha = 255 }
  end
end

function M.toggleOverlay()
  pathfinding.debugOverlay = not pathfinding.debugOverlay
  cue(pathfinding.debugOverlay and "Navigation grid overlay ON" or "Navigation grid overlay OFF")
end

-- Building Walls And Cover (config.toml). Off: the profiles of structures.toml are taken away,
-- so sight and cover in and around buildings are the game's; on again, they are put back.
-- Called every frame of a battle (qm.toml, wayfinder:update); does nothing unless it changed.
local OWNER = "wayfinder"
local stored -- key -> profile while they are taken away

-- Wayfinder's profile keys: QuarterMaster 2.4.1 lists them; 2.4.0 keeps each key's owner in
-- QM.Structures.owners.
local function ownKeys(S)
  if S.keys then return S.keys(OWNER) end
  local out = {}
  for key, owner in pairs(S.owners) do
    if owner == OWNER then out[#out + 1] = key end
  end
  return out
end

function M.structures()
  local S = QM and QM.Structures
  if not (S and (S.keys or type(S.owners) == "table")) then return end
  local v = player and player.option_structuresEnabled
  local on = v == 1 or v == true -- unset is off, the default
  if on == (stored == nil) then return end
  if not on then
    stored = {}
    for _, key in ipairs(ownKeys(S)) do
      stored[key] = S.profile(key)
      S.define(key, nil, OWNER)
    end
  else
    -- shortcut: a key another mod also profiles stays without one while ours is off, as
    -- QuarterMaster keeps one profile per key; upgrade if two such mods are run together.
    for key, profile in pairs(stored) do
      if S.profile(key) == nil then S.define(key, profile, OWNER) end
    end
    stored = nil
  end
  S.rebuild()
end

return M
