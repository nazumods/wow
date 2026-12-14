local wb = require("Warbandeer.spec.warbandeer")

-- #1145: after `/wbc delete` the Summary showed the last character twice until /reload. A roster
-- table's update() only grows its row pool, so the surplus row kept its stale cells; OnBeforeShow
-- must trim the pool to the roster it just built (TableFrame:ResizeRows), as VaultRoster does.
describe("Summary roster refresh (#1145)", function()
  local ClassSummary

  before_each(function()
    local classes = {}
    local lua = setmetatable({
      Class = function(_, ctor, opts)
        local c = { __ctor = ctor, __opts = opts, new = function(_, o) return o end }
        classes[#classes + 1] = c
        return c
      end,
    }, { __index = function() return wb.anything() end })
    wb.loadFlavored("retail", { "views/SummaryView.lua" }, { ns = { lua = lua } })
    ClassSummary = classes[1]   -- the roster table is the first Class the file declares
  end)

  after_each(function() wb.restoreGlobals() end)

  -- A roster-table stand-in that records what OnBeforeShow asked of it.
  local function table_for(roster)
    local t = { colInfo = {}, rows = {}, calls = {} }
    function t:GetCharacters() return roster end
    function t:GetRowData() return {} end
    function t:decorateRow(cells) return cells end
    function t:update() self.calls[#self.calls + 1] = "update" end
    function t:ResizeRows(n) self.resized = n; self.calls[#self.calls + 1] = "resize" end
    function t:GetFooterData() return {} end
    function t:setFooter() self.calls[#self.calls + 1] = "footer" end
    function t:Width() return 0 end
    t.footerRow = { Width = function() end }
    return t
  end

  it("trims the row pool to the roster size", function()
    local t = table_for({ { name = "A" }, { name = "B" } })
    ClassSummary.OnBeforeShow(t)
    assert.equals(2, t.resized)
  end)

  it("shrinks when a character was deleted since the last show", function()
    local roster = { { name = "A" }, { name = "B" }, { name = "C" } }
    local t = table_for(roster)
    ClassSummary.OnBeforeShow(t)
    assert.equals(3, t.resized)
    roster[3] = nil   -- /wbc delete C
    ClassSummary.OnBeforeShow(t)
    assert.equals(2, t.resized)
  end)

  it("resizes after the cells are refreshed", function()
    local t = table_for({ { name = "A" } })
    ClassSummary.OnBeforeShow(t)
    assert.same({ "update", "resize", "footer" }, t.calls)
  end)

  it("hides every row when the roster empties (last character deleted)", function()
    local t = table_for({})
    ClassSummary.OnBeforeShow(t)
    assert.equals(0, t.resized)
  end)
end)
