-- Profession specialization capture (#1146): data/profspecs.lua is pure given an injected C_ProfSpecs,
-- and API:GetProfSpecs (profhelpers.lua) reads the stored result.

local function load()
  local ns = { api = {} }
  assert(loadfile("Warbandeer_Characters/data/profspecs.lua"))("Warbandeer_Characters", ns)
  assert(loadfile("Warbandeer_Characters/profhelpers.lua"))("Warbandeer_Characters", ns)
  return ns
end

-- states: tabID -> Enum.ProfessionsSpecTabState (0 Locked, 1 Unlocked, 2 Unlockable)
local function specs(tabs, states)
  return {
    GetConfigIDForSkillLine = function() return 99 end,
    GetSpecTabIDsForSkillLine = function() return tabs end,
    GetStateForTab = function(id, config)
      assert.equal(99, config)
      return states[id]
    end,
    GetTabInfo = function(id) return { name = "Tab " .. id } end,
  }
end

describe("ns.CaptureProfSpecs", function()
  it("returns only the unlocked tabs, in tab order", function()
    local ns = load()
    assert.same({ "Tab 1", "Tab 3" }, ns.CaptureProfSpecs(2823, specs({ 1, 2, 3 }, { [1] = 1, [2] = 0, [3] = 1 })))
  end)

  it("returns an empty list when tabs exist but none is unlocked", function()
    local ns = load()
    assert.same({}, ns.CaptureProfSpecs(2823, specs({ 1, 2 }, { [1] = 2, [2] = 0 })))
  end)

  it("returns nil (keep the previous capture) when the API is missing, as on Forever", function()
    local ns = load()
    assert.is_nil(ns.CaptureProfSpecs(2823, nil))
    assert.is_nil(ns.CaptureProfSpecs(2823, {}))
    local partial = specs({ 1 }, { [1] = 1 })
    partial.GetTabInfo = nil
    assert.is_nil(ns.CaptureProfSpecs(2823, partial))
  end)

  it("returns nil when there is no config or no tab list for the skill line", function()
    local ns = load()
    local noConfig = specs({ 1 }, { [1] = 1 })
    noConfig.GetConfigIDForSkillLine = function() return nil end
    assert.is_nil(ns.CaptureProfSpecs(2823, noConfig))
    local zeroConfig = specs({ 1 }, { [1] = 1 })
    zeroConfig.GetConfigIDForSkillLine = function() return 0 end
    assert.is_nil(ns.CaptureProfSpecs(2823, zeroConfig))
    local noTabs = specs({ 1 }, { [1] = 1 })
    noTabs.GetSpecTabIDsForSkillLine = function() return nil end
    assert.is_nil(ns.CaptureProfSpecs(2823, noTabs))
  end)

  it("skips tabs with no name", function()
    local ns = load()
    local p = specs({ 1, 2 }, { [1] = 1, [2] = 1 })
    p.GetTabInfo = function(id) return id == 1 and { name = "" } or nil end
    assert.same({}, ns.CaptureProfSpecs(2823, p))
  end)
end)

describe("WarbandeerApi GetProfSpecs", function()
  it("reads the stored names for a parent skill line", function()
    local ns = load()
    local toon = { professions = { details = { [171] = { specs = { "Transmutation" } } } } }
    assert.same({ "Transmutation" }, ns.api:GetProfSpecs(toon, 171))
  end)

  it("is nil without scan data for that profession", function()
    local ns = load()
    assert.is_nil(ns.api:GetProfSpecs({}, 171))
    assert.is_nil(ns.api:GetProfSpecs({ professions = { details = { [171] = {} } } }, 171))
    assert.is_nil(ns.api:GetProfSpecs({ professions = { details = {} } }, 171))
  end)
end)
