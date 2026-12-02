-- Notifications: what is worth a look now (no AH scan today, profession cooldowns ready, price alerts hit, mail
-- running out, reagents running low). Shown on the Notifications tab, counted on the bell (Views/Bell.lua), and at
-- login in chat (Settings). Rebuilt when something they read changes (events), never on a timer, except one wake-up
-- at the moment the next profession cooldown is ready.
local _, ns = ...
local U = ns.Util

local N = {}
ns.Notify = N

-- Each class's spell reagents (checked against the classic item table)
N.REAGENTS = {
  PRIEST = { 17028, 17029, 17056 },                          -- Holy Candle, Sacred Candle, Light Feather
  MAGE = { 17020, 17031, 17032, 17056 },                     -- Arcane Powder, Runes of Teleportation and Portals, Light Feather
  DRUID = { 17021, 17026, 17034, 17035, 17036, 17037, 17038 }, -- Wild Berries, Wild Thornroot, Maple to Ironwood Seed
  PALADIN = { 17033, 21177 },                                -- Symbol of Divinity, Symbol of Kings
  SHAMAN = { 17030, 17057, 17058 },                          -- Ankh, Shiny Fish Scales, Fish Oil
  WARLOCK = { 6265, 5565, 16583 },                           -- Soul Shard, Infernal Stone, Demonic Figurine
  ROGUE = { 5140, 5530 },                                    -- Flash Powder, Blinding Powder
}

function N.Class()
  local _, class = UnitClass("player")
  return U.Readable(class) and class or nil
end

local function itemName(id)
  local name = ns.Recipes.ItemName(id) or (U.GetItemInfo and U.GetItemInfo(id))
  return type(name) == "string" and name or ("Item " .. id)
end
N.ItemName = itemName

-- What this character keeps with it: its class's reagents (always listed, set or not), then the items you added.
-- { { id, keep, below, have, added } }. Set per character in ns.char.reagents[id] = { keep, below, added }.
function N.Reagents()
  local out, listed = {}, {}
  local set = ns.char and ns.char.reagents or {}
  for _, id in ipairs(N.REAGENTS[N.Class() or ""] or {}) do
    local s = set[id]
    listed[id] = true
    out[#out + 1] = { id = id, keep = s and s.keep, below = s and s.below, have = ns.Recipes.BagCount(id) }
  end
  local added = {}
  for id, s in pairs(set) do
    if not listed[id] then
      added[#added + 1] = { id = id, keep = s.keep, below = s.below, have = ns.Recipes.BagCount(id), added = true,
        name = itemName(id) }
    end
  end
  table.sort(added, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  for _, e in ipairs(added) do out[#out + 1] = e end
  return out
end

-- below: tell me when fewer than this are in your bags (nil: stop); keep: how many you like to have (TOF buys up to it
-- at a vendor that sells it)
function N.SetReagent(id, keep, below)
  ns.char.reagents = ns.char.reagents or {}
  if below and below > 0 then
    ns.char.reagents[id] = { keep = (keep and keep > 0) and keep or nil, below = below }
  else
    ns.char.reagents[id] = nil
  end
  N.Changed()
end

-- What TOF tells you about, each on or off (the Notifications tab)
N.KINDS = {
  { key = "stock", label = "Reagents and items running low" },
  { key = "noscan", label = "No AH scan today" },
  { key = "cooldowns", label = "Profession cooldowns ready" },
  { key = "alerts", label = "Price alerts" },
  { key = "mail", label = "Mail about to run out" },
}

function N.On(key)
  if key == "cooldowns" then return ns.Cooldowns.Enabled() end
  return not (ns.db and ns.db.notifyOff and ns.db.notifyOff[key])
end

function N.SetOn(key, on)
  if key == "cooldowns" then
    ns.db.cooldownsOff = (not on) or nil
  else
    ns.db.notifyOff = ns.db.notifyOff or {}
    ns.db.notifyOff[key] = (not on) or nil
  end
  N.Changed()
end

-- At a vendor: buy what you keep "When low" (under "Tell me under"), "Always" (up to "Keep with me"), or "Off"
function N.BuyMode() return (ns.db and ns.db.autoBuy) or "low" end
function N.SetBuyMode(v) ns.db.autoBuy = v end

local function who(rec, name)
  local hex = U.ClassHex(rec and rec.class)
  return hex and U.Color(hex, name) or name
end

-- What is worth a look now, most pressing first: { icon, text, open = { kind, id } or tab = "tab" }
function N.List()
  local out = {}
  local R = ns.Recipes
  -- reagents and items running low on this character
  if N.On("stock") then
    for _, r in ipairs(N.Reagents()) do
      if r.below and r.have < r.below then
        local text = ("%s: %d left"):format(itemName(r.id), r.have)
        if r.keep and r.keep > r.have then text = text .. (", buy %d to have %d"):format(r.keep - r.have, r.keep) end
        out[#out + 1] = { icon = U.ItemIcon(r.id), text = text .. ".", open = { "item", r.id }, kind = "stock" }
      end
    end
  end
  if N.On("noscan") and Auctionator and ns.Prices and not ns.Prices.ScannedToday() then
    out[#out + 1] = { icon = ns.ICONS.prices, text = "No AH scan today.", tab = "prices", kind = "noscan" }
  end
  for _, r in ipairs(ns.Cooldowns.Ready()) do
    local what = #r.recipes == 1 and r.recipes[1] or (table.concat(r.recipes, ", ", 1, #r.recipes - 1) .. " and " .. r.recipes[#r.recipes])
    out[#out + 1] = { icon = ns.Pages.SkillIcon(r.skill) or ns.ICONS.planner, text = what .. " ready on " .. who(r, r.name) .. ".",
      tab = "chars", kind = "cooldowns" }
  end
  if N.On("alerts") then
    for _, h in ipairs(ns.Alerts.Today()) do
      out[#out + 1] = { icon = U.ItemIcon(h.id), open = { "item", h.id }, kind = "alerts",
        text = ("%s at %s on the %s (alert %s)."):format(R.ItemName(h.id) or ("Item " .. h.id), R.Money(h.price),
          ns.Prices.LABEL[h.market] or "AH", R.Money(h.target)) }
    end
  end
  if N.On("mail") then
    for _, c in ipairs(ns.Inventory.Characters()) do
      local rec = c.record
      if rec.mailExpires and rec.mail and next(rec.mail) then
        local days = math.floor((rec.mailExpires - time()) / 86400)
        if days <= 3 then
          out[#out + 1] = { icon = ns.ICONS.bank, tab = "bank", kind = "mail",
            text = days <= 0 and ("Mail on " .. who(rec, c.name) .. " runs out today.")
              or (("Mail on %s runs out in %d day%s."):format(who(rec, c.name), days, days == 1 and "" or "s")) }
        end
      end
    end
  end
  return out
end

function N.Count() return #N.List() end

---------------------------------------------------------------------------------------------------------------------
-- At a vendor: what you keep, bought up to "Keep with me" when you open a vendor that sells it (once per visit)
---------------------------------------------------------------------------------------------------------------------
local MAX_CALLS = 40      -- purchases asked for in one visit, at most

local function merchantItemID(i)
  local id = GetMerchantItemID and GetMerchantItemID(i)
  if type(id) == "number" and U.Readable(id) then return id end
  local link = GetMerchantItemLink and GetMerchantItemLink(i)
  return (type(link) == "string" and U.Readable(link)) and tonumber(link:match("item:(%d+)")) or nil
end

-- what to buy now: { [itemID] = how many }
function N.ToBuy()
  local mode, want = N.BuyMode(), {}
  if mode == "off" then return want end
  for _, r in ipairs(N.Reagents()) do
    if r.keep and r.below and r.have < r.keep and (mode == "always" or r.have < r.below) then want[r.id] = r.keep - r.have end
  end
  return want
end

-- returns true when it looked at the vendor's items (it had them)
function N.Restock()
  if not (GetMerchantNumItems and BuyMerchantItem and GetMerchantItemInfo) then return true end
  if InCombatLockdown and InCombatLockdown() then return true end
  local want = N.ToBuy()
  if not next(want) then return true end
  local n = GetMerchantNumItems()
  if type(n) ~= "number" or not U.Readable(n) or n == 0 then return false end
  local money = GetMoney and GetMoney()
  money = (type(money) == "number" and U.Readable(money)) and money or 0
  local calls, said = 0, {}
  for i = 1, n do
    local id = merchantItemID(i)
    local need = id and want[id]
    if need and need > 0 then
      local _, _, price, per, available, purchasable, _, extended = GetMerchantItemInfo(i)
      if type(price) == "number" and U.Readable(price) and U.Readable(per) and not extended and purchasable ~= false then
        per = (type(per) == "number" and per > 0) and per or 1          -- items in one purchase (a stack of arrows)
        local units = math.ceil(need / per)
        if type(available) == "number" and U.Readable(available) and available >= 0 then units = math.min(units, available) end
        local afford = price > 0 and math.floor(money / price) or units
        if afford < units then said[#said + 1] = ("not enough gold for all the %s."):format(itemName(id)) end
        units = math.min(units, afford)
        local done = 0
        if per == 1 then   -- several at once, up to a stack
          local max = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)
          max = (type(max) == "number" and U.Readable(max) and max > 0) and max or 20
          while done < units and calls < MAX_CALLS do
            local q = math.min(units - done, max)
            BuyMerchantItem(i, q)
            done, calls = done + q, calls + 1
          end
        else               -- one purchase is a whole bundle
          while done < units and calls < MAX_CALLS do
            BuyMerchantItem(i)
            done, calls = done + 1, calls + 1
          end
        end
        if done > 0 then
          money = money - done * price
          want[id] = nil
          said[#said + 1] = ("bought %d %s for %s."):format(done * per, itemName(id), ns.Recipes.MoneyText(done * price))
        end
      end
    end
  end
  for _, line in ipairs(said) do ns.Print(line) end
  return true
end

---------------------------------------------------------------------------------------------------------------------
-- Telling the bell and the tab: once per frame at most, whatever fired
---------------------------------------------------------------------------------------------------------------------
local queued = false
function N.Changed()
  if queued then return end
  queued = true
  local function go()
    queued = false
    ns.Fire("NOTIFY_CHANGED")
  end
  if C_Timer then C_Timer.After(0, go) else go() end
end

-- one wake-up when the next profession cooldown is ready (a cooldown becoming ready fires no event)
local wakeAt
local function wakeForCooldowns()
  local now, soonest = time(), nil
  for _, c in ipairs(ns.Inventory.Characters()) do
    for _, at in pairs(c.record.cooldowns or {}) do
      if at > now and (not soonest or at < soonest) then soonest = at end
    end
  end
  if not soonest or soonest == wakeAt or not C_Timer then return end
  wakeAt = soonest
  C_Timer.After(soonest - now + 1, function()
    if wakeAt ~= soonest then return end
    wakeAt = nil
    N.Changed()
    wakeForCooldowns()
  end)
end

-- At login (not on a reload) they go to chat too. Settings: Notifications.
function N.LoginChat() return not (ns.db and ns.db.loginRemindersOff) end

ns.Listen("LOADED", function()
  for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_CLOSED" }) do
    ns.On(ev, N.Changed)
  end
  -- a vendor opened: buy once per visit (its list may come a moment after it opens: then at its first update). Never
  -- again in the same visit: the bags haven't counted the first purchase yet, it would buy twice.
  local visited = false
  ns.On("MERCHANT_SHOW", function() visited = N.Restock() end)
  ns.On("MERCHANT_UPDATE", function() if not visited then visited = N.Restock() end end)
  ns.On("MERCHANT_CLOSED", function() visited = true end)
  ns.On("PLAYER_ENTERING_WORLD", function(_, initial)
    wakeForCooldowns()
    if not (initial and N.LoginChat()) then return end
    for i, r in ipairs(N.List()) do
      if i <= 8 then ns.Print(r.text) end
    end
  end)
end)
for _, msg in ipairs({ "INVENTORY_CHANGED", "PRICE_RECORDED", "PRICES_READY", "COOLDOWNS_CHANGED", "KNOWN_CHANGED",
  "ALERTS_CHANGED" }) do
  ns.Listen(msg, function()
    N.Changed()
    if msg == "COOLDOWNS_CHANGED" then wakeForCooldowns() end
  end)
end
