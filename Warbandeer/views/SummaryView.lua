---@type Warbandeer
local ns = select(2, ...)
local ui = ns.ui
local filter = ns.lua.lists.filter
local Class, TableFrame, Texture = ns.lua.Class, ui.TableFrame, ui.Texture
local theme = ns.theme

-- Faction modes, left→right (also the segment order).
local FACTIONS = {"alliance", "horde", "both"}

-- A roster that would exceed ~95% of the screen height scrolls instead of growing
-- the window off the display — a large warband, or the merged "both" roster, can
-- run past the bottom of the screen. The active table is hosted in a ScrollFrame
-- capped at this height (whole table scrolls); shorter rosters fit fully and the
-- themed scrollbar hides itself. Computed live so it tracks resolution / UI-scale
-- changes; WINDOW_CHROME leaves room for the titlebar + Fit padding so the *window*
-- stays within 95%, not just the table.
local SCROLLBAR_W = 16
local WINDOW_CHROME = 34
local function maxTableHeight()
  return UIParent:GetHeight() * 0.95 - WINDOW_CHROME
end

-- Build the colInfo list for a given (visible) column set: shallow-copy each
-- column's colInfo with uppercased text headers (icon-only columns have no name
-- and are unaffected; the muted header color comes from the theme). The source
-- colInfo is left untouched, and a fresh list is returned each call — addCol
-- mutates colInfo in place (the dynamic DMF column), so each ClassSummary needs
-- its own copy or that column would leak into every sibling table.
---@param cols SummaryColumn[]
---@return table[]
-- A consistent gutter inserted to the LEFT of every column but the first, so
-- adjacent columns always keep a gap regardless of which the user has hidden.
-- Unlike a cell inset (hPad), this spaces the column *frames* apart and so never
-- shrinks a column's content area — the tightly-sized number columns keep their
-- full width. Added on top of any padLeft a column declares itself (e.g. the
-- catch-up column's larger group spacer).
local COL_GUTTER = 5

-- Forever's UI font is wider than Retail's, so the fixed pixel widths (tuned on Retail) clip
-- the short headers ("Lvl", "iLvl", "<180") and tight number cells there. On Forever only, each
-- fixed-width column is grown (never shrunk) to fit its header and widest cell; Retail keeps its
-- declared widths untouched.
local FIT_FIXED = ns.flavor and ns.flavor.isForever or false

-- TableFrame:SetColumns reuses a column's frames by `colInfo.key`, so the key must change whenever
-- something fixed at frame-build time does. The one such thing here is the last column's header
-- `padding` (set in buildColInfo below), and Gold — normally last — is itself toggleable, so
-- "last" is part of a column's frame identity: the spec is its key, and while last it has a second,
-- stable key of its own. Each column therefore owns at most two header bundles, however often the
-- settings are toggled.
local lastKeys = setmetatable({}, { __mode = "k" })
---@param c SummaryColumn
---@param isLast boolean
---@return table
local function frameKey(c, isLast)
  if not isLast then return c end
  local k = lastKeys[c]
  if not k then
    k = {}
    lastKeys[c] = k
  end
  return k
end

local function buildColInfo(cols)
  return ns.lua.lists.map(cols, function(c, i)
    local info = {}
    for k, v in pairs(c.colInfo) do info[k] = v end
    info.key = frameKey(c, i == #cols)
    if info.name and info.name ~= "" then info.name = info.name:upper() end
    if i > 1 then info.padLeft = (info.padLeft or 0) + COL_GUTTER end
    -- inset the outer columns' cells so they don't sit against the table edges
    if i == 1 then info.hPadL = 8 end
    -- the right-aligned Gold column also insets its header to match its cells:
    -- cells use hPadR, headers use the symmetric `padding`, so set both (the
    -- header's left inset is invisible under right-justification)
    if i == #cols then info.hPadR = 8; info.padding = 8 end
    return info
  end)
end

-- Per-faction roster table: one row per character, one column per SummaryColumn.
-- `faction` selects the roster: a single side, or "both" for the merged warband list.
---@class ClassSummary: TableFrame
---@field faction "alliance"|"horde"|"both"  which roster this table shows
---@field columns SummaryColumn[] the visible columns this table renders (passed in)
---@field _columns SummaryColumn[] row-iteration list (columns + any dynamic DMF column)
---@field _toons Character[]      row index -> character (refreshed each OnBeforeShow)
local ClassSummary = Class(TableFrame, function(self)
  -- the row builders walk _columns; SummaryColumnsDelayed may append the DMF column
  self._columns = self.columns
  ns.SummaryColumnsDelayed(self)

  local toons = self:GetCharacters()
  self._toons = toons
  self.data = {}
  for i, t in ipairs(toons) do
    self.data[i] = self:decorateRow(self:GetRowData(t), i)
  end
  self:update()

  -- The module surface behind the table provides the glass backing; rows stay
  -- transparent with a thin divider above each one. The logged-in character's
  -- row gets the muted-gold selected wash, and still-levelling characters are
  -- dimmed so the max-level roster reads first (see restRow).
  for i, row in ipairs(self.rows) do
    self:restRow(i)
    Texture:new{
      parent = row,
      layer = ui.layer.Overlay,
      position = {
        TopLeft = {row, ui.edge.TopLeft, 0, 0},
        TopRight = {row, ui.edge.TopRight, 0, 0},
        Height = 1,
      },
      color = theme.colors.divider,
    }
  end

  self:setFooter(self:GetFooterData(toons))

  -- Size any opted-in column (e.g. Titles) to the widest cell it actually shows. We resize the
  -- column and grow the table + rowArea by the delta directly rather than calling
  -- TableFrame:Autosize, whose width recompute is the plain sum of column widths and so drops the
  -- per-column gutters this view inserts (COL_GUTTER) — under-sizing the frame and spilling the
  -- last column past the window edge.
  for i, info in ipairs(self.colInfo) do
    if info.autosize then self:AutosizeColumn(i) elseif FIT_FIXED then self:AutosizeColumn(i, true) end
  end

  -- Dev-only column-boundary guides (toggled by /wb debug); off by default. Built last so
  -- they sit at the final, post-autosize column boundaries.
  self:_syncColumnGuides()
end, {
  faction = "alliance",
  backdrop = {color = ns.Colors.TransparentBlack},
  footerBackdrop = {color = theme.colors.moduleHi},
  -- Footer totals size to their own content and anchor to their column by one edge,
  -- so a data column stays free to autosize below its (far wider) aggregate total.
  detachedFooter = true,
})

-- Resize column `i` to the widest text it currently renders (its header + every cell), then grow
-- the table + rowArea by the delta so the gutter-spaced column chain and the pinned footer stay
-- aligned (see the call site for why TableFrame:Autosize can't be used here). Cells and the footer
-- cell anchor to their column's edges, so the resize reflows them and every column after it.
---@param i integer  column index to size
---@param growOnly? boolean  never shrink below the declared width (the Forever header/cell fit)
function ClassSummary:AutosizeColumn(i, growOnly)
  local col = self.cols[i]
  if not col then return end
  local widest = (col.header.label and col.header.label:UnboundedWidth()) or 0
  for r = 1, #self.rows do
    local cell = self.cells[r] and self.cells[r][i]
    if cell and cell.label then widest = math.max(widest, cell.label:UnboundedWidth()) end
  end
  local target = math.ceil(widest) + 6  -- +6: a little breathing room before the next column
  -- Honour an optional minWidth floor: e.g. Gold shrinks to its data cells but stays
  -- wide enough that its (detached, far wider) g/s/c grand total clears the neighbour
  -- footer total to its left whenever the Titles buffer column is visible (#540).
  local minW = self.colInfo[i] and self.colInfo[i].minWidth
  if minW and target < minW then target = minW end
  if growOnly then
    -- Cells are inset by hPadL/hPadR (the first and last columns carry 8px each, buildColInfo) and
    -- the header by `padding`; the fit above measured bare text, so add the insets back or the
    -- outer columns come out ~8px short of their text.
    local info = self.colInfo[i]
    if info then
      local hPad = info.hPad or self.hPad or 0
      target = target + (info.hPadL or hPad) + (info.hPadR or hPad)
    end
    if target < col:Width() then target = col:Width() end
  end
  local delta = target - col:Width()
  if delta == 0 then return end
  col:Width(target)
  self:Width(self:Width() + delta)
  self.rowArea:Width(self.rowArea:Width() + delta)
end

-- Dev debug (/wb debug on): a 1px vertical guide at each column's right edge, so column
-- autosize/reflow alignment can be eyeballed in-game — do the cells and the detached footer
-- totals stay on their column boundaries after a column resizes? Parented into rowArea so the
-- guides clip to the scroll viewport and draw over the scrolled cells (the header/footer bands
-- are out of scope); anchored to each TableCol's right edge, drawn after AutosizeColumn so they
-- sit at the final boundaries. Pooled (one Texture per boundary, re-anchored and hidden rather
-- than recreated) because a /wb debug toggle or a column toggle re-syncs them: with debug off
-- they are all hidden, with it on each boundary gets a guide.
function ClassSummary:_syncColumnGuides()
  local guides = self._guides or {}
  self._guides = guides
  local want = ns.db.settings.debug and (#self.cols - 1) or 0
  for i = 1, math.max(want, #guides) do
    local g = guides[i]
    if i > want then
      g:Hide()
    else
      if not g then
        g = Texture:new{
          parent = self.rowArea,
          layer = ui.layer.Overlay,
          position = { Width = 1 },
          color = {1, 0, 0, 0.8},
        }
        guides[i] = g
      end
      g:ClearAllPoints()
      g:TopLeft(self.cols[i], ui.edge.TopRight, 0, 0)
      g:BottomLeft(self.cols[i], ui.edge.BottomRight, 0, 0)
      g:Show()
    end
  end
end

-- Swap this table to the current visible column set in place (TableFrame:SetColumns), reusing
-- the frames of every column that has been shown before. Re-derives the row-iteration list
-- (`columns`/`_columns`) and the colInfo (with the DMF column appended while the faire is open,
-- as at construction), then leaves the cell CONTENT stale on purpose: the next OnBeforeShow
-- re-feeds data, footer and autosize for the new columns, which showing the table triggers.
---@param cols SummaryColumn[]  the visible column set (ns.VisibleSummaryColumns)
function ClassSummary:SetVisibleColumns(cols)
  self.columns = ns.lua.lists.map(cols)
  self._columns = self.columns
  local infos = buildColInfo(cols)
  local dmf = ns.SummaryDMFColumn()
  if dmf then
    infos[#infos + 1] = ns.SummaryDMFColInfo(dmf)
    self._columns[#self._columns + 1] = dmf
  end
  self:SetColumns(infos)
  self:_syncColumnGuides()
end

-- This table's roster, sorted by level/ilvl/name. "both" returns the whole warband
-- unfiltered (the faction column distinguishes the sides); a single-side table
-- filters to that faction.
---@return Character[]
function ClassSummary:GetCharacters()
  local toons = ns.api.GetAllCharacters() -- returns a copy
  if self.faction ~= "both" then
    local wantAlliance = self.faction == "alliance"
    toons = filter(toons, function(t)
      return t.isAlliance == wantAlliance
    end)
  end
  table.sort(toons, ns.byLevelIlvl)
  return toons
end

-- Resting backdrop for row i: muted-gold wash for the logged-in character,
-- dimmed for still-levelling characters, transparent otherwise.
---@param i integer  row index
function ClassSummary:restRow(i)
  local row, toon = self.rows[i], self._toons[i]
  if not row then return end
  if toon and toon.name == ns.api.GetCurrentCharacter() then
    row:backdropColor(theme.colors.selected)
  elseif toon and (toon.basic.level or 0) < ns.wow.maxLevel then
    row:backdropColor(0, 0, 0, 0.22)
  else
    row:backdropColor(0, 0, 0, 0)
  end
end

-- One cell per column, by position. A column's getData may return nil (no data);
-- map it to "" so the cell array stays index-aligned with the columns — `lists.map`
-- would otherwise drop nils and shift every later column left for that row.
---@param toon Character
---@return table cells  one cell per column, index-aligned with self._columns
function ClassSummary:GetRowData(toon)
  local cells = {}
  for n, c in ipairs(self._columns) do
    cells[n] = c.getData(toon) or ""
  end
  return cells
end

-- Make every cell in row `i` drive the row's hover highlight and click-through to Detail
-- (see ns.DecorateRowCells). The hooks resolve the row + character live (self.rows[i] /
-- self._toons[i]) so they stay correct across re-sorts. Footer cells are left untouched.
---@param cells table  the row's per-column cell data array
---@param i integer    row index
---@return table cells
function ClassSummary:decorateRow(cells, i)
  return ns.DecorateRowCells(cells, {
    row  = function() return self.rows[i] end,
    rest = function() self:restRow(i) end,
    toon = function() return self._toons[i] end,
  })
end

-- per-column footer cell data, keyed by column index (columns without a
-- getFooter are left absent so they render no footer cell)
---@param toons Character[]
---@return table footer  per-column footer cell data, keyed by column index
function ClassSummary:GetFooterData(toons)
  local footer = {}
  for i,c in ipairs(self._columns) do
    if c.getFooter then footer[i] = c.getFooter(toons) end
  end
  return footer
end

function ClassSummary:OnBeforeShow()
  local toons = self:GetCharacters()
  self._toons = toons   -- keep row→character mapping current for hover/click
  self.data = {}
  for i,t in ipairs(toons) do
    self.data[i] = self:decorateRow(self:GetRowData(t), i)
  end
  self:update()
  -- Reconcile the pool with the roster this pass built (#1145). update() only ever grows it, so after
  -- a /wbc delete the surplus row kept showing its stale cells -- the last character twice -- and kept
  -- the scroll range (and window height) one row too tall until /reload.
  self:ResizeRows(#toons)
  self:setFooter(self:GetFooterData(toons))
  -- Re-fit opted-in columns (Gold, Titles) to the refreshed cells: a gold total that gained a
  -- digit since the build would otherwise overflow its column until /reload.
  for i, info in ipairs(self.colInfo) do
    if info.autosize then self:AutosizeColumn(i) elseif FIT_FIXED then self:AutosizeColumn(i, true) end
  end
  -- Re-sorting can move characters between rows, so refresh resting backdrops.
  for i in ipairs(self.rows) do self:restRow(i) end
  -- The footer band is re-anchored under the scroll host with a fixed width (SummaryView's
  -- makeTable), so it must follow the table's width as columns are swapped or autosized.
  self.footerRow:Width(self:Width())
end

---@class SummaryView: Frame
---@field alliance ClassSummary
---@field horde ClassSummary
---@field both ClassSummary
---@field _scrolls table<string, ScrollFrame>  faction mode -> the table's capped scroll host
---@field _faction "alliance"|"horde"|"both"  which roster is visible
---@field _segments table<string, Frame>?     titlebar faction segments (built by BuildFilter)
---@field _filter Frame?                       titlebar faction segmented control
---@field _healed table<string, boolean>       faction tables already font-healed while visible
local SummaryView = Class(ui.Frame, function(self)
  -- default to the current character's faction on first open
  local current = ns.api:GetCharacterData()
  self._faction = (not current or current.isAlliance) and "alliance" or "horde"
  -- Tracks which faction tables have had their cold-session font heal applied while
  -- visible (see _healFaction) — the two that start hidden can't be healed up front.
  self._healed = {}

  -- The user-visible column set (identity columns + non-hidden toggleable ones),
  -- resolved fresh each build so a settings toggle is reflected on rebuild. Each
  -- table gets its OWN column list + colInfo copy: SummaryColumnsDelayed appends the
  -- dynamic DMF column to each (via _columns / addCol), so a shared list would double-add.
  local cols = ns.VisibleSummaryColumns()
  self._scrolls = {}
  -- Build a roster table and host ONLY its row area in a ScrollFrame, so the header
  -- row and the totals footer stay pinned while the rows scroll (a tall warband — or
  -- the merged "both" roster — can exceed the screen). The table's `rowArea` becomes
  -- the scroll child; the footer is re-anchored just below the scroll viewport (out of
  -- the scroll area). Table (header cols + footer) and scroll (rows) are siblings in the
  -- view, so layout() toggles BOTH per faction.
  local function makeTable(faction)
    local tbl = ClassSummary:new{
      parent = self,
      position = { TopLeft = {0, 0} },
      faction = faction,
      columns = ns.lua.lists.map(cols),
      colInfo = buildColInfo(cols),
    }
    local scroll = ui.ScrollFrame:new{
      parent = self,
      scrollbar = true,
      scrollbarWidth = SCROLLBAR_W,
      position = { TopLeft = {0, -tbl.headerHeight} },
    }
    scroll:Child(tbl.rowArea)
    tbl.footerRow:ClearAllPoints()
    tbl.footerRow:TopLeft(scroll, ui.edge.BottomLeft, 0, 0)
    tbl.footerRow:Width(tbl:Width())
    self._scrolls[faction] = scroll
    return tbl
  end
  self.alliance = makeTable("alliance")
  self.horde    = makeTable("horde")
  self.both     = makeTable("both")

  self:layout()

  -- Cold-session FontString rasterization heal (see ns.HealCellFonts). Only the
  -- initially-shown roster can be healed here: the glitch re-rasterizes a string
  -- only while it is actually being drawn, and layout() has just hidden the other
  -- two tables — so those are healed the first time they're switched to, in
  -- _healFaction. (Healing all three up front leaves the hidden Alliance/Both name,
  -- Played and Titles cells blank until /reload.)
  self:_healFaction(self._faction)
end, {
  name   = "summary",
  background = theme.colors.window,
})
SummaryView.name = "summary"
SummaryView._title = "Summary"
ns.views.SummaryView = SummaryView

-- The currently visible roster table.
---@return ClassSummary
function SummaryView:_activeTable()
  if self._faction == "horde" then return self.horde end
  if self._faction == "both" then return self.both end
  return self.alliance
end

function SummaryView:layout()
  for _, f in ipairs(FACTIONS) do
    local shown = self._faction == f
    self[f]:SetShown(shown)            -- header cols + pinned totals footer
    self._scrolls[f]:SetShown(shown)   -- the scrolling row area
  end

  -- Only the row area scrolls; the header + footer sit outside it. Cap the whole view
  -- (header + rows + footer) at ~95% of the screen height — the rows get whatever is
  -- left and scroll once they'd exceed it. The scrollbar's visibility and its reserved
  -- gutter both derive from one truth: the live scroll range (`scroll:Scrolls()`, the
  -- same range `_syncScrollbar` reads) — so a short roster keeps a tight, bar-free right
  -- edge and the two can never disagree.
  local t = self:_activeTable()
  local scroll = self._scrolls[self._faction]
  local headerH, footerH = t.headerHeight, t.footerHeight
  local rowsH = t.rowArea:Height()
  local avail = maxTableHeight() - headerH - footerH
  -- Cap the viewport at the available height, but treat a roster within ~0.5px of
  -- fitting as fitting, so float noise never trips a scrollbar for a full roster.
  local capH = rowsH <= avail + 0.5 and rowsH or avail
  scroll:Height(capH)
  scroll:Refresh()   -- settle the scroll range for this viewport + (possibly re-sorted) rows
  local scrolling = scroll:Scrolls()   -- reserve the gutter iff the bar is actually showing
  scroll:Width(t:Width() + (scrolling and SCROLLBAR_W or 0))
  -- keep the table frame (its transparent column backgrounds) covering exactly the
  -- header + visible rows + footer band
  t:Height(headerH + capH + footerH)

  self:Width(scroll:Width())
  self:Height(headerH + capH + footerH)
end

-- Swap all three roster tables to the current VisibleSummaryColumns in place, so a column
-- show/hide setting costs no new frames. Cell content is refreshed when a roster is next shown: the
-- active one on the layout() the caller runs next (SetShown runs its OnBeforeShow), the others when
-- setFaction reaches them. No font re-heal: the cold-session glitch never recurs within a session.
function SummaryView:SetColumns()
  local cols = ns.VisibleSummaryColumns()
  for _, f in ipairs(FACTIONS) do self[f]:SetVisibleColumns(cols) end
end

---@param mode "alliance"|"horde"|"both"
function SummaryView:setFaction(mode)
  if self._faction == mode then return end
  self._faction = mode
  self:updateFilter()
  self:layout()   -- showing the active roster runs its OnBeforeShow (the refresh) before the sizing below
  self:_healFaction(mode)             -- heal now that this roster is visible (see below)
  if ns.MainWindow then ns.MainWindow:Fit() end
end

-- Faction filter + cold-session font heal: see views/FactionFilter.lua.
---@param faction "alliance"|"horde"|"both"
function SummaryView:_healFaction(faction) ns.FactionFilter.Heal(self, faction) end

---@param parent Frame
---@return Frame
function SummaryView:BuildFilter(parent) return ns.FactionFilter.Build(self, parent) end

function SummaryView:updateFilter() ns.FactionFilter.Update(self) end

function SummaryView:OnBeforeShow()
  ns.api:RefreshCurrentCharacterField("weeklies", "keystone")
  ns.api:RefreshCurrentCharacterField("weeklies", "dungeons")
  ns.api:RefreshCurrentCharacterField("weeklies", "vault")
  ns.api:RefreshCurrentCharacterField("weeklies", "hasUnclaimedVault")
  -- DMF has no live event handler, so refresh it on show or the column stays
  -- stale after completing the faire quests this session
  ns.api:RefreshCurrentCharacterField("weeklies", "DMF")
  -- Only the visible roster needs a rebuild; setFaction refreshes the others as they become
  -- active. layout() shows the active roster, and showing it runs its OnBeforeShow, so no
  -- explicit call here (it rebuilt the roster twice, #1054).
  self:layout()
end
