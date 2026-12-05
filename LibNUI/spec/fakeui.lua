-- Loads the REAL LibNUI/TableFrame.lua + TableColumns.lua against a small fake widget layer, so the
-- column-swap logic (frame reuse, re-indexing, re-anchoring) can be asserted without the game.
-- Nothing here proves a frame renders; it proves which frames are reused, hidden, and where each
-- cell is anchored. Paths are relative to the AddOns root, where busted runs.
--
-- Every fake widget records its anchors (`pts[POINT] = args`), size, and shown flag. Only the
-- methods the two files call are implemented.

local libn = require("LibNAddOn.spec.libn")

local M = {}

local EDGES = { "Top", "Center", "TopLeft", "TopRight", "Bottom", "BottomLeft", "BottomRight", "Left", "Right" }

---@param Class function  ns.lua.Class
---@return table ui  the fake `ns.ui`, plus a `created` counter table per fake class
local function buildUi(Class)
  local ui = {
    edge = {}, justify = { Left = "LEFT", Center = "CENTER", Right = "RIGHT" },
    layer = { Overlay = "OVERLAY", Artwork = "ARTWORK" },
    created = { TableCol = 0, TableRow = 0, Cell = 0 },
  }
  for _, e in ipairs(EDGES) do ui.edge[e] = e:upper() end

  -- Region/Frame: anchors, size, shown flag; `Position` applies a position table the way
  -- LibNUI's Region:Position does (each key is a method, tables are unpacked).
  local Frame = Class(nil, function(self)
    self.pts, self.shown, self.w, self.h = {}, true, 0, 0
    self._widget = { IsShown = function() return self.shown end }
    if self.position then self:Position(self.position) end
  end)
  function Frame:Width(w) if w == nil then return self.w end self.w = w end
  function Frame:Height(h) if h == nil then return self.h end self.h = h end
  function Frame:Show() self.shown = true end
  function Frame:Hide() self.shown = false end
  function Frame:SetShown(b) self.shown = b and true or false end
  function Frame:ClearAllPoints() self.pts = {} end
  function Frame:SetPoint(point, ...) self.pts[point] = { ... } end
  for _, e in ipairs(EDGES) do
    Frame[e] = function(self, ...) self:SetPoint(ui.edge[e], ...) end
  end
  function Frame:Position(position)
    for k, v in pairs(position) do
      if self[k] then
        if type(v) == "table" then self[k](self, unpack(v)) elseif v ~= false then self[k](self, v) end
      end
    end
  end
  ui.Frame, ui.Texture = Frame, Class(Frame, function() end)

  ui.TableCol = Class(Frame, function(self)
    ui.created.TableCol = ui.created.TableCol + 1
    self.header = { label = {} }
  end)
  function ui.TableCol:backdropColor(c) self.stripe = c end
  function ui.TableCol:SetSortState(active, desc) self.sortActive, self.sortDesc = active, desc end

  ui.TableRow = Class(Frame, function(self)
    ui.created.TableRow = ui.created.TableRow + 1
    self.header = {}
  end)
  function ui.TableRow:backdropColor(c) self.stripe = c end

  ui.Cell = Class(Frame, function() ui.created.Cell = ui.created.Cell + 1 end)
  function ui.Cell:update(data) self.data = data end
  return ui
end

-- A fresh namespace with LibNAddOn's Class and the real TableFrame loaded on the fake widgets.
---@return table ns, table ui
function M.load()
  local ns = libn.load()
  local ui = buildUi(ns.lua.Class)
  ns.ui = ui
  assert(loadfile("LibNUI/TableFrame.lua"))("LibNUI", ns)
  assert(loadfile("LibNUI/TableColumns.lua"))("LibNUI", ns)
  return ns, ui
end

return M
