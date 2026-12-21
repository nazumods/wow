---@class Warbandeer_Collected
---@field CurrentRelease fun(): number
---@field NewSetIds { patch: string?, ids: table<number, boolean> }  data/newsets.lua
---@field NewLookIds { patch: string?, ids: table<number, boolean> }  data/newlooks.lua
---@field UnratedScope fun(kind: "set"|"weapon"): UnratedScope
---@field UnratedSets fun(groups: table[], scope: UnratedScope, db: table, seen: table<number, boolean>?, upcoming: boolean?): UnratedEntry[]
---@field UnratedWeapons fun(sources: table[], scope: UnratedScope, db: table, seen: table<number, boolean>?, upcoming: boolean?): UnratedEntry[]
---@field SetRated fun(db: table, setId: number): boolean
---@field SetNeedsRating fun(db: table, setId: number, scope: UnratedScope, release: number): boolean
---@field GroupHasUnratedSet fun(db: table, grp: table, scope: UnratedScope): boolean
---@field WeaponCellUnrated fun(db: table, visuals: number[], scope: UnratedScope, release: number): boolean
---@field GroupHasUnratedWeapon fun(db: table, grp: table, scope: UnratedScope): boolean
---@field RateUnrated fun(self, entry: UnratedEntry, rank: string): number, number[]
---@field ClearRated fun(self, kind: "set"|"weapon", ids: number[], rank: string): number
---@field ParseUnratedArgs fun(args: string?): UnratedAction
local ns = select(2, ...)

-- "What is new and still unrated?" — the pure selection behind `/collected unrated` (batch L, CO7).
-- New content arrives unrated (ratings are user-authored, nothing is bundled), so the goal tracker
-- has nothing to suggest from until the user rates it; this lists what is waiting.
--
-- Pure over plain tables so it runs under busted: the caller hands in the source groups, a scope and
-- the account db. **What "new" means is the scope** (`ns.UnratedScope`):
--   * with data (data/newsets.lua, data/newlooks.lua): an id the last patch's PTR delta added. Written
--     by tools/update-sets.ps1, stamped with the patch, kept after the patch goes live, replaced when the
--     next patch's delta appears. Matched by id alone, whatever row the live grid files it under.
--   * without data (an empty list): FALLBACK to the whole current release, `#ns.Releases` (all of
--     Midnight while 12.2 is still release 12). Callers say so in their output.
--
-- Scope: armour sets (tier keyed by setId) and weapon looks (tier keyed by visualID). Cosmetics and
-- illusions have no tier store and no release tag, so they cannot be "unrated" or "new" yet.

---@class UnratedEntry
---@field kind "set"|"weapon"
---@field id number  the group (sets) or source (weapons) id
---@field name string
---@field category string?
---@field upcoming boolean  from the PTR-only delta, not live yet
---@field total number  how many sets / looks the group holds
---@field ids number[]  the unrated setIds / visualIDs, in authored order

---The newest release in the list.
---@return number
function ns.CurrentRelease()
  return #ns.Releases
end

---@class UnratedScope
---@field release number  fallback: the current release
---@field ids table<number, boolean>?  the new-in-patch ids, or nil when there is no data (fallback)
---@field patch string?  the patch those ids were added in

---What "new" means right now, for sets or weapon looks. Falls back to the whole current release when
---the id list is empty (a fresh install of the data, or before any PTR delta was ever generated).
---@param kind "set"|"weapon"
---@return UnratedScope
function ns.UnratedScope(kind)
  local new = kind == "set" and ns.NewSetIds or ns.NewLookIds
  local ids = new and new.ids and next(new.ids) and new.ids or nil
  return { release = ns.CurrentRelease(), ids = ids, patch = ids and new.patch or nil }
end

-- Is this set / look new under `scope`? `release` is its group's (fallback only).
local function isNew(scope, id, release)
  if scope.ids then return scope.ids[id] == true end
  return release == scope.release
end

-- A set counts as rated when it has a baseline tier OR any per-race override: an override means the
-- user has already looked at it.
---@param db table  needs `rank` and `raceRank`
---@param setId number
---@return boolean
local function setRated(db, setId)
  return db.rank[setId] ~= nil or db.raceRank[setId] ~= nil
end
ns.SetRated = setRated

-- Row/cell tests for the grids' "unrated only" filter. Same notion of "unrated" as the lists above,
-- as pure functions of the db so the filter decision is specced rather than left to the client.

---Is this set new under `scope` and still without a tier? The per-cell test of the "unrated only" filter.
---@param db table
---@param setId number
---@param scope UnratedScope
---@param release number  the group's release (fallback only)
---@return boolean
function ns.SetNeedsRating(db, setId, scope, release)
  return isNew(scope, setId, release) and not setRated(db, setId)
end

---Does any new set of this armour group lack a tier?
---@param db table
---@param grp table  ns.Sets / ns.PtrSets group
---@param scope UnratedScope
---@return boolean
function ns.GroupHasUnratedSet(db, grp, scope)
  for _, set in ipairs(grp.sets) do
    if set.id and isNew(scope, set.id, grp.release) and not setRated(db, set.id) then return true end
  end
  return false
end

---Does any new look in this weapon cell (one source x type bucket) lack a tier?
---@param db table
---@param visuals number[]
---@param scope UnratedScope
---@param release number  the source row's release (fallback only)
---@return boolean
function ns.WeaponCellUnrated(db, visuals, scope, release)
  for _, v in ipairs(visuals) do
    if isNew(scope, v, release) and db.weaponRank[v] == nil then return true end
  end
  return false
end

---Does any cell of this weapon source hold a new, unrated look?
---@param db table
---@param grp table  ns.WeaponSources / ns.WeaponPtrSources group
---@param scope UnratedScope
---@return boolean
function ns.GroupHasUnratedWeapon(db, grp, scope)
  for _, visuals in pairs(grp.types) do
    if ns.WeaponCellUnrated(db, visuals, scope, grp.release) then return true end
  end
  return false
end

---Armour groups holding at least one new, unrated set (`total` counts the group's new sets).
---@param groups table[]  ns.Sets / ns.PtrSets shape
---@param scope UnratedScope
---@param db table  needs `rank` and `raceRank`
---@param seen table<number, boolean>?  setIds already listed by an earlier call (updated in place)
---@param upcoming boolean?
---@return UnratedEntry[]
function ns.UnratedSets(groups, scope, db, seen, upcoming)
  seen = seen or {}
  local out = {}
  for _, grp in ipairs(groups) do
    do
      local ids, total = {}, 0
      for _, set in ipairs(grp.sets) do
        if set.id and isNew(scope, set.id, grp.release) and not seen[set.id] then
          seen[set.id] = true
          total = total + 1
          if not setRated(db, set.id) then ids[#ids + 1] = set.id end
        end
      end
      if #ids > 0 then
        out[#out + 1] = { kind = "set", id = grp.id, name = grp.name, category = grp.category,
          upcoming = upcoming or false, total = total, ids = ids }
      end
    end
  end
  return out
end

---Weapon sources holding at least one new, unrated look. A look can sit under several weapon types of
---one source; it is counted once.
---@param sources table[]  ns.WeaponSources / ns.WeaponPtrSources shape
---@param scope UnratedScope
---@param db table  needs `weaponRank`
---@param seen table<number, boolean>?  visualIDs already listed by an earlier call (updated in place)
---@param upcoming boolean?
---@return UnratedEntry[]
function ns.UnratedWeapons(sources, scope, db, seen, upcoming)
  seen = seen or {}
  local out = {}
  for _, src in ipairs(sources) do
    do
      local types = {}
      for t in pairs(src.types) do types[#types + 1] = t end
      table.sort(types)   -- pairs order is unspecified; keep the id order stable between runs
      local ids, total = {}, 0
      for _, t in ipairs(types) do
        for _, v in ipairs(src.types[t]) do
          if isNew(scope, v, src.release) and not seen[v] then
            seen[v] = true
            total = total + 1
            if db.weaponRank[v] == nil then ids[#ids + 1] = v end
          end
        end
      end
      if #ids > 0 then
        out[#out + 1] = { kind = "weapon", id = src.id, name = src.name, category = src.category,
          upcoming = upcoming or false, total = total, ids = ids }
      end
    end
  end
  return out
end

---Give every unrated item of one entry the same baseline tier. Only items the entry lists as unrated
---are touched, so a rating made since the list was built is never overwritten.
---@param entry UnratedEntry
---@param rank string  one of ns.Ranks
---@return number rated  how many items were written
---@return number[] ids  which ones, so a caller can offer an undo
function ns:RateUnrated(entry, rank)
  local ids = {}
  for _, id in ipairs(entry.ids) do
    if entry.kind == "set" then
      if not setRated(self.db, id) then self:SetBaselineRank(id, rank); ids[#ids + 1] = id end
    elseif self.db.weaponRank[id] == nil then
      self:SetWeaponRank(id, rank); ids[#ids + 1] = id
    end
  end
  return #ids, ids
end

---Undo a bulk rating: clear the baseline tier of each id, but only where it still equals `rank`, so
---anything the user re-rated in between is left alone.
---@param kind "set"|"weapon"
---@param ids number[]
---@param rank string  the tier the bulk rating wrote
---@return number cleared
function ns:ClearRated(kind, ids, rank)
  local cleared = 0
  for _, id in ipairs(ids) do
    if kind == "set" then
      if self.db.rank[id] == rank then self:SetBaselineRank(id, nil); cleared = cleared + 1 end
    elseif self.db.weaponRank[id] == rank then
      self:SetWeaponRank(id, nil); cleared = cleared + 1
    end
  end
  return cleared
end

---@class UnratedAction
---@field action "list"|"rate"|"undo"|"usage"
---@field all boolean?  list: lift the row cap
---@field kind "set"|"weapon"?  rate
---@field id number?  rate
---@field rank string?  rate: upper-cased tier

---Parse the argument string of `/collected unrated`. Anything unrecognised is `usage`, never a
---silent fallback to the list: a mistyped `rate` must not look like it did something.
---@param args string?
---@return UnratedAction
function ns.ParseUnratedArgs(args)
  local words = {}
  for w in (args or ""):gmatch("%S+") do words[#words + 1] = w end
  local verb = words[1] and words[1]:lower()
  if not verb then return { action = "list" } end
  if verb == "all" and #words == 1 then return { action = "list", all = true } end
  if verb == "undo" and #words == 1 then return { action = "undo" } end
  if verb == "rate" and #words == 4 then
    local kind, id, rank = words[2]:lower(), words[3], words[4]:upper()
    if (kind == "set" or kind == "weapon") and id:match("^%d+$") and ns.RankIndex[rank] then
      return { action = "rate", kind = kind, id = tonumber(id), rank = rank }
    end
  end
  return { action = "usage" }
end
