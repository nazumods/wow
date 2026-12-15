---@type Warbandeer_Characters
local ns = select(2, ...)

-- Wowhead URLs for the "Share on Discord" affordances (#500). Pure (no WoW API) so it is unit-tested.
-- Exposed to the other Warbandeer addons through `WarbandeerApi:WowheadURL` / `:WowheadFromLink`,
-- because each addon has its own `ns` and all of them already depend on this one.
--
-- Kinds are Wowhead's own URL segments (`https://www.wowhead.com/<kind>=<id>`). The set is closed on
-- purpose: the same helper will feed a bot that must only ever post wowhead.com links (#500 phase 2).

-- WoW: Forever lives under its own branch (`/forever/item=19019`); the bare path is Retail's database, so a
-- Forever item id resolves to the wrong page (or a 404) there. Verified against wowhead.com 2026-12-14.
local BASE = "https://www.wowhead.com/%s%s=%d"

---@alias WowheadKind "item"|"spell"|"quest"|"achievement"|"currency"|"transmog-set"

---@type table<string, true>
local KINDS = { item = true, spell = true, quest = true, achievement = true, currency = true, ["transmog-set"] = true }

-- Hyperlink type → Wowhead kind, for the link types that map one-to-one.
---@type table<string, WowheadKind>
local LINK_KINDS = { item = "item", spell = "spell", quest = "quest", achievement = "achievement", currency = "currency" }

---@class WarbandeerWowhead
local M = {}
ns.wowhead = M

---Canonical Wowhead URL for an entity, or nil for an unknown kind or a non-positive id.
---`forever` selects the WoW: Forever branch. `bonus` (item only) is the list of bonus ids from the link, so
---the page opens at the shared item's own ilvl / upgrade track rather than the base item; a non-positive
---entry drops the whole list rather than build a half-valid query.
---@param kind WowheadKind
---@param id number
---@param forever boolean?
---@param bonus number[]?
---@return string?
function M.URL(kind, id, forever, bonus)
  if not KINDS[kind] or type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return nil end
  local url = BASE:format(forever and "forever/" or "", kind, id)
  if kind == "item" and bonus and #bonus > 0 then
    local parts = {}
    for i, b in ipairs(bonus) do
      if type(b) ~= "number" or b < 1 or b % 1 ~= 0 then return url end
      parts[i] = ("%d"):format(b)
    end
    url = url .. "?bonus=" .. table.concat(parts, ":")
  end
  return url
end

-- Bonus ids of an item link payload: fields are itemID:enchant:gem1-4:suffix:unique:level:spec:modifiers:
-- difficulty:numBonusIDs:bonus1..n, so the count is field 13 and the ids follow it.
---@param payload string  everything after `item:` up to the closing `|h`
---@return number[]?
local function itemBonus(payload)
  local fields = {}
  for f in (payload .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = f end
  local n = tonumber(fields[13])
  if not n or n < 1 then return nil end
  local out = {}
  for i = 1, n do
    local b = tonumber(fields[13 + i])
    if not b then return nil end
    out[i] = b
  end
  return out
end

---Kind and numeric id from a WoW hyperlink (`|cff…|Hitem:19019::…|h[Name]|h|r`) or a bare
---`item:19019` payload; nil for a link type with no Wowhead page of its own.
---@param link string
---For an item link the third return is its bonus id list (nil when it has none).
---@return WowheadKind? kind, number? id, number[]? bonus
function M.FromLink(link)
  if type(link) ~= "string" then return nil end
  local linkType, id = link:match("|H(%a+):(%d+)")
  if not linkType then linkType, id = link:match("^(%a+):(%d+)") end
  local kind = linkType and LINK_KINDS[linkType]
  if not kind then return nil end
  local payload = kind == "item" and link:match("|Hitem:([^|]*)|h")
  return kind, tonumber(id), payload and itemBonus(payload) or nil
end
