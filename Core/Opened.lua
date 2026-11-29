-- What you got from the containers you opened (crates, clams, lockboxes), kept for the account. No database knows
-- what most of Forever's own crates hold; this fills that in from your own openings, and from your guild's: each
-- opening is sent to the guild as one addon message, and every guildmate's TOF adds it up (kept apart from yours).
-- Which container: the one you used from your bags just before the loot window opened, else the one the game
-- holds locked in your bags while its loot window is open. Events only.
local _, ns = ...

local U = ns.Util
local OP = {}
ns.Opened = OP

local USE_WINDOW = 3          -- seconds between using a container and its loot window
local lastUse                 -- { id, t }
local recorded = false        -- this loot window was counted

local function store()
  ns.db.opened = ns.db.opened or {}
  return ns.db.opened
end

local function readable(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil and not U.Readable(v) then return false end
  end
  return true
end

local function guildStore()
  ns.db.guildOpened = ns.db.guildOpened or {}
  return ns.db.guildOpened
end

function OP.Sharing() return not (ns.db and ns.db.shareOff) end

local function add(rec, got)
  rec.n = rec.n + 1
  rec.last = time()
  for id, qty in pairs(got) do
    local e = rec.items[id] or { times = 0, qty = 0 }
    rec.items[id] = e
    e.times, e.qty = e.times + 1, e.qty + qty
  end
end

---------------------------------------------------------------------------------------------------------------------
-- Guild sharing: "O1|box|id:qty,id:qty" on the TOF addon prefix
---------------------------------------------------------------------------------------------------------------------
local PREFIX = "TOF"
local MAX_MSG = 250

local function send(box, got)
  if not OP.Sharing() or not (IsInGuild and IsInGuild()) then return end
  local CI = C_ChatInfo
  if not (CI and CI.SendAddonMessage) then return end
  local msg = "O1|" .. box .. "|"
  local first = true
  for id, qty in pairs(got) do
    local part = (first and "" or ",") .. id .. ":" .. qty
    if #msg + #part > MAX_MSG then break end
    msg, first = msg .. part, false
  end
  pcall(CI.SendAddonMessage, PREFIX, msg, "GUILD")
end

local function receive(prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "GUILD" or not OP.Sharing() then return end
  if not readable(text, sender) or type(text) ~= "string" then return end
  local me = U.PlayerName()      -- the full name: on WoW Forever addon messages come from "First Surname"
  if type(sender) == "string" and (Ambiguate and Ambiguate(sender, "none") or sender) == me then return end
  local box, list = text:match("^O1|(%d+)|([%d:,]+)$")
  box = tonumber(box)
  if not box then return end
  local got = {}
  for id, qty in list:gmatch("(%d+):(%d+)") do
    id, qty = tonumber(id), tonumber(qty)
    if id and qty and qty > 0 and qty < 10000 then got[id] = qty end
  end
  if not next(got) then return end
  local g = guildStore()
  g[box] = g[box] or { n = 0, items = {} }
  add(g[box], got)
  ns.Fire("OPENED_CHANGED", box)
end

local function slotInfo(bag, slot)
  local CC = C_Container
  if not (CC and CC.GetContainerItemInfo) then return nil end
  local info = CC.GetContainerItemInfo(bag, slot)
  if not info or not readable(info.itemID, info.hasLoot, info.isLocked) then return nil end
  return info
end

-- the container the game holds locked while its loot window is open
local function lockedContainer()
  local CC = C_Container
  if not (CC and CC.GetContainerNumSlots) then return nil end
  for _, bag in ipairs(ns.Inventory.BagIDs()) do
    local n = CC.GetContainerNumSlots(bag)
    if type(n) == "number" and U.Readable(n) then
      for slot = 1, n do
        local info = slotInfo(bag, slot)
        if info and info.isLocked and info.hasLoot then return info.itemID end
      end
    end
  end
  return nil
end

-- the loot came from an item (not a corpse or a chest), when the client can say
local function fromItem()
  if not GetLootSourceInfo then return true end
  local guid = GetLootSourceInfo(1)
  if type(guid) ~= "string" or not U.Readable(guid) then return true end
  return guid:find("^Item") ~= nil
end

local function record()
  if recorded then return end
  local n = GetNumLootItems and GetNumLootItems() or 0
  if type(n) ~= "number" or not U.Readable(n) or n == 0 then return end
  if not fromItem() then return end
  local box
  if lastUse and GetTime() - lastUse.t <= USE_WINDOW then box = lastUse.id end
  box = box or lockedContainer()
  if type(box) ~= "number" then return end
  local got = {}
  for i = 1, n do
    local link = GetLootSlotLink and GetLootSlotLink(i)
    if type(link) == "string" and U.Readable(link) then
      local id = tonumber(link:match("item:(%d+)"))
      local _, _, qty = GetLootSlotInfo(i)
      if id and id ~= box then
        qty = (type(qty) == "number" and U.Readable(qty) and qty > 0) and qty or 1
        got[id] = (got[id] or 0) + qty
      end
    end
  end
  if not next(got) then return end
  recorded = true
  lastUse = nil
  local rec = store()[box] or { n = 0, items = {} }
  store()[box] = rec
  add(rec, got)
  send(box, got)
  ns.Fire("OPENED_CHANGED", box)
end

local function onUse(bag, slot)
  local info = type(bag) == "number" and type(slot) == "number" and slotInfo(bag, slot)
  if info and info.hasLoot ~= false then lastUse = { id = info.itemID, t = GetTime() } end
end

ns.Listen("LOADED", function()
  if C_Container and C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", onUse) end
  if UseContainerItem then hooksecurefunc("UseContainerItem", onUse) end
  ns.On("LOOT_READY", record)
  ns.On("LOOT_OPENED", record)
  ns.On("LOOT_CLOSED", function() recorded = false end)
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
  ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender) receive(prefix, text, channel, sender) end)
end)

-- { n = times opened, items = { [itemID] = { times, qty } }, last } or nil
function OP.Get(box) return ns.db and ns.db.opened and ns.db.opened[box] end
function OP.GetGuild(box) return ns.db and ns.db.guildOpened and ns.db.guildOpened[box] end

-- yours and the guild's together: { n, items = { [id] = { times, qty } }, mine = n, guild = n } or nil
function OP.GetAll(box)
  local a, b = OP.Get(box), OP.GetGuild(box)
  if not a and not b then return nil end
  local out = { n = 0, items = {}, mine = a and a.n or 0, guild = b and b.n or 0 }
  for _, rec in ipairs({ a or { n = 0, items = {} }, b or { n = 0, items = {} } }) do
    out.n = out.n + rec.n
    for id, e in pairs(rec.items) do
      local o = out.items[id] or { times = 0, qty = 0 }
      out.items[id] = o
      o.times, o.qty = o.times + e.times, o.qty + e.qty
    end
  end
  return out
end
