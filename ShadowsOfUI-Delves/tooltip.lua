---@type ShadowsOfUI_Delves
local ns = select(2, ...)

local floor = math.floor
local Player = ns.wow.Player
local LABEL = NORMAL_FONT_COLOR
local MUTED = GRAY_FONT_COLOR
local DETAIL = WHITE_FONT_COLOR -- the run-count / [%] / XP-hr detail text
local VALUE = CreateColor(0.78, 0.44, 1.0) -- bright violet accent for the data value (a brighter take on epic purple, pops on the dark tooltip)

-- GetDelveStats walks every tracked character, and the pin tooltip re-runs this about every 0.2s while
-- hovered (#1084). Keep the last answer for a second: long enough to cover a hover, short enough that a
-- run finishing is picked up on the next look.
local STATS_TTL = 1
local statsKey, statsAt, statsVal
local function delveStats(poiName)
  local tier = ns.AssumedTier()
  local key = poiName .. "\031" .. tostring(tier)
  local now = GetTime()
  if key ~= statsKey or not statsAt or now - statsAt >= STATS_TTL then
    statsKey, statsAt, statsVal = key, now, ns.api:GetDelveStats(poiName, tier)
  end
  return statsVal
end

-- Append the current character's average completion time for `poiName` to a tooltip (or a muted
-- "no runs" hint for a delve we haven't timed), plus an average-XP line for leveling characters.
-- Returns false when there's nothing to show.
---@param tooltip table
---@param poiName string?
---@return boolean appended
local function appendDelveTime(tooltip, poiName)
  if not poiName then return false end
  local stats = delveStats(poiName)
  local me = ns.api:GetCurrentCharacter()
  local mine
  if stats then
    for _, s in ipairs(stats) do
      if s.name == me then mine = s; break end
    end
  end
  if mine then
    local label = mine.scope ~= "all" and ("Avg completion (%s): "):format(mine.scope) or "Avg completion: "
    local runs = DETAIL:WrapTextInColorCode(("· %d run%s"):format(mine.count, mine.count == 1 and "" or "s"))
    local tail = mine.scope == "all" and (" " .. DETAIL:WrapTextInColorCode("(all tiers)")) or ""
    tooltip:AddLine(LABEL:WrapTextInColorCode(label) .. VALUE:WrapTextInColorCode(ns.FormatDuration(mine.avg)) .. "  " .. runs .. tail, nil, nil, nil, true)

    -- Leveling value: average XP per run + XP/hr (avg XP ÷ avg time).  Leveling-only — XP isn't
    -- tracked at max level, and an explicit cap gate (mirroring ShadowsOfUI-QuestXP) drops any
    -- stale leveling-run XP still lingering in the rolling window on a freshly-capped character.
    if not Player:isMaxLevel() and mine.avgXp and mine.avgXp > 0 then
      local xpLabel = mine.scope ~= "all" and ("Avg XP (%s): "):format(mine.scope) or "Avg XP: "
      -- Share of a full level: avg XP over the current level's total XP (UnitXPMax, start-to-ding).
      local maxXP = Player:GetMaxXP()
      local pct = maxXP > 0 and (" " .. DETAIL:WrapTextInColorCode(("[%d%%]"):format(floor(mine.avgXp / maxXP * 100 + 0.5)))) or ""
      local rate = ""
      if mine.avg > 0 then
        local perHour = floor(mine.avgXp / mine.avg * 3600 + 0.5)
        rate = "  " .. DETAIL:WrapTextInColorCode(("· %s XP/hr"):format(AbbreviateNumbers(perHour)))
      end
      tooltip:AddLine(LABEL:WrapTextInColorCode(xpLabel) .. VALUE:WrapTextInColorCode(BreakUpLargeNumbers(mine.avgXp)) .. pct .. rate, nil, nil, nil, true)
    end
  else
    tooltip:AddLine(MUTED:WrapTextInColorCode("No timed runs yet"), nil, nil, nil, true)
  end
  return true
end

-- Delve entrance pins build their tooltip in DelveEntrancePinMixin:OnMouseEnter (hooked below,
-- deferred — NOT the AreaPOIPinMixin base; see the block comment on the hook); gate to delve
-- pins via C_AreaPoiInfo.GetDelvesForMap, append our line, and re-Show so the tooltip resizes
-- around it (mirrors ShadowsOfUI-Quests).  Shift hides the block (suite convention).
-- The delve entrances on a map don't change within a session, but the pin tooltip re-runs this about
-- every 0.2s while hovered (#1084): remember each map's entrance ids as a set. Only a non-empty answer is
-- kept, since an empty one can just mean the map's POI data hasn't loaded yet.
local delveIdsByMap = {}
local function isDelveEntrance(mapID, areaPoiID)
  local set = delveIdsByMap[mapID]
  if not set then
    local delves = C_AreaPoiInfo.GetDelvesForMap(mapID)
    if not (delves and #delves > 0) then return false end
    set = {}
    for _, id in ipairs(delves) do set[id] = true end
    delveIdsByMap[mapID] = set
  end
  return set[areaPoiID] == true
end

local function onPinEnter(pin)
  if IsShiftKeyDown() then return end
  local poiInfo = pin.poiInfo
  local areaPoiID = (poiInfo and poiInfo.areaPoiID) or pin.areaPoiID
  if not areaPoiID then return end
  local map = pin.GetMap and pin:GetMap()
  local mapID = map and map.GetMapID and map:GetMapID()
  if not mapID then return end
  if not isDelveEntrance(mapID, areaPoiID) then return end
  local name = poiInfo and poiInfo.name
  if not name then
    local info = C_AreaPoiInfo.GetAreaPOIInfo(mapID, areaPoiID)
    name = info and info.name
  end
  if appendDelveTime(GameTooltip, name) then GameTooltip:Show() end
end

-- Delve entrance pins use DelveEntrancePinMixin, which lives in Blizzard_SharedMapDataProviders —
-- a LoadOnDemand package that only loads with the World Map, AFTER us. So the mixin is nil at
-- login; defer the hook until that package loads (ContinueOnAddOnLoaded fires immediately if it's
-- already up). We hook DelveEntrancePinMixin directly, not the AreaPOIPinMixin base: the delve pin
-- is a CreateSubPin of it, and CreateSubPin COPIES the parent's methods, so a base-mixin hook never
-- reaches the copy the pins actually call. Guarded so a client/mixin rename just disables the line.
EventUtil.ContinueOnAddOnLoaded("Blizzard_SharedMapDataProviders", function()
  if DelveEntrancePinMixin and DelveEntrancePinMixin.OnMouseEnter then
    hooksecurefunc(DelveEntrancePinMixin, "OnMouseEnter", onPinEnter)
  end
end)
