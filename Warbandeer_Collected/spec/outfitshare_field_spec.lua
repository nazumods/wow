local collected = require("Warbandeer_Collected.spec.collected")

-- #1039 wiring: outfitshare_spec pins the length rule itself (ns.OutfitInputTooLong); this pins that
-- the share row actually USES it. Without these, deleting the `maxLetters` option or the guard in
-- `ImportOutfit` leaves every spec green while the field silently lets a cut-off paste import as a
-- different outfit. The row's file is loaded over stubbed widgets (it only defines methods at load).

local function chameleon()
  local t
  t = setmetatable({}, { __index = function() return function() return t end end })
  return t
end

describe("the outfit share row's length cap (#1039)", function()
  local ns, DressingRoom, fieldOpts, text, printed, parsed, entered

  before_each(function()
    ns = collected.loadOutfitShare(collected.load())
    fieldOpts, text, printed, parsed, entered = nil, "", {}, {}, {}
    local field = { _widget = chameleon() }
    function field:Text(v) if v == nil then return text end text = v end
    DressingRoom = {
      _k = { selBox = function() end, GRIDW = 572, ROWH = 24, ROW4 = 96 },
      _rowButton = function() return {} end,
      _enableRow = function() end,
      _syncShare = function() end,
    }
    ns.DressingRoom = DressingRoom
    ns.ui = {
      Frame = { new = function() return chameleon() end },
      Label = { new = function() return chameleon() end },
      EditBox = { new = function(_, opts) fieldOpts = opts return field end },
    }
    ns.Print = function(msg) printed[#printed + 1] = msg end
    ns.ParseOutfitInput = function(str) parsed[#parsed + 1] = str return nil, "stub refusal" end
    assert(loadfile("Warbandeer_Collected/controls/DressingRoomOutfitShare.lua"))("Warbandeer_Collected", ns)
    DressingRoom._shareField = field
    DressingRoom._shareHint = chameleon()
    DressingRoom._shareRow = chameleon()
    DressingRoom.EnterOutfitMode = function(_, title) entered[#entered + 1] = title end
  end)

  it("caps the paste field one character above the limit", function()
    DressingRoom:_buildShare(chameleon())
    assert.equal(ns.OUTFIT_INPUT_MAX + 1, fieldOpts.maxLetters)
  end)

  it("refuses an over-long field without parsing it (what a truncated paste arrives as)", function()
    text = ("1,"):rep(128) -- 256 characters, the longest the field can hold
    DressingRoom:ImportOutfit()
    assert.equal(0, #parsed)
    assert.equal(0, #entered)
    assert.matches("longer than 255 characters", printed[1])
    assert.equal(("1,"):rep(128), text) -- left in place so the user can see what they pasted
  end)

  it("refuses an over-long command argument too, whitespace padding included", function()
    DressingRoom:ImportOutfit(("x"):rep(250) .. (" "):rep(10))
    assert.equal(0, #parsed)
    assert.matches("longer than 255 characters", printed[1])
  end)

  it("hands a string at the limit to the parser unchanged", function()
    DressingRoom:ImportOutfit(("x"):rep(ns.OUTFIT_INPUT_MAX))
    assert.equal(1, #parsed)
    assert.equal(ns.OUTFIT_INPUT_MAX, #parsed[1])
  end)
end)
