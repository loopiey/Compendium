-- Recipes (Data/Recipes.lua, built on first use), the reagent tree, what you have, prices, and the recipes
-- this character knows (read while a profession window is open, kept per character).
local _, ns = ...

local D, U = ns.Data, ns.Util
local R = {}
ns.Recipes = R

local data              -- the generated table
local usedIn            -- reagent itemID -> { recipeIDs }

local function load()
  if not data then
    data = ns.LoadRecipeData and ns.LoadRecipeData() or { recipes = {}, byItem = {}, skills = {}, lines = {}, vendorBuy = {}, names = {} }
    ns.LoadRecipeData = nil
  end
  return data
end

function R.Data() return load() end
function R.Build() return load().build end
function R.Get(recipeID) return load().recipes[recipeID] end
function R.SkillName(skill) return load().skills[skill] end

-- recipeIDs that make itemID (shared list: don't change it)
function R.For(itemID) return load().byItem[itemID] end

-- recipeIDs that use itemID as a reagent
function R.UsedIn(itemID)
  if not usedIn then
    usedIn = {}
    for rid, rec in pairs(load().recipes) do
      for _, r in ipairs(rec.reagents) do
        local list = usedIn[r[1]]
        if list then list[#list + 1] = rid else usedIn[r[1]] = { rid } end
      end
    end
    for _, list in pairs(usedIn) do table.sort(list) end
  end
  return usedIn[itemID]
end

---------------------------------------------------------------------------------------------------------------------
-- Gathered materials: herbs, ore, leather, enchanting materials (by item class, from the client tables)
---------------------------------------------------------------------------------------------------------------------
R.GATHER_SKILL = { herb = "Herbalism", ore = "Mining", skin = "Skinning", de = "Disenchant" }

-- Does this recipe only turn one gathered thing into another (ore into a bar, scraps into leather, small shards
-- into a large one)? Then the item still counts as gathered. One reagent only: the client files salt under
-- leather too, and hide + salt is a real Leatherworking craft. (Bronze from copper and tin is a Mining recipe,
-- so it still shows Mining.)
local function isConversion(rid, kind)
  local rec = R.Get(rid)
  return #rec.reagents == 1 and load().gather[rec.reagents[1][1]] == kind
end

-- "herb", "ore", "skin" or "de" when the item's real source is gathering, else nil. A real craft from other
-- materials (a cured hide needs salt) is not gathering.
function R.Gather(itemID)
  local kind = load().gather[itemID]
  if not kind then return nil end
  local list = R.For(itemID)
  if list then
    for _, rid in ipairs(list) do
      if not isConversion(rid, kind) then return nil end
    end
  end
  return kind
end

-- A swap: one reagent in, the same count out, on a cooldown or named Transmute (Earth to Water). Not a real
-- source when the item also drops: you farm essences, the transmute only trades one for another.
local function isSwap(rid)
  local rec = R.Get(rid)
  if #rec.reagents ~= 1 or rec.reagents[1][2] ~= rec.out[2] then return false end
  return rec.cd ~= nil or (rec.name or ""):find("^Transmute") ~= nil
end

local function hasNaturalSource(itemID)
  local info = D.Item(itemID)
  for _, key in ipairs({ "npcDrops", "objectDrops", "itemDrops", "vendors", "questRewards" }) do
    local t = info[key]
    if type(t) == "table" and #t > 0 then return true end
  end
  return false
end

-- Is crafting only the second way to get it? Gathered materials, and items whose every recipe is a swap while
-- they also drop, sell or come from a quest. These open on their sources, and their recipe stays closed.
local secondary = {}
function R.CraftIsSecondary(itemID)
  local v = secondary[itemID]
  if v ~= nil then return v end
  v = false
  local list = R.For(itemID)
  if list then
    if R.Gather(itemID) then
      v = true
    else
      local allSwaps = true
      for _, rid in ipairs(list) do if not isSwap(rid) then allSwaps = false break end end
      v = allSwaps and hasNaturalSource(itemID)
    end
  end
  secondary[itemID] = v
  return v
end

-- An item name even when QuestieDB doesn't have it (Forever-only reagents)
function R.ItemName(itemID)
  return D.Name("item", itemID) or load().names[itemID]
end

---------------------------------------------------------------------------------------------------------------------
-- Known recipes (per character)
---------------------------------------------------------------------------------------------------------------------
function R.Known(recipeID)
  local k = ns.char and ns.char.known
  return k and k[recipeID] == true or false
end

-- Has this character ever opened this profession here (so "not known" means something)?
function R.Scanned(skill)
  local s = ns.char and ns.char.scanned
  return s and s[skill] ~= nil or false
end

local scanQueued = false
local function scan()
  scanQueued = false
  local T = C_TradeSkillUI
  if not T or not T.GetAllRecipeIDs or not T.GetRecipeInfo then return end
  if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild()) then return end
  local ids = T.GetAllRecipeIDs()
  if type(ids) ~= "table" or #ids == 0 then return end
  local known = ns.char.known
  local recipes = load().recipes
  local skills = {}
  local added = 0
  for _, id in ipairs(ids) do
    local info = T.GetRecipeInfo(id)
    if info and info.learned then
      if not known[id] then added = added + 1 end
      known[id] = true
      local rec = recipes[id]
      if rec then skills[rec.skill] = true end
    end
  end
  for skill in pairs(skills) do ns.char.scanned[skill] = time() end
  if added > 0 then ns.Fire("KNOWN_CHANGED") end
end

local function queueScan()
  if scanQueued or not ns.char then return end
  scanQueued = true
  C_Timer.After(0, scan)   -- once, after the window has filled its list
end

ns.Listen("LOADED", function()
  ns.char.known = ns.char.known or {}
  ns.char.scanned = ns.char.scanned or {}
  for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
    ns.On(ev, queueScan)
  end
end)

---------------------------------------------------------------------------------------------------------------------
-- Have and prices
---------------------------------------------------------------------------------------------------------------------
local function itemCount(itemID, bank)
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = count and count(itemID, bank, false, bank) or 0
  return (type(n) == "number" and U.Readable(n)) and n or 0
end

-- in your bags now
function R.BagCount(itemID) return itemCount(itemID, false) end

-- in your bank: what the client knows, or what Tome of Forever saw on your last visit, whichever is more (the bank only
-- changes while it is open, and then the saved copy is fresh)
function R.BankCount(itemID)
  local client = itemCount(itemID, true) - itemCount(itemID, false)
  local saved = ns.Inventory and ns.Inventory.Bank(itemID) or 0
  return math.max(client, saved, 0)
end

-- What you have: this character's bags, bank and mailbox; with "Count what you have on: All characters" (Settings,
-- Planner) every other character's too.
function R.Have(itemID)
  local mail = ns.Inventory and ns.Inventory.Mail(itemID) or 0
  local n = R.BagCount(itemID) + R.BankCount(itemID) + mail
  if ns.db and ns.db.countAlts and ns.Inventory then
    for _, alt in ipairs(ns.Inventory.Alts(itemID)) do n = n + alt.count end
  end
  return n
end

local CALLER = ns.KEY

-- Auctionator's public API only. nil without Auctionator or without a scan of this item.
function R.AuctionPrice(itemID)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or not api.GetAuctionPriceByItemID then return nil end
  local ok, price = pcall(api.GetAuctionPriceByItemID, CALLER, itemID)
  if ok and type(price) == "number" and price > 0 then return price end
  return nil
end

-- days since Auctionator last saw it on the AH (0 = today), nil when never or over 21 days
function R.AuctionAge(itemID)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or not api.GetAuctionAgeByItemID then return nil end
  local ok, days = pcall(api.GetAuctionAgeByItemID, CALLER, itemID)
  if ok and type(days) == "number" then return days end
  return nil
end

function R.HasAuctionator()
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  return api ~= nil and api.GetAuctionPriceByItemID ~= nil
end

-- the vendor price per unit, when a vendor sells it (QuestieDB) and the client tables give its price
function R.VendorPrice(itemID)
  local vendors = D.Get("item", itemID, "vendors")
  if type(vendors) ~= "table" or #vendors == 0 then return nil end
  return load().vendorBuy[itemID]
end

-- what a vendor asks, as the vendor shows it: price, count (count > 1 for things sold several at a time, arrows)
function R.VendorOffer(itemID)
  local st = load().vendorStack and load().vendorStack[itemID]
  if st then return st[1], st[2] end
  local p = R.VendorPrice(itemID)
  if p and p > 0 then return p, 1 end
  return nil
end

-- money as shown in TOF: the game's gold, silver and copper coins (Settings: or letters). nil for nil.
local COIN = { g = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:1:0|t", s = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:1:0|t", c = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:1:0|t" }
function R.Money(copper)
  if not copper then return nil end
  if ns.db and ns.db.moneyLetters then return R.MoneyText(copper) end
  copper = math.floor(copper + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g > 0 then return s > 0 and (g .. COIN.g .. " " .. s .. COIN.s) or (g .. COIN.g) end
  if s > 0 then return c > 0 and (s .. COIN.s .. " " .. c .. COIN.c) or (s .. COIN.s) end
  return c .. COIN.c
end

-- every coin, as the game shows a purse: 147g 11s 88c (characters' gold). Letters when set.
function R.MoneyFull(copper)
  if not copper then return nil end
  copper = math.floor(copper + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local letters = ns.db and ns.db.moneyLetters
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. (letters and "g" or COIN.g) end
  if s > 0 or (g > 0 and c > 0) then parts[#parts + 1] = s .. (letters and "s" or COIN.s) end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. (letters and "c" or COIN.c) end
  return table.concat(parts, " ")
end

-- a gain or a loss: "+1g 5s", "-30s"
function R.SignedMoney(copper)
  if not copper then return nil end
  return (copper < 0 and "-" or "+") .. R.Money(math.abs(copper))
end

-- the cheaper of vendor and AH, and where: price, "vendor"|"ah"
function R.BuyPrice(itemID)
  local v, a = R.VendorPrice(itemID), R.AuctionPrice(itemID)
  if v and (not a or v <= a) then return v, "vendor" end
  if a then return a, "ah" end
  return nil
end

-- what a vendor pays for it
function R.SellPrice(itemID)
  local sell = select(11, U.GetItemInfo(itemID))
  if type(sell) == "number" and sell > 0 then return sell end
  return nil
end

-- 1g 10s 5c, shortest form: for text typed in or sent to chat (chat shows no icons)
function R.MoneyText(copper)
  if not copper then return nil end
  copper = math.floor(copper + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g > 0 then return s > 0 and ("%dg %02ds"):format(g, s) or ("%dg"):format(g) end
  if s > 0 then return c > 0 and ("%ds %02dc"):format(s, c) or ("%ds"):format(s) end
  return ("%dc"):format(c)
end

---------------------------------------------------------------------------------------------------------------------
-- Choosing a recipe and the tree
---------------------------------------------------------------------------------------------------------------------
-- The recipe for itemID to show: one you know first, then the lowest skill. avoid = items already on the path,
-- so transmute circles (Earth -> Water -> Earth) never loop.
function R.Pick(itemID, avoid)
  local list = R.For(itemID)
  if not list then return nil end
  local best, bestScore
  for _, rid in ipairs(list) do
    local rec = R.Get(rid)
    local loops = false
    if avoid then
      for _, r in ipairs(rec.reagents) do if avoid[r[1]] then loops = true break end end
    end
    if not loops then
      local score = (R.Known(rid) and 0 or 100000) + (rec.rank or rec.yellow or 0)
      if not bestScore or score < bestScore then best, bestScore = rid, score end
    end
  end
  return best
end

local MAX_DEPTH = 6

-- Should a crafted reagent open up by default? Same profession as its parent, or a recipe you know.
-- Gathered materials (bars, leather from scraps) and dropped ones with only a transmute stay closed: you farm
-- them, the arrow still opens them.
function R.ExpandByDefault(parentSkill, rid)
  local rec = R.Get(rid)
  if not rec or R.CraftIsSecondary(rec.out[1]) then return false end
  return rec.skill == parentSkill or R.Known(rid)
end

--[[ The reagent tree for count of itemID.
  node = { item, need, have, lack, depth, key, recipe?, yield?, crafts?, skill?, open?, children = {node...} }
  have comes out of one shared pool, so an item used in two branches isn't counted twice. Crafted reagents
  break down for what you lack only. expand(node, parent) -> bool decides whether a crafted reagent breaks down
  (default R.ExpandByDefault). totals = { [itemID] = { need, have, lack } } over the leaves (what to gather/buy).
  pool: what is left of each item's Have, shared between several trees (the Planner's goals); fresh when nil.
  showCovered(node) -> bool: an open reagent you already have enough of still shows its recipe (the item page, when
  you open it yourself). Those reagents are covered = true: greyed, nothing lacks, and they stay out of totals. ]]
function R.Tree(itemID, count, expand, recipeID, pool, showCovered)
  pool = pool or {}
  local function take(item, n)
    if pool[item] == nil then pool[item] = R.Have(item) end
    local got = math.min(pool[item], n)
    pool[item] = pool[item] - got
    return got
  end
  local totals = {}
  local function addTotal(node)
    local t = totals[node.item]
    if not t then t = { need = 0, have = 0, lack = 0 }; totals[node.item] = t end
    t.need, t.have, t.lack = t.need + node.need, t.have + node.have, t.lack + node.lack
  end

  local root
  local function build(item, need, depth, path, parent, forced, covered)
    local node = { item = item, need = need, children = {}, depth = depth, covered = covered or nil }
    node.key = parent and (parent.key .. "/" .. item) or tostring(item)   -- stable path, for open/closed state
    if depth == 0 then
      node.have, node.lack = 0, need      -- the goal itself: make all of it
    elseif covered then
      node.have, node.lack = math.min(R.Have(item), need), 0   -- shown only: takes nothing from the pool
    else
      node.have = take(item, need)
      node.lack = need - node.have
    end
    local rid = forced or R.Pick(item, path)
    if rid and depth < MAX_DEPTH then
      local rec = R.Get(rid)
      node.recipe, node.skill, node.yield = rid, rec.skill, rec.out[2]
      local open = depth == 0
      if not open then
        if expand then open = expand(node, parent) else open = R.ExpandByDefault(parent.skill, rid) end
      end
      node.open = open
      if open and node.lack > 0 then
        node.crafts = math.ceil(node.lack / math.max(rec.out[2], 1))
        path[item] = true
        for _, r in ipairs(rec.reagents) do
          node.children[#node.children + 1] = build(r[1], r[2] * node.crafts, depth + 1, path, node)
        end
        path[item] = nil
      elseif open and node.lack == 0 and showCovered and showCovered(node) then
        -- you have enough: what it is made of, for one batch of what you need, greyed
        node.crafts = math.ceil(node.need / math.max(rec.out[2], 1))
        node.coveredBreakdown = true
        path[item] = true
        for _, r in ipairs(rec.reagents) do
          node.children[#node.children + 1] = build(r[1], r[2] * node.crafts, depth + 1, path, node, nil, true)
        end
        path[item] = nil
      end
    end
    if depth > 0 and not node.covered and (#node.children == 0 or node.coveredBreakdown) then addTotal(node) end
    return node
  end
  root = build(itemID, count or 1, 0, {}, nil, recipeID)
  return root, totals
end
