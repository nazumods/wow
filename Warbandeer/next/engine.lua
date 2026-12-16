---@class Warbandeer
---@field NextEngine NextEngine
local ns = select(2, ...)

-- `/wb next` ranking and bucketing. Pure Lua (no client, no frames) so it runs under busted.
--
-- Priority is entirely the user's: nothing is shown until a goal is pinned, or a goal's `suggested`
-- flag says the user's own ratings/wishlists point at it. The engine never assumes a weight.

---@class NextGoal
---@field id string                stable key; what pins and mutes are stored under
---@field category string
---@field title string
---@field detail string?
---@field minutes number?          remaining effort; nil = open-ended (cannot be sized honestly)
---@field rng boolean?             effort is luck-driven, so `minutes` is capped
---@field suggested boolean?       the user's own ratings/wishlists point at it
---@field strength number?         how strongly (orders suggestions within a bucket)

---@class NextConfig
---@field pins table<string, boolean>
---@field mutes table<string, boolean>

---@class NextRow
---@field goal NextGoal
---@field state "pinned"|"suggested"

---@class NextSection
---@field key string
---@field title string
---@field rows NextRow[]

---@class NextEngine
local Engine = {}
ns.NextEngine = Engine

---Luck-driven goals never claim more than this many minutes.
Engine.RNG_EFFORT_CAP_MINUTES = 600

-- Bucket order is display order. "open" holds goals with no honest estimate.
Engine.BUCKETS = {
  { key = "short",  title = "Under 1 hour" },
  { key = "medium", title = "1 to 2 hours" },
  { key = "long",   title = "Over 2 hours" },
  { key = "open",   title = "Open-ended" },
}

---Get the config table out of a saved-variables table, creating it on first use.
---@param db table
---@return NextConfig
function Engine.Config(db)
  local cfg = db.nextGoals
  if not cfg then
    cfg = { pins = {}, mutes = {} }
    db.nextGoals = cfg
  end
  cfg.pins = cfg.pins or {}
  cfg.mutes = cfg.mutes or {}
  return cfg
end

---@param goal NextGoal
---@return number? minutes  nil when open-ended
function Engine.Effort(goal)
  local m = goal.minutes
  if not m then return nil end
  if goal.rng and m > Engine.RNG_EFFORT_CAP_MINUTES then return Engine.RNG_EFFORT_CAP_MINUTES end
  return m
end

---@param goal NextGoal
---@return string key  one of Engine.BUCKETS
function Engine.Bucket(goal)
  local m = Engine.Effort(goal)
  if not m then return "open" end
  if m < 60 then return "short" end
  if m <= 120 then return "medium" end
  return "long"
end

---Pinning clears a mute: the two states are exclusive.
---@param cfg NextConfig
---@param id string
function Engine.Pin(cfg, id)
  cfg.pins[id] = true
  cfg.mutes[id] = nil
end

---@param cfg NextConfig
---@param id string
function Engine.Unpin(cfg, id) cfg.pins[id] = nil end

---Muting clears a pin.
---@param cfg NextConfig
---@param id string
function Engine.Mute(cfg, id)
  cfg.mutes[id] = true
  cfg.pins[id] = nil
end

---@param cfg NextConfig
---@param id string
function Engine.Unmute(cfg, id) cfg.mutes[id] = nil end

---Left-click: a pinned goal unpins, anything else pins.
---@param cfg NextConfig
---@param id string
function Engine.TogglePin(cfg, id)
  if cfg.pins[id] then Engine.Unpin(cfg, id) else Engine.Pin(cfg, id) end
end

---Right-click: a muted goal comes back, anything else is muted.
---@param cfg NextConfig
---@param id string
function Engine.ToggleMute(cfg, id)
  if cfg.mutes[id] then Engine.Unmute(cfg, id) else Engine.Mute(cfg, id) end
end

local function byOrder(a, b)
  local ap, bp = a.state == "pinned", b.state == "pinned"
  if ap ~= bp then return ap end
  local as, bs = a.goal.strength or 0, b.goal.strength or 0
  if as ~= bs then return as > bs end
  local ae, be = Engine.Effort(a.goal) or 0, Engine.Effort(b.goal) or 0
  if ae ~= be then return ae < be end
  return a.goal.title < b.goal.title
end

local function byTitle(a, b) return a.title < b.title end

---Sort goals into what to show.
---@param goals NextGoal[]
---@param cfg NextConfig
---@return { empty: boolean, sections: NextSection[], picker: NextGoal[], muted: NextGoal[] }
function Engine.Build(goals, cfg)
  local byBucket, picker, muted = {}, {}, {}
  local visible = 0
  for _, g in ipairs(goals) do
    if cfg.mutes[g.id] then
      muted[#muted + 1] = g
    elseif cfg.pins[g.id] or g.suggested then
      local key = Engine.Bucket(g)
      byBucket[key] = byBucket[key] or {}
      local rows = byBucket[key]
      rows[#rows + 1] = { goal = g, state = cfg.pins[g.id] and "pinned" or "suggested" }
      visible = visible + 1
    else
      picker[#picker + 1] = g
    end
  end
  local sections = {}
  for _, b in ipairs(Engine.BUCKETS) do
    local rows = byBucket[b.key]
    if rows then
      table.sort(rows, byOrder)
      sections[#sections + 1] = { key = b.key, title = b.title, rows = rows }
    end
  end
  table.sort(picker, byTitle)
  table.sort(muted, byTitle)
  return { empty = visible == 0, sections = sections, picker = picker, muted = muted }
end
