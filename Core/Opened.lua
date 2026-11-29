-- What you got from the containers you opened (crates, clams, lockboxes), kept for the account. No database knows
-- what most of Forever's own crates hold; this fills that in from your own openings.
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
  rec.n = rec.n + 1
  rec.last = time()
  for id, qty in pairs(got) do
    local e = rec.items[id] or { times = 0, qty = 0 }
    rec.items[id] = e
    e.times, e.qty = e.times + 1, e.qty + qty
  end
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
end)

-- { n = times opened, items = { [itemID] = { times, qty } }, last } or nil
function OP.Get(box) return ns.db and ns.db.opened and ns.db.opened[box] end
