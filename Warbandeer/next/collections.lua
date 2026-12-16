---@class Warbandeer
---@field NextCollections NextCollections
local ns = select(2, ...)

-- Collection goals for `/wb next`, driven by what the user has already told Collected.
-- Only S and A tiers and wishlist flags count as interest; B and below are ignored.
-- Goals are open-ended: Collected does not size the remaining work.

---@class NextCollections
local Collections = {}
ns.NextCollections = Collections

-- Fixed list so the picker always has something to offer, even with no ratings yet.
local DOMAINS = {
  { id = "collect:sets",      title = "Armor sets",    tiers = "sets",    wanted = "sets" },
  { id = "collect:weapons",   title = "Weapon looks",  tiers = "weapons", wanted = "weapons" },
  { id = "collect:cosmetics", title = "Shirts and tabards", wanted = "cosmetics" },
  { id = "collect:illusions", title = "Illusions",     wanted = "illusions" },
}

---@param interest CollectedInterest?  from WarbandeerCollectedApi:Interest(); nil when Collected is absent
---@return NextGoal[]
function Collections.Goals(interest)
  local goals = {}
  for _, d in ipairs(DOMAINS) do
    local top, a, wanted = 0, 0, 0
    if interest then
      local t = d.tiers and interest[d.tiers]
      if t then top, a = t.S, t.A end
      wanted = interest.wanted[d.wanted] or 0
    end
    local parts = {}
    if top > 0 then parts[#parts + 1] = top .. " S" end
    if a > 0 then parts[#parts + 1] = a .. " A" end
    if wanted > 0 then parts[#parts + 1] = wanted .. " wishlisted" end
    goals[#goals + 1] = {
      id = d.id,
      category = "collections",
      title = "Collect " .. d.title:lower(),
      detail = #parts > 0 and table.concat(parts, ", ") or nil,
      suggested = (top + a + wanted) > 0,
      strength = top * 2 + a + wanted,
    }
  end
  return goals
end
