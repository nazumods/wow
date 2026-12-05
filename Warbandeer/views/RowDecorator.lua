---@type Warbandeer
local ns = select(2, ...)

-- Row hover + click-through shared by the Summary, Gear, Vault, Profs and Crafting tables.
-- Chains each cell's onEnter/onLeave onto the row's hover highlight (so per-column tooltips keep
-- working) and gives a cell with no onClick of its own a click that opens the row's character in
-- Detail. A cell's own onClick wins and replaces that fallback (e.g. iLvl/Upgrades -> Gear).
--
-- Each cell is a shallow COPY of the source data: several getData functions return shared table
-- objects (e.g. ns.factionIcon[...]), so mutating them in place would chain wrappers across every
-- row sharing the object. Plain string/number cells become {text=...}. The hooks resolve the row,
-- character and resting backdrop live (not captured), so they stay correct across re-sorts.

---@class RowDecoratorHooks
---@field row fun(): Frame?        the row's frame, or nil if the pool has not grown to it yet
---@field rest fun()               restore the row's resting backdrop (called on mouse leave)
---@field toon fun(): Character?   the character the row represents, or nil for none

---@class Warbandeer
---@field DecorateRowCells fun(cells: table, hooks: RowDecoratorHooks): table
function ns.DecorateRowCells(cells, hooks)
  for n, cell in ipairs(cells) do
    local src = type(cell) == "table" and cell or { text = cell }
    local copy = {}
    for k, v in pairs(src) do copy[k] = v end
    local onEnter, onLeave, onClick = src.onEnter, src.onLeave, src.onClick
    copy.onEnter = function(s)
      local row = hooks.row()
      if row then row:backdropColor(ns.theme.colors.hover) end
      if onEnter then onEnter(s) end
    end
    copy.onLeave = function(s)
      hooks.rest()
      if onLeave then onLeave(s) end
    end
    copy.onClick = function(s)
      if onClick then onClick(s); return end
      local toon, w = hooks.toon(), ns.MainWindow
      if toon and w then
        w:getView("detail"):Select(toon)
        w:view("detail")
      end
    end
    cells[n] = copy
  end
  return cells
end
