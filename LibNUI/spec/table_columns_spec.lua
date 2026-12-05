local fake = require("LibNUI.spec.fakeui")

-- TableFrame:SetColumns (LibNUI/TableColumns.lua): swap a table's column set in place, reusing the
-- frames of every keyed column that has ever been shown. Real TableFrame/TableColumns code on fake
-- widgets (spec/fakeui.lua): proves frame reuse, hide/restore, re-indexing and re-anchoring, not
-- rendering. The frame-leak regression is the `created` counters staying flat across toggles.
describe("TableFrame:SetColumns", function()
  local ui, tbl

  local function info(key, extra)
    local i = { key = key, name = key, width = 20 }
    for k, v in pairs(extra or {}) do i[k] = v end
    return i
  end

  local function infos(keys)
    local out = {}
    for i, k in ipairs(keys) do out[i] = info(k) end
    return out
  end

  -- A 2-row table over `keys`, fed one cell per column ("<key>1", "<key>2" for rows 1 and 2).
  local function build(keys, opts)
    opts = opts or {}
    tbl = ui.TableFrame:new{
      colInfo = infos(keys), cellWidth = 20, cellHeight = 10, headerHeight = 10,
      detachedFooter = opts.detachedFooter, onSort = opts.onSort,
    }
    tbl.data = {}
    for r = 1, 2 do
      tbl.data[r] = {}
      for c, k in ipairs(keys) do tbl.data[r][c] = k .. r end
    end
    tbl:update()
    return tbl
  end

  local function frames()
    return ui.created.TableCol, ui.created.Cell
  end

  -- Frames hold anchors to other frames (a cyclic graph), so compare an anchor field by field
  -- rather than with assert.same: the anchor `point` of `f` must be {target, ...}.
  local function anchor(f, point, target, ...)
    local p = f.pts[point]
    assert.is_table(p, "no " .. point .. " anchor")
    assert.equals(target, p[1])
    for i, v in ipairs({ ... }) do assert.equals(v, p[i + 1]) end
  end

  before_each(function()
    ui = select(2, fake.load())
  end)

  it("reuses the column and cell frames of columns that stay, even when reordered", function()
    build({ "a", "b", "c" })
    local colA, colC = tbl.cols[1], tbl.cols[3]
    local cellA2, cellC1 = tbl.cells[2][1], tbl.cells[1][3]
    local cols0, cells0 = frames()

    tbl:SetColumns(infos({ "c", "a" }))

    assert.equals(colC, tbl.cols[1])
    assert.equals(colA, tbl.cols[2])
    assert.equals(cellC1, tbl.cells[1][1])
    assert.equals(cellA2, tbl.cells[2][2])
    local cols1, cells1 = frames()
    assert.equals(cols0, cols1)
    assert.equals(cells0, cells1)
    assert.equals(2, tbl.numCols)
  end)

  it("hides a dropped column and its cells, and shows the same frames when its key returns", function()
    build({ "a", "b", "c" })
    local colB, cellB1, cellB2 = tbl.cols[2], tbl.cells[1][2], tbl.cells[2][2]

    tbl:SetColumns(infos({ "a", "c" }))
    assert.is_false(colB.shown)
    assert.is_false(cellB1.shown)
    assert.is_false(cellB2.shown)
    assert.is_true(tbl.cols[2].shown)

    tbl:SetColumns(infos({ "a", "b", "c" }))
    assert.equals(colB, tbl.cols[2])
    assert.is_true(colB.shown)
    assert.equals(cellB1, tbl.cells[1][2])
    assert.is_true(cellB1.shown)
    assert.is_true(cellB2.shown)
  end)

  it("does not create frames when a column is toggled off and on repeatedly (the leak)", function()
    build({ "a", "b", "c" })
    local cols0, cells0 = frames()
    for _ = 1, 5 do
      tbl:SetColumns(infos({ "a", "c" }))
      tbl:SetColumns(infos({ "a", "b", "c" }))
    end
    local cols1, cells1 = frames()
    assert.equals(cols0, cols1)
    assert.equals(cells0, cells1)
    assert.equals(2, ui.created.TableRow)
  end)

  it("keeps a cell that was hidden before its column was banked hidden on return", function()
    build({ "a", "b" })
    local cell = tbl.cells[2][2]
    cell:Hide()   -- e.g. blanked by update() or hidden with its row by ResizeRows
    tbl:SetColumns(infos({ "a" }))
    tbl:SetColumns(infos({ "a", "b" }))
    assert.is_false(cell.shown)
    assert.is_true(tbl.cells[1][2].shown)
  end)

  it("builds a frame only for a column that has never been shown, then fills it on update", function()
    build({ "a" })
    local cols0 = frames()
    tbl:SetColumns(infos({ "a", "z" }))
    assert.equals(cols0 + 1, (frames()))
    assert.is_nil(tbl.cells[1][2])   -- cells arrive with the next update(), as for any new column

    tbl.data = { { "a1", "z1" }, { "a2", "z2" } }
    tbl:update()
    assert.equals("z1", tbl.cells[1][2].data)
    assert.equals(tbl.cols[2], tbl.cells[1][2].pts.LEFT[1])
  end)

  it("abandons a column without a key instead of reusing it", function()
    build({ "a", "b" })
    tbl.colInfo[2].key = nil
    local old = tbl.cols[2]
    local cols0 = frames()
    tbl:SetColumns({ info("a"), { name = "b", width = 20 } })
    assert.is_false(old.shown)
    assert.are_not.equals(old, tbl.cols[2])
    assert.equals(cols0 + 1, (frames()))
  end)

  it("re-chains the header anchors and recomputes the table width", function()
    build({ "a", "b", "c" })
    tbl:SetColumns({ info("c"), info("a", { padLeft = 5 }), info("b", { width = 30, padLeft = 5 }) })

    local c, a, b = tbl.cols[1], tbl.cols[2], tbl.cols[3]
    anchor(c, "TOPLEFT", 0, 0)
    anchor(a, "TOPLEFT", c, "TOPRIGHT", 5, 0)
    anchor(b, "TOPLEFT", a, "TOPRIGHT", 5, 0)
    assert.equals(20, c:Width())
    assert.equals(30, b:Width())
    local want = 20 + (20 + 5) + (30 + 5)
    assert.equals(want, tbl:Width())
    assert.equals(want, tbl.rowArea:Width())
  end)

  it("re-anchors every cell to its new slot, so per-slot padding follows the slot", function()
    build({ "a", "b" })
    tbl:SetColumns({ info("b", { hPadL = 8 }), info("a", { hPadR = 8 }) })

    local first, last = tbl.cells[1][1], tbl.cells[1][2]
    anchor(first, "LEFT", tbl.cols[1], "LEFT", 8, 0)
    anchor(first, "RIGHT", tbl.cols[1], "RIGHT", 0, 0)
    anchor(last, "RIGHT", tbl.cols[2], "RIGHT", -8, 0)
    anchor(first, "TOP", tbl.rows[1], "TOP")
  end)

  it("re-indexes the footer cells and hides/restores a banked column's footer", function()
    build({ "a", "b", "c" }, { detachedFooter = true })
    tbl:setFooter({ [1] = "fa", [3] = "fc" })
    local footA, footC = tbl.footerCells[1], tbl.footerCells[3]

    tbl:SetColumns(infos({ "c", "a" }))
    assert.equals(footC, tbl.footerCells[1])
    assert.equals(footA, tbl.footerCells[2])
    assert.is_nil(tbl.footerCells[3])
    anchor(tbl.footerCells[1], "BOTTOMLEFT", tbl.cols[1], "BOTTOMLEFT", 0, 0)

    tbl:SetColumns(infos({ "b" }))
    assert.is_false(footA.shown)
    assert.is_false(footC.shown)
    tbl:SetColumns(infos({ "a", "c" }))
    assert.is_true(footA.shown)
    assert.equals(footA, tbl.footerCells[1])
  end)

  it("rewires sortable headers to their new slot and drops a sort whose column left", function()
    local sorted = {}
    build({ "a", "b" }, { onSort = function(_, key, desc) sorted[#sorted + 1] = { key, desc } end })
    tbl:SetColumns({ info("a", { sortable = true }), info("b", { sortable = true, sortKey = "bee" }) })

    tbl.cols[2].onHeaderClick()
    assert.same({ { "bee", false } }, sorted)
    assert.equals("bee", (tbl:Sort()))

    tbl:SetColumns({ info("a", { sortable = true }) })
    assert.is_nil((tbl:Sort()))
    tbl.cols[1].onHeaderClick()
    assert.same({ 1, false }, sorted[2])
  end)

  it("keeps the active sort on the same column when an index-keyed column moves slot", function()
    build({ "a", "b" })
    tbl:SetColumns({ info("a", { sortable = true }), info("b", { sortable = true }) })
    tbl.cols[2].onHeaderClick()  -- sorts "b" (implicit key = slot 2)
    assert.equals(2, (tbl:Sort()))

    tbl:SetColumns({ info("b", { sortable = true }), info("a", { sortable = true }) })
    assert.equals(1, (tbl:Sort()))
    assert.is_true(tbl.cols[1].sortActive)
    assert.is_false(tbl.cols[2].sortActive)
  end)
end)
