---@type ShadowsOfUI_Ilvl
local ns = select(2, ...)

local GetItemUpgradeInfo  = C_Item.GetItemUpgradeInfo
local IsItemDataCachedByID = C_Item.IsItemDataCachedByID
local GetItemInfoInstant  = C_Item.GetItemInfoInstant
local GetItemQualityColor = C_Item.GetItemQualityColor

local NUMBER_FONT = [[Fonts\ARIALN.TTF]]
local TRACK_HEX   = "ffffd100"     -- gold (inset combined label)
local TRACK_RGB   = { 1, 0.82, 0 } -- gold (overlay track text)

-- Inset (character / inspect) label position per slot-button name. Left-column
-- slots get their label to the RIGHT of the icon, right-column slots to the
-- LEFT — i.e. always toward the centre of the panel, where it's easy to scan.
-- { point, relativePoint, x, y, justifyH }
-- Built by a pure function so a spec can drive both flavors; render.lua assigns the
-- live table for the detected flavor just below.
---@param isForever boolean? WoW: Forever client
---@return table<string, table> positions
function ns.BuildInsetPositions(isForever)
    local positions = {}
    local ONRIGHT = { "LEFT", "RIGHT", 6, 0, "LEFT" }
    local ONLEFT  = { "RIGHT", "LEFT", -6, 0, "RIGHT" }
    -- Forever's bottom row is MainHand -> SecondaryHand -> Ranged, 6 px apart (5 px on
    -- inspect), so a beside-the-icon label would sit on the neighbouring icon: the
    -- off hand's on the Ranged icon. Label that row above its icons instead.
    local ABOVE   = { "BOTTOM", "TOP", 0, 3, "CENTER" }
    for _, slot in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }) do
        positions["Character" .. slot .. "Slot"] = ONRIGHT
        positions["Inspect" .. slot .. "Slot"]   = ONRIGHT
    end
    for _, slot in ipairs({ "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }) do
        positions["Character" .. slot .. "Slot"] = ONLEFT
        positions["Inspect" .. slot .. "Slot"]   = ONLEFT
    end
    -- Weapons sit at the bottom centre; label them like the columns (main hand to
    -- its left, off hand to its right) but vertically centred so they drop below
    -- the wrist / trinket-2 labels at the column bottoms instead of overlapping.
    -- The Ranged buttons exist only on Forever (no ammo: it is not weapon/armor).
    for _, prefix in ipairs({ "Character", "Inspect" }) do
        positions[prefix .. "MainHandSlot"]      = isForever and ABOVE or ONLEFT
        positions[prefix .. "SecondaryHandSlot"] = isForever and ABOVE or ONRIGHT
        positions[prefix .. "RangedSlot"]        = isForever and ABOVE or ONRIGHT
    end
    return positions
end

local InsetPositions = ns.BuildInsetPositions(ns.flavor and ns.flavor.isForever)
ns.InsetPositions = InsetPositions

local trackMemo, trackMemoSize = {}, 0
local TRACK_MEMO_MAX = 1024

-- Compact upgrade-track code (e.g. "C2" = Champion 2, "H6" = Hero 6) from a full
-- item hyperlink, or nil for non-upgradeable gear. GetItemUpgradeInfo accepts
-- only a hyperlink — passing an ItemLocation errors.
---@param link string? full item hyperlink
---@return string? track
function ns.TrackFromLink(link)
    if not link then return end
    -- Bag redraws ask for every slot's track again and again (#1084); a link fixes its upgrade info,
    -- so remember the answer (false = "not upgradeable", worth keeping too). Bounded so a long
    -- session of looted gear can't grow it without limit.
    local hit = trackMemo[link]
    if hit ~= nil then return hit or nil end
    local up = GetItemUpgradeInfo(link)
    local track
    if up and up.trackString and up.currentLevel and up.currentLevel > 0 then
        track = (up.trackString:match("^[%z\1-\127\194-\244][\128-\191]*") or "") .. up.currentLevel
    end
    -- A "no track" answer is only trustworthy once the item's data is loaded; a link seen before that
    -- (Baganator hands us links ahead of any ContinueOnItemLoad) would otherwise stay "not upgradeable".
    if not track then
        local id = tonumber(link:match("item:(%d+)"))
        if not (id and IsItemDataCachedByID and IsItemDataCachedByID(id)) then return end
    end
    if trackMemoSize >= TRACK_MEMO_MAX then trackMemo, trackMemoSize = {}, 0 end
    trackMemo[link] = track or false
    trackMemoSize = trackMemoSize + 1
    return track
end

-- Gear we tag: a weapon or armor piece at or above the minimum-quality setting.
---@param itemInfo number|string itemID or item link
function ns.WantGear(itemInfo, quality)
    if (quality or 0) < ((ns.db and ns.db.minQuality or 3) - 1) then return false end
    local classID = select(6, GetItemInfoInstant(itemInfo))
    return classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor
end

-- ilvl + compact upgrade-track code for an equippable item, or nil when the item
-- isn't gear we want to tag.
---@param item table loaded Item
---@return integer? ilvl, integer? quality, string? track
function ns.ItemDetails(item)
    if not item or item:IsItemEmpty() then return end
    local quality = item:GetItemQuality() or 0
    if not ns.WantGear(item:GetItemID(), quality) then return end
    -- A freshly-seen bag item's GetItemLink can be sparse, so for items with a
    -- live location pull the authoritative container/inventory link; else use the
    -- item link (loot/guild bank).
    local link
    local loc = item:GetItemLocation()
    if loc and loc:IsValid() then
        if loc:IsBagAndSlot() then
            link = C_Container.GetContainerItemLink(loc:GetBagAndSlot())
        elseif loc:IsEquipmentSlot() then
            link = GetInventoryItemLink("player", loc:GetEquipmentSlot())
        end
    end
    return item:GetCurrentItemLevel() or 0, quality, ns.TrackFromLink(link or item:GetItemLink())
end

local function makeFS(parent, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(NUMBER_FONT, size, "OUTLINE")
    fs:Hide()
    return fs
end

-- One overlay Frame per button (a frame level above it), shared by both display
-- modes. The FontStrings are created on demand so a button can switch between
-- inset and overlay at runtime when the setting changes.
local function frameFor(button)
    if not button.soiOverlay then
        local o = CreateFrame("Frame", nil, button)
        o:SetAllPoints()
        o:SetFrameLevel(button:GetFrameLevel() + 1)
        button.soiOverlay = o
    end
    return button.soiOverlay
end

local function ensureOverlay(button, big)
    if button.soiIlvl then return end
    local o = frameFor(button)
    button.soiIlvl = makeFS(o, big and 15 or 13)
    button.soiIlvl:SetPoint("TOPRIGHT", -2, -2)
    button.soiTrack = makeFS(o, big and 13 or 11)
    button.soiTrack:SetPoint("BOTTOMLEFT", 2, 2)
end

-- Inset is only ever the paperdoll, so its label is the larger size.
local function ensureInset(button)
    if button.soiInset then return end
    local pos = InsetPositions[button:GetName() or ""] or { "LEFT", "RIGHT", 6, 0, "LEFT" }
    button.soiInset = makeFS(frameFor(button), 14)
    button.soiInset:SetPoint(pos[1], button, pos[2], pos[3], pos[4])
    button.soiInset:SetJustifyH(pos[5])
end

-- Average equipped item level, shown at the top centre of a paperdoll model.
-- Created lazily on the host frame; hidden when no item level is available.
---@param parent table frame to host the label (a paperdoll model)
---@param ilvl integer? equipped average item level, or nil/0 to hide
function ns.SetAvgIlvl(parent, ilvl)
    if not parent.soiAvg then
        parent.soiAvg = makeFS(parent, 18)
        parent.soiAvg:SetPoint("TOP", parent, "TOP", 0, -6)
    end
    if ilvl and ilvl > 0 then
        parent.soiAvg:SetFormattedText("%d ilvl", ilvl)
        parent.soiAvg:Show()
    else
        parent.soiAvg:Hide()
    end
end

function ns.CleanButton(button)
    -- Invalidate any in-flight ContinueOnItemLoad paint (see UpdateButton) so a stale
    -- callback can't repaint a button that was just cleared (e.g. slot emptied, mode off).
    button.soiToken = (button.soiToken or 0) + 1
    if button.soiIlvl  then button.soiIlvl:Hide() end
    if button.soiTrack then button.soiTrack:Hide() end
    if button.soiInset then button.soiInset:Hide() end
end

local function applyOverlay(button, ilvl, quality, track)
    local r, g, b = GetItemQualityColor(quality)
    button.soiIlvl:SetText(ilvl)
    button.soiIlvl:SetTextColor(r, g, b)
    button.soiIlvl:Show()
    if track then
        button.soiTrack:SetText(track)
        button.soiTrack:SetTextColor(TRACK_RGB[1], TRACK_RGB[2], TRACK_RGB[3])
        button.soiTrack:Show()
    else
        button.soiTrack:Hide()
    end
end

local function applyInset(button, ilvl, quality, track)
    local r, g, b = GetItemQualityColor(quality)
    local text = "|c" .. CreateColor(r, g, b):GenerateHexColor() .. ilvl .. "|r"
    if track then
        text = text .. "  |c" .. TRACK_HEX .. track .. "|r"
    end
    button.soiInset:SetText(text)
    button.soiInset:Show()
end

-- Tag a button with its item's ilvl/track once the item data has loaded. Callers
-- ns.CleanButton(button) first, so switching mode (or toggling a place off)
-- clears the other label set.
---@param button table item button (frame)
---@param item table? Item, or nil to leave the button clean
---@param inset boolean? inset beside the icon instead of overlaid on it
---@param big boolean? larger font (paperdoll panels)
function ns.UpdateButton(button, item, inset, big)
    -- A slot button can have several item loads in flight during rapid bag churn
    -- (vendoring/looting): a later refresh that resolves synchronously (cached item)
    -- can be clobbered by an earlier callback for the old item firing late. Stamp the
    -- button and let only the newest callback paint. Bump before the early-return so an
    -- emptying slot also invalidates a prior in-flight paint.
    local token = (button.soiToken or 0) + 1
    button.soiToken = token
    if not item or item:IsItemEmpty() then return end
    item:ContinueOnItemLoad(function()
        if button.soiToken ~= token then return end
        local ilvl, quality, track = ns.ItemDetails(item)
        if not ilvl then return ns.CleanButton(button) end
        if inset then
            ensureInset(button)
            applyInset(button, ilvl, quality, track)
        else
            ensureOverlay(button, big)
            applyOverlay(button, ilvl, quality, track)
        end
    end)
end
