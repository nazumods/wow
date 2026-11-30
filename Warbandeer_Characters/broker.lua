---@type Warbandeer_Characters
local ns = select(2, ...)
local insert = table.insert
local Class = ns.lua.Class
local GetServerTime = GetServerTime
local DateAndTime = C_DateAndTime
local LAST_DAILY_RESET = GetServerTime() + DateAndTime.GetSecondsUntilDailyReset() - (60*60*24)
-- The weekly reset that most recently happened (next reset minus a full week). This is a
-- real boundary and a valid timestamp: <= now, within the last 7 days.
local LAST_RESET = GetServerTime() + DateAndTime.GetSecondsUntilWeeklyReset() - (60*60*24*7)
-- Most recent Sunday 00:00 UTC, derived from the epoch ALONE — never from
-- GetCurrentCalendarTime(). That call is unreliable at addon-load time (the
-- calendar system isn't warm yet — see Warbandeer's init.lua, which pre-warms it),
-- and a zeroed read (weekday=0, hour=0, minute=0) turned the old formula's
-- `-(weekday-1)*day` into `+1 day`, pushing the anchor a day into the FUTURE. That
-- read as a brand-new boundary and fired a spurious Sunday reset that wiped every
-- character's Sunday-cadence data (only the active char was re-populated). Epoch
-- day-of-week is deterministic (1970-01-01 was a Thursday) and needs no calendar
-- API, so this anchor is always valid and identical across every realm/timezone.
local SECONDS_PER_DAY = 24 * 60 * 60
local SECONDS_PER_WEEK = 7 * SECONDS_PER_DAY
-- DMF doesn't reset at Sunday 00:00 UTC: it resets at midnight US Pacific, which is
-- 08:00 UTC under PST (07:00 under PDT). Anchoring at 00:00 UTC fired the reset 7-8h
-- early — during that Sunday-morning window the quests are still flagged complete, so
-- logging in wiped every stored character's DMF completion and only the active toon
-- (re-read live) showed complete again. Anchor at the LATEST real reset (midnight PST,
-- 08:00 UTC): in summer this fires up to an hour late, which is harmless (it only shows
-- a stale "complete" briefly) — whereas firing early destroys good data. The candidate
-- below is this week's Sunday 08:00 UTC; if that's still in the future, fall back a week
-- so the anchor stays a PAST Sunday reset (the invariant the InitBrokers logic relies on).
local SUNDAY_RESET_OFFSET = 8 * 60 * 60 -- midnight US Pacific (PST) in UTC

---The Sunday DMF reset that most recently happened as of `now`, from the epoch alone.
---@param now integer server time
---@return integer
local function sundayAnchor(now)
  local epochDays = math.floor(now / SECONDS_PER_DAY)
  local sundayOffset = (epochDays + 4) % 7 -- 0 = Sunday; +4 aligns the Thursday epoch
  local anchor = (epochDays - sundayOffset) * SECONDS_PER_DAY + SUNDAY_RESET_OFFSET
  if anchor > now then anchor = anchor - SECONDS_PER_WEEK end
  return anchor
end
local LAST_SUNDAY_RESET = sundayAnchor(GetServerTime())

-- The daily/weekly anchors are recomputed every login from the seconds-until APIs,
-- which can skew by a second between sessions. A genuine new boundary advances by
-- at least a day, so only treat an anchor as "new" when it moved by more than this
-- slack. (The Sunday anchor above is now jitter-free, but the same guard applies.)
local RESET_SLACK = 12 * 60 * 60
ns.RESET_SLACK = RESET_SLACK

-- expose reset boundaries for non-broker (account-wide) data that resets on the same cadence
---@class Warbandeer_Characters
---@field LAST_DAILY_RESET integer
---@field LAST_RESET integer
---@field LAST_SUNDAY_RESET integer
---@field RESET_SLACK integer seconds an anchor must move by to count as a new boundary (absorbs clock skew)
ns.LAST_DAILY_RESET = LAST_DAILY_RESET
ns.LAST_RESET = LAST_RESET
ns.LAST_SUNDAY_RESET = LAST_SUNDAY_RESET


---A field's completeness declaration for the `/wbc missing` report (see missing.lua).
---A descriptor (or bare function) makes the field *tracked*; `false` opts it out
---explicitly; a nil `missing` (undeclared) is auto-flagged so a new field can't
---silently escape the report — `ns:AuditMissing` / `/wbc missing audit` surface it.
---@class MissingDescriptor
---@field label string? label emitted when the field's stored value is nil (default check)
---@field maxLevel boolean? only flag at max level
---@field order integer? position within the per-character report line (ascending; unset sorts last)
---@field check (fun(toon: Character, value: any): string|string[]|nil)? custom evaluator returning label(s)

---@class BrokerField
---@field get fun(self: BrokerField, toon: Character, currentValue: any?): any
---@field maxLevel boolean?
---@field order integer?
---@field missing MissingDescriptor|false|(fun(toon: Character, value: any): string|string[]|nil)?
---@field reset? fun(self: BrokerField, toon: Character): any
---@field resetOn string?
---@field seasonal boolean? saved value is a table tagged with the `id` it was read under; see Broker:DropStale
---@field legacy { id: integer, since: string }? with `seasonal`: untagged saves from a character last played on/after `since` ("YYYY-MM-DD") were read under `id`; see Broker:DropStale
---@field [string] any

---@class Broker
---@field new function constructor
---@field name string
---@field fields table<string, BrokerField>
---@field fieldOrder string[] field names sorted by `order` priority, then alphabetically
local Broker = Class(nil, function() end)

---Prepare the broker for a character: ensure its data table exists, sort the
---field order, wire field event handlers, and default auto-reset functions.
---@param toon Character
function Broker:Init(toon)
  local broker = self.name
  if not toon[self.name] then toon[self.name] = {} end
  -- order the fields by priority
  self.fieldOrder = {}
  for name,_ in pairs(self.fields or {}) do
    insert(self.fieldOrder, name)
  end
  table.sort(self.fieldOrder, function(a,b)
    if self.fields[a].order and self.fields[b].order then return self.fields[a].order < self.fields[b].order end
    if self.fields[a].order then return true end
    if self.fields[b].order then return false end
    return a < b
  end)

  -- set up any event handlers we need
  if self.fields then
    for name,field in pairs(self.fields) do
      field.set = function(_, val) toon[broker][name] = val end
      field.get_live = function() return toon[broker][name] end
      if field.event then
        if not field.eventHandler then
          -- `eventDelay` is a DEBOUNCE, not a plain delay: a burst of events (e.g.
          -- BAG_UPDATE_DELAYED, COMBAT_RATING_UPDATE, CURRENCY_DISPLAY_UPDATE) collapses
          -- to a single get() once it settles, via LibNAddOn's keyed reset-trailing
          -- `ns:debounce` (fires eventDelay after the LAST event in the burst).
          -- Without this every event scheduled its own full scan — N events → N scans,
          -- which pegged the CPU for heavy fields. A field needing tighter control (e.g.
          -- reputations' self-trigger suppression) supplies its own eventHandler instead.
          local debounceKey = broker .. "." .. name
          field.eventHandler = function(f, ...)
            if field.eventFilter and not field.eventFilter(f, ...) then return end
            if field.eventDelay then
              ns:debounce(debounceKey, field.eventDelay, function()
                toon[broker][name] = field:get(toon, toon[broker][name])
              end)
            else
              toon[broker][name] = field:get(toon, toon[broker][name])
            end
          end
        end
        -- register for the event(s)
        local events = type(field.event) == "table" and field.event or {field.event}
        for _,ev in ipairs(events) do
          ns:registerEvent(ev, function(_, ...)
            field.eventHandler(field, toon[broker][name], ...)
          end)
        end
        -- Store toon reference so custom eventHandlers (like reputations) can access it
        field._toon = toon
      end

      -- auto-reset for simple fields
      if field.resetOn and not field.reset then
        field.reset = function() return nil end
      end
    end
  end

end
ns.Broker = Broker

---Re-fetch every field's value for a character, in field order.
---@param toon Character
function Broker:Update(toon)
  -- Same guard as Reset (belt-and-suspenders): every current caller passes the
  -- already-Init'd currentData, so `toon[self.name]` is always present today —
  -- but bail rather than nil-index if a future caller hands us an un-Init'd toon.
  if not self.fields or not toon[self.name] then return end
  for _, name in ipairs(self.fieldOrder) do
    toon[self.name][name] = self.fields[name]:get(toon, toon[self.name][name])
  end
end

---The latest local calendar day ("YYYY-MM-DD") a character was logged in, from its per-day played-time
---buckets (data/playtime.lua), or nil when it has none (never seen since those buckets existed).
---@param toon Character
---@return string?
local function lastPlayedDay(toon)
  local byDay = toon.playtime and toon.playtime.byDay
  local last
  if type(byDay) == "table" then
    for day in pairs(byDay) do
      if type(day) == "string" and (not last or day > last) then last = day end
    end
  end
  return last
end

---Drop saved values of `seasonal` fields that were read under a different currency id than the
---field's current one: they belong to a past season, and keeping them would show an unplayed character
---as holding the new season's currency. The value returns on that character's next scan. Wholly derived
---from `field.id`, so a season change needs no extra step.
---
---An entry with no `id` predates tagging. When the field declares `legacy = { id, since }` and the
---character was last logged in on or after `since` (the first day the addon read `legacy.id`), the entry
---was read under `legacy.id`: it is tagged with it in place -- so it then survives only while `legacy.id`
---is still the field's id -- rather than dropped. Anything else untagged (an older save, a bare number, a
---character with no played-time record) is dropped.
---@param toon Character
function Broker:DropStale(toon)
  local data = toon[self.name]
  if not self.fields or not data then return end
  local played
  for name, field in pairs(self.fields) do
    if field.seasonal then
      local v = data[name]
      if type(v) == "table" and v.id == nil and field.legacy then
        played = played or lastPlayedDay(toon) or ""
        if played >= field.legacy.since then v.id = field.legacy.id end
      end
      if v ~= nil and (type(v) ~= "table" or v.id ~= field.id) then data[name] = nil end
    end
  end
end

---Reset every field whose `resetOn` matches the given cadence.
---@param type integer reset cadence: ns.RESET_SUNDAY, ns.RESET_DAILY, or ns.RESET_WEEKLY
---@param toon Character
function Broker:Reset(type, toon)
  -- Skip a toon with no data table for this broker yet. InitBrokers Init's only
  -- the current character, so an alt that hasn't logged in since this broker was
  -- added has no `toon[self.name]` table — its table (and values) are created on
  -- that alt's own next Init. Nothing to reset here, and indexing the nil table
  -- is the #624 login crash.
  if self.fields and toon[self.name] then
    for _,name in ipairs(self.fieldOrder) do
      if self.fields[name].resetOn == type then
        toon[self.name][name] = self.fields[name]:reset(toon)
      end
    end
  end
end

---@class Warbandeer_Characters
---@field Broker Broker
---@field brokers table<string, Broker> registered brokers by name
---@field brokerOrder string[] broker names in registration order
---@field RESET_SUNDAY integer reset cadence: Sunday DMF reset (midnight US Pacific / 08:00 UTC)
---@field RESET_DAILY integer reset cadence: daily reset
---@field RESET_WEEKLY integer reset cadence: weekly reset
ns.brokers = {}
ns.brokerOrder = {}
ns.RESET_SUNDAY = 0
ns.RESET_DAILY = 1
ns.RESET_WEEKLY = 7

---Create and register a named broker; callers then populate its `fields`.
---@class Warbandeer_Characters
---@field RegisterBroker fun(self, name: string): Broker
function ns:RegisterBroker(name)
  self.brokers[name] = Broker:new{name = name}
  insert(self.brokerOrder, name)
  return self.brokers[name]
end

---A completeness provider for the `/wbc missing` report backing data that ISN'T a broker
---field (account-wide caches, top-level character fields, optional-addon data). Registered
---co-located with the data it checks; missing.lua's walker evaluates it in `order` alongside
---the broker fields' own `missing` descriptors, so a new cache participates the same way.
---@class MissingProvider
---@field order integer? position within the per-character report line (ascending; unset sorts last)
---@field name string? stable identifier for `ns:AuditMissing`'s duplicate-order report (providers have no broker.field name)
---@field maxLevel boolean? only evaluate at max level
---@field check fun(toon: Character): string|string[]|nil evaluator returning label(s), or nil when complete

---@class Warbandeer_Characters
---@field missingProviders MissingProvider[] non-broker completeness providers
---@field RegisterMissing fun(self, provider: MissingProvider)
ns.missingProviders = {}
function ns:RegisterMissing(provider)
  insert(self.missingProviders, provider)
end

---@class WarbandeerCharactersDB
---@field lastDailyReset number?
---@field lastReset number?
---@field lastSundayReset number?

---Init every broker for the current character, then apply any daily/weekly/
---Sunday resets that have elapsed since the last login (with clock-skew slack).
---@class Warbandeer_Characters
---@field InitBrokers fun(self)
function ns:InitBrokers()
  for _,name in ipairs(self.brokerOrder) do
    self.brokers[name]:Init(self.currentData)
  end

  for _, t in pairs(self.db.characters) do
    for _, name in ipairs(self.brokerOrder) do
      self.brokers[name]:DropStale(t)
    end
  end

  self:ApplyResets()
  self:ScheduleResets()
end

---Reset every character's data for one cadence.
---@param self Warbandeer_Characters
---@param cadence integer
local function resetAll(self, cadence)
  for _,t in pairs(self.db.characters) do
    for _,name in ipairs(self.brokerOrder) do
      self.brokers[name]:Reset(cadence, t)
    end
  end
end

---Apply any daily/weekly/Sunday resets whose anchor has moved past the stored one (with clock-skew
---slack), stamping the new anchor. Returns true if any cadence reset.
---@class Warbandeer_Characters
---@field ApplyResets fun(self): boolean
function ns:ApplyResets()
  local fired = false
  if self.db.lastDailyReset == nil or LAST_DAILY_RESET - self.db.lastDailyReset > RESET_SLACK then
    self.db.lastDailyReset = LAST_DAILY_RESET
    resetAll(self, ns.RESET_DAILY)
    fired = true
  end

  if self.db.lastReset == nil or LAST_RESET - self.db.lastReset > RESET_SLACK then
    self.db.lastReset = LAST_RESET
    -- new week, reset data
    resetAll(self, ns.RESET_WEEKLY)
    fired = true
  end

  if self.db.lastSundayReset == nil or LAST_SUNDAY_RESET - self.db.lastSundayReset > RESET_SLACK then
    self.db.lastSundayReset = LAST_SUNDAY_RESET
    resetAll(self, ns.RESET_SUNDAY)
    fired = true
  elseif self.db.lastSundayReset > LAST_SUNDAY_RESET then
    -- The Sunday anchor is always a past Sunday midnight; a stored value in the
    -- future is corrupt (e.g. written by the old formula when a zeroed calendar
    -- read pushed it a day forward). Correct it down — without resetting — so the
    -- next genuine boundary still fires on time instead of being skipped.
    self.db.lastSundayReset = LAST_SUNDAY_RESET
  end
  return fired
end

-- A session that spans a reset (#1107): the anchors above are fixed at file load and ApplyResets otherwise
-- runs only at login, so a character online across the reset keeps last week's data (sticky `get`s carry
-- it) and, once it logs out, the NEXT login wipes the data it earned after the reset. A timer fires just
-- after the nearest boundary, recomputes the anchors, applies the resets and re-reads the live character.
local RESET_TIMER_PAD = 5 -- seconds after the boundary, so the server's own reset has happened
local resetTimerGen = 0

---Recompute the three anchors from the live clock (what a fresh login would see).
function ns:RefreshResetAnchors()
  local now = GetServerTime()
  LAST_DAILY_RESET = now + DateAndTime.GetSecondsUntilDailyReset() - SECONDS_PER_DAY
  LAST_RESET = now + DateAndTime.GetSecondsUntilWeeklyReset() - SECONDS_PER_WEEK
  LAST_SUNDAY_RESET = sundayAnchor(now)
  ns.LAST_DAILY_RESET, ns.LAST_RESET, ns.LAST_SUNDAY_RESET = LAST_DAILY_RESET, LAST_RESET, LAST_SUNDAY_RESET
end

---Seconds until the nearest daily/weekly/Sunday boundary.
---@return integer
local function secondsUntilNextReset()
  local untilSunday = LAST_SUNDAY_RESET + SECONDS_PER_WEEK - GetServerTime()
  return math.min(DateAndTime.GetSecondsUntilDailyReset(), DateAndTime.GetSecondsUntilWeeklyReset(), untilSunday)
end

---(Re)arm the single reset timer; a newer call supersedes an armed one.
---@class Warbandeer_Characters
---@field ScheduleResets fun(self)
function ns:ScheduleResets()
  resetTimerGen = resetTimerGen + 1
  local gen = resetTimerGen
  C_Timer.After(math.max(secondsUntilNextReset(), 0) + RESET_TIMER_PAD, function()
    if gen ~= resetTimerGen then return end
    self:RefreshResetAnchors()
    if self:ApplyResets() then
      if self.RolloverWarbandWeek then self:RolloverWarbandWeek() end
      -- The client's saved-instance list is still last week's until asked again; the answer
      -- (UPDATE_INSTANCE_INFO) re-reads the lockouts (#1046).
      RequestRaidInfo()
      self:refresh()
    end
    self:ScheduleResets()
  end)
end
