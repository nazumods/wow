local inv = require("ShadowsOfUI-Inventory.spec.inventory")

describe("ShadowsOfUI-Inventory tooltip block", function()
  local function report(over)
    local r = { characters = {}, warband = 0, guilds = {}, total = 0 }
    for k, v in pairs(over or {}) do r[k] = v end
    return r
  end

  it("adds nothing when the item is not tracked", function()
    local _, state = inv.load({ report = nil })
    assert.same({}, state.hover(100))
  end)

  it("adds nothing while Shift is held", function()
    local _, state = inv.load({ report = report({ total = 1 }), shift = true })
    assert.same({}, state.hover(100))
  end)

  it("ignores a tooltip with no item id", function()
    local _, state = inv.load({ report = report({ total = 1 }) })
    local lines = {}
    state.handler({ AddLine = function(_, t) lines[#lines + 1] = t end }, {})
    assert.same({}, lines)
  end)

  it("renders header, one line per character, and the total footer", function()
    local chars = { { name = "Ann", classKey = "Mage", bags = 3, bank = 2, mail = 0, total = 5 } }
    local _, state = inv.load({ report = report({ characters = chars, total = 5 }) })
    local lines = state.hover(100)
    assert.same({ "Warband Inventory" }, lines[1])
    assert.same({ "  Ann", "5  (Bags: 3, Bank: 2)" }, lines[2])
    assert.same({ "Total owned", "5" }, lines[#lines])
  end)

  it("lists only non-zero sources, in bags, bank, mail order", function()
    local chars = { { name = "Ann", classKey = "Mage", bags = 0, bank = 4, mail = 1, total = 5 } }
    local _, state = inv.load({ report = report({ characters = chars, total = 5 }) })
    assert.equal("5  (Bank: 4, Mail: 1)", state.hover(100)[2][2])
  end)

  it("suffixes the realm for a character on another realm", function()
    local chars = { { name = "Bob", realm = "Draenor", classKey = "Mage", bags = 1, bank = 0, mail = 0, total = 1 } }
    local _, state = inv.load({ report = report({ characters = chars, total = 1 }) })
    assert.equal("  Bob (Draenor)", state.hover(100)[2][1])
  end)

  it("shows the warband bank and guild banks only when present", function()
    local _, state = inv.load({ report = report({ warband = 7, guilds = { { name = "Guild A", count = 2 } }, total = 9 }) })
    local lines = state.hover(100)
    assert.same({ "  Warband bank", "7" }, lines[2])
    assert.same({ "  Guild A", "2" }, lines[3])

    local bare = select(2, inv.load({ report = report({ characters = inv.chars("C", 1), total = 1 }) }))
    for _, l in ipairs(bare.hover(100)) do assert.is_not.equal("  Warband bank", l[1]) end
  end)

  it("shows sixteen characters in full", function()
    local _, state = inv.load({ report = report({ characters = inv.chars("C", 16), total = 16 }) })
    local lines = state.hover(100)
    assert.equal(1 + 16 + 1, #lines) -- header + chars + total
    assert.equal("  C16", lines[17][1])
  end)

  it("collapses past sixteen to fifteen names plus a /swinv hint naming the item", function()
    local _, state = inv.load({ report = report({ characters = inv.chars("C", 20), total = 20 }) })
    local lines = state.hover(4242)
    assert.equal("  C15", lines[16][1])
    assert.equal("  +5 more — /swinv 4242 for the full list", lines[17][1])
    assert.equal("Total owned", lines[18][1])
  end)
end)

describe("ShadowsOfUI-Inventory /swinv", function()
  it("prints usage for a bad argument", function()
    local _, state = inv.load()
    _G.SlashCmdList.SUI_WINV("nonsense")
    assert.matches("Usage", state.chat[1])
  end)

  it("says nothing is tracked when there is no report", function()
    local _, state = inv.load({ report = nil })
    _G.SlashCmdList.SUI_WINV("item:100::")
    assert.matches("No copies of", state.chat[1])
  end)

  it("accepts an item link or a bare id and prints the breakdown", function()
    local chars = { { name = "Ann", classKey = "Mage", bags = 3, bank = 2, mail = 1, total = 6 } }
    local _, state = inv.load({ report = { characters = chars, warband = 4, guilds = { { name = "G", count = 2 } }, total = 12 } })
    _G.SlashCmdList.SUI_WINV("|cff0070dd|Hitem:4242::::|h[Thing]|h|r")
    assert.is_truthy(state.chat[1]:find("Test Item", 1, true))
    assert.is_truthy(state.chat[1]:find("12 total", 1, true))
    assert.is_truthy(state.chat[2]:find("Ann: 6 (bags 3, bank 2, mail 1)", 1, true))
    assert.is_truthy(state.chat[3]:find("Warband bank: 4", 1, true))
    assert.is_truthy(state.chat[4]:find("G: 2", 1, true))
    assert.equal(4, #state.chat)
  end)
end)
