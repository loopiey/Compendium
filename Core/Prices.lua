-- AH price history, recorded from Auctionator. Every price Auctionator saves (full scan or a single search) passes
-- through its Database:SetPrice; TOF notes it there with the time, so several scans a day show the day's movement.
-- On first use it also takes the daily history Auctionator already has.
--
-- Kept in ns.db.prices:
--   today = { day, items = { [itemID] = "t,price,qty;..." } }   this day's samples as they come in (t: minutes)
--   items = { [itemID] = packed }    older history, one compressed string per item, unpacked only when looked at:
--     s = { t, price, qty, ... }     samples of the last RAW_DAYS days
--     d = { day, low, high, qty, ... }  one entry per older day, up to KEEP days
-- A new day folds the previous days into the packed strings (spread over frames, see Core/Async.lua).
local _, ns = ...

local PH = {}
ns.Prices = PH

PH.RAW_DAYS = 14
PH.KEEP_DEFAULT = 90
local EPOCH = time({ year = 2020, month = 1, day = 1, hour = 0 })   -- Auctionator counts days from here too
local SAME_SCAN = 60          -- seconds: a second write of one item within this is the same scan

local E = C_EncodingUtil
local METHOD = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate

local function minutes(t) return math.floor(((t or time()) - EPOCH) / 60) end
local function dayOf(t) return math.floor(((t or time()) - EPOCH) / 86400) end
PH.Day = dayOf

function PH.Keep() return (ns.db and ns.db.priceKeep) or PH.KEEP_DEFAULT end
function PH.Recording() return not (ns.db and ns.db.pricesOff) end

local function store()
  ns.db.prices = ns.db.prices or {}
  local p = ns.db.prices
  p.items = p.items or {}
  p.today = p.today or { day = dayOf(), items = {} }
  return p
end

---------------------------------------------------------------------------------------------------------------------
-- Packing
---------------------------------------------------------------------------------------------------------------------
local function pack(t)
  if not (E and E.SerializeCBOR) then return t end            -- no encoder: keep the table as it is
  local bytes = E.SerializeCBOR(t)
  if E.CompressString then bytes = E.CompressString(bytes, METHOD) end
  return E.EncodeBase64 and E.EncodeBase64(bytes) or bytes
end

local function unpackItem(v)
  if type(v) == "table" then   -- stored without the encoder: a copy, so reading never changes what is kept
    local s = {}
    for i, x in ipairs(v.s or {}) do s[i] = x end
    return { s = s, d = v.d or {} }
  end
  if type(v) ~= "string" or not E then return { s = {}, d = {} } end
  local ok, t = pcall(function()
    local bytes = E.DecodeBase64 and E.DecodeBase64(v) or v
    if E.DecompressString then bytes = E.DecompressString(bytes, METHOD) end
    return E.DeserializeCBOR(bytes)
  end)
  if not ok or type(t) ~= "table" then return { s = {}, d = {} } end
  t.s, t.d = t.s or {}, t.d or {}
  return t
end

local function parseToday(str, out)
  for t, p, q in (str or ""):gmatch("(%d+),(%d+),(%d+);") do
    out[#out + 1], out[#out + 2], out[#out + 3] = tonumber(t), tonumber(p), tonumber(q)
  end
  return out
end

---------------------------------------------------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------------------------------------------------
local fold        -- defined below

local stamp = 0          -- goes up with every price kept: the summaries cache knows it is stale

local function record(dbKey, price, available)
  local p = store()
  local today = dayOf()
  if p.today.day ~= today then fold() end
  local id, now = tonumber(dbKey), minutes()
  local q = (type(available) == "number" and available > 0) and math.floor(available) or 0
  local entry = ("%d,%d,%d;"):format(now, math.floor(price), q)
  local cur = p.today.items[id]
  if cur then
    -- the same scan writing the item again (another stack size): keep the lowest
    local lt, lp = cur:match("(%d+),(%d+),%d+;$")
    if lt and now - tonumber(lt) <= SAME_SCAN / 60 then
      if math.floor(price) < tonumber(lp) then
        p.today.items[id] = cur:gsub("%d+,%d+,%d+;$", entry)
        return id
      end
      return nil
    end
    p.today.items[id] = cur .. entry
  else
    p.today.items[id] = entry
  end
  return id
end

local function onSetPrice(_, dbKey, price, available)
  if not PH.Recording() or type(dbKey) ~= "string" or not dbKey:find("^%d+$") then return end
  if type(price) ~= "number" or price <= 0 then return end
  local id = record(dbKey, price, available)
  if id then
    stamp = stamp + 1
    ns.Fire("PRICE_RECORDED", id)   -- an open page of this item draws its chart again
  end
end

-- one item: add the finished days' samples, turn samples older than RAW_DAYS into daily entries, drop old days
local function foldItem(p, id, todayStr, today)
  local t = unpackItem(p.items[id])
  if todayStr then parseToday(todayStr, t.s) end
  local rawFrom, keepFrom = today - PH.RAW_DAYS, today - PH.Keep()
  local s, byDay = {}, {}
  for i = 1, #t.s, 3 do
    local tm, pr, q = t.s[i], t.s[i + 1], t.s[i + 2]
    local d = math.floor(tm / 1440)
    if d >= rawFrom then
      s[#s + 1], s[#s + 2], s[#s + 3] = tm, pr, q
    elseif d >= keepFrom then
      local e = byDay[d]
      if not e then byDay[d] = { pr, pr, q } else
        e[1], e[2], e[3] = math.min(e[1], pr), math.max(e[2], pr), math.max(e[3], q)
      end
    end
  end
  local days = {}
  for i = 1, #t.d, 4 do
    local d = t.d[i]
    if d >= keepFrom and not byDay[d] then byDay[d] = { t.d[i + 1], t.d[i + 2], t.d[i + 3] } end
  end
  for d, e in pairs(byDay) do days[#days + 1] = { d, e[1], e[2], e[3] } end
  table.sort(days, function(a, b) return a[1] < b[1] end)
  local flat = {}
  for _, e in ipairs(days) do flat[#flat + 1], flat[#flat + 2], flat[#flat + 3], flat[#flat + 4] = e[1], e[2], e[3], e[4] end
  if #s == 0 and #flat == 0 then p.items[id] = nil return end
  p.items[id] = pack({ s = s, d = flat })
end

-- a new day: yesterday's samples go into the packed history; once a day, spread over frames
fold = function()
  local p = store()
  local today = dayOf()
  local old = p.today
  p.today = { day = today, items = {} }
  local lastFull = p.folded or 0
  if not next(old.items) and lastFull == today then return end
  ns.Async.Start("prices-fold-" .. old.day, function()   -- one job per finished day: none can swallow another
    local n = 0
    for id, str in pairs(old.items) do
      foldItem(p, id, str, today)
      n = n + 1
      if n % 25 == 0 then ns.Async.Check() end
    end
    -- every item once a day, so old days leave even for items no longer on sale
    if lastFull < today then
      local ids = {}
      for id in pairs(p.items) do if not old.items[id] then ids[#ids + 1] = id end end
      for i, id in ipairs(ids) do
        foldItem(p, id, nil, today)
        if i % 25 == 0 then ns.Async.Check() end
      end
      p.folded = today
    end
  end)
end

-- Auctionator's own daily history (low, high, on sale), taken once per item that TOF has nothing for yet
local function importAuctionator()
  local db = Auctionator and Auctionator.Database and Auctionator.Database.db
  local p = store()
  if type(db) ~= "table" or p.imported then return end
  local today = dayOf()
  ns.Async.Start("prices-import", function()
    local n = 0
    for key, e in pairs(db) do
      if type(key) == "string" and key:find("^%d+$") and type(e) == "table" and type(e.l) == "table" then
        local id = tonumber(key)
        if not p.items[id] then
          local flat = {}
          for d, low in pairs(e.l) do
            d = tonumber(d)
            if d and d < today and d >= today - PH.Keep() and type(low) == "number" then
              local high = type(e.h) == "table" and tonumber(e.h[tostring(d)]) or low
              local q = type(e.a) == "table" and tonumber(e.a[tostring(d)]) or 0
              flat[#flat + 1] = { d, low, high, q }
            end
          end
          if #flat > 0 then
            table.sort(flat, function(a, b) return a[1] < b[1] end)
            local d = {}
            for _, x in ipairs(flat) do d[#d + 1], d[#d + 2], d[#d + 3], d[#d + 4] = x[1], x[2], x[3], x[4] end
            p.items[id] = pack({ s = {}, d = d })
          end
        end
      end
      n = n + 1
      if n % 50 == 0 then ns.Async.Check() end
    end
    p.imported = true
  end)
end

local hooked = false
local function hook()
  if hooked then return end
  local db = Auctionator and Auctionator.Database
  if type(db) ~= "table" or type(db.SetPrice) ~= "function" then return end
  hooked = true
  hooksecurefunc(db, "SetPrice", onSetPrice)
  local p = store()
  if p.today.day ~= dayOf() then fold() end
  importAuctionator()
end

ns.Listen("LOADED", function()
  hook()
  ns.On("PLAYER_LOGIN", hook)   -- Auctionator makes its database while loading; it may come after us
end)

---------------------------------------------------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------------------------------------------------
-- { samples = { {t (unix), price, qty}, ... } oldest first, days = { {day, low, high, qty}, ... } } or nil
function PH.History(id)
  local p = ns.db and ns.db.prices
  if not p then return nil end
  local packed, todayStr = p.items and p.items[id], p.today and p.today.items[id]
  if not packed and not todayStr then return nil end
  local t = unpackItem(packed)
  if todayStr then parseToday(todayStr, t.s) end
  local out = { samples = {}, days = {} }
  for i = 1, #t.s, 3 do out.samples[#out.samples + 1] = { EPOCH + t.s[i] * 60, t.s[i + 1], t.s[i + 2] } end
  for i = 1, #t.d, 4 do out.days[#out.days + 1] = { t.d[i], t.d[i + 1], t.d[i + 2], t.d[i + 3] } end
  return out
end

-- now (latest price), its time, avg7 (mean of each day's low over the last 7 days), low30, high30, first day seen
function PH.Summary(id)
  local h = PH.History(id)
  if not h then return nil end
  local perDay = {}
  for _, d in ipairs(h.days) do perDay[d[1]] = { d[2], d[3] } end
  for _, s in ipairs(h.samples) do
    local d = dayOf(s[1])
    local e = perDay[d]
    if not e then perDay[d] = { s[2], s[2] } else e[1], e[2] = math.min(e[1], s[2]), math.max(e[2], s[2]) end
  end
  local today = dayOf()
  local sum, n, low, high, first = 0, 0, nil, nil, nil
  for d, e in pairs(perDay) do
    if d > today - 7 then sum, n = sum + e[1], n + 1 end
    if d > today - 30 then
      low = low and math.min(low, e[1]) or e[1]
      high = high and math.max(high, e[2]) or e[2]
    end
    first = first and math.min(first, d) or d
  end
  local last = h.samples[#h.samples]
  local now, at = last and last[2], last and last[1]
  if not now then
    local d = h.days[#h.days]
    now, at = d and d[2], d and (EPOCH + d[1] * 86400)
  end
  local days = 0
  for _ in pairs(perDay) do days = days + 1 end
  return { now = now, at = at, avg7 = n > 0 and math.floor(sum / n) or nil, low30 = low, high30 = high,
    firstDay = first, days = days, scans = #h.samples }
end

-- One entry per day with a price, oldest first: { day, low, high, qty, scans }. Days from the last RAW_DAYS come
-- from every scan (scans = how many); older ones were kept as one entry (scans = nil).
function PH.Daily(id)
  local h = PH.History(id)
  if not h then return nil end
  local by, list = {}, {}
  for _, d in ipairs(h.days) do
    local e = { d[1], d[2], d[3], d[4] }
    by[d[1]] = e
    list[#list + 1] = e
  end
  for _, smp in ipairs(h.samples) do
    local d = dayOf(smp[1])
    local e = by[d]
    if not e then
      e = { d, smp[2], smp[2], smp[3], 0 }
      by[d] = e
      list[#list + 1] = e
    end
    e[2], e[3] = math.min(e[2], smp[2]), math.max(e[3], smp[2])
    e[4] = smp[3]                      -- how many were up at the day's last scan
    e[5] = (e[5] or 0) + 1
  end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  return list
end

-- the time a day starts (for dates on the chart)
function PH.DayTime(day) return EPOCH + day * 86400 end

-- Every item's summary, for the Prices tab. Reading thousands of histories at once would hitch, so it is read in
-- slices (ns.Async) the first time it is asked for, and again after new prices came in.
-- Returns the summaries (nil before the first read) and whether they are up to date.
local summaries, summaryStamp = nil, -1
function PH.Summaries() return summaries, summaryStamp == stamp end

function PH.LoadSummaries(onDone)
  ns.Async.Start("prices-summaries", function()
    local p = ns.db and ns.db.prices
    local want = stamp
    local ids, seen = {}, {}
    for id in pairs(p and p.items or {}) do ids[#ids + 1] = id; seen[id] = true end
    for id in pairs(p and p.today and p.today.items or {}) do
      if not seen[id] then ids[#ids + 1] = id end
    end
    local out = {}
    for i, id in ipairs(ids) do
      out[id] = PH.Summary(id)
      if i % 25 == 0 then ns.Async.Check() end
    end
    summaries, summaryStamp = out, want
  end, onDone)
end

-- items, samples today, characters of storage (about the bytes it adds to the saved file)
function PH.Status()
  local p = ns.db and ns.db.prices
  if not p then return { items = 0, today = 0, bytes = 0 } end
  local items, bytes, today = 0, 0, 0
  for _, v in pairs(p.items or {}) do items = items + 1; bytes = bytes + (type(v) == "string" and #v or 200) end
  for id, v in pairs(p.today and p.today.items or {}) do
    today = today + 1; bytes = bytes + #v
    if not (p.items and p.items[id]) then items = items + 1 end   -- seen only today so far
  end
  return { items = items, today = today, bytes = bytes, hooked = hooked }
end

PH._onSetPrice, PH._fold, PH._hook = onSetPrice, fold, hook   -- for the test harness
