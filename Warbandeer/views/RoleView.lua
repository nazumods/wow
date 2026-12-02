---@type Warbandeer
local ns = select(2, ...)
local max = math.max
---@type LibNUI
local ui = ns.ui

local Class, Frame, TableFrame, Texture = ns.lua.Class, ui.Frame, ui.TableFrame, ui.Texture
local Colors = ns.Colors
local theme = ns.theme

local TransparentBackdrop = {color = Colors.TransparentBlack}

-- Faction crests normalized to a common 16px width (the shared Colors.Strings.Icons
-- render Alliance at 16 but Horde at 19, so names in a column wouldn't line up across
-- factions). HeaderSpacer is a same-width transparent inline texture so the spec
-- header text lines up with the names below it (which are pushed right by the crest).
local AllianceIcon = "|TInterface\\TargetingFrame\\UI-PVP-ALLIANCE:16:16:0:0:64:64:0:32:0:38|t"
local HordeIcon    = "|TInterface\\TargetingFrame\\UI-PVP-HORDE:16:16:0:0:64:64:0:38:0:36|t"
local HeaderSpacer = "|T:16:16:0:0|t "

-- Per-character name cell: faction crest + name, with a hover highlight and
-- click-through to the Detail view (mirrors GearView/SummaryView). Each name is
-- its own cell (a spec column stacks one toon per row), so the highlight + click
-- target the individual character rather than the whole row.
local function nameCell(toon)
  return {
    text = (toon.isAlliance and AllianceIcon or HordeIcon) .. " " .. toon.name,
    onEnter = function(cell)
      if not cell._hl then
        cell._hl = Texture:new{
          parent = cell,
          layer = ui.layer.Background,
          position = { All = true },
          color = theme.colors.hover,
        }
      else
        cell._hl:Show()
      end
    end,
    onLeave = function(cell)
      if cell._hl then cell._hl:Hide() end
    end,
    onClick = function()
      local w = ns.MainWindow
      if w then
        local d = w:getView("detail")
        ---@cast d DetailView
        d:Select(toon)
        w:view("detail")
      end
    end,
  }
end

-- One class's spec-by-spec character table (class-coloured accent on top).
---@class ClassTable: TableFrame
---@field classKey string   class token (e.g. "DeathKnight")
---@field className string  display name (e.g. "Death Knight")
---@field specs string[]    spec names, one column each
local ClassTable = Class(TableFrame, function(self)
  Texture:new{
    parent = self,
    position = {
      TopLeft = {self, ui.edge.TopLeft, -2, 2},
      TopRight = {self, ui.edge.TopRight, 2, 0},
    },
    color = Colors[self.classKey],
  }

  self.offsetX = self.headerWidth
  self.offsetY = self.headerHeight
  self.rowArea:TopLeft(0, -self.offsetY)

  self:addRow({
    name = self.className,
    backdrop = TransparentBackdrop,
    color = Colors[self.classKey],
  })
  for _, spec in ipairs(self.specs) do
    self:addCol({
      name = HeaderSpacer .. spec,
      width = 105,
      justifyH = ui.justify.Left,
      backdrop = TransparentBackdrop,
    })
  end
  self:Width(#self.specs * 105 + self.headerWidth)

  self:Refill()
end)

-- (Re)build this class's name grid from the live roster. Run at construction and again each time
-- the view shows, so a spec change or a new character appears without a /reload. Rows and cells are
-- pooled (WoW frames are never collected): extra rows are added on demand, surplus ones hidden.
function ClassTable:Refill()
  local data = {}
  local counts = {}
  local specIdx = {}
  for i, spec in ipairs(self.specs) do specIdx[spec] = i end
  for _, t in pairs(ns.api.GetAllCharacters()) do
    if t.classKey == self.classKey and t.basic and t.basic.specialization then
      local spec = t.basic.specialization.active or t.basic.specialization.primary
      local idx = specIdx[spec]
      if idx then
        counts[idx] = (counts[idx] or 0) + 1
        data[counts[idx]] = data[counts[idx]] or {}
        data[counts[idx]][idx] = nameCell(t)
      end
    end
  end
  self.data = data
  -- rows[1] carries the class label; one more row than stacked characters (as built originally)
  while #self.rows < #data + 1 do self:addRow({ backdrop = TransparentBackdrop }) end
  self:update()
  self:ResizeRows(#data + 1)
  -- a cell from an earlier fill that this one leaves empty must not keep showing its old name
  for rowN, rowCells in pairs(self.cells) do
    for colN, cell in pairs(rowCells) do
      if not (data[rowN] and data[rowN][colN]) then cell:SetShown(false) end
    end
  end
end

local Classes = {"Priest", "Rogue", "Warrior", "Hunter", "Monk", "Evoker", "Paladin", "DeathKnight", "Mage", "Shaman", "Warlock", "DemonHunter", "Druid"}
---@class RoleView: Frame
local RoleView = Class(Frame, function(self)
  for _, c in ipairs(Classes) do
    self[c] = self:table(c, {10, 0})
  end
  self:_layout()
end, {
  name = "roles",
})
RoleView.name = "roles"
RoleView._title = "Roles"
ns.views.RoleView = RoleView

---@param classKey string  class token (e.g. "DeathKnight")
---@param pos table        LibNUI TopLeft position spec
---@return ClassTable
function RoleView:table(classKey, pos)
  return ClassTable:new{
    parent = self,
    position = {
      TopLeft = pos,
    },
    headerWidth = 110,
    className = ns.wow.ClassByKey[classKey],
    classKey = classKey,
    specs = ns.wow.Specializations[classKey],
  }
end

-- Lay the class tables out three to a row, each row as tall as its tallest table, and size the
-- view to fit. Re-run after a refill because a table's height follows its roster.
function RoleView:_layout()
  local widthMax, width, height = 20, 20, 20
  local last, offsetY, n, rh = nil, -10, 1, 0
  for _, c in ipairs(Classes) do
    if n > 3 then
      n = 1
      offsetY = offsetY - rh - 20
      height = height + rh + 20
      widthMax = max(widthMax, width)
      width = 20
      rh = 0
      last = nil
    end
    local t = self[c]
    t:ClearAllPoints()
    if last then t:TopLeft(last, ui.edge.TopRight, 20, 0) else t:TopLeft(10, offsetY) end
    width = width + t:Width() + 20
    rh = max(rh, t:Height())
    last = t
    n = n + 1
  end
  widthMax = max(widthMax, width)
  height = height + rh
  self:Width(widthMax)
  self:Height(height)
end

-- Re-read the roster each time the view shows, so a spec change or a new character appears on the
-- next open instead of waiting for a /reload.
function RoleView:OnBeforeShow()
  for _, c in ipairs(Classes) do self[c]:Refill() end
  self:_layout()
  if self.parent and self.parent.Fit then self.parent:Fit() end
end
