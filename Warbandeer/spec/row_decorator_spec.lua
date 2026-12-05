local wb = require("Warbandeer.spec.warbandeer")

-- ns.DecorateRowCells: the hover + click-through shared by the Summary, Gear, Vault, Profs and
-- Crafting tables (#1060). Real file; the theme and main window are small fakes.
describe("ns.DecorateRowCells", function()
  local ns, opened, selected, shown, backdrop

  before_each(function()
    opened, selected, shown, backdrop = {}, {}, {}, {}
    local detail = { Select = function(_, toon) selected[#selected + 1] = toon end }
    ns = wb.loadFlavored("retail", { "views/RowDecorator.lua" }, {
      ns = {
        theme = { colors = { hover = "HOVER" } },
        MainWindow = {
          getView = function(_, name) opened[#opened + 1] = "get:" .. name; return detail end,
          view = function(_, name) shown[#shown + 1] = name end,
        },
      },
    })
  end)
  after_each(function() wb.restoreGlobals() end)

  local toon = { name = "Alt" }
  local function hooks(row)
    local rested = 0
    return {
      row = function() return row end,
      rest = function() rested = rested + 1 end,
      toon = function() return toon end,
    }, function() return rested end
  end
  local function fakeRow()
    return { backdropColor = function(_, c) backdrop[#backdrop + 1] = c end }
  end

  it("turns plain cells into {text=...} copies and leaves a shared source table untouched", function()
    local shared = { text = "icon" }
    local h = hooks(fakeRow())
    local cells = ns.DecorateRowCells({ "name", 7, shared }, h)
    assert.equals("name", cells[1].text)
    assert.equals(7, cells[2].text)
    assert.equals("icon", cells[3].text)
    assert.is_not.equals(shared, cells[3])
    assert.is_nil(shared.onEnter)
    assert.is_nil(shared.onClick)
  end)

  it("hover highlights the live row and chains the cell's own onEnter/onLeave", function()
    local order = {}
    local h, restedCount = hooks(fakeRow())
    local cells = ns.DecorateRowCells({
      { text = "x", onEnter = function() order[#order + 1] = "enter" end,
        onLeave = function() order[#order + 1] = "leave" end },
    }, h)
    cells[1].onEnter({})
    cells[1].onLeave({})
    assert.same({ "HOVER" }, backdrop)
    assert.equals(1, restedCount())
    assert.same({ "enter", "leave" }, order)
  end)

  it("hover is a no-op when the row is not in the pool yet", function()
    local h = hooks(nil)
    local cells = ns.DecorateRowCells({ "x" }, h)
    assert.has_no.errors(function() cells[1].onEnter({}) end)
    assert.same({}, backdrop)
  end)

  it("a cell with no onClick opens its character in Detail", function()
    local cells = ns.DecorateRowCells({ "x" }, (hooks(fakeRow())))
    cells[1].onClick({})
    assert.same({ toon }, selected)
    assert.same({ "detail" }, shown)
  end)

  it("a cell's own onClick wins and does not also open Detail", function()
    local clicked = 0
    local cells = ns.DecorateRowCells({ { text = "ilvl", onClick = function() clicked = clicked + 1 end } },
      (hooks(fakeRow())))
    cells[1].onClick({})
    assert.equals(1, clicked)
    assert.same({}, selected)
    assert.same({}, shown)
  end)

  it("click does nothing when the row has no character", function()
    local h = hooks(fakeRow())
    h.toon = function() return nil end
    local cells = ns.DecorateRowCells({ "x" }, h)
    cells[1].onClick({})
    assert.same({}, shown)
  end)
end)
