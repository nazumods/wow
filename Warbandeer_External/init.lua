---@class Warbandeer_External: AddOn
local ns = LibNAddOn(...)

-- Outbox state lives in WarbandeerExternalDB (account-wide SavedVariables; the client writes it only
-- on logout or /reload, which is when the desktop app can first see a Push):
--   outbox         { {id, at, kind, payload}, ... }  append-only, oldest first, bounded
--   nextId         next entry id; monotonic, never reused
--   cursor         highest id acknowledged by the desktop app (via the inbox); everything <= it is pruned
--   dropped        count of entries lost to the size cap before they were acknowledged
--   droppedThrough id of the newest entry lost that way (0 = none) -- lets a reader tell
--                  "I missed some" from "there was nothing"
--   instance       random id of this SavedVariables file; the cursor only counts for the instance it
--                  was issued against, so a wiped file can't have its fresh entries pruned by an old inbox
function ns:MigrateDB()
  local db = ns.db
  if db.outbox == nil then db.outbox = {} end
  if db.nextId == nil then db.nextId = 1 end
  if db.cursor == nil then db.cursor = 0 end
  if db.dropped == nil then db.dropped = 0 end
  if db.droppedThrough == nil then db.droppedThrough = 0 end
  if db.instance == nil then db.instance = ns.outbox.NewInstance(GetServerTime(), math.random(0, 0xFFFFFF)) end
  db.version = 1
end

-- The desktop app can only acknowledge through the inbox, which lands on the next addon load, so
-- prune once per login against whatever the inbox says.
ns:registerEvent("PLAYER_LOGIN", function()
  ns.outbox.AckFromInbox(ns.db, _G.WarbandeerExternalInbox)
end)
