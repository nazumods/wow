---@class Warbandeer_Collected
local ns = select(2, ...)

-- `/collected unrated` lists new unrated sets and weapon looks. "New" is the last patch's PTR delta
-- (data/newsets.lua, data/newlooks.lua), or the whole current expansion until that data exists. Parsing and rating live in unrated.lua (specced);
-- this file is only chat I/O.

local MAX_ROWS = 25   -- chat rows per listing; `/collected unrated all` lifts it
local lastBulk        -- { kind, ids, rank, name } of the latest rate, for `undo` (session only)

local function collect()
  local db = ns.db
  local sets, looks = ns.UnratedScope("set"), ns.UnratedScope("weapon")
  local rows, seenSets, seenLooks = {}, {}, {}
  local function add(list) for _, e in ipairs(list) do rows[#rows + 1] = e end end
  -- Live first so an id present in both lists is reported once, as live.
  add(ns.UnratedSets(ns.Sets, sets, db, seenSets, false))
  add(ns.UnratedSets(ns.PtrSets, sets, db, seenSets, true))
  add(ns.UnratedWeapons(ns.WeaponSources, looks, db, seenLooks, false))
  add(ns.UnratedWeapons(ns.WeaponPtrSources, looks, db, seenLooks, true))
  return rows, sets, looks
end

-- How a scope reads in chat: the patch the ids came from, or the fallback, said plainly.
local function describe(scope)
  if scope.ids then return "added in " .. (scope.patch or "the last patch") end
  return ("ALL of %s (no new-id data yet)"):format(ns.Releases[scope.release])
end

local function usage()
  ns.Print("/collected unrated [all] — list; /collected unrated rate <set|weapon> <id> <" ..
    table.concat(ns.Ranks, "|") .. "> — rate EVERY unrated item in that row; /collected unrated undo — revert the last rate.")
end

ns:registerCommand("unrated", nil, function(self, args)
  local cmd = ns.ParseUnratedArgs(args)
  if cmd.action == "usage" then usage() return end
  if cmd.action == "undo" then
    if not lastBulk then ns.Print("Nothing to undo — no bulk rating this session.") return end
    local n = self:ClearRated(lastBulk.kind, lastBulk.ids, lastBulk.rank)
    ns.Print(("Cleared %d %s rating(s) in %s."):format(n, lastBulk.kind, lastBulk.name))
    lastBulk = nil
    self:NotifyRatingsChanged()
    return
  end
  local rows, setScope, lookScope = collect()
  if cmd.action == "rate" then
    for _, e in ipairs(rows) do
      if e.kind == cmd.kind and e.id == cmd.id then
        local n, ids = self:RateUnrated(e, cmd.rank)
        lastBulk = { kind = e.kind, ids = ids, rank = cmd.rank, name = e.name }
        ns.Print(("Rated all %d unrated %s(s) in %s as %s. Undo with /collected unrated undo."):format(n, e.kind, e.name, cmd.rank))
        self:NotifyRatingsChanged()
        return
      end
    end
    ns.Print(("No unrated %s row with id %d — run /collected unrated for the list."):format(cmd.kind, cmd.id))
    return
  end
  if #rows == 0 then
    ns.Print(("Nothing unrated: sets %s, weapon looks %s."):format(describe(setScope), describe(lookScope)))
    return
  end
  ns.Print(("Unrated — sets %s; weapon looks %s:"):format(describe(setScope), describe(lookScope)))
  ns.Print("Rate gives EVERY unrated item in a row the tier: /collected unrated rate <set|weapon> <id> <S|A|B|C|F>")
  local shown = cmd.all and #rows or math.min(#rows, MAX_ROWS)
  for i = 1, shown do
    local e = rows[i]
    ns.Print(("%s %d — %s (%d of %d unrated)%s"):format(e.kind, e.id, e.name, #e.ids, e.total,
      e.upcoming and " (upcoming)" or ""))
  end
  if shown < #rows then ns.Print(("…and %d more rows — /collected unrated all"):format(#rows - shown)) end
end, "List new unrated sets and weapon looks; rate a row in one go, or undo")
