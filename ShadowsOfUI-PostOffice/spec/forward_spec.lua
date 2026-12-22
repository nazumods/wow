-- Drives the REAL forward.lua through its registered callbacks against a fake bag + mail API: the
-- take -> (split ->) attach shuttle, the dead-button timeout (#1037), and the abort paths. Events
-- are fired by hand (fire("BAG_UPDATE_DELAYED")) so each step of the shuttle is explicit. Frames are
-- inert stubs. Path is relative to the AddOns root, where busted runs.
local GLOBALS = {
  "CreateFrame", "ATTACHMENTS_MAX_SEND", "C_Container", "InboxFrame", "OpenMailFrame", "OpenMailReplyButton",
  "OpenMailSubject", "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailBodyEditBox", "MailFrameTab_OnClick",
  "GetInboxItem", "GetInboxText", "GetInboxHeaderInfo", "TakeInboxItem", "ClickSendMailItemButton", "ClearCursor",
  "CursorHasItem",
}

describe("ShadowsOfUI-PostOffice Forward", function()
  local saved, ns, st, button, onHide, onUpdate, showFn

  local function fakeFrame()
    local f = { scripts = {}, text = "" }
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:SetText(t) self.text = t end
    function f:GetText() return self.text end
    function f:SetFocus() end
    function f:Enable() self.disabled = false end
    function f:Disable() self.disabled = true end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    f.SetSize, f.SetPoint = function() end, function() end
    return f
  end

  -- Fire every handler currently registered for `event` (a snapshot, as the handlers unregister themselves).
  local function fire(event)
    local list = {}
    for fn in pairs(st.handlers[event] or {}) do list[#list + 1] = fn end
    for _, fn in ipairs(list) do fn() end
  end

  local function handlerCount()
    local n = 0
    for _, set in pairs(st.handlers) do for _ in pairs(set) do n = n + 1 end end
    return n
  end

  -- One bag (0) of 4 slots; `bag[s]` = { itemID, stackCount } or nil.
  local function fakeBags()
    local bag = {}
    _G.C_Container = {
      GetContainerNumSlots = function(b) return b == 0 and 4 or 0 end,
      GetContainerNumFreeSlots = function(b)
        if b ~= 0 then return 0 end
        local n = 0
        for s = 1, 4 do if not bag[s] then n = n + 1 end end
        return n
      end,
      GetContainerItemInfo = function(b, s)
        local e = b == 0 and bag[s]
        return e and { itemID = e[1], stackCount = e[2] } or nil
      end,
      PickupContainerItem = function(b, s) st.picked[#st.picked + 1] = b .. ":" .. s end,
      SplitContainerItem = function(b, s, n) st.splits[#st.splits + 1] = b .. ":" .. s .. ":" .. n end,
    }
    return bag
  end

  before_each(function()
    saved = {}
    for _, k in ipairs(GLOBALS) do saved[k] = _G[k] end
    st = { handlers = {}, timers = {}, picked = {}, splits = {}, taken = {}, attached = {}, cleared = 0, tab = nil,
           letter = { { 111, 1 } }, sendSlot = 1, cursor = false }
    _G.ATTACHMENTS_MAX_SEND = 12
    _G.CreateFrame = function() button = fakeFrame(); return button end
    _G.OpenMailFrame, _G.OpenMailReplyButton = fakeFrame(), fakeFrame()
    _G.OpenMailSubject = fakeFrame(); _G.OpenMailSubject:SetText("Hello")
    _G.SendMailNameEditBox, _G.SendMailSubjectEditBox, _G.SendMailBodyEditBox = fakeFrame(), fakeFrame(), fakeFrame()
    _G.InboxFrame = { openMailID = 3 }
    _G.MailFrameTab_OnClick = function(_, tab) st.tab = tab end
    _G.GetInboxText = function() return "body text" end
    _G.GetInboxHeaderInfo = function() return nil, nil, nil, nil, 0, 0, nil, #st.letter end
    -- attachment i is the i-th remaining entry of st.letter = { itemID, count }
    _G.GetInboxItem = function(_, i)
      local e = st.letter[i]
      if e then return nil, e[1], nil, e[2] end
    end
    _G.TakeInboxItem = function(_, i) st.taken[#st.taken + 1] = table.remove(st.letter, i) end
    _G.ClickSendMailItemButton = function(slot) st.attached[#st.attached + 1] = slot end
    _G.ClearCursor = function() st.cleared = st.cleared + 1 end
    _G.CursorHasItem = function() return st.cursor end
    fakeBags()

    ns = {
      db = { forward = true },
      LAST_BAG = 0,
      FirstFreeSendSlot = function() return st.sendSlot end,
      registerEvent = function(_, ev, fn) st.handlers[ev] = st.handlers[ev] or {}; st.handlers[ev][fn] = true end,
      unregisterEvent = function(_, ev, fn) if st.handlers[ev] then st.handlers[ev][fn] = nil end end,
      after = function(_, ms, fn) st.timers[#st.timers + 1] = { ms = ms, fn = fn } end,
      OnMailShow = function(fn) showFn = fn end,
      OnMailHide = function(fn) onHide = fn end,
      OnOpenMailUpdate = function(fn) onUpdate = fn end,
    }
    assert(loadfile("ShadowsOfUI-PostOffice/forward.lua"))("ShadowsOfUI-PostOffice", ns)
    showFn() -- builds the Forward button
  end)

  after_each(function()
    for _, k in ipairs(GLOBALS) do _G[k] = saved[k] end
  end)

  local function click() button.scripts.OnClick() end

  it("copies the subject (prefixed FW:) and body onto the Send Mail tab", function()
    st.letter = {}
    click()
    assert.are.equal(2, st.tab)
    assert.are.equal("FW: Hello", SendMailSubjectEditBox:GetText())
    assert.are.equal("body text", SendMailBodyEditBox:GetText())
  end)

  it("does not double-prefix a subject that is already FW:", function()
    st.letter = {}
    OpenMailSubject:SetText("FW: Hello")
    click()
    assert.are.equal("FW: Hello", SendMailSubjectEditBox:GetText())
  end)

  it("does nothing when the Forward setting is off", function()
    ns.db.forward = false
    click()
    assert.are.equal(0, #st.taken)
    assert.is_nil(st.tab)
  end)

  it("shuttles a whole-stack attachment: take, pick up, attach", function()
    st.letter = { { 111, 5 } }
    click()
    assert.same({ { 111, 5 } }, st.taken)
    local bag = fakeBags(); bag[2] = { 111, 5 } -- the taken stack lands alone in a slot
    fire("BAG_UPDATE_DELAYED")
    assert.same({ "0:2" }, st.picked)
    assert.same({ 1 }, st.attached)
    assert.are.equal(0, #st.splits)
    assert.are.equal(0, handlerCount()) -- letter is empty: shuttle finished, nothing left registered
  end)

  it("isolates the amount via an empty slot when the take merged into a bigger stack", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 20 } -- merged: 20 in one slot, 3 slots free
    click()
    fire("BAG_UPDATE_DELAYED")
    assert.same({ "0:1:5" }, st.splits) -- split exactly our amount
    assert.are.equal(0, #st.attached)    -- not attached until the split lands and is parked
    st.cursor = true
    fire("CURSOR_CHANGED")
    assert.same({ "0:2" }, st.picked)    -- parked in the first empty slot
    bag[2] = { 111, 5 }                  -- the deposit committed
    fire("BAG_UPDATE_DELAYED")
    assert.same({ "0:2", "0:2" }, st.picked)
    assert.same({ 1 }, st.attached)
    assert.are.equal(0, handlerCount())
  end)

  it("locates the stack that actually holds the taken amount, skipping smaller stacks of the same item", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 3 }; bag[2] = { 111, 20 } -- slot 1 can't be ours: 3 < 5
    click()
    fire("BAG_UPDATE_DELAYED")
    assert.same({ "0:2:5" }, st.splits)
  end)

  it("ignores a cursor change that did not put the split on the cursor", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 20 }
    click()
    fire("BAG_UPDATE_DELAYED")             -- split issued, waiting on CURSOR_CHANGED
    st.cursor = false
    fire("CURSOR_CHANGED")                 -- an unrelated change: nothing on the cursor yet
    assert.are.equal(0, #st.picked)
    st.cursor = true
    fire("CURSOR_CHANGED")                 -- now the split has landed
    assert.same({ "0:2" }, st.picked)
  end)

  it("waits for the parked stack to commit before picking it up and attaching", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 20 }
    click()
    fire("BAG_UPDATE_DELAYED")
    st.cursor = true
    fire("CURSOR_CHANGED")                 -- parked at 0:2, deposit not yet committed
    fire("BAG_UPDATE_DELAYED")             -- unrelated bag update: slot 2 still empty
    assert.same({ "0:2" }, st.picked)      -- no second pickup
    assert.are.equal(0, #st.attached)
    bag[2] = { 111, 5 }                    -- deposit commits
    fire("BAG_UPDATE_DELAYED")
    assert.same({ 1 }, st.attached)
  end)

  it("keeps going to the next attachment after attaching one", function()
    st.letter = { { 111, 1 }, { 222, 1 } }
    click()
    local bag = fakeBags(); bag[1] = { 111, 1 }
    fire("BAG_UPDATE_DELAYED")
    assert.same({ 1 }, st.attached)
    assert.same({ { 111, 1 }, { 222, 1 } }, st.taken) -- second take issued by the first deposit
    bag[2] = { 222, 1 }
    fire("BAG_UPDATE_DELAYED")
    assert.same({ 1, 1 }, st.attached)
  end)

  it("gives up cleanly when no bag slot is free to isolate a merged stack", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 20 }; bag[2] = { 1, 1 }; bag[3] = { 2, 1 }; bag[4] = { 3, 1 }
    click()
    fire("BAG_UPDATE_DELAYED")
    assert.are.equal(0, #st.splits)
    assert.are.equal(0, handlerCount())
  end)

  it("bails without attaching when no outgoing slot is free", function()
    st.letter = { { 111, 1 } }
    st.sendSlot = nil
    click()
    local bag = fakeBags(); bag[1] = { 111, 1 }
    fire("BAG_UPDATE_DELAYED")
    assert.are.equal(0, #st.attached)
    assert.are.equal(1, st.cleared) -- the held item goes back to the bags
    assert.are.equal(0, handlerCount())
  end)

  describe("a take the server refuses (#1037)", function()
    it("arms a timeout and, when it fires with the take still pending, frees the button", function()
      st.letter = { { 111, 1 } }
      click()
      assert.are.equal(1, #st.timers)
      assert.are.equal(3000, st.timers[1].ms)
      st.timers[1].fn()                    -- no BAG_UPDATE_DELAYED ever came
      assert.are.equal(0, handlerCount())  -- reset: the bag handler is gone
      st.letter = { { 333, 1 } }
      click()                              -- not dead: a fresh shuttle starts
      assert.are.equal(2, #st.taken)
    end)

    it("ignores a stale timeout once the shuttle has moved on", function()
      st.letter = { { 111, 1 }, { 222, 1 } }
      click()
      local bag = fakeBags(); bag[1] = { 111, 1 }
      fire("BAG_UPDATE_DELAYED")           -- first take done; second take now in flight
      st.timers[1].fn()                    -- the first take's timer fires late
      assert.are.equal(1, handlerCount())  -- second take's handler still registered
    end)
  end)

  it("ignores a second click while a shuttle is running", function()
    st.letter = { { 111, 1 }, { 222, 1 } }
    click()
    click()
    assert.are.equal(1, #st.taken)
  end)

  it("aborts on mailbox close and drops every handler", function()
    st.letter = { { 111, 5 } }
    local bag = fakeBags(); bag[1] = { 111, 20 }
    click()
    fire("BAG_UPDATE_DELAYED")             -- split issued: CURSOR_CHANGED now registered
    assert.is_true(handlerCount() > 0)
    onHide()
    assert.are.equal(0, handlerCount())
    st.letter = { { 444, 1 } }
    click()                                -- a new shuttle can start afterwards
    assert.are.equal(2, #st.taken)
  end)

  describe("button state", function()
    it("disables for a letter with money, or with more attachments than free bag slots", function()
      _G.GetInboxHeaderInfo = function() return nil, nil, nil, nil, 100, 0, nil, 1 end
      onUpdate()
      assert.is_true(button.disabled)
      _G.GetInboxHeaderInfo = function() return nil, nil, nil, nil, 0, 0, nil, 5 end
      onUpdate() -- 4 free slots, 5 attachments
      assert.is_true(button.disabled)
    end)

    it("enables for a plain letter and hides when the setting is off", function()
      onUpdate()
      assert.is_false(button.disabled)
      ns.db.forward = false
      onUpdate()
      assert.is_false(button.shown)
    end)
  end)
end)
