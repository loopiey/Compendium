-- Price alerts: an item and a price, set on the item's AH price panel. When a scan finds the item at or below it,
-- TOF says so in chat (once per item a day) and on the Welcome page for the rest of the day. Checked as each price is
-- recorded (Core/Prices.lua), nothing else runs.
local _, ns = ...

local U, R = ns.Util, ns.Recipes
local AL = {}
ns.Alerts = AL

local function alerts()
  ns.db.priceAlerts = ns.db.priceAlerts or {}
  return ns.db.priceAlerts
end
-- today's finds: { [item] = { price, market, day, at } }, the lowest of the day
local function hits()
  ns.db.priceHits = ns.db.priceHits or {}
  return ns.db.priceHits
end

function AL.Get(id) return ns.db and ns.db.priceAlerts and ns.db.priceAlerts[id] end

-- copper nil or 0: no alert
function AL.Set(id, copper)
  if copper and copper > 0 then alerts()[id] = math.floor(copper) else alerts()[id] = nil end
  hits()[id] = nil
  ns.Fire("ALERTS_CHANGED", id)
end

function AL.Count()
  local n = 0
  for _ in pairs(ns.db and ns.db.priceAlerts or {}) do n = n + 1 end
  return n
end

-- today's finds, cheapest against its alert first: { { id, price, target, market } }
function AL.Today()
  local out, today = {}, ns.Prices.Day()
  for id, h in pairs(ns.db and ns.db.priceHits or {}) do
    local target = AL.Get(id)
    if h.day == today and target then
      out[#out + 1] = { id = id, price = h.price, target = target, market = h.market }
    end
  end
  table.sort(out, function(a, b)
    local x, y = a.price / a.target, b.price / b.target
    if x ~= y then return x < y end
    return a.id < b.id
  end)
  return out
end

local function itemText(id)
  return U.ItemLink(id) or R.ItemName(id) or ("item " .. id)
end

ns.Listen("PRICE_RECORDED", function(id, market, price)
  local target = AL.Get(id)
  if not (target and type(price) == "number" and price <= target) then return end
  local h, today = hits(), ns.Prices.Day()
  local cur = h[id]
  local first = not (cur and cur.day == today)
  if not first and cur.price <= price then return end
  h[id] = { price = price, market = market, day = today, at = time() }
  if first then
    ns.Print(("%s %s on the %s (alert: %s)."):format(itemText(id), R.MoneyText(price),
      ns.Prices.LABEL[market] or "AH", R.MoneyText(target)))
  end
  ns.Fire("ALERTS_CHANGED", id)
end)

-- yesterday's finds are gone the next day
ns.Listen("LOADED", function()
  local today = ns.Prices.Day()
  for id, h in pairs(ns.db.priceHits or {}) do
    if h.day ~= today then ns.db.priceHits[id] = nil end
  end
end)
