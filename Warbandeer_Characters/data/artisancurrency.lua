---@type Warbandeer_Characters
local ns = select(2, ...)
-- Midnight expansion content: Forever has none, so this broker never registers there (nazumods/wow#987).
-- Gate at registration (CONTRIBUTING, "Writing for several clients"): nothing below registers.
if not ns:Supports("midnight") then return end
local GetServerTime = GetServerTime

---@class ArtisanCurrencyEntry
---@field name string
---@field currencyId integer
---@field quantity integer
---@field maxQuantity integer
---@field lastUpdated integer

---@class Character
---@field artisanCurrency ArtisanCurrencyBroker?

---@class ArtisanCurrencyBroker: Broker
---@field data table<integer, ArtisanCurrencyEntry>?

-- skill line -> currency table: ns.ARTISAN_CURRENCIES (profhelpers.lua).

local function tryCapture(skillLineID, profName, result)
  local currencyId = ns.ARTISAN_CURRENCIES[skillLineID]
  if not currencyId then return end
  local curr = C_CurrencyInfo.GetCurrencyInfo(currencyId)
  -- GetCurrencyInfo returns nil for a currency the character hasn't discovered yet.
  if not curr then return end
  result[skillLineID] = {
    name        = profName,
    currencyId  = currencyId,
    quantity    = curr.quantity    or 0,
    maxQuantity = curr.maxQuantity or 0,
    lastUpdated = GetServerTime(),
  }
end

ns.ArtisanCurrency = ns:RegisterBroker("artisanCurrency")
ns.ArtisanCurrency.fields = {
  data = {
    missing = false,
    -- Called at login and on CURRENCY_DISPLAY_UPDATE. No profession window needed.
    get = function(self, toon, currentValue)
      local result = {}
      if currentValue then for k, v in pairs(currentValue) do result[k] = v end end
      local profs = toon.basic and toon.basic.professions
      if not profs then return result end
      for _, slot in ipairs({"primary", "secondary"}) do
        local p = profs[slot]
        if p and p.skillID then tryCapture(p.skillID, p.name, result) end
      end
      return result
    end,

    event = "CURRENCY_DISPLAY_UPDATE",
    -- Unfiltered (several profession currencies), so it fires on every currency change
    -- all session. Debounce a burst into one profession scan.
    eventDelay = 1000,
  },
}
