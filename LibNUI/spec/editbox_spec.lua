local libn = require("LibNAddOn.spec.libn")

-- EditBox max-letters support (LibNUI/EditBox.lua): the `maxLetters` construction field and the
-- `MaxLetters` getter/setter. Real EditBox code on a fake Frame whose widget records what the class
-- asks of it; this proves the calls made, not the client's truncation behaviour.
describe("EditBox max letters", function()
  local ui

  before_each(function()
    local ns = libn.load()
    ui = {}
    ui.Frame = ns.lua.Class(nil, function(frame)
      local w = { max = 0 }
      function w:SetMultiLine() end
      function w:SetAutoFocus() end
      function w:SetFontObject() end
      function w:SetMaxLetters(n) self.max = n; self.sets = (self.sets or 0) + 1 end
      function w:GetMaxLetters() return self.max end
      function w:GetText() return "" end
      frame._widget = w
    end)
    ns.ui = ui
    assert(loadfile("LibNUI/EditBox.lua"))("LibNUI", ns)
  end)

  it("applies maxLetters at construction", function()
    local box = ui.EditBox:new{ maxLetters = 24 }
    assert.are.equal(24, box._widget.max)
  end)

  it("leaves the client default (no cap) when maxLetters is not given", function()
    local box = ui.EditBox:new{}
    assert.are.equal(0, box._widget.max)
    assert.is_nil(box._widget.sets) -- never touched: existing consumers behave exactly as before
  end)

  it("maxLetters = 0 is passed through as an explicit no-cap", function()
    local box = ui.EditBox:new{ maxLetters = 0 }
    assert.are.equal(1, box._widget.sets)
    assert.are.equal(0, box._widget.max)
  end)

  it("applies the cap before the initial text", function()
    local order = {}
    local ns2 = libn.load()
    local F = ns2.lua.Class(nil, function(frame)
      frame._widget = {
        SetAutoFocus = function() end,
        SetMaxLetters = function() order[#order + 1] = "cap" end,
        SetText = function() order[#order + 1] = "text" end,
        GetText = function() return "" end,
      }
    end)
    ns2.ui = { Frame = F }
    assert(loadfile("LibNUI/EditBox.lua"))("LibNUI", ns2)
    ns2.ui.EditBox:new{ maxLetters = 3, text = "abcdef" }
    assert.same({ "cap", "text" }, order)
  end)

  it("MaxLetters(n) sets the cap and returns the box for chaining", function()
    local box = ui.EditBox:new{}
    assert.are.equal(box, box:MaxLetters(10))
    assert.are.equal(10, box._widget.max)
  end)

  it("MaxLetters() reads the current cap", function()
    local box = ui.EditBox:new{ maxLetters = 7 }
    assert.are.equal(7, box:MaxLetters())
  end)

  it("MaxLetters(0) lifts the cap", function()
    local box = ui.EditBox:new{ maxLetters = 7 }
    box:MaxLetters(0)
    assert.are.equal(0, box:MaxLetters())
  end)
end)
