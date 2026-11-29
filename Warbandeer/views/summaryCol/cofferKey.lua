---@type Warbandeer
local ns = select(2, ...)
if not ns:Supports("delves") then return end -- Restored Coffer Keys are a delve currency: no delves, no column
---@type LibNUI
local ui = ns.ui

-- restored coffer keys (+ shards as fractional, 100 shards = 1 key)
table.insert(
  ns.SummaryColumns,
  ns.SummaryColumn:new{
    key = "cofferKey", label = "Coffer Keys",
    iconPath = "Interface\\AddOns\\Warbandeer\\icons\\key.tga",
    iconColor = ns.theme.colors.muted,
    width = 40,
    justifyH = ui.justify.Center,
    tooltip = {
      "Restored Coffer Keys",
      "Keys + shards/100 as a fractional total. Red when shards are capped.",
    },
    getData = function(t)
      if not t.currency then return "" end
      local keys = t.currency.RestoredCofferKey or 0
      local shards = t.currency.CofferKeyShard
      local shardQty = shards and shards.quantity or 0
      -- known 0 at max level reads as a muted em-dash; below-max stays empty. A weekly-capped
      -- character holding 0 (spent the shards, 600/600 earned) still renders, in capped red.
      if keys == 0 and shardQty == 0 and not (shards and shards.capped) then
        return t.basic.level >= ns.wow.maxLevel and ns.ZeroDash or ""
      end
      local tipColor   = shards and shards.capped and ns.CappedColor or ns.UncappedColor
      local heldLine   = keys .. " keys, " .. shardQty .. " shards"
      local earnedLine = "Earned this week: " .. (shards and shards.earned or 0)
        .. "/" .. (shards and shards.weeklyMax or 600)
      local total = keys + shardQty / 100
      return {
        text = total == 0 and "0" or ("%.2f"):format(total),
        justifyH = ui.justify.Right,
        fontInfo = ns.theme.fonts.number,
        color = tipColor,
        onEnter = function(self)
          ns.AnchorTip(self)
          ui.tip:ClearLines()
          ui.tip:AddLine(heldLine, tipColor[1], tipColor[2], tipColor[3])
          ui.tip:AddLine(earnedLine, tipColor[1], tipColor[2], tipColor[3])
          ui.tip:Show()
        end,
        onLeave = function() ui.tip:Hide() end,
      }
    end,
  }
)
