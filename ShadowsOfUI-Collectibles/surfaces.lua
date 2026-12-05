---@type ShadowsOfUI_Collectibles
local ns = select(2, ...)

local function db(key) return ns.db and ns.db[key] end

-- The tint for an item link, or nil for "leave it alone": the known-item colour
-- (with optional desaturation) if owned/learned, else the green collectible tint
-- when enabled and the item is still collectible.
---@return number? r, number? g, number? b, boolean? desaturate
local function tintFor(link)
  if not link then return nil end
  if ns.IsKnown(link) then
    local r, g, b = ns.KnownColor()
    return r, g, b, db("monochrome")
  elseif db("markUncollected") and ns.IsCollectible(link) then
    local c = ns.UncollectedColor
    return c[1], c[2], c[3], false
  end
end

-- Merchant ───────────────────────────────────────────────────────────────────

local function updateMerchant()
  local on = db("merchant")
  for i = 1, MERCHANT_ITEMS_PER_PAGE do
    local itemButton = _G["MerchantItem" .. i .. "ItemButton"]
    local merchantButton = _G["MerchantItem" .. i]
    if itemButton and merchantButton then
      local index = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + i
      local link = on and GetMerchantItemLink(index)
      local r, g, b, desat
      if link then r, g, b, desat = tintFor(link) end
      -- Only paint when we have a tint. This hook runs AFTER
      -- MerchantFrame_UpdateMerchantInfo, which repaints every button from
      -- scratch, so leaving untinted buttons alone preserves Blizzard's own cues
      -- (red = unusable, grey = can't afford, heirloom desaturation) instead of
      -- stomping them all to white.
      if r then
        SetItemButtonNameFrameVertexColor(merchantButton, r, g, b)
        SetItemButtonSlotVertexColor(merchantButton, r, g, b)
        SetItemButtonTextureVertexColor(itemButton, 0.9 * r, 0.9 * g, 0.9 * b)
        SetItemButtonNormalTextureVertexColor(itemButton, 0.9 * r, 0.9 * g, 0.9 * b)
        SetItemButtonDesaturated(itemButton, desat)
      end
    end
  end
end

hooksecurefunc("MerchantFrame_UpdateMerchantInfo", updateMerchant)

-- The Buyback tab repaints the SAME MerchantItem<i>ItemButton frames via a different function, so
-- our Buy-tab paint can ride a recycled button onto an unrelated bought-back item (#737).
--
-- Only the desaturation leaks. Blizzard's `MerchantFrame_UpdateBuybackInfo` already resets all four
-- vertex colours on every button, in each of its branches (red = unusable, white = usable, grey =
-- empty row) — but it never calls SetItemButtonDesaturated; its only such call is on the Buy path,
-- for known heirlooms. So a bought-back item lands in a slot a desaturated collectible occupied and
-- renders greyed out.
--
-- Resetting the four colours here as well would be actively WRONG: it would overwrite exactly the
-- cues Blizzard just set, the same hazard `updateMerchant`'s comment above calls out. Clearing only
-- the property Blizzard leaves alone is safe precisely because there is nothing of its own to stomp.
--
-- NOT the shape of ShadowsOfUI-HousingVendor's #592 fix, despite the identical root cause (button
-- reuse across tabs): that addon owns the overlay frames it creates, so a blanket CleanOverlay is
-- correct there. This one owns no frames — it mutates Blizzard's own button properties.
local function clearMerchantDesaturation()
  for i = 1, MERCHANT_ITEMS_PER_PAGE do
    local itemButton = _G["MerchantItem" .. i .. "ItemButton"]
    if itemButton then SetItemButtonDesaturated(itemButton, false) end
  end
end
hooksecurefunc("MerchantFrame_UpdateBuybackInfo", clearMerchantDesaturation)

ns.AddRefresher(function()
  -- Tab-gated: an external refresh (learning a collectible, a settings toggle) while the Buyback
  -- tab is open would otherwise repaint Buy-tab tints straight onto buyback rows — the larger of
  -- the two leaks, and unlike the desaturation one it drags all five properties across.
  if MerchantFrame and MerchantFrame:IsShown() and MerchantFrame.selectedTab == 1 then updateMerchant() end
end)

-- Auction House browse list ────────────────────────────────────────────────────

-- The row glow is our OWN texture on the row, never Blizzard's `SelectedHighlight`. This hook runs
-- after Blizzard's alternate-row/selection callback (Blizzard_AuctionHouseItemList.lua:188-191), which
-- owns that highlight: hiding it for untinted rows erased the real selection, and forcing it on for
-- tinted ones left a stale glow. An overlay we create and fully control can be shown/hidden without
-- ever reading or restoring Blizzard's state (rows are recycled, so any saved copy would go stale).
local function setRowGlow(button, r, g, b)
  local glow = button._suiTint
  if r then
    if not glow then
      glow = button:CreateTexture(nil, "BORDER")
      glow:SetAllPoints(button)
      glow:SetTexture("Interface\\Buttons\\WHITE8X8")
      glow:SetBlendMode("ADD")
      button._suiTint = glow
    end
    glow:SetVertexColor(r, g, b)
    glow:SetAlpha(0.2)
    glow:Show()
  elseif glow then
    glow:Hide()
  end
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
  local scrollBox = AuctionHouseFrame.BrowseResultsFrame.ItemList.ScrollBox

  local function updateAH()
    local on = db("auctionHouse")
    for _, button in ipairs({ scrollBox.ScrollTarget:GetChildren() }) do
      local key = button.rowData and button.rowData.itemKey
      local cell = button.cells and button.cells[2]
      if key and key.itemID and cell and cell.Icon then
        local link
        if on then
          link = key.itemID == 82800
            and ("|Hbattlepet:%d::::::|h[Dummy]|h"):format(key.battlePetSpeciesID)
            or ("item:%d"):format(key.itemID)
        end
        local r, g, b, desat
        if link then r, g, b, desat = tintFor(link) end
        setRowGlow(button, r, g, b)
        if not r then r, g, b, desat = 1, 1, 1, false end
        cell.Icon:SetVertexColor(r, g, b)
        if cell.IconBorder then cell.IconBorder:SetVertexColor(r, g, b) end
        cell.Icon:SetDesaturated(desat)
      end
    end
  end

  hooksecurefunc(scrollBox, "Update", updateAH)
  ns.AddRefresher(function() if AuctionHouseFrame:IsShown() then updateAH() end end)
end)

-- Guild bank: not supported yet. The 12.0 guild bank rework left GuildBankFrame's
-- Columns/Buttons as a hidden data-only structure (their icons report IsShown but
-- IsVisible=false), so tinting them paints nothing. Revisit once the new visible
-- guild-bank frame is identified.

-- Decor owned-state isn't available from the API immediately after login; kicking
-- off a catalog search primes it (fires HOUSING_STORAGE_UPDATED once ready).
-- Forever documents C_HousingCatalog but has no housing, so the feature table decides.
function ns:onLogin()
  if ns:Supports("housing") and C_HousingCatalog and C_HousingCatalog.CreateCatalogSearcher then
    C_HousingCatalog.CreateCatalogSearcher()
  end
end
