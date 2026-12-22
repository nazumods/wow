local bars = require("Warbandeer_Bars.spec.bars")

-- restore.lua touches no WoW API at load time (every C_* reference is and-guarded), so
-- ns.Restore can be driven out of game against the fake action bar in spec/bars.lua.
-- These specs cover the petaction/futurespell branch (#751): both types are documented as
-- "cleared on restore", but picking the action up without dropping it let the shared
-- place/blank tail put it straight back, so a pre-existing action survived a restore that
-- should have blanked it.
describe("Warbandeer_Bars restore", function()
  local ns, bar

  local SLOT = 5

  ---@param initial table?  starting bar contents, { [slotID] = { type, index } }
  local function setup(initial)
    bar = bars.actionbars(initial)
    ns  = bars.loadRestore(bar.env)
  end

  local function restore(slots)
    ns.Restore({ slots = slots }, { bars = true }, true)
  end

  for _, case in ipairs({
    { type = "petaction",   label = "pet action" },
    { type = "futurespell", label = "unlearned spell" },
  }) do
    describe(case.type .. " slots", function()
      local warning = "Slot " .. SLOT .. ": " .. case.label .. " can't be restored — slot cleared"

      it("blanks a slot the character already has an action in", function()
        setup({ [SLOT] = { "spell", 1234 } })
        restore({ { id = SLOT, type = case.type } })
        assert.is_nil(bar.slots[SLOT])
      end)

      it("blanks a slot that already holds the same type", function()
        -- the "current state already matches" early-out must not apply here: the wanted
        -- state for these types is empty, never "whatever is there now"
        setup({ [SLOT] = { case.type } })
        restore({ { id = SLOT, type = case.type } })
        assert.is_nil(bar.slots[SLOT])
      end)

      it("leaves an already-empty slot empty and says nothing", function()
        setup()
        restore({ { id = SLOT, type = case.type } })
        assert.is_nil(bar.slots[SLOT])
        -- no "Slot error:" from the pcall, and no warning about a button that never existed
        assert.are.same({}, ns.printed)
      end)

      it("warns about the slot it cleared", function()
        setup({ [SLOT] = { "spell", 1234 } })
        restore({ { id = SLOT, type = case.type } })
        assert.are.same({ "|cffff9900[Bars]|r " .. warning }, ns.printed)
      end)

      it("drops the picked-up action instead of leaking it onto the cursor", function()
        -- the bug: a non-empty cursor at the tail placed the action back into the slot;
        -- a leak would also swap into whichever slot the loop handles next
        setup({ [SLOT] = { "spell", 1234 }, [SLOT + 1] = { "spell", 5678 } })
        restore({
          { id = SLOT,     type = case.type },
          { id = SLOT + 1, type = "spell", index = 99 },
        })
        assert.is_nil(bar.cursor)
        assert.is_nil(bar.slots[SLOT])
        assert.are.same({ "spell", 99 }, bar.slots[SLOT + 1])
      end)
    end)
  end

  describe("ordinary slots are unaffected", function()
    it("still places a spell slot", function()
      setup()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      assert.are.same({ "spell", 42 }, bar.slots[SLOT])
      assert.is_nil(bar.cursor)
      assert.are.same({}, ns.printed)
    end)

    it("leaves a spell slot that already holds that spell untouched", function()
      setup({ [SLOT] = { "spell", 42 } })
      restore({ { id = SLOT, type = "spell", index = 42 } })
      assert.are.same({ "spell", 42 }, bar.slots[SLOT])
    end)

    it("clears a slot the profile doesn't mention", function()
      setup({ [SLOT] = { "spell", 42 }, [SLOT + 1] = { "spell", 5678 } })
      restore({ { id = SLOT, type = "spell", index = 42 } })
      assert.is_nil(bar.slots[SLOT + 1])
    end)
  end)

  -- #1032: restoring macros alone creates/finds the macros but must not touch the bars.
  describe("macro slots", function()
    local macro = { id = 1, name = "Pull", body = "/cast Foo", icon = "icon" }
    local MACRO_ID = 7

    local function restoreMacros(include)
      setup({ [SLOT] = { "spell", 42 } })
      bar.env.GetMacroInfo = function(i)
        if i == MACRO_ID then return macro.name, "icon", macro.body end
      end
      bar.env.GetNumMacros = function() return 0, 0 end
      bar.env.strtrim = function(str) return (str:gsub("^%s+", ""):gsub("%s+$", "")) end
      bar.env.strsub = string.sub
      bar.env.PickupMacro = function(id) bar.cursor = { "macro", id } end
      ns.Restore({
        macros = { macro },
        slots = { { id = SLOT, type = "macro", index = macro.id } },
      }, include, true)
    end

    it("places no actions on a macros-only restore", function()
      restoreMacros({ macros = true })
      assert.are.same({ "spell", 42 }, bar.slots[SLOT])
    end)

    it("still places the macro when bars are restored too", function()
      restoreMacros({ macros = true, bars = true })
      assert.are.same({ "macro", MACRO_ID }, bar.slots[SLOT])
    end)
  end)

  describe("undo", function()
    -- capture stand-in that records the live bar as a profile ns.Restore can re-apply
    local function liveCapture()
      bar.env.IsPetActive = function() return false end  -- undo re-applies the pet bar section
      ns.Capture = function(include, acct, char)
        local slots = {}
        for id, a in pairs(bar.slots) do slots[#slots + 1] = { id = id, type = a[1], index = a[2] } end
        return { slots = slots, include = include, acct = acct, charMacros = char,
          char = "Tester", specID = 250, spec = "Blood" }  -- char/specID: the profile identity Undo checks
      end
    end

    it("saves the live setup, with every section, before a restore", function()
      setup({ [SLOT] = { "spell", 1234 } })
      liveCapture()
      restore({ { id = SLOT + 1, type = "spell", index = 99 } })
      local pre = ns.db.preRestore
      assert.same({ bars = true, macros = true, bindings = true, petbar = true }, pre.include)
      assert.is_true(pre.acct)
      assert.is_true(pre.charMacros)
      assert.same({ { id = SLOT, type = "spell", index = 1234 } }, pre.slots)
    end)

    it("does not save anything when the restore is refused in combat", function()
      setup({ [SLOT] = { "spell", 1234 } })
      bar.env.InCombatLockdown = function() return true end
      restore({})
      assert.is_nil(ns.db.preRestore)
    end)

    it("reports nothing to undo before any restore", function()
      setup()
      local undone, why = ns.Undo()
      assert.is_false(undone)
      assert.equal("none", why)
      assert.same({}, ns.printed)
    end)

    it("refuses in combat without touching the bar or the saved setup", function()
      setup({ [SLOT] = { "spell", 1234 } })
      liveCapture()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      local saved = ns.db.preRestore
      bar.env.InCombatLockdown = function() return true end
      ns.printed = {}
      local undone, why = ns.Undo()
      assert.is_false(undone)
      assert.equal("combat", why)
      assert.same({ "spell", 42 }, bar.slots[SLOT])
      assert.equal(saved, ns.db.preRestore)
      assert.same({ "Cannot undo during combat." }, ns.printed)
    end)

    it("refuses when the saved setup is from another character", function()
      setup({ [SLOT] = { "spell", 1234 } })
      liveCapture()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      ns.CurrentProfileKey = function() return "Alt" end
      local undone, why = ns.Undo()
      assert.is_false(undone)
      assert.equal("other", why)
      assert.same({ "spell", 42 }, bar.slots[SLOT])
    end)

    it("refuses when the spec has changed since the restore", function()
      setup({ [SLOT] = { "spell", 1234 } })
      liveCapture()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      ns.db.preRestore.specID = 251
      local undone, why = ns.Undo()
      assert.is_false(undone)
      assert.equal("other", why)
      assert.same({ "spell", 42 }, bar.slots[SLOT])
    end)

    it("puts the bar back after a restore that blanked and replaced slots", function()
      setup({ [SLOT] = { "spell", 1234 }, [SLOT + 1] = { "spell", 5678 } })
      liveCapture()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      assert.same({ "spell", 42 }, bar.slots[SLOT])
      assert.is_nil(bar.slots[SLOT + 1])  -- cleared as unused

      assert.is_true(ns.Undo())
      assert.same({ "spell", 1234 }, bar.slots[SLOT])
      assert.same({ "spell", 5678 }, bar.slots[SLOT + 1])
    end)

    it("undoing twice redoes the restore", function()
      setup({ [SLOT] = { "spell", 1234 } })
      liveCapture()
      restore({ { id = SLOT, type = "spell", index = 42 } })
      ns.Undo()
      ns.Undo()
      assert.same({ "spell", 42 }, bar.slots[SLOT])
    end)
  end)

  describe("spellbook pickup fallback", function()
    -- PickupSpell fails (a form-specific ability); the shared spellbook walk finds the item by id
    -- and picks it up by index. The walker is spellbook.lua's, loaded by bars.loadRestore.
    local function setupBook(items)
      bar = bars.actionbars()
      bar.env.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Flyout = 3 } }
      bar.env.C_Spell.PickupSpell = function() end
      bar.env.C_Spell.GetOverrideSpell = function(id) return id end
      bar.env.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #items } end,
        GetSpellBookItemType = function(si) return "spell", nil, items[si] end,
        PickupSpellBookItem = function(si) bar.cursor = { "spell", items[si] } end,
      }
      ns = bars.loadRestore(bar.env)
    end

    it("picks the spell up by spellbook index when PickupSpell fails", function()
      setupBook({ 100, 200, 300 })
      restore({ { id = SLOT, type = "spell", index = 200 } })
      assert.same({ "spell", 200 }, bar.slots[SLOT])
    end)

    it("leaves the slot empty when the spell is not in the spellbook", function()
      setupBook({ 100, 300 })
      restore({ { id = SLOT, type = "spell", index = 200 } })
      assert.is_nil(bar.slots[SLOT])
    end)

    it("stops at the first match instead of picking up every copy", function()
      setupBook({ 200, 200 })
      local pickups = 0
      local pickup = bar.env.C_SpellBook.PickupSpellBookItem
      bar.env.C_SpellBook.PickupSpellBookItem = function(...) pickups = pickups + 1; return pickup(...) end
      ns = bars.loadRestore(bar.env)
      restore({ { id = SLOT, type = "spell", index = 200 } })
      assert.are.equal(1, pickups)
    end)
  end)

  describe("spellbook override and flyout maps", function()
    -- One book: spell 100 (overridden to 150 while shapeshifted), a flyout (id 7) whose slot spell 200
    -- is overridden to 250, and the flyout's own book entry at index 3.
    local function setupBook(pickupable)
      bar = bars.actionbars()
      bar.env.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Flyout = 3 } }
      bar.env.C_Spell.PickupSpell = function(id) if pickupable[id] then bar.cursor = { "spell", id } end end
      bar.env.C_Spell.GetOverrideSpell = function(id) return id == 100 and 150 or id end
      bar.env.GetFlyoutInfo = function() return "Drawer", "", 1, true end
      bar.env.GetFlyoutSlotInfo = function() return 200, 250 end
      bar.env.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 3 } end,
        GetSpellBookItemType = function(si)
          if si == 1 then return "spell", nil, 100 end
          if si == 2 then return "spell", nil, 300 end
          return 3, 7, nil
        end,
        PickupSpellBookItem = function(si) bar.cursor = { si == 3 and "flyout" or "spell", si == 3 and 7 or si } end,
      }
      ns = bars.loadRestore(bar.env)
    end

    it("maps a captured override id back to the base spell", function()
      setupBook({ [100] = true })
      restore({ { id = SLOT, type = "spell", index = 150 } })
      assert.same({ "spell", 100 }, bar.slots[SLOT])
    end)

    it("maps a flyout slot's override id back to its base spell", function()
      setupBook({ [200] = true })
      restore({ { id = SLOT, type = "spell", index = 250 } })
      assert.same({ "spell", 200 }, bar.slots[SLOT])
    end)

    it("restores a flyout slot by picking its spellbook entry up", function()
      setupBook({})
      restore({ { id = SLOT, type = "flyout", index = 7 } })
      assert.same({ "flyout", 7 }, bar.slots[SLOT])
    end)
  end)
end)
