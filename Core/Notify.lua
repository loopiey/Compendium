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

-- this character's reagents and what you keep of each: { { id, keep, below, have } }
function N.Reagents()
  local out = {}
  local set = ns.char and ns.char.reagents or {}
  for _, id in ipairs(N.REAGENTS[N.Class() or ""] or {}) do
    local s = set[id]
    out[#out + 1] = { id = id, keep = s and s.keep, below = s and s.below, have = ns.Recipes.BagCount(id) }
  end
  return out
end

-- below: tell me when fewer than this are in your bags (nil: stop); keep: how many you like to have
function N.SetReagent(id, keep, below)
  ns.char.reagents = ns.char.reagents or {}
  if below and below > 0 then
    ns.char.reagents[id] = { keep = (keep and keep > 0) and keep or nil, below = below }
  else
    ns.char.reagents[id] = nil
  end
  N.Changed()
end

local function who(rec, name)
  local hex = U.ClassHex(rec and rec.class)
  return hex and U.Color(hex, name) or name
end

-- What is worth a look now, most pressing first: { icon, text, open = { kind, id } or tab = "tab" }
function N.List()
  local out = {}
  local R = ns.Recipes
  -- reagents running low on this character
  for _, r in ipairs(N.Reagents()) do
    if r.below and r.have < r.below then
      local name = R.ItemName(r.id) or (U.GetItemInfo and U.GetItemInfo(r.id))
      if type(name) ~= "string" then name = "Item " .. r.id end
      local text = ("%s: %d left"):format(name, r.have)
      if r.keep and r.keep > r.have then text = text .. (", buy %d to have %d"):format(r.keep - r.have, r.keep) end
      out[#out + 1] = { icon = U.ItemIcon(r.id), text = text .. ".", open = { "item", r.id }, kind = "reagent" }
    end
  end
  if Auctionator and ns.Prices and not ns.Prices.ScannedToday() then
    out[#out + 1] = { icon = ns.ICONS.prices, text = "No AH scan today.", tab = "prices" }
  end
  for _, r in ipairs(ns.Cooldowns.Ready()) do
    local what = #r.recipes == 1 and r.recipes[1] or (table.concat(r.recipes, ", ", 1, #r.recipes - 1) .. " and " .. r.recipes[#r.recipes])
    out[#out + 1] = { icon = ns.Pages.SkillIcon(r.skill) or ns.ICONS.planner, text = what .. " ready on " .. who(r, r.name) .. ".",
      tab = "chars" }
  end
  for _, h in ipairs(ns.Alerts.Today()) do
    out[#out + 1] = { icon = U.ItemIcon(h.id), open = { "item", h.id },
      text = ("%s at %s on the %s (alert %s)."):format(R.ItemName(h.id) or ("Item " .. h.id), R.Money(h.price),
        ns.Prices.LABEL[h.market] or "AH", R.Money(h.target)) }
  end
  for _, c in ipairs(ns.Inventory.Characters()) do
    local rec = c.record
    if rec.mailExpires and rec.mail and next(rec.mail) then
      local days = math.floor((rec.mailExpires - time()) / 86400)
      if days <= 3 then
        out[#out + 1] = { icon = ns.ICONS.bank, tab = "bank", text = days <= 0 and ("Mail on " .. who(rec, c.name) .. " runs out today.")
          or (("Mail on %s runs out in %d day%s."):format(who(rec, c.name), days, days == 1 and "" or "s")) }
      end
    end
  end
  return out
end

function N.Count() return #N.List() end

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
