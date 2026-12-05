---@type LibNUI_AddOn
local ns = select(2, ...)
---@class LibNUI
local ui = ns.ui
local TableFrame = ui.TableFrame
local TopRight = ui.edge.TopRight

-- ─── Replacing a table's column set in place (`SetColumns`) ───────────────────────────────────
--
-- WoW frames are never garbage-collected, so a consumer whose user can show/hide columns used to
-- have two choices: throw the whole table away and build another (every row and cell frame leaks,
-- each toggle), or never offer the toggle. `SetColumns` is the third: the same TableFrame swaps to
-- a new column list, and the frames of every column that has ever been shown are kept and reused.
--
-- A column is identified by `colInfo[i].key` (any non-nil value that is unique within the list; a
-- table or string both work — Warbandeer passes the column spec itself). A column's frames — the
-- header, its cell in every row, its footer cell — are one "bundle". Columns that leave the list
-- are hidden and banked by key in `_colBank`; a key that returns is taken back out of the bank and
-- shown again instead of being rebuilt. A column with NO key cannot be recognised later, so it is
-- hidden and abandoned (its frames still leak) — give every column of a table that will call
-- `SetColumns` a key.

-- Hide a bundle, remembering which of its frames were showing: a cell blanked by `update()` or
-- hidden with its row by `ResizeRows` must stay hidden when its column comes back.
---@param b {col: TableCol, cells: table<integer, Cell>, footer: Cell?}
local function retire(b)
  b.col:Hide()
  for _, cell in pairs(b.cells) do
    cell._wasShown = cell._widget:IsShown()
    cell:Hide()
  end
  if b.footer then
    b.footer._wasShown = b.footer._widget:IsShown()
    b.footer:Hide()
  end
end

-- Undo `retire`: show the header and exactly the cells that were showing when it was hidden.
---@param b {col: TableCol, cells: table<integer, Cell>, footer: Cell?}
local function revive(b)
  b.col:Show()
  for _, cell in pairs(b.cells) do
    if cell._wasShown then cell:Show() end
    cell._wasShown = nil
  end
  if b.footer then
    if b.footer._wasShown then b.footer:Show() end
    b.footer._wasShown = nil
  end
end

-- Swap the table to `colInfo`, a list of colInfo entries (as `colInfo` in the constructor) that
-- each carry a unique `key`. Order, width, `padLeft` and per-column cell padding (`hPad*`) are all
-- re-derived from the new list; the table takes ownership of the list (like `addCol`, it is stored
-- as `self.colInfo` and mutated by later `addCol` calls), so pass a fresh copy per table.
--
-- What is and is not carried over for a column that is reused:
--   * Header content — `name`, icon (`atlas`/`path`/...), `tooltip`, `sortable`, `color`, `padding`,
--     `backdrop` — is fixed when the column is first built, so the same key must mean the same
--     header. (`sortKey`/`descFirst` ARE re-read, and the header is re-wired to the new index.)
--   * Position, width (reset to `info.width`/`cellWidth`, discarding a previous `Autosize`), the
--     even/odd stripe (when no explicit backdrop) and every cell's anchors are re-applied.
--   * Cell CONTENT is not touched. The cells are re-indexed to their new column slots, but `data`
--     still describes the old layout: re-feed it (rebuild `self.data`, then `update()`, and
--     `setFooter` if the table has one), and re-run any column autosize. A column that is new to
--     the table gets its cells from that `update()`.
--   * Rows are untouched, so a banked column's cells may be stale-visible after rows were resized
--     while it was banked: follow with `update()` / `ResizeRows(n)` as the table normally does.
--   * Virtual tables: `_top` is cleared so the next `_rebind` re-points the window; call
--     `RefreshViewport()` afterwards to rebind now.
--
-- Constructed like every dynamic table: the table must have been built with `colInfo = {}` (or any
-- colInfo/colNames), since `offsetY` is baked in at construction from whether column names exist.
---@param colInfo table[]  new column list; every entry needs a unique `key`
---@return TableFrame
function TableFrame:SetColumns(colInfo)
  local bank = self._colBank
  if not bank then
    bank = {}
    self._colBank = bank
  end

  -- The header of the active sort, remembered by frame: a column with no explicit `sortKey` is keyed
  -- by its slot index, so when it moves the sort state has to follow the column, not the number.
  local activeSortCol
  for _, c in ipairs(self._sortCols) do
    if c.key == self._sortKey then activeSortCol = c.col end
  end

  -- 1. Lift the current columns into bundles. Keyed ones wait in `live` to be matched below; the
  -- rest can never be matched again, so they are hidden for good.
  local live = {}
  for i, col in ipairs(self.cols) do
    local b = { col = col, cells = {}, footer = self.footerCells and self.footerCells[i] }
    for r = 1, #self.cells do b.cells[r] = self.cells[r][i] end
    local key = self.colInfo[i] and self.colInfo[i].key
    if key == nil then retire(b) else live[key] = b end
  end

  -- 2. Assemble the new column list: keep a live bundle, revive a banked one, or build fresh.
  -- `cols`/`colInfo` are installed up front because cellPosition and detachedFooterPosition read
  -- the table's own lists.
  local cols, cells, footers, names = {}, {}, {}, {}
  self.colInfo, self.cols = colInfo, cols
  for r = 1, #self.cells do cells[r] = {} end
  local sortCols = {}
  local total = 0
  for i, info in ipairs(colInfo) do
    local key = info.key
    local b
    if key ~= nil then
      b = live[key]
      live[key] = nil
      if not b then
        b = bank[key]
        if b then
          bank[key] = nil
          revive(b)
        end
      end
    end
    if not b then b = { col = self:_makeCol(i, info, cols[i - 1]), cells = {} } end
    local col = b.col
    cols[i] = col
    names[i] = info.name or ""

    local w = info.width or self.cellWidth
    local padLeft = (i > 1 and info.padLeft) or 0
    total = total + w + padLeft
    col:Width(w)
    if i == 1 then col:TopLeft(self.offsetX, 0) else col:TopLeft(cols[i - 1], TopRight, padLeft, 0) end
    if not (info.backdrop or self.backdrop or self.colBackdrop) then
      col:backdropColor(math.fmod(i, 2) == 0 and "colEven" or "colOdd")
    end
    if info.sortable then
      col.onHeaderClick = function() self:_clickSort(info.sortKey or i, info.descFirst) end
      local entry = { col = col, key = info.sortKey or i }
      sortCols[#sortCols + 1] = entry
      if col == activeSortCol then self._sortKey = entry.key end
    end

    -- Re-index this column's cells to slot i and re-anchor them (padding follows the slot's info).
    for r = 1, #self.cells do
      local cell = b.cells[r]
      cells[r][i] = cell
      if cell and self.rows[r] then cell:Position(self:cellPosition(i, self.rows[r])) end
    end
    if b.footer then
      footers[i] = b.footer
      local pos = self.detachedFooter and self:detachedFooterPosition(i, b.footer._footerJustify)
        or self:cellPosition(i, self.footerRow)
      b.footer:Position(pos)
    end
  end

  -- 3. Whatever is left over has left the list: hide it and bank it for a later return.
  for key, b in pairs(live) do
    retire(b)
    bank[key] = b
  end

  self.cells = cells
  if self.footerCells then self.footerCells = footers end
  self.colNames, self.numCols = names, #cols
  self._sortCols = sortCols
  local active = false
  for _, c in ipairs(sortCols) do if c.col == activeSortCol then active = true end end
  if not active then self._sortKey, self._sortDesc = nil, nil end
  self:_refreshSortHeaders()
  self._top = nil

  self:Width(self.offsetX + total)
  self.rowArea:Width(self.offsetX + total)
  return self
end
