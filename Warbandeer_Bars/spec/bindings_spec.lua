local bars = require("Warbandeer_Bars.spec.bars")

-- ns.Restore's bindings pass (RestoreBindings, #1037): the restored set must MATCH the profile
-- (live keys absent from it are unbound, not unioned), an empty bind list is "no binding data",
-- and the result is saved into the set the profile was captured under. Driven against a fake
-- client whose bindings are a list of { command, key1, key2 } read back through GetBinding.
describe("Warbandeer_Bars RestoreBindings", function()
  local ns, live, saved, currentSet

  ---@param initial table  live bindings, { { command, key1, key2 }, ... }
  local function setup(initial)
    live, saved, currentSet = initial, {}, 1
    local bar = bars.actionbars()
    bar.env.GetNumBindings = function() return #live end
    bar.env.GetBinding = function(i)
      local b = live[i]
      return b[1], "category", b[2], b[3]
    end
    -- SetBinding(key) with no command unbinds the key; with one, binds it (rebinding moves it
    -- off whatever command held it, like the client)
    bar.env.SetBinding = function(key, command)
      for _, b in ipairs(live) do
        if b[2] == key then b[2] = nil end
        if b[3] == key then b[3] = nil end
      end
      if command then
        for _, b in ipairs(live) do
          if b[1] == command then
            if not b[2] then b[2] = key else b[3] = key end
            return
          end
        end
        live[#live + 1] = { command, key }
      end
    end
    bar.env.SaveBindings = function(set) saved[#saved + 1] = set end
    bar.env.GetCurrentBindingSet = function() return currentSet end
    ns = bars.loadRestore(bar.env)
  end

  local function restore(binds, bindingSet)
    ns.Restore({ binds = binds, bindingSet = bindingSet }, { bindings = true }, true)
  end

  local function keysFor(command)
    for _, b in ipairs(live) do
      if b[1] == command then return b[2], b[3] end
    end
  end

  it("leaves the live bindings alone when the profile has none", function()
    setup({ { "ACTIONBUTTON5", "F5" } })
    restore({})
    assert.equal("F5", keysFor("ACTIONBUTTON5"))
    assert.same({}, saved)
  end)

  it("unbinds a live key the profile does not mention", function()
    setup({ { "ACTIONBUTTON5", "F5" }, { "ACTIONBUTTON6", "F6" } })
    restore({ { command = "ACTIONBUTTON6", key1 = "F6" } })
    assert.is_nil(keysFor("ACTIONBUTTON5"))
    assert.equal("F6", keysFor("ACTIONBUTTON6"))
  end)

  it("binds both keys of a profile entry", function()
    setup({})
    restore({ { command = "ACTIONBUTTON1", key1 = "1", key2 = "NUMPAD1" } })
    local k1, k2 = keysFor("ACTIONBUTTON1")
    assert.equal("1", k1)
    assert.equal("NUMPAD1", k2)
  end)

  it("moves a key to the command the profile names", function()
    setup({ { "ACTIONBUTTON5", "F5" } })
    restore({ { command = "ACTIONBUTTON7", key1 = "F5" } })
    assert.is_nil(keysFor("ACTIONBUTTON5"))
    assert.equal("F5", keysFor("ACTIONBUTTON7"))
  end)

  it("unbinds a live key2 when key1 is nil", function()
    setup({ { "ACTIONBUTTON5", nil, "F5" }, { "ACTIONBUTTON6", "F6" } })
    restore({ { command = "ACTIONBUTTON6", key1 = "F6" } })
    local k1, k2 = keysFor("ACTIONBUTTON5")
    assert.is_nil(k1)
    assert.is_nil(k2)
  end)

  it("binds key2 when the profile entry has no key1", function()
    setup({})
    restore({ { command = "ACTIONBUTTON6", key2 = "F6" } })
    local k1, k2 = keysFor("ACTIONBUTTON6")
    assert.equal("F6", k1 or k2)
  end)

  it("saves into the binding set the profile was captured under", function()
    setup({ { "ACTIONBUTTON5", "F5" } })
    currentSet = 1
    restore({ { command = "ACTIONBUTTON5", key1 = "F5" } }, 2)
    assert.same({ 2 }, saved)
  end)

  it("falls back to the active binding set for an older profile", function()
    setup({ { "ACTIONBUTTON5", "F5" } })
    currentSet = 2
    restore({ { command = "ACTIONBUTTON5", key1 = "F5" } })
    assert.same({ 2 }, saved)
  end)
end)
