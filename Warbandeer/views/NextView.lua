---@type Warbandeer
local ns = select(2, ...)
local ui = ns.ui
local Class, Frame, Label, Button, Accordion = ns.lua.Class, ui.Frame, ui.Label, ui.Button, ui.Accordion
local theme = ns.theme
local Engine, Collections = ns.NextEngine, ns.NextCollections

local WIDTH, HEIGHT, ROW_H = 460, 380, 22

-- `/wb next`: what to work on, as chosen by the user. Starts empty by design. Goals appear once the
-- user pins one, or once their own S/A ratings and wishlists in Collected suggest one.
--   click          pin / unpin
--   right-click    mute / restore
---@class NextView: Frame
---@field hint Label
---@field list Accordion
local NextView = Class(Frame, function(self)
  self.hint = Label:new{
    parent = self,
    color = "muted",
    text = "Click a goal to pin it. Right-click to hide it. Suggestions come from your S and A ratings and wishlists in Collected.",
    position = { TopLeft = { 6, -4 }, TopRight = { -6, -4 } },
  }
  self.hint:WordWrap(true)
  self._seen = {}  -- section keys already given their initial expansion (see Refresh)
  self.list = Accordion:new{
    parent = self,
    rowHeight = ROW_H,
    position = { TopLeft = { 0, -34 }, BottomRight = { 0, 0 } },
    createRow = function(acc) return self:_createRow(acc) end,
    updateRow = function(_, row, data, section) return self:_updateRow(row, data, section) end,
  }
  self:Width(WIDTH)
  self:Height(HEIGHT)
end, {})
NextView.name = "next"
NextView._title = "Next"
ns.views.NextView = NextView

function NextView:_createRow(acc)
  local row = Button:new{ parent = acc:Content(), glow = false, background = { 0, 0, 0, 0 } }
  row.title = Label:new{ parent = row, position = { Left = { row, ui.edge.Left, 24, 0 } } }
  row.detail = Label:new{ parent = row, color = "muted", position = { Right = { row, ui.edge.Right, -6, 0 } } }
  row:SetScript("OnMouseUp", function(_, mouseButton)
    local cfg = Engine.Config(ns.db)
    local id = row._goalId
    if mouseButton == "RightButton" then Engine.ToggleMute(cfg, id) else Engine.TogglePin(cfg, id) end
    self:Refresh()
  end)
  return row
end

---@param row table
---@param data { goal: NextGoal, state: string? }
function NextView:_updateRow(row, data)
  local g = data.goal
  row._goalId = g.id
  row.title:Text(g.title)
  row.title:Color(data.state == "pinned" and theme.colors.gold or "text")
  row.detail:Text((data.state == "suggested" and "suggested" or "") .. (g.detail and ("  " .. g.detail) or ""))
  return ROW_H
end

---@return NextGoal[]
local function currentGoals()
  local api = WarbandeerCollectedApi
  local interest = api and api.Interest and api:Interest() or nil
  return Collections.Goals(interest)
end

---Rebuild the sections from the current config and Collected's ratings.
function NextView:Refresh()
  local built = Engine.Build(currentGoals(), Engine.Config(ns.db))
  local sections = {}
  for _, s in ipairs(built.sections) do
    sections[#sections + 1] = { key = s.key, title = s.title, rows = s.rows, expanded = true }
  end
  local function plain(goals)
    local rows = {}
    for i, g in ipairs(goals) do rows[i] = { goal = g } end
    return rows
  end
  if #built.picker > 0 then
    sections[#sections + 1] = {
      key = "picker", title = built.empty and "Pick what you care about" or "More goals",
      rows = plain(built.picker), expanded = built.empty,
    }
  end
  if #built.muted > 0 then
    sections[#sections + 1] = { key = "muted", title = "Hidden", rows = plain(built.muted) }
  end
  self.list:SetSections(sections)
  -- Accordion reads `expanded` only at construction, never from SetSections, so each section's
  -- initial state is applied here, once per key; after that the user's own toggles stand.
  for _, s in ipairs(sections) do
    if not self._seen[s.key] then
      self._seen[s.key] = true
      if s.expanded then self.list:Expand(s.key) end
    end
  end
end

-- Live-refresh when a rating or wishlist changes while the view is open (same hook Overview uses).
if WarbandeerCollectedApi and WarbandeerCollectedApi.OnRatingsChanged then
  WarbandeerCollectedApi:OnRatingsChanged(function()
    local view = ns.MainWindow and ns.MainWindow:ShownView()
    if view and view.name == "next" then view:Refresh() end
  end)
end

function NextView:OnBeforeShow()
  self:Refresh()
end
