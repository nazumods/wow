---@type Warbandeer_External
local ns = select(2, ...)

-- The published surface other addons use (global `WarbandeerExternalApi`, bound from X-NUI-API).
-- Consumers list this addon in OptionalDeps and degrade when it is absent. Nothing here touches
-- another addon's SavedVariables.

---@class WarbandeerExternalApi
local API = ns.api

---Queue a message for the desktop app. It reaches the desktop app after the next /reload or logout
---(the client only writes SavedVariables then). Payloads must be small plain data.
---@param kind string  e.g. "share.link"
---@param payload table?
---@return number? id
---@return string? err
function API:Push(kind, payload)
  return ns.outbox.Push(ns.db, kind, payload, GetServerTime())
end

---A value the desktop app put in the inbox, or nil. Always check WrittenAt / IsStale first: the inbox
---is a snapshot from whenever the desktop app last wrote it, and the addon can't see it change.
---@param key string
---@return any
function API:Get(key)
  local inbox = _G.WarbandeerExternalInbox
  return inbox and inbox.data and inbox.data[key]
end

---Epoch seconds of the desktop app's last inbox write; 0 when it never wrote one.
---@return number
function API:WrittenAt()
  local inbox = _G.WarbandeerExternalInbox
  local written = inbox and inbox.writtenAt
  return type(written) == "number" and written or 0
end

---True when the inbox is older than `maxAgeSeconds` (or was never written).
---@param maxAgeSeconds number
---@return boolean
function API:IsStale(maxAgeSeconds)
  return ns.outbox.IsStale(_G.WarbandeerExternalInbox, maxAgeSeconds, GetServerTime())
end
