---@type Warbandeer_Collected
local ns = select(2, ...)

-- What the user has said they care about, summarised for sibling addons (Warbandeer's `/wb next`).
-- Plain reads over the rating and wishlist tables, so it runs without the client.

---@class CollectedInterestTally
---@field S number
---@field A number
---@field B number

---@class CollectedInterest
---@field sets CollectedInterestTally     armour sets by baseline tier (race overrides are ignored)
---@field weapons CollectedInterestTally  weapon looks by tier
---@field wanted { sets: number, weapons: number, cosmetics: number, illusions: number }

---@param ranks table<any, string>  id -> tier letter
---@return CollectedInterestTally
local function tally(ranks)
  local t = { S = 0, A = 0, B = 0 }
  for _, r in pairs(ranks) do
    if t[r] then t[r] = t[r] + 1 end
  end
  return t
end

---Counts of S/A/B-rated armour sets and weapon looks plus the four wishlist sizes.
---@return CollectedInterest
function ns:InterestSummary()
  return {
    sets = tally(self.db.rank),
    weapons = tally(self.db.weaponRank),
    wanted = {
      sets = self:WantedCount(),
      weapons = self:WeaponWantedCount(),
      cosmetics = self:CosmeticWantedCount(),
      illusions = self:IllusionWantedCount(),
    },
  }
end
