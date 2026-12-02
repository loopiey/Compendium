-- Planner tab: your goals on the left, every goal's reagents as one shopping list on the right, grouped into
-- Craft yourself / Buy on the AH / Farm / Vendor, each line with its verdict and why. Gold per hour sits in the
-- title bar. Built the first time the tab opens.
local _, ns = ...

local T, K, U, R, G, PL = ns.Theme, ns.Kit, ns.Util, ns.Recipes, ns.Goals, ns.Planner
local C = T.C
local V = {}
ns.PlannerView = V

local LEFT_W, GOAL_H, ROW_H = 300, 76, 28
local VERDICT_COLOR = { craft = C.accent, buy = C.blue, farm = C.green, vendor = C.teal }

local COLUMNS = {
  { key = "check", width = 16, frame = "check" },
  { key = "name", flex = 1.5, style = "medium", size = 13 },
  { key = "need", width = 44, style = "mono", size = 12, color = C.num, justify = "RIGHT" },
  { key = "have", width = 44, style = "mono", size = 12, color = C.num, justify = "RIGHT" },
  { key = "cost", width = 124, style = "mono", size = 12, color = C.num, justify = "RIGHT" },
  { key = "verdict", width = 64, frame = "tag" },
  { key = "why", flex = 1.3, size = 12, color = C.sub },
}

local function itemText(id, size)
  local name = R.ItemName(id) or ("#" .. id)
  local q = U.ItemQuality(id)
  local icon = U.ItemIcon(id)
  local s = q and U.Color(U.QualityHex(q), name) or name
  if icon then s = ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t  "):format(icon, size, size) .. s end
  return s, q ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- Goal cards (left)
---------------------------------------------------------------------------------------------------------------------
local function makeGoalRow(list, view)
  local row = CreateFrame("Button", nil, list)
  row.line = T.Edge(row, "BOTTOM", C.rowLine)
  row.hl = T.Fill(row, C.hover, "BACKGROUND", 1)
  row.hl:Hide()
  row.icon = K.IconBox(row, 30)
  row.icon:SetPoint("TOPLEFT", 16, -10)
  row.name = T.Text(row, "medium", 13, C.text)
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 56, -10)
  row.name:SetPoint("RIGHT", row, "RIGHT", -34, 0)
  row.sub = T.Text(row, "regular", 11.5, C.sub)
  row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", 56, -28)
  row.sub:SetPoint("RIGHT", row, "RIGHT", -16, 0)
  row.track = T.Fill(row, C.chip, "ARTWORK")
  row.track:ClearAllPoints()
  row.track:SetPoint("TOPLEFT", row, "TOPLEFT", 56, -47)
  row.track:SetPoint("TOPRIGHT", row, "TOPRIGHT", -16, -47)
  row.track:SetHeight(4)
  row.fill = T.Fill(row, C.accent, "ARTWORK", 1)
  row.fill:ClearAllPoints()
  row.fill:SetPoint("TOPLEFT", row.track, "TOPLEFT")
  row.fill:SetHeight(4)
  row.pct = T.Text(row, "regular", 11, C.dim)
  row.pct:SetPoint("TOPLEFT", row, "TOPLEFT", 56, -56)
  row.pct:SetPoint("RIGHT", row, "RIGHT", -16, 0)

  local x = K.IconButton(row, "close", 18)
  x:SetPoint("TOPRIGHT", -10, -8)
  T.SetBorder(x.edges, { 0, 0, 0, 0 })
  x.glyph:SetColor(C.dim)
  x:SetScript("OnEnter", function(self)
    self.glyph:SetColor(C.red)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Remove from the Planner", 1, 1, 1)
    GameTooltip:Show()
  end)
  x:SetScript("OnLeave", function(self)
    self.glyph:SetColor(C.dim)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  x:SetScript("OnClick", function() if row.item then G.Remove("item", row.item.item) end end)

  row:RegisterForClicks("LeftButtonUp")
  row:SetScript("OnEnter", function(self)
    self.hl:Show()
    if not self.item then return end
    K.TooltipAtCursor(self)
    GameTooltip:SetItemByID(self.item.item)
    GameTooltip:AddLine("Click: open its page  ·  Change the count with its In Planner button", 0.6, 0.64, 0.7, true)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function(self)
    self.hl:Hide()
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  row:SetScript("OnClick", function(self)
    if not self.item then return end
    if IsModifiedClick("CHATLINK") then
      local link = U.ItemLink(self.item.item)
      if link and U.InsertIntoChat(link) then return end
    end
    ns.UI.Open("item", self.item.item)
  end)
  row:SetScript("OnSizeChanged", function(self) if self.item then self:SetProgress(self.item.progress) end end)
  function row:SetProgress(p)
    local w = self.track:GetWidth()
    if not w or w <= 0 then w = math.max(1, (self:GetWidth() or LEFT_W) - 72) end
    self.fill:SetWidth(math.max(1, w * math.max(0, math.min(1, p or 0))))
    self.fill:SetShown((p or 0) > 0)
  end
  return row
end

local function updateGoalRow(row, info, view)
  local q = U.ItemQuality(info.item)
  row.icon:SetItem(info.item, q and U.QualityHex(q) or nil)
  local name = R.ItemName(info.item) or ("#" .. info.item)
  row.name:SetText((q and U.Color(U.QualityHex(q), name) or name) .. (info.want > 1 and U.Color(C.dim.hex, "  ×" .. info.want) or ""))
  if not q then U.WhenItemLoaded(info.item, function() view:QueueRefresh() end) end
  local parts = {}
  if info.skill then
    parts[#parts + 1] = info.skill .. (info.rank and (" " .. info.rank) or "")
    if not info.known then parts[#parts + 1] = "recipe not known" end
  end
  local r = info.reagents == 1 and "1 reagent" or (info.reagents .. " reagents")
  parts[#parts + 1] = info.crafted > 0 and (r .. ", " .. info.crafted .. " crafted") or r
  row.sub:SetText(table.concat(parts, " · "))
  row:SetProgress(info.progress)
  local pct = math.floor(info.progress * 100 + 0.5)
  local have = info.want > 1 and (("  ·  have %d of %d"):format(info.have, info.want)) or ""
  row.pct:SetText(pct .. "% gathered" .. have)
end

---------------------------------------------------------------------------------------------------------------------
-- Shopping list rows (right)
---------------------------------------------------------------------------------------------------------------------
local function makeCheck(row)
  local b = CreateFrame("Button", nil, row)
  b:SetSize(16, 16)
  b.edges = T.Border(b, C.iconEdge)
  b.on = T.Fill(b, C.accent, "ARTWORK")
  b.on:ClearAllPoints()
  b.on:SetPoint("TOPLEFT", 3, -3)
  b.on:SetPoint("BOTTOMRIGHT", -3, 3)
  b:SetScript("OnClick", function()
    local it = row.item
    if it and it.type == "row" and not it.r.done then PL.SetChecked(it.r.item, not it.r.checked) end
  end)
  b:SetScript("OnEnter", function(self)
    local it = row.item
    if not it or it.type ~= "row" then return end
    T.SetBorder(self.edges, C.text)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if it.r.done then
      GameTooltip:SetText("You have enough", 1, 1, 1)
    else
      GameTooltip:SetText(it.r.checked and "Handled. Click to put it back on the list." or "Click when it's handled", 1, 1, 1)
      GameTooltip:AddLine("Checked lines leave the totals, the chat share and the AH search.", 0.6, 0.64, 0.7, true)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    T.SetBorder(self.edges, self.edgeColor or C.iconEdge)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  function b:SetState(checked, done)
    self.on:SetShown(checked or done)
    self.on:SetColorTexture(done and C.green[1] or C.accent[1], done and C.green[2] or C.accent[2], done and C.green[3] or C.accent[3])
    self.edgeColor = (checked and C.accent) or (done and C.green) or C.iconEdge
    T.SetBorder(self.edges, self.edgeColor)
  end
  return b
end

local function makeRow(list, view)
  local row = CreateFrame("Button", nil, list)
  row.line = T.Edge(row, "BOTTOM", C.rowLine)
  row.hl = T.Fill(row, C.hover, "BACKGROUND", 1)
  row.hl:Hide()
  row.check = makeCheck(row)
  row.tag = K.Tag(row)
  K.Columns(row, COLUMNS, 10, 20, 12)
  row.group = T.Text(row, "medium", 11, C.dim)
  row.group:SetPoint("BOTTOMLEFT", 20, 6)
  row.groupCount = T.Text(row, "mono", 11, C.dim)
  row.groupCount:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 20, 6)

  row:RegisterForClicks("LeftButtonUp")
  row:SetScript("OnEnter", function(self)
    local it = self.item
    if not it or it.type ~= "row" then return end
    self.hl:Show()
    local r = it.r
    K.TooltipAtCursor(self)
    GameTooltip:SetItemByID(r.item)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(it.verdict .. ": " .. (r.why or ""), 0.88, 0.71, 0.3, true)
    if r.cost and r.lack > 0 then GameTooltip:AddLine(("Buying %d: %s"):format(r.lack, R.Money(r.cost)), 0.8, 0.82, 0.86) end
    if not ns.ItemTooltip.Enabled() then ns.Inventory.AddTooltipLines(r.item, function(text, cr, cg, cb) GameTooltip:AddLine(text, cr, cg, cb) end) end
    local age = r.group ~= "vendor" and R.AuctionAge(r.item)
    if age then
      GameTooltip:AddLine("AH price seen " .. (age == 0 and "today" or age == 1 and "yesterday" or (age .. " days ago")),
        0.6, 0.64, 0.7)
    end
    if r.hours and r.lack > 0 then
      GameTooltip:AddLine(("Farming %d: about %s, worth %s at your gold per hour"):format(r.lack, PL.Duration(r.hours),
        R.Money(r.hours * PL.GoldPerHour())), 0.8, 0.82, 0.86, true)
    end
    GameTooltip:AddLine("Click: open its page", 0.6, 0.64, 0.7)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function(self)
    self.hl:Hide()
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  row:SetScript("OnClick", function(self)
    local it = self.item
    if not it or it.type ~= "row" then return end
    if IsModifiedClick("CHATLINK") then
      local link = U.ItemLink(it.r.item)
      if link and U.InsertIntoChat(link) then return end
    end
    ns.UI.Open("item", it.r.item)
  end)
  return row
end

local function showRowParts(row, isRow)
  for _, key in ipairs({ "name", "need", "have", "cost", "why" }) do row.cols[key]:SetShown(isRow) end
  row.check:SetShown(isRow)
  if not isRow then row.tag:Hide() end
  row.group:SetShown(not isRow)
  row.groupCount:SetShown(not isRow)
end

local function updateRow(row, it, view)
  row.hl:Hide()
  if it.type == "group" then
    showRowParts(row, false)
    row.line:Show()
    row.group:SetText(it.label:upper())
    -- the count sits after the label: measured, nothing hangs from the font string
    row.groupCount:ClearAllPoints()
    row.groupCount:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 20 + math.ceil(row.group:GetUnboundedStringWidth()) + 8, 6)
    row.groupCount:SetText(it.count)
    T.SetColor(row.group, VERDICT_COLOR[it.key] or C.dim)
    return
  end
  showRowParts(row, true)
  row.line:Show()
  local r = it.r
  local text, known = itemText(r.item, 14)
  if not known then U.WhenItemLoaded(r.item, function() view:QueueRefresh() end) end
  if r.skill then text = text .. U.Color(C.dim.hex, "  (" .. r.skill .. ")") end
  row.cols.name:SetText(text)
  row.cols.need:SetText(r.need)
  local have = math.max(R.Have(r.item), r.have)   -- all you have, past what the list needs too
  row.cols.have:SetText(have)
  T.SetColor(row.cols.have, (have >= r.need and C.green) or (have == 0 and C.dim) or C.num)
  row.cols.cost:SetText(r.cost and r.lack > 0 and R.Money(r.cost) or (r.lack > 0 and U.Color(C.dim.hex, "?") or ""))
  row.tag:Set(it.verdict, false, VERDICT_COLOR[r.group])
  row.cols.why:SetText(r.done and "you have enough" or (r.why or ""))
  row.check:SetState(r.checked, r.done)
  local dim = (r.checked or r.done) and 0.45 or 1
  for _, key in ipairs({ "name", "need", "have", "cost", "why" }) do row.cols[key]:SetAlpha(dim) end
  row.tag:SetAlpha(dim)
end

---------------------------------------------------------------------------------------------------------------------
-- Gold per hour, in the window's title bar
---------------------------------------------------------------------------------------------------------------------
local function makeGoldBox(win)
  local f = CreateFrame("Frame", nil, win.head)
  f:SetSize(220, 28)
  f:SetPoint("RIGHT", win.head, "RIGHT", -50, 0)
  local box = CreateFrame("EditBox", nil, f)
  box:SetSize(76, 26)
  box:SetPoint("RIGHT", 0, 0)
  box:SetAutoFocus(false)
  box:SetMaxLetters(12)
  box:SetJustifyH("CENTER")
  box:SetFontObject(T.Font("mono", 13))
  box:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.chip)
  local label = T.Text(f, "regular", 12, C.sub)
  label:SetPoint("RIGHT", box, "LEFT", -8, 0)
  label:SetText("Your gold per hour")
  f.label, f.box = label, box

  local function show()
    box:SetText(R.MoneyText(PL.GoldPerHour()) or "")
    box:SetTextColor(PL.IsDefaultGoldPerHour() and C.muted[1] or C.accent[1],
      PL.IsDefaultGoldPerHour() and C.muted[2] or C.accent[2], PL.IsDefaultGoldPerHour() and C.muted[3] or C.accent[3])
  end
  local function commit(self)
    local v = PL.ParseMoney(self:GetText())
    if v and v > 0 then PL.SetGoldPerHour(v) end
    show()
    self:ClearFocus()
  end
  box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent); self:HighlightText() end)
  box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip); show() end)
  box:SetScript("OnEnterPressed", commit)
  box:SetScript("OnEscapePressed", function(self) show(); self:ClearFocus() end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Your gold per hour", 1, 1, 1)
    GameTooltip:AddLine("What an hour of your playing earns: 60g, 1g 50s, or just 60. The Planner buys when the AH "
      .. "costs less than the farming time is worth, and farms when it doesn't.", 0.6, 0.64, 0.7, true)
    if PL.IsDefaultGoldPerHour() then GameTooltip:AddLine("Not set yet: 50g is a guess.", 0.88, 0.71, 0.3, true) end
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
  -- Never over the tabs: with less room the label gets short ("Gold / h"), then goes (the box's tooltip says it).
  local LABELS = { { "Your gold per hour", 112 }, { "Gold / h", 50 } }
  function f:Fit()
    local tabsRight, right = win.tabs:GetRight(), win.head:GetRight()
    if not tabsRight or not right then return end
    local room = (right - 50) - tabsRight - 16            -- from the tabs' end to the box's right edge
    local text
    for _, l in ipairs(LABELS) do
      if room >= 76 + 8 + l[2] then text = l[1] break end
    end
    label:SetText(text or "")
    label:SetShown(text ~= nil)
    box:SetShown(room >= 76)
  end
  win.head:HookScript("OnSizeChanged", function() if f:IsShown() then f:Fit() end end)
  f:SetScript("OnShow", function(self)
    self:Fit()
    C_Timer.After(0, function() if self:IsShown() then self:Fit() end end)   -- the tabs measured once their font loaded
  end)

  f.Sync = show
  show()
  return f
end

---------------------------------------------------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------------------------------------------------
local EXPLAIN = "Buy when the AH price is lower than what the farming time is worth at your gold per hour; farm when "
  .. "it isn't. Craft what you know. Bags and bank count as Have. Farm times are rough: a good spot and the best "
  .. "drop chance."
local EXPLAIN_H = 124

function V.Create(parent, win)
  local f = CreateFrame("Frame", nil, parent)
  local plan

  -- left: goals
  local left = CreateFrame("Frame", nil, f)
  left:SetPoint("TOPLEFT")
  left:SetPoint("BOTTOMLEFT")
  left:SetWidth(LEFT_W)
  T.Fill(left, C.header)
  T.Edge(left, "RIGHT", C.line)

  local goalsTitle = T.Text(left, "medium", 11, C.dim)
  goalsTitle:SetPoint("TOPLEFT", 16, -16)
  goalsTitle:SetText("PLANNED")
  local goalsCount = T.Text(left, "mono", 11, C.dim)
  goalsCount:SetPoint("TOPLEFT", left, "TOPLEFT", 82, -16)

  local explain = CreateFrame("Frame", nil, left)
  explain:SetPoint("BOTTOMLEFT", 12, 12)
  explain:SetPoint("BOTTOMRIGHT", -12, 12)
  explain:SetHeight(EXPLAIN_H)
  T.Fill(explain, C.page)
  T.Border(explain, C.line)
  local explainTitle = T.Text(explain, "medium", 11, C.dim)
  explainTitle:SetPoint("TOPLEFT", 12, -10)
  explainTitle:SetText("HOW THE VERDICT WORKS")
  local explainText = T.Text(explain, "regular", 11.5, C.sub)
  explainText:SetPoint("TOPLEFT", explain, "TOPLEFT", 12, -28)
  explainText:SetPoint("BOTTOMRIGHT", -12, 8)
  explainText:SetWordWrap(true)
  explainText:SetJustifyV("TOP")
  explainText:SetText(EXPLAIN)

  local add = K.Button(left, "+ Add an item", "ghost")
  add:SetPoint("BOTTOMLEFT", explain, "TOPLEFT", 0, 10)
  add.tooltip = "Search for an item, open it, and press Add to Planner on its page."
  add:SetScript("OnClick", function()
    win.tabs:Select("search")
    win.search:Focus()
  end)

  local view = f
  local goalList = K.List(left, GOAL_H, function(l) return makeGoalRow(l, view) end,
    function(row, info) updateGoalRow(row, info, view) end)
  -- fixed offsets above the Add goal button (12 + box + 10 + button + 8)
  local listBottom = 12 + EXPLAIN_H + 10 + 28 + 8
  goalList:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -36)
  goalList:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -1, listBottom)

  local noGoals = T.Text(left, "regular", 12.5, C.sub)
  noGoals:SetPoint("TOPLEFT", left, "TOPLEFT", 16, -44)
  noGoals:SetPoint("RIGHT", left, "RIGHT", -16, 0)
  noGoals:SetWordWrap(true)
  noGoals:SetJustifyH("LEFT")
  noGoals:SetText("Nothing planned yet. Search for an item, open it, and press Add to Planner. Its reagents show up here as "
    .. "one shopping list.")

  -- right: the shopping list
  local right = CreateFrame("Frame", nil, f)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT")
  right:SetPoint("BOTTOMRIGHT")

  local head = CreateFrame("Frame", nil, right)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(52)
  local title = T.Text(head, "semibold", 15, C.text)
  title:SetPoint("LEFT", 20, 0)
  title:SetText("Shopping list")
  local hint = T.Text(head, "regular", 12, C.sub)
  hint:SetPoint("LEFT", head, "LEFT", 140, -1)

  local ahBtn = K.Button(head, "Search AH for \"Buy\"", "default")
  ahBtn:SetPoint("RIGHT", -16, 0)
  local share = K.Button(head, "Share list in chat", "default")
  share:SetPoint("RIGHT", ahBtn, "LEFT", -8, 0)
  share.tooltip = "Put what you still need in your chat box, with real item links. You press Enter."
  hint:SetPoint("RIGHT", share, "LEFT", -12, 0)

  local colHead = CreateFrame("Frame", nil, right)
  colHead:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
  colHead:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -10, 0)
  colHead:SetHeight(26)
  T.Fill(colHead, C.header)
  T.Edge(colHead, "TOP", C.line)
  T.Edge(colHead, "BOTTOM", C.line)
  colHead.check = CreateFrame("Frame", nil, colHead)
  colHead.check:SetSize(16, 16)
  colHead.tag = CreateFrame("Frame", nil, colHead)
  colHead.tag:SetSize(64, 16)
  K.Columns(colHead, COLUMNS, 10, 20, 12)
  local heads = { name = "ITEM", need = "NEED", have = "HAVE", cost = "BUY COST", why = "WHY" }
  for key, text in pairs(heads) do
    local fs = colHead.cols[key]
    fs:SetFontObject(T.Font("medium", 11))
    T.SetColor(fs, C.dim)
    fs:SetText(text)
  end
  local verdictHead = T.Text(colHead.tag, "medium", 11, C.dim)
  verdictHead:SetPoint("LEFT")
  verdictHead:SetText("VERDICT")

  local foot = CreateFrame("Frame", nil, right)
  foot:SetPoint("BOTTOMLEFT")
  foot:SetPoint("BOTTOMRIGHT")
  foot:SetHeight(44)
  T.Edge(foot, "TOP", C.line)
  local footBuy = T.Text(foot, "regular", 12.5, C.sub)
  footBuy:SetPoint("LEFT", 20, 0)
  local footFarm = T.Text(foot, "regular", 12.5, C.sub)
  footFarm:SetPoint("RIGHT", foot, "RIGHT", -20, 0)
  footFarm:SetJustifyH("RIGHT")

  local list = K.List(right, ROW_H, function(l) return makeRow(l, view) end, function(row, it) updateRow(row, it, view) end)
  list:SetPoint("TOPLEFT", colHead, "BOTTOMLEFT", 0, 0)
  list:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 2)

  local empty = T.Text(right, "regular", 12.5, C.sub)
  empty:SetPoint("TOPLEFT", colHead, "BOTTOMLEFT", 20, -20)
  empty:SetPoint("RIGHT", right, "RIGHT", -20, 0)
  empty:SetWordWrap(true)
  empty:SetJustifyH("LEFT")

  local gold = makeGoldBox(win)
  gold:Hide()
  f.gold = gold

  local function paintAH()
    local can = PL.CanSearchAH()
    ahBtn:SetEnabled(can and plan ~= nil and #PL.Open(plan, { "buy" }) > 0)
    if not can then
      ahBtn.tooltip = "Needs Auctionator."
    elseif PL.ahOpen then
      ahBtn.tooltip = "Search the auction house for every open Buy line, with Auctionator."
    else
      ahBtn.tooltip = "Makes an Auctionator shopping list \"" .. ns.SHORT .. "\" with the open Buy lines. Search it at "
        .. "the auction house, or press this again there."
    end
  end

  function f:Refresh()
    plan = PL.Build()
    goalsCount:SetText(#plan.goals > 0 and tostring(#plan.goals) or "")
    goalList:SetData(plan.goals, true)
    noGoals:SetShown(#plan.goals == 0)

    local data = {}
    for _, g in ipairs(plan.groups) do
      data[#data + 1] = { type = "group", key = g.key, label = g.label, count = #g.rows }
      for _, r in ipairs(g.rows) do data[#data + 1] = { type = "row", r = r, verdict = g.verdict } end
    end
    list:SetData(data, true)
    if #plan.goals == 0 then
      empty:SetText("The reagents of what you plan show up here: what to craft yourself, what to buy, what to farm and what a "
        .. "vendor sells, with a verdict and why for each.")
    elseif #data == 0 then
      empty:SetText("You have everything your plan needs.")
    end
    empty:SetShown(#data == 0)
    hint:SetText((#plan.goals > 1 and "every planned item, sub-crafts broken down" or "sub-crafts broken down")
      .. (R.HasAuctionator() and "" or " · AH prices need Auctionator"))

    local t = plan.totals
    local buy = U.Color(C.text.hex, R.Money(t.buy) or "0c")
    if t.buyMissing > 0 then buy = buy .. U.Color(C.dim.hex, (" + %d without a price"):format(t.buyMissing)) end
    if (t.fees or 0) > 0 then buy = buy .. "   Crafting fees  " .. U.Color(C.text.hex, R.Money(t.fees)) end
    footBuy:SetText("To buy  " .. buy)
    footFarm:SetText("Farm time  " .. U.Color(C.text.hex, t.farmHours > 0 and ("about " .. PL.Duration(t.farmHours)) or "none"))
    share:SetEnabled(t.open > 0)
    paintAH()
    gold.Sync()
  end

  local pending = false
  function f:QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
      pending = false
      if f:IsVisible() then list:Refresh(); goalList:Refresh() end
    end)
  end

  share:SetScript("OnClick", function(self)
    ns.GoalPopup.Hide()
    ns.SharePopup.Toggle(self, "plan", 0)
  end)
  ahBtn:SetScript("OnClick", function()
    if not plan then return end
    local ok, msg = PL.SearchAH(plan)
    ns.Print(ok and msg or ("|cffff6060" .. msg .. "|r"))
  end)

  -- rebuilt when something it shows changes, only while it is on screen; opening the tab rebuilds it anyway
  local function changed() if f:IsVisible() then f:Refresh() end end
  ns.Listen("GOALS_CHANGED", changed)
  ns.Listen("PLAN_CHANGED", changed)
  ns.Listen("KNOWN_CHANGED", changed)
  ns.Listen("AH_CHANGED", function() if f:IsVisible() then paintAH() end end)
  ns.On("BAG_UPDATE_DELAYED", changed)
  ns.On("SKILL_LINES_CHANGED", changed)
  ns.Listen("INVENTORY_CHANGED", changed)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and api.RegisterForDBUpdate then pcall(api.RegisterForDBUpdate, ns.KEY .. "Planner", changed) end

  ns.Listen("RELAYOUT", changed)
  f:SetScript("OnShow", function() f:Refresh() end)
  return f
end
