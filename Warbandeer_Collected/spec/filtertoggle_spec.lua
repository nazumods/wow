local collected = require("Warbandeer_Collected.spec.collected")

-- ns.filterToggle (GridShared.lua): the shared filter-strip button. The hover tooltip is assigned on
-- the Button instance after construction (:new options never override class methods, #1086), and the
-- hover border must still light, so the handler chains Button.OnEnter/OnLeave.

describe("filterToggle", function()
  local ns, shown, hidden, tipText, glow

  -- Minimal widget classes: every constructor returns a plain instance; Button carries the real
  -- shape that matters here (class OnEnter/OnLeave that light the border).
  local function class(extra)
    local C = {}
    C.new = function(_, opts)
      local o = setmetatable({ _widget = {} }, { __index = C })
      for k, v in pairs(opts or {}) do o[k] = v end
      return o
    end
    for k, v in pairs(extra or {}) do C[k] = v end
    return C
  end

  before_each(function()
    shown, hidden, tipText, glow = 0, 0, nil, 0
    _G.GameTooltip = {
      SetOwner = function() end,
      SetText = function(_, t) tipText = t end,
      Show = function() shown = shown + 1 end,
      Hide = function() hidden = hidden + 1 end,
    }
    local Button = class{
      OnEnter = function() glow = glow + 1 end,
      OnLeave = function() glow = glow - 1 end,
    }
    local Frame = class{ Color = function() end }
    ns = { ui = { Frame = Frame, Texture = Frame, Label = Frame, Button = Button,
      layer = {}, justify = {} } }
    ns = collected.loadGridShared(ns)
  end)

  local strip = { Height = function() return 20 end }
  local theme = { colors = { gold = { 1, 1, 0 }, divider = { 0.3, 0.3, 0.3 } }, fonts = {} }

  -- filterToggle returns border, face; the Button is the face's parent.
  local function build(spec)
    local btn
    local Button = ns.ui.Button
    local orig = Button.new
    Button.new = function(c, o) btn = orig(c, o); return btn end
    ns.filterToggle(strip, theme, spec)
    Button.new = orig
    return btn
  end

  it("shows the tooltip on hover and hides it on leave", function()
    local btn = build{ x = 0, text = "PTR", tip = function() return "hello" end, onClick = function() end }
    btn.OnEnter(btn)
    assert.equals("hello", tipText)
    assert.equals(1, shown)
    btn.OnLeave(btn)
    assert.equals(1, hidden)
  end)

  it("still lights the hover border while the tooltip shows", function()
    local btn = build{ x = 0, text = "PTR", tip = function() return "x" end, onClick = function() end }
    btn.OnEnter(btn)
    assert.equals(1, glow)
    btn.OnLeave(btn)
    assert.equals(0, glow)
  end)

  it("leaves the class handlers alone when there is no tip", function()
    local btn = build{ x = 0, text = "X", onClick = function() end }
    assert.equals(ns.ui.Button.OnEnter, btn.OnEnter)
  end)

  -- The #1086 regression itself: the PTR pill in BuildGridStrip had no `tip`, so it got no handlers.
  describe("BuildGridStrip", function()
    local function stripButtons(grid)
      local btns = {}
      local Button = ns.ui.Button
      local orig = Button.new
      Button.new = function(c, o) local b = orig(c, o); btns[#btns + 1] = b; return b end
      ns.ui.FilterDropdown = class{}
      ns.ui.Frame.Height = function() return 20 end
      ns.ui.Frame.Width = function() end
      ns.BuildGridStrip(grid, {}, nil, "sets")
      Button.new = orig
      return btns
    end

    local function newGrid()
      return { STRIP_H = 20, Theme = function() return theme end,
        ExpansionOptions = function() return {} end, CategoryOptions = function() return {} end }
    end

    it("gives the PTR, wanted, unrated and sort toggles a tooltip", function()
      local btns = stripButtons(newGrid())
      assert.equals(4, #btns)
      for i = 1, 4 do
        assert.is_true(btns[i].OnEnter ~= ns.ui.Button.OnEnter, "toggle " .. i .. " has no tooltip handler")
      end
    end)

    it("words the unrated tooltip for both states", function()
      local grid = newGrid()
      local unr = stripButtons(grid)[3]
      unr.OnEnter(unr)
      assert.equals("Show only sets you haven't rated yet", tipText)
      grid._unratedOnly = true
      unr.OnEnter(unr)
      assert.equals("Unrated only — click to show all sets", tipText)
    end)

    it("words the PTR tooltip for both states", function()
      local grid = newGrid()
      local ptr = stripButtons(grid)[1]
      ptr.OnEnter(ptr)
      assert.equals("Preview the upcoming sets from the PTR", tipText)
      grid._ptr = true
      ptr.OnEnter(ptr)
      assert.equals("PTR preview — click to show the live sets", tipText)
    end)
  end)
end)
