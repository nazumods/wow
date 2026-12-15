---@type Warbandeer_External
local ns = select(2, ...)

---@param seconds number
---@return string
local function ago(seconds)
  if seconds < 90 then return ("%ds"):format(seconds) end
  if seconds < 5400 then return ("%dm"):format(seconds / 60) end
  if seconds < 172800 then return ("%dh"):format(seconds / 3600) end
  return ("%dd"):format(seconds / 86400)
end

-- `/wbext`: status of both queues, so "did my share go out" and "how old is this data" are answerable.
ns:registerCommand("", nil, function(self)
  local db = ns.db
  local api = ns.api
  local written = api:WrittenAt()
  self.Print(("Outbox: %d waiting (next id %d, acknowledged through %d)."):format(#db.outbox, db.nextId, db.cursor))
  if db.dropped > 0 then
    self.Print(("|cffff8000%d entries were dropped unsent|r (through id %d) -- the desktop app wasn't reading fast enough."):format(
      db.dropped, db.droppedThrough))
  end
  if written <= 0 then
    self.Print("Inbox: the desktop app has not written one yet.")
  else
    local age = GetServerTime() - written
    self.Print(("Inbox: written %s ago by %s."):format(ago(math.max(age, 0)), _G.WarbandeerExternalInbox.generator or "?"))
  end
  self.Print("Queues sync on /reload or logout; the inbox only changes when the addon loads.")
end, "Show outbox and inbox status")
