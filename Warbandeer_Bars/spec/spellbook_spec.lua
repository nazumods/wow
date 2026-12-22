-- ns.WalkSpellbook, the one spellbook walk capture.lua and restore.lua share. A fake C_SpellBook
-- with two skill lines (3 + 2 items); item indexes continue across lines via itemIndexOffset.
local bars = require("Warbandeer_Bars.spec.bars")

describe("Warbandeer_Bars WalkSpellbook", function()
  local function fakeEnv(calls)
    return {
      Enum = { SpellBookSpellBank = { Player = 0 } },
      C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 2 end,
        GetSpellBookSkillLineInfo = function(idx)
          if idx == 1 then return { itemIndexOffset = 0, numSpellBookItems = 3 } end
          return { itemIndexOffset = 3, numSpellBookItems = 2 }
        end,
        GetSpellBookItemType = function(si, bank)
          calls[#calls + 1] = { si, bank }
          return "spell", si * 10, si * 100
        end,
      },
    }
  end

  it("visits every item across skill lines with its index, type, id and spell id", function()
    local calls, seen = {}, {}
    local ns = {}
    bars.loadSpellbook(ns, fakeEnv(calls))
    local stopped = ns.WalkSpellbook(function(si, spellType, id, spellId)
      seen[#seen + 1] = { si, spellType, id, spellId }
    end)
    assert.is_false(stopped)
    assert.are.equal(5, #seen)
    assert.are.same({ 4, "spell", 40, 400 }, seen[4])
    assert.are.equal(0, calls[1][2]) -- always the Player bank
  end)

  it("stops at the first truthy return and reports it", function()
    local calls, visited = {}, 0
    local ns = {}
    bars.loadSpellbook(ns, fakeEnv(calls))
    local stopped = ns.WalkSpellbook(function(si)
      visited = visited + 1
      return si == 2
    end)
    assert.is_true(stopped)
    assert.are.equal(2, visited)
    assert.are.equal(2, #calls)
  end)

  it("returns false without calling fn when the spellbook API is absent", function()
    local ns, called = {}, false
    bars.loadSpellbook(ns, {})
    assert.is_false(ns.WalkSpellbook(function() called = true end))
    assert.is_false(called)
  end)

  it("skips a skill line the client returns nothing for", function()
    local env = fakeEnv({})
    env.C_SpellBook.GetSpellBookSkillLineInfo = function(idx)
      if idx == 2 then return { itemIndexOffset = 3, numSpellBookItems = 2 } end
    end
    local ns, n = {}, 0
    bars.loadSpellbook(ns, env)
    ns.WalkSpellbook(function() n = n + 1 end)
    assert.are.equal(2, n)
  end)
end)
