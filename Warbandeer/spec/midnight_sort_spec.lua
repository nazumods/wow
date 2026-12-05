local wb = require("Warbandeer.spec.warbandeer")

-- MidnightProfs.SortEntries: the roster order behind the Midnight Professions table (#1060).
-- Entries are {toon, keys}; keys[1]=faction, [2]=name, [3..]=profession skills, last=knowledge.
describe("MidnightProfs.SortEntries", function()
  local sortEntries

  before_each(function()
    local ns = wb.loadFlavored("retail", { "views/MidnightProfs.lua" })
    sortEntries = ns.views.MidnightProfs.SortEntries
  end)
  after_each(function() wb.restoreGlobals() end)

  local function entry(name, level, ...)
    return { toon = { name = name, basic = { level = level } }, keys = { 0, name, ... } }
  end
  local function names(entries)
    local out = {}
    for i, e in ipairs(entries) do out[i] = e.toon.name end
    return out
  end

  it("with no sort column: level descending, ties by name", function()
    local list = { entry("Bea", 80), entry("Cy", 90), entry("Al", 80), entry("Di", 90) }
    sortEntries(list, nil, nil)
    assert.same({ "Cy", "Di", "Al", "Bea" }, names(list))
  end)

  it("ascending: lowest key first, equal keys by name", function()
    local list = { entry("Cy", 90, 50), entry("Al", 90, 10), entry("Bea", 90, 50), entry("Di", 90, 30) }
    sortEntries(list, 3, true)
    assert.same({ "Al", "Di", "Bea", "Cy" }, names(list))
  end)

  it("descending: highest key first, equal keys still by name ascending", function()
    local list = { entry("Cy", 90, 50), entry("Al", 90, 10), entry("Bea", 90, 50), entry("Di", 90, 30) }
    sortEntries(list, 3, false)
    assert.same({ "Bea", "Cy", "Di", "Al" }, names(list))
  end)

  it("sorting on the name column orders alphabetically", function()
    local list = { entry("Cy", 90), entry("Al", 90), entry("Bea", 90) }
    sortEntries(list, 2, true)
    assert.same({ "Al", "Bea", "Cy" }, names(list))
    sortEntries(list, 2, false)
    assert.same({ "Cy", "Bea", "Al" }, names(list))
  end)

  it("a sort column ignores level", function()
    local list = { entry("Low", 10, 99), entry("High", 90, 1) }
    sortEntries(list, 3, false)
    assert.same({ "Low", "High" }, names(list))
  end)
end)
