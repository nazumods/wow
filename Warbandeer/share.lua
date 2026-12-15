---@type Warbandeer
local ns = select(2, ...)
local ui = ns.ui

-- "Share on Discord" (#500, phase 1): Ctrl-click an item row (Detail gear, Suggested box) or
-- `/wb share [item link]` opens the shared copy window with the Wowhead URL pre-highlighted, ready
-- for one Ctrl+C and a paste into Discord. No network, no taint. The URL building is
-- WarbandeerApi:WowheadURL (Warbandeer_Characters/wowhead.lua).

---@class Warbandeer
---@field ShareWowhead fun(kind: WowheadKind, id: number, name: string?, bonus: number[]?): boolean
---@field ShareLink fun(link: string): boolean

---Open the copy window with the Wowhead URL for `kind`/`id`. False when the pair has no URL.
---@param kind WowheadKind
---@param id number
---@param name string?  friendly label for the title bar
---@param bonus number[]?  item bonus ids, so the page opens at the shared piece's ilvl / track
---@return boolean shown
function ns.ShareWowhead(kind, id, name, bonus)
  local url = ns.api:WowheadURL(kind, id, bonus)
  if not url then return false end
  ui.ShowCopyWindow(("Wowhead: %s — Ctrl+C, then paste in Discord"):format(name or kind), url)
  return true
end

---Share the Wowhead page of a WoW hyperlink. False when the link type has no Wowhead page.
---@param link string
---@return boolean shown
function ns.ShareLink(link)
  local kind, id, bonus = ns.api:WowheadFromLink(link)
  if not kind or not id then return false end
  return ns.ShareWowhead(kind, id, link:match("%[(.-)%]"), bonus)
end
