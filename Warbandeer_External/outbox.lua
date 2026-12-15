---@type Warbandeer_External
local ns = select(2, ...)

-- The outbox model: pure Lua over a plain `db` table, so it is unit-tested (spec/outbox_spec.lua).
-- init.lua owns the SavedVariables table and calls these with it.

---@class ExternalEntry
---@field id number      monotonic per SavedVariables instance, never reused
---@field at number      epoch seconds of the Push
---@field kind string    what the payload is, e.g. "share.link"
---@field payload table? plain data only (see IsPlain)

---@class ExternalDB
---@field outbox ExternalEntry[]
---@field nextId number
---@field cursor number
---@field dropped number
---@field droppedThrough number
---@field instance string

---@class ExternalOutbox
local M = {}
ns.outbox = M

-- Hard cap on unacknowledged entries. SavedVariables are parsed at login on every character, so an
-- outbox nothing prunes is a login-time cost; this is the backstop for a desktop app that isn't running.
M.MAX_ENTRIES = 200
-- Plain-data nesting limit; also what stops a self-referencing table from recursing forever.
M.MAX_DEPTH = 6

---An id for one SavedVariables file: when it was created plus a random part.
---@param now number  epoch seconds
---@param rand number integer from math.random
---@return string
function M.NewInstance(now, rand)
  return ("%x-%06x"):format(now, rand)
end

---Is `v` serializable plain data (string / number / boolean / table of such)? A function, userdata or
---over-deep table would be dropped or break the SavedVariables write, so Push refuses them.
---@param v any
---@param depth number?
---@return boolean
function M.IsPlain(v, depth)
  depth = depth or 0
  local t = type(v)
  if t == "string" or t == "boolean" then return true end
  -- NaN and +-inf are written to SavedVariables as text Lua can't parse back, losing the whole file.
  if t == "number" then return v == v and v ~= math.huge and v ~= -math.huge end
  if t ~= "table" or depth >= M.MAX_DEPTH then return false end
  for k, x in pairs(v) do
    local kt = type(k)
    if kt ~= "string" and kt ~= "number" then return false end
    if not M.IsPlain(x, depth + 1) then return false end
  end
  return true
end

---Deep copy of plain data, so a caller mutating its payload after Push can't rewrite a queued entry.
---@generic T
---@param v T
---@return T
function M.Copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = M.Copy(x) end
  return out
end

---Drop the oldest entries beyond MAX_ENTRIES, recording that it happened.
---@param db ExternalDB
function M.Trim(db)
  local q = db.outbox
  local over = #q - M.MAX_ENTRIES
  if over <= 0 then return end
  db.dropped = db.dropped + over
  db.droppedThrough = q[over].id
  local kept = {}
  for i = over + 1, #q do kept[#kept + 1] = q[i] end
  db.outbox = kept
end

---Append an entry. Returns its id, or nil plus a reason when the arguments are unusable.
---@param db ExternalDB
---@param kind string
---@param payload table?
---@param at number  epoch seconds
---@return number? id
---@return string? err
function M.Push(db, kind, payload, at)
  if type(kind) ~= "string" or kind == "" then return nil, "kind must be a non-empty string" end
  if payload ~= nil and (type(payload) ~= "table" or not M.IsPlain(payload)) then
    return nil, "payload must be a table of plain data (strings, numbers, booleans, tables)"
  end
  local id = db.nextId
  db.nextId = id + 1
  local q = db.outbox
  q[#q + 1] = { id = id, at = at, kind = kind, payload = M.Copy(payload) }
  M.Trim(db)
  return id
end

---Acknowledge entries up to `cursor` and prune them. Ignored unless the cursor was issued against this
---SavedVariables instance, is a number, and moves forward; it is clamped to the ids actually issued.
---@param db ExternalDB
---@param cursor number?
---@param instance string?
---@return number pruned  how many entries were removed
function M.Ack(db, cursor, instance)
  if instance ~= db.instance or type(cursor) ~= "number" or cursor <= db.cursor then return 0 end
  cursor = math.min(cursor, db.nextId - 1)
  if cursor <= db.cursor then return 0 end
  db.cursor = cursor
  local kept = {}
  for _, e in ipairs(db.outbox) do
    if e.id > cursor then kept[#kept + 1] = e end
  end
  local pruned = #db.outbox - #kept
  db.outbox = kept
  return pruned
end

---Acknowledge from a loaded inbox. The addon folder can be shared by several clients (Forever symlinks
---the Retail checkout), each with its own SavedVariables instance, so an inbox may carry a per-instance
---`cursors = { [instance] = id }` map; the single `instance` + `cursor` pair is still honoured.
---@param db ExternalDB
---@param inbox table?
---@return number pruned
function M.AckFromInbox(db, inbox)
  if type(inbox) ~= "table" then return 0 end
  local cursors = inbox.cursors
  if type(cursors) == "table" then
    local c = cursors[db.instance]
    if c ~= nil then return M.Ack(db, c, db.instance) end
  end
  return M.Ack(db, inbox.cursor, inbox.instance)
end

---Is the inbox older than `maxAge` seconds? An inbox the desktop app never wrote (writtenAt 0) is stale.
---@param inbox table?
---@param maxAge number
---@param now number  epoch seconds
---@return boolean
function M.IsStale(inbox, maxAge, now)
  local written = inbox and inbox.writtenAt
  if type(written) ~= "number" or written <= 0 then return true end
  return now - written > maxAge
end
