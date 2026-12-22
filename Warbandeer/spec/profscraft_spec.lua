local wb = require("Warbandeer.spec.warbandeer")

-- #1101: who the Professions tooltip names as the crafter. bestCrafter / bestQualityCrafter are
-- locals in views/summaryCol/profsCraft.lua, so they are driven through ns.profsCol.emptyHints (the
-- "who can craft a piece for this empty slot" line) with the real file loaded and the account's
-- characters faked. One recipe, several crafters; the line names the winner.

local SKILL, EQUIP, ITEM = 2872, "INVTYPE_PROFESSION_TOOL", 5001

---@param crafters { name: string, skill: integer, main: boolean?, quality: integer?, qualityConc: integer? }[]
---@return table profsCol
local function load(crafters)
  local toons, byName = {}, {}
  for _, c in ipairs(crafters) do
    byName[c.name] = c
    toons[#toons + 1] = {
      name = c.name,
      basic = { professions = { { skillID = SKILL } } },
      professions = { details = { [SKILL] = { recipes = { midnight = { learned = {
        { id = 77, quality = c.quality, qualityConc = c.qualityConc },
      } } } } } },
    }
  end
  local ns = wb.loadFlavored("retail", { "views/summaryCol/profsCraft.lua" }, {
    ns = {
      api = {
        GetAllCharacters = function() return toons end,
        ResolveRecipeOutput = function()
          return { itemID = ITEM, rarity = 3, equipLoc = EQUIP, name = "Fine Toolbox", skillID = SKILL }
        end,
        GetBankProfGear = function() return {} end,
      },
      data = {
        FindProf = function(toon) return { skillLevel = byName[toon.name].skill } end,
        GetProfIntent = function(name) return byName[name].main and "main" or nil end,
      },
    },
    globals = { C_Item = { GetItemInfo = function() end, GetItemInfoInstant = function() end } },
  })
  return ns.profsCol
end

---@param crafters table[]
---@return string? line
local function hint(crafters)
  return load(crafters).emptyHints(SKILL, EQUIP)[1]
end

describe("Professions craft hints", function()
  after_each(function() wb.restoreGlobals() end)

  describe("bestQualityCrafter (recipes with quality data)", function()
    it("prefers a crafter who needs no concentration over a higher tier that does", function()
      local line = hint({
        { name = "Spender", skill = 100, quality = nil, qualityConc = 5 },
        { name = "Plain", skill = 10, quality = 3 },
      })
      assert.is_truthy(line:find("Plain can craft one (R3 T3)", 1, true))
    end)

    it("prefers the higher tier when concentration need is equal", function()
      local line = hint({
        { name = "Low", skill = 100, quality = 3 },
        { name = "High", skill = 10, quality = 4 },
      })
      assert.is_truthy(line:find("High can craft one (R3 T4)", 1, true))
    end)

    it("breaks a tier tie toward the profession's main, whatever the skill", function()
      local line = hint({
        { name = "Skilled", skill = 100, quality = 4 },
        { name = "Main", skill = 10, quality = 4, main = true },
      })
      assert.is_truthy(line:find("Main can craft one (R3 T4)", 1, true))
    end)

    it("breaks a tie between two mains (or two non-mains) toward raw skill", function()
      local line = hint({
        { name = "Novice", skill = 10, quality = 4, main = true },
        { name = "Expert", skill = 90, quality = 4, main = true },
      })
      assert.is_truthy(line:find("Expert can craft one", 1, true))
    end)

    it("says '(R3 T4, concentration)' when only concentration reaches the tier", function()
      local line = hint({ { name = "Spender", skill = 50, qualityConc = 4 } })
      assert.is_truthy(line:find("Spender can craft one (R3 T4, concentration)", 1, true))
    end)

    it("names nobody when no crafter reaches any tier above zero", function()
      assert.is_nil(hint({ { name = "Zero", skill = 50, quality = 0, qualityConc = 0 } }))
    end)
  end)

  describe("bestCrafter (recipes not yet re-scanned for quality)", function()
    it("falls back to a plain line, preferring the main over a higher skill", function()
      local line = hint({
        { name = "Skilled", skill = 100 },
        { name = "Main", skill = 10, main = true },
      })
      assert.is_truthy(line:find("Main can craft one.", 1, true))
      assert.is_nil(line:find("(R", 1, true))
    end)

    it("falls back to the highest skill when none is the main", function()
      local line = hint({
        { name = "Novice", skill = 10 },
        { name = "Expert", skill = 90 },
      })
      assert.is_truthy(line:find("Expert can craft one.", 1, true))
    end)

    it("does not fall back once any crafter has quality data (they just can't reach a tier)", function()
      assert.is_nil(hint({
        { name = "Scanned", skill = 10, quality = 0 },
        { name = "Unscanned", skill = 90 },
      }))
    end)
  end)
end)
