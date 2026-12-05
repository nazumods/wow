local wb = require("Warbandeer.spec.warbandeer")

-- ns.RefreshSummaryColumns / ns.RefreshVaultColumns (window.lua): a column show/hide setting swaps
-- the existing view's columns in place (#1111). The old implementation forgot the view and let
-- getView build a fresh one, abandoning a whole 3-roster frame tree per toggle (WoW frames are
-- never collected); the regression guard is that the view object is never dropped. The real
-- window.lua with fake window/view objects; the column swap itself is LibNUI's spec.
describe("column visibility refresh", function()
  local ns, calls, window, summary, vault

  local function fakeView(name)
    return {
      SetColumns = function() calls[#calls + 1] = name .. ":SetColumns" end,
      layout = function() calls[#calls + 1] = name .. ":layout" end,
      Hide = function() calls[#calls + 1] = name .. ":Hide" end,
    }
  end

  before_each(function()
    ns = wb.loadFlavored("retail", { "window.lua" })
    calls = {}
    summary, vault = fakeView("summary"), fakeView("vault")
    window = {
      views = { summary = summary, vault = vault },
      _view = summary,
      Fit = function() calls[#calls + 1] = "Fit" end,
    }
    ns.MainWindow = window
  end)
  after_each(function() wb.restoreGlobals() end)

  it("swaps the current Summary view's columns in place, then re-lays-out and refits the window", function()
    ns.RefreshSummaryColumns()
    assert.same({ "summary:SetColumns", "summary:layout", "Fit" }, calls)
  end)

  it("never forgets or hides the view (no rebuild, so no abandoned frames)", function()
    ns.RefreshSummaryColumns()
    ns.RefreshSummaryColumns()
    assert.equals(summary, window.views.summary)
    assert.equals(summary, window._view)
    for _, c in ipairs(calls) do assert.is_not.equals("summary:Hide", c) end
  end)

  it("updates a Summary view that is not showing without laying out or refitting the window", function()
    window._view = vault
    ns.RefreshSummaryColumns()
    assert.same({ "summary:SetColumns" }, calls)
    assert.equals(summary, window.views.summary)
  end)

  it("does the same for the Great Vault view, leaving Summary alone", function()
    window._view = vault
    ns.RefreshVaultColumns()
    assert.same({ "vault:SetColumns", "vault:layout", "Fit" }, calls)
    window._view = summary
    calls = {}
    ns.RefreshVaultColumns()
    assert.same({ "vault:SetColumns" }, calls)
  end)

  it("is a no-op before the window or the view exists", function()
    window.views.summary = nil
    ns.RefreshSummaryColumns()
    assert.same({}, calls)
    ns.MainWindow = nil
    assert.has_no.errors(function() ns.RefreshSummaryColumns() end)
    assert.has_no.errors(function() ns.RefreshVaultColumns() end)
  end)
end)
