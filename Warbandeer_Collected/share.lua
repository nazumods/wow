---@type Warbandeer_Collected
local ns = select(2, ...)
local ui = ns.ui

-- "Share on Discord" (#500, phase 1): Ctrl-click a set cell opens the shared copy window with the
-- set's Wowhead URL pre-highlighted, ready for one Ctrl+C and a paste into Discord. URL building is
-- WarbandeerApi:WowheadURL (Warbandeer_Characters/wowhead.lua; this addon depends on it).

---@class Warbandeer_Collected
---@field ShareSet fun(setId: number, name: string?): boolean

---@param setId number  transmog set id
---@param name string?  friendly label for the title bar
---@return boolean shown  false when the id has no Wowhead URL
function ns.ShareSet(setId, name)
  local url = ns.api:WowheadURL("transmog-set", setId)
  if not url then return false end
  ui.ShowCopyWindow(("Wowhead: %s — Ctrl+C, then paste in Discord"):format(name or "transmog set"), url)
  return true
end
