---@type Warbandeer_Characters
local ns = select(2, ...)

-- Profession specializations (nazumods/wow#1146): which specialization tabs (Alchemy: Transmutation,
-- Potion Mastery; Engineering: Goblin / Gnome; ...) a character has unlocked. Pure given the injected
-- C_ProfSpecs table, so it is spec-testable; data/professions.lua calls it from the trade-skill scan
-- and stores the result as `professions.details[skillLineID].specs` (a list of tab names).

-- Enum.ProfessionsSpecTabState.Unlocked (documented values: 0 Locked, 1 Unlocked, 2 Unlockable)
local TAB_UNLOCKED = 1

---The names of the specialization tabs already unlocked for a skill line, in tab order. Returns nil when
---the API can't answer (missing on the client, no config yet) so the caller keeps the previous capture;
---returns an empty list when the profession has tabs but none is unlocked (or has no specializations).
---@param skillLineID integer  the expansion (child) skill line the spec tabs hang off
---@param P table?  C_ProfSpecs (injected; nil / missing functions = unsupported client, e.g. Forever)
---@return string[]?
function ns.CaptureProfSpecs(skillLineID, P)
  if not (P and P.GetSpecTabIDsForSkillLine and P.GetConfigIDForSkillLine
          and P.GetStateForTab and P.GetTabInfo) then return nil end
  local configID = P.GetConfigIDForSkillLine(skillLineID)
  -- 0 is Blizzard's "no config" (ProfessionsSpecFrameMixin:Refresh checks `configID == 0`); 0 is truthy in Lua
  if not configID or configID == 0 then return nil end
  local tabIDs = P.GetSpecTabIDsForSkillLine(skillLineID)
  if not tabIDs then return nil end
  local names = {}
  for _, tabID in ipairs(tabIDs) do
    if P.GetStateForTab(tabID, configID) == TAB_UNLOCKED then
      local info = P.GetTabInfo(tabID)
      if info and info.name and info.name ~= "" then names[#names + 1] = info.name end
    end
  end
  return names
end

---Total specialization points spent across all of a skill line's spec trees. Returns nil when the API
---can't answer (missing on the client, no config yet) so the caller keeps the previous capture.
---Spend comes from C_Traits.GetTreeCurrencyInfo (`spentInTree` per currency): TraitTreeInfo has no
---`pointsSpent` field, so reading it always summed to 0.
---@param skillLineID integer  the expansion (child) skill line the spec trees hang off (#1198)
---@param P table?  C_ProfSpecs (injected)
---@param T table?  C_Traits (injected)
---@return integer?
function ns.CaptureSpecPoints(skillLineID, P, T)
  if not (P and P.GetConfigIDForSkillLine and T and T.GetConfigInfo and T.GetTreeCurrencyInfo) then return nil end
  local configID = P.GetConfigIDForSkillLine(skillLineID)
  if not configID or configID == 0 then return nil end
  local configInfo = T.GetConfigInfo(configID)
  if not (configInfo and configInfo.treeIDs) then return nil end
  local points = 0
  for _, treeID in ipairs(configInfo.treeIDs) do
    for _, cur in ipairs(T.GetTreeCurrencyInfo(configID, treeID, false) or {}) do
      points = points + (cur.spentInTree or 0)
    end
  end
  return points
end
