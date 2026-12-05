-- Loads the REAL ShadowsOfUI-Inventory/tooltip.lua against a fake warband so the "Warband Inventory"
-- tooltip block and the /swinv command can be driven out of game. `state.report` is what
-- ns.api:GetItemCounts(itemID) returns; `state.shift` is IsShiftKeyDown(). Path is relative to the AddOns root.
local M = {}

---@param init { report: table?, shift: boolean? }?
---@return table ns, table state
function M.load(init)
  local state = { report = nil, shift = false, chat = {} }
  for k, v in pairs(init or {}) do state[k] = v end

  local wrap = { WrapTextInColorCode = function(_, t) return t end }
  _G.NORMAL_FONT_COLOR, _G.GRAY_FONT_COLOR, _G.WHITE_FONT_COLOR, _G.HIGHLIGHT_FONT_COLOR = wrap, wrap, wrap, wrap
  _G.BreakUpLargeNumbers = function(n) return tostring(n) end
  _G.IsShiftKeyDown = function() return state.shift end
  _G.SlashCmdList = {}
  _G.C_Item = { GetItemInfo = function() return "Test Item" end }

  local ns = {
    RegisterChangelog = function() end,
    Print = function(...) state.chat[#state.chat + 1] = table.concat({ ... }, " ") end,
    Colors = { className = function(name) return name end },
    OnItemTooltip = function(_, fn) state.handler = fn end,
    api = { GetItemCounts = function() return state.report end },
  }
  _G.LibNAddOn = function() return ns end
  assert(loadfile("ShadowsOfUI-Inventory/tooltip.lua"))("ShadowsOfUI-Inventory", ns)

  ---Fire the item-tooltip hook; returns the left/right text of every line added.
  function state.hover(itemID)
    local lines = {}
    local tip = {
      AddLine = function(_, t) lines[#lines + 1] = { t } end,
      AddDoubleLine = function(_, l, r) lines[#lines + 1] = { l, r } end,
    }
    state.handler(tip, { id = itemID })
    return lines
  end
  return ns, state
end

---`n` character entries named `<prefix>1..n`, each holding one bag copy.
function M.chars(prefix, n)
  local out = {}
  for i = 1, n do
    out[i] = { name = prefix .. i, classKey = "Mage", bags = 1, bank = 0, mail = 0, total = 1 }
  end
  return out
end

return M
