local wb = require("Warbandeer.spec.warbandeer")

-- #1101: ns.EnchantMismatchSlots (controls/UpgradeMark.lua) turns ShadowsOfUI-Upgrade's mismatch
-- list into the slot-keyed set the Detail view reads. The real file is loaded; the optional upgrade
-- addon's published api is faked per test (absent = the OptionalDep isn't installed).

local function load(api)
  return wb.loadFlavored("retail", { "controls/UpgradeMark.lua" }, {
    globals = { ShadowsOfUI_UpgradeApi = api },
    ns = { db = { ignoredEnchants = {} } },
  })
end

describe("ns.EnchantMismatchSlots", function()
  after_each(function() wb.restoreGlobals() end)

  it("is an empty set when the upgrade addon is absent", function()
    assert.same({}, load(nil).EnchantMismatchSlots("Triandra-Silvermoon"))
  end)

  it("is an empty set when the api predates EnchantMismatches", function()
    assert.same({}, load({}).EnchantMismatchSlots("Triandra-Silvermoon"))
  end)

  it("is an empty set when nothing mismatches", function()
    local ns = load({ EnchantMismatches = function() return {} end })
    assert.same({}, ns.EnchantMismatchSlots("Triandra-Silvermoon"))
  end)

  it("keys each mismatch by slot, keeping only the four fields the view reads", function()
    local asked
    local ns = load({ EnchantMismatches = function(_, name)
      asked = name
      return {
        { slot = "Back", applied = "Old Cloak Enchant", recommended = "New Cloak Enchant",
          itemID = 111, enchantID = 7001, extra = "dropped" },
        { slot = "Finger1", applied = "Old Ring", recommended = "New Ring", enchantID = 7002 },
      }
    end })
    local set = ns.EnchantMismatchSlots("Triandra-Silvermoon")
    assert.equals("Triandra-Silvermoon", asked)
    assert.same({ applied = "Old Cloak Enchant", recommended = "New Cloak Enchant", itemID = 111, enchantID = 7001 }, set.Back)
    assert.same({ applied = "Old Ring", recommended = "New Ring", enchantID = 7002 }, set.Finger1)
  end)

  it("does not filter the accept list (the view decides per slot)", function()
    local ns = load({ EnchantMismatches = function()
      return { { slot = "Back", applied = "A", recommended = "B", itemID = 111, enchantID = 7001 } }
    end })
    ns.db.ignoredEnchants["111:7001"] = true
    assert.is_not_nil(ns.EnchantMismatchSlots("X").Back)
  end)
end)
