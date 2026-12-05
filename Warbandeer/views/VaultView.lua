---@class Warbandeer
local ns = select(2, ...)
-- The Great Vault does not exist on Forever: never register the view there (no tab, no slash
-- command, no ring slice). Gated before any frame is built or ns.views is touched.
if not ns:Supports("greatVault") then return end
---@type LibNUI
local ui = ns.ui
local theme = ns.theme
local Class, Label = ns.lua.Class, ui.Label
local map = ns.lua.lists.map

-- Faction modes, left→right (also the segment order of the shared control, views/FactionFilter.lua).
local FACTIONS = { "alliance", "horde", "both" }

local SCROLLBAR_W = 16
local WINDOW_CHROME = 34
local FOOTER_H = 18
local COL_GUTTER = 5

-- A large roster (or the merged "both" list) can exceed the screen; cap the scroll viewport so the
-- window stays within ~95% of the display height and the rows scroll instead.
local function maxTableHeight()
  return UIParent:GetHeight() * 0.95 - WINDOW_CHROME
end

-- colInfo for a (visible) vault column set: uppercased headers, a gutter left of every column but
-- the first, and the outer columns inset off the table edge. A fresh list per table.
---@param cols SummaryColumn[]
local function buildColInfo(cols)
  return map(cols, function(c, i)
    local info = {}
    for k, v in pairs(c.colInfo) do info[k] = v end
    info.key = c  -- frame identity for TableFrame:SetColumns (everything index-dependent below is cell padding, re-applied per slot)
    if info.name and info.name ~= "" then info.name = info.name:upper() end
    if i > 1 then info.padLeft = (info.padLeft or 0) + COL_GUTTER end
    if i == 1 then info.hPadL = 8 end
    if i == #cols then info.hPadR = 8 end
    return info
  end)
end

---@class VaultView: Frame
---@field alliance VaultRoster
---@field horde VaultRoster
---@field both VaultRoster
---@field footer Label                        warband tally under the table (left)
---@field legend Label                        pip legend under the table (right of the footer)
---@field emptyMsg Label                       centered placeholder when the roster has no max-level chars
---@field _scrolls table<string, ScrollFrame>  faction mode -> the table's capped scroll host
---@field _faction "alliance"|"horde"|"both"
---@field _segments table<string, Frame>?      titlebar faction segments (built by BuildFilter)
---@field _filter Frame?                        titlebar faction segmented control
---@field _healed table<string, boolean>        faction tables already cold-font-healed while visible
local VaultView = Class(ui.Frame, function(self)
  local current = ns.api:GetCharacterData()
  self._faction = (not current or current.isAlliance) and "alliance" or "horde"
  self._healed = {}
  self._scrolls = {}

  -- The user-visible column set (identity columns + non-hidden toggleable ones), resolved once so
  -- all three faction tables render the same columns; a settings toggle is picked up on rebuild.
  local cols = ns.VisibleVaultColumns()

  -- Each table renders its header + column backgrounds; only its row area scrolls (hosted in a
  -- ScrollFrame just below the header), so header + footer stay pinned for a tall warband.
  local function makeTable(faction)
    local tbl = ns.VaultRoster:new{
      parent = self,
      position = { TopLeft = { 0, 0 } },
      faction = faction,
      columns = cols,
      colInfo = buildColInfo(cols),
    }
    local scroll = ui.ScrollFrame:new{
      parent = self,
      scrollbar = true,
      scrollbarWidth = SCROLLBAR_W,
      position = { TopLeft = { 0, -tbl.headerHeight } },
    }
    scroll:Child(tbl.rowArea)
    self._scrolls[faction] = scroll
    return tbl
  end
  self.alliance = makeTable("alliance")
  self.horde    = makeTable("horde")
  self.both     = makeTable("both")

  self.footer = Label:new{
    parent = self,
    color = { 1, 1, 1, 0.55 },
    justifyH = ui.justify.Left,
    position = { TopLeft = { 2, -1 } },
  }

  -- Right-aligned pip legend on the footer line, so the gold-disc = unlocked / muted-ring =
  -- locked meaning of the track pips reads at a glance without hovering a cell (anchored in layout).
  self.legend = Label:new{
    parent = self,
    color = { 1, 1, 1, 0.55 },
    justifyH = ui.justify.Right,
  }

  -- Centered placeholder when the active roster has no max-level characters: the Great Vault is a
  -- max-level-only feature, so a warband of levellers (or a faction side with none) has nothing to show.
  self.emptyMsg = Label:new{
    parent = self,
    color = theme.colors.muted,
    justifyH = ui.justify.Center,
    position = { Top = { 0, -26 }, Hide = true },
  }

  self:layout()
  self:_healFaction(self._faction)
end, {
  name = "vault",
  background = theme.colors.window,
})
VaultView.name = "vault"
VaultView._title = "Great Vault"
ns.views.VaultView = VaultView

-- Swap all three roster tables to the current VisibleVaultColumns in place, so a column show/hide
-- setting costs no new frames. Cell content refreshes when each table is next shown (the active one
-- on the layout() the caller runs next). No font re-heal: the cold-session glitch never recurs.
function VaultView:SetColumns()
  local cols = ns.VisibleVaultColumns()
  for _, f in ipairs(FACTIONS) do self[f]:SetVisibleColumns(cols, buildColInfo(cols)) end
end

---@return VaultRoster
function VaultView:_activeTable()
  if self._faction == "horde" then return self.horde end
  if self._faction == "both" then return self.both end
  return self.alliance
end

-- Warband tally under the table: character count + how many have an unclaimed vault reward.
function VaultView:_updateFooter()
  local toons = self:_activeTable()._toons
  local n, unclaimed = #toons, 0
  for _, t in ipairs(toons) do
    if t.weeklies and t.weeklies.hasUnclaimedVault then unclaimed = unclaimed + 1 end
  end
  local s = n .. (n == 1 and " character" or " characters")
  if unclaimed > 0 then s = s .. "   |cffe6c35c" .. unclaimed .. "|r with an unclaimed reward" end
  self.footer:Text(s)
end

function VaultView:layout()
  local empty = #self:_activeTable()._toons == 0
  for _, f in ipairs(FACTIONS) do
    local shown = self._faction == f and not empty
    self[f]:SetShown(shown)
    self._scrolls[f]:SetShown(shown)
  end
  if empty then return self:_layoutEmpty() end
  self.emptyMsg:Hide()
  self.footer:Show()
  self.legend:Show()

  local t = self:_activeTable()
  local scroll = self._scrolls[self._faction]
  local headerH = t.headerHeight
  local rowsH = t.rowArea:Height()
  local avail = maxTableHeight() - headerH - FOOTER_H
  -- treat a roster within ~0.5px of fitting as fitting, so float noise never trips a scrollbar
  local capH = rowsH <= avail + 0.5 and rowsH or avail
  scroll:Height(capH)
  scroll:Refresh()
  local scrolling = scroll:Scrolls()  -- reserve the gutter only when the bar actually shows
  scroll:Width(t:Width() + (scrolling and SCROLLBAR_W or 0))
  t:Height(headerH + capH)  -- table frame covers header + visible rows (column backgrounds)

  self:_updateFooter()
  self.footer:ClearAllPoints()
  self.footer:TopLeft(scroll, ui.edge.BottomLeft, 2, -4)

  self.legend:Text(ns.VaultPip(true) .. " unlocked   " .. ns.VaultPip(false) .. " locked")
  self.legend:ClearAllPoints()
  self.legend:TopRight(scroll, ui.edge.BottomRight, -2, -4)

  self:Width(scroll:Width())
  self:Height(headerH + capH + FOOTER_H)
end

-- Size the view around the centered empty-state message. The tables and their scroll hosts are
-- already hidden by layout() before this runs; the footer + legend belong to the populated layout.
function VaultView:_layoutEmpty()
  self.footer:Hide()
  self.legend:Hide()
  local msg
  if self._faction == "both" then
    msg = "No max-level characters yet — the Great Vault unlocks at level " .. ns.wow.maxLevel .. "."
  else
    msg = "No max-level " .. (self._faction == "alliance" and "Alliance" or "Horde") .. " characters."
  end
  self.emptyMsg:Text(msg)
  local w = self.emptyMsg:UnboundedWidth() + 40  -- breathing room on both sides of the message
  -- Never narrower than the floor MainWindow:Fit will apply anyway. The Vault's titlebar floor is
  -- wide (title + faction filter + close button), so sizing purely to the message left the window
  -- wider than the view -- and the message, centred within the view, visibly left of centre in the
  -- window (#746). Standalone/embedded hosts have no window to ask, and keep the message width.
  local host = ns.MainWindow
  if host then w = math.max(w, host:MinContentWidth(self)) end
  self.emptyMsg:Width(w)
  self.emptyMsg:Show()
  self:Width(w)
  self:Height(64)
end

---@param mode "alliance"|"horde"|"both"
function VaultView:setFaction(mode)
  if self._faction == mode then return end
  self._faction = mode
  self:updateFilter()
  self:_activeTable():OnBeforeShow()  -- refresh the newly shown roster before sizing
  self:layout()
  self:_healFaction(mode)
  if ns.MainWindow then ns.MainWindow:Fit() end
end

-- Faction filter + cold-session font heal (once per faction): see views/FactionFilter.lua.
---@param faction "alliance"|"horde"|"both"
function VaultView:_healFaction(faction) ns.FactionFilter.Heal(self, faction) end

function VaultView:OnBeforeShow()
  ns.api:RefreshCurrentCharacterField("weeklies", "vault")
  ns.api:RefreshCurrentCharacterField("weeklies", "vaultSlots")
  ns.api:RefreshCurrentCharacterField("weeklies", "keystone")
  ns.api:RefreshCurrentCharacterField("weeklies", "dungeons")
  ns.api:RefreshCurrentCharacterField("weeklies", "hasUnclaimedVault")
  ns.api:RefreshCurrentCharacterField("instances", "locks")
  self:_activeTable():OnBeforeShow()
  self:layout()
end

-- Built into the titlebar by MainWindow.
---@param parent Frame
---@return Frame
function VaultView:BuildFilter(parent) return ns.FactionFilter.Build(self, parent) end

function VaultView:updateFilter() ns.FactionFilter.Update(self) end
