-- The Welcome page (the window's name in the title bar): shown the first time the window opens on this account.
-- What TOF does, as cards that lead to its tabs; reminders (no AH scan today, mail about to run out); tips.
local _, ns = ...

local T, K = ns.Theme, ns.Kit
local C = T.C
local W = {}
ns.Welcome = W

W.CURSEFORGE = "https://www.curseforge.com/wow/addons/tome-of-forever"
W.GITHUB = "https://github.com/loopiey/TomeOfForever"
W.LINKS = { { "CurseForge", W.CURSEFORGE }, { "GitHub", W.GITHUB } }
W.ISSUES = W.GITHUB .. "/issues"

-- the versions a bug report needs
function W.Versions()
  local version, build = GetBuildInfo()
  return ("Tome of Forever %s, WoW %s (%s)"):format(ns.VERSION or "?", tostring(version or "?"), tostring(build or "?"))
end

local CARDS = {
  { tab = "search", icon = ns.ICONS.search, title = "Search",
    text = "Any item, NPC, object or quest: who drops it, who sells it, what it's made from." },
  { tab = "planner", icon = ns.ICONS.planner, title = "Planner",
    text = "Everything you want to make as one shopping list: craft it, buy it or farm it." },
  { tab = "bank", icon = ns.ICONS.bank, title = "Inventory",
    text = "Bags, bank and mail of every character, from anywhere." },
  { tab = "chars", icon = ns.ICONS.chars, title = "Characters",
    text = "Gold, professions, lockouts, attunements and reputations of each character." },
  { tab = "prices", icon = ns.ICONS.prices, title = "Prices",
    text = "Every Auctionator scan, kept. Each item's price against its average." },
  { tab = "settings", icon = ns.ICONS.settings, title = "Settings",
    text = "Map pins, chat links, tooltips, reminders, guild sharing, AH prices." },
  { link = W.LINKS, icon = ns.ICONS.links, title = "Updates",
    text = "New versions of Tome of Forever, on CurseForge and GitHub." },
  { bug = true, icon = ns.ICONS.bug, title = "Report a bug",
    text = "Where to report it, and your versions to paste in." },
}

local GAP, CARD_H, MAX_W = 12, 96, 1000
local function columns(w) return w >= 920 and 4 or 3 end
local LINE_H, MAX_REMINDERS = 22, 6

-- A link to copy: addons can't open a browser, so the link sits selected in a box for Ctrl+C. TOF's own box, not
-- one of Blizzard's popups (those are shared by the whole interface; an addon showing one can be blamed later for
-- what Blizzard's next popup does).
local linkBox
local ROW = 36
-- links: a link, or { { label, link }, ... } (one box each); title: the box's name (the card's)
function W.ShowLink(links, title)
  if type(links) == "string" then links = { { nil, links } } end
  if not linkBox then
    local name = ns.KEY .. "LinkBox"
    local f = CreateFrame("Frame", name, UIParent)
    f:SetWidth(480)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    T.Fill(f, C.panel)
    T.Border(f, C.border)
    f.title = T.Text(f, "semibold", 13, C.text)
    f.title:SetPoint("TOPLEFT", 16, -14)
    local close = K.IconButton(f, "close", 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    f.rows = {}
    table.insert(UISpecialFrames, name)   -- Escape closes it
    linkBox = f
  end
  local f = linkBox
  for i, l in ipairs(links) do
    local r = f.rows[i]
    if not r then
      r = {}
      r.label = T.Text(f, "medium", 12, C.num)
      r.label:SetPoint("TOPLEFT", 16, -(42 + (i - 1) * ROW) - 7)
      local box = CreateFrame("EditBox", nil, f)
      box:SetPoint("TOPLEFT", 104, -(42 + (i - 1) * ROW))
      box:SetPoint("RIGHT", -16, 0)
      box:SetHeight(28)
      box:SetAutoFocus(false)
      box:SetFontObject(T.Font("mono", 12))
      box:SetTextColor(C.text[1], C.text[2], C.text[3])
      box:SetTextInsets(8, 8, 0, 0)
      T.Fill(box, C.input)
      box.edges = T.Border(box, C.chip)
      box:SetScript("OnEscapePressed", function() f:Hide() end)
      box:SetScript("OnEnterPressed", function() f:Hide() end)
      box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent); self:HighlightText() end)
      box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip); self:HighlightText(0, 0) end)
      box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(self.link); self:HighlightText() end end)
      r.box = box
      f.rows[i] = r
    end
    r.label:SetText(l[1] or "")
    r.box.link = l[2]
    r.box:SetText(l[2])
    r.label:Show()
    r.box:Show()
  end
  for i = #links + 1, #f.rows do f.rows[i].label:Hide(); f.rows[i].box:Hide() end
  f.title:SetText(title or ns.NAME)
  f:SetHeight(42 + #links * ROW + 10)
  f.box = f.rows[1].box
  f:SetFrameStrata(ns.UI.PopupStrata())   -- above the window, whichever layer it is on (it shares the map's)
  f:Show()
  f.rows[1].box:SetFocus()
  f.rows[1].box:HighlightText()
end

-- What is worth a look today: { icon, text, tab }
function W.Reminders()
  local out = {}
  if Auctionator and ns.Prices and not ns.Prices.ScannedToday() then
    out[#out + 1] = { icon = ns.ICONS.prices, text = "No AH scan today.", tab = "prices" }
  end
  for _, r in ipairs(ns.Cooldowns.Ready()) do
    local hex = ns.Util.ClassHex(r.class)
    local who = hex and ns.Util.Color(hex, r.name) or r.name
    local what = #r.recipes == 1 and r.recipes[1] or (table.concat(r.recipes, ", ", 1, #r.recipes - 1) .. " and " .. r.recipes[#r.recipes])
    out[#out + 1] = { icon = ns.Pages.SkillIcon(r.skill) or ns.ICONS.planner, text = what .. " ready on " .. who .. "." }
  end
  for _, h in ipairs(ns.Alerts.Today()) do
    out[#out + 1] = { icon = ns.Util.ItemIcon(h.id), open = { "item", h.id },
      text = ("%s at %s on the %s (alert %s)."):format(ns.Recipes.ItemName(h.id) or ("Item " .. h.id), ns.Recipes.Money(h.price),
        ns.Prices.LABEL[h.market] or "AH", ns.Recipes.Money(h.target)) }
  end
  for _, c in ipairs(ns.Inventory.Characters()) do
    local rec = c.record
    if rec.mailExpires and rec.mail and next(rec.mail) then
      local days = math.floor((rec.mailExpires - time()) / 86400)
      if days <= 3 then
        local hex = ns.Util.ClassHex(rec.class)
        local who = hex and ns.Util.Color(hex, c.name) or c.name
        out[#out + 1] = { icon = ns.ICONS.bank, tab = "bank", text = days <= 0 and ("Mail on " .. who .. " runs out today.")
          or (("Mail on %s runs out in %d day%s."):format(who, days, days == 1 and "" or "s")) }
      end
    end
  end
  return out
end

-- At login (not on a reload) the reminders go to chat too. Settings: Reminders.
function W.LoginReminders() return not (ns.db and ns.db.loginRemindersOff) end
ns.Listen("LOADED", function()
  ns.On("PLAYER_ENTERING_WORLD", function(_, initial)
    if not (initial and W.LoginReminders()) then return end
    for i, r in ipairs(W.Reminders()) do
      if i <= MAX_REMINDERS then ns.Print(r.text) end
    end
  end)
end)

-- onPick(tab): a card or a reminder was clicked
function W.Create(parent, onPick)
  local f = CreateFrame("Frame", nil, parent)
  f:Hide()

  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetSize(64, 64)
  logo:SetTexture(ns.ICONS.welcome)
  local title = T.Text(f, "semibold", 24, C.text)
  title:SetText(ns.NAME)
  local sub = T.Text(f, "regular", 13, C.sub)
  sub:SetText("WoW Forever's database, without leaving the game.")

  local cards = {}
  for i, spec in ipairs(CARDS) do
    local card = CreateFrame("Button", nil, f)
    card:SetHeight(CARD_H)
    card.bg = T.Fill(card, C.panel)
    card.edges = T.Border(card, C.border)
    card.icon = K.IconBox(card, 40)
    card.icon:SetPoint("TOPLEFT", 14, -14)
    card.icon:SetTexture(spec.icon)
    card.title = T.Text(card, "semibold", 14, C.text)
    card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 12, -1)
    card.title:SetText(spec.title)
    card.text = T.Text(card, "regular", 12, C.sub)
    card.text:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -5)
    card.text:SetPoint("RIGHT", -14, 0)
    card.text:SetJustifyH("LEFT")
    card.text:SetJustifyV("TOP")
    card.text:SetWordWrap(true)
    card.text:SetText(spec.text)
    card:SetScript("OnEnter", function(self)
      T.SetBorder(self.edges, C.accent)
      T.SetColor(self.title, C.accentHi)
    end)
    card:SetScript("OnLeave", function(self)
      T.SetBorder(self.edges, C.border)
      T.SetColor(self.title, C.text)
    end)
    card:SetScript("OnClick", function()
      if spec.bug then
        W.ShowLink({ { "Report", W.ISSUES }, { "Versions", W.Versions() } }, spec.title)
      elseif spec.link then
        W.ShowLink(spec.link, spec.title)
      else
        onPick(spec.tab, spec)
      end
    end)
    cards[i] = card
  end

  -- reminders: a line each, click to go there
  local remindHead = T.Text(f, "medium", 11, C.dim)
  remindHead:SetText("REMINDERS")
  local lines = {}
  for i = 1, MAX_REMINDERS do
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(LINE_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT")
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.text = T.Text(b, "regular", 12.5, C.num)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT")
    b.text:SetJustifyH("LEFT")
    b:SetScript("OnEnter", function(self) T.SetColor(self.text, C.accentHi) end)
    b:SetScript("OnLeave", function(self) T.SetColor(self.text, C.num) end)
    b:SetScript("OnClick", function(self)
      if self.open then ns.UI.Open(self.open[1], self.open[2]) elseif self.tab then onPick(self.tab, {}) end
    end)
    b:Hide()
    lines[i] = b
  end
  local shown = 0

  local tips = T.Text(f, "regular", 12, C.dim)
  tips:SetJustifyH("CENTER")
  tips:SetWordWrap(true)

  local function layout()
    local w = math.min(f:GetWidth() - 40, MAX_W)
    if w <= 0 then return end
    local COLS = columns(w)
    local rows = math.ceil(#cards / COLS)
    local cardsH = rows * CARD_H + (rows - 1) * GAP
    local remindH = shown > 0 and (20 + shown * LINE_H + 8) or 0
    local total = 64 + 14 + 30 + 22 + 28 + cardsH + 24 + remindH + 36
    local top = math.max(16, (f:GetHeight() - total) / 2)
    logo:ClearAllPoints()
    logo:SetPoint("TOP", f, "TOP", 0, -top)
    title:ClearAllPoints()
    title:SetPoint("TOP", logo, "BOTTOM", 0, -14)
    sub:ClearAllPoints()
    sub:SetPoint("TOP", title, "BOTTOM", 0, -8)
    local cw = (w - GAP * (COLS - 1)) / COLS
    local left = (f:GetWidth() - w) / 2
    local y = top + 64 + 14 + 30 + 22 + 28
    for i, card in ipairs(cards) do
      local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
      local inRow = math.min(COLS, #cards - row * COLS)          -- a last row that isn't full sits in the middle
      local shift = (COLS - inRow) * (cw + GAP) / 2
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", f, "TOPLEFT", left + shift + col * (cw + GAP), -(y + row * (CARD_H + GAP)))
      card:SetWidth(cw)
    end
    y = y + cardsH + 24
    remindHead:SetShown(shown > 0)
    if shown > 0 then
      remindHead:ClearAllPoints()
      remindHead:SetPoint("TOPLEFT", f, "TOPLEFT", left, -y)
      y = y + 20
      for i = 1, shown do
        local b = lines[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", left, -(y + (i - 1) * LINE_H))
        b:SetWidth(w)
      end
      y = y + shown * LINE_H + 8
    end
    tips:ClearAllPoints()
    tips:SetPoint("TOP", f, "TOP", 0, -y)
    tips:SetWidth(w)
  end

  function f:Refresh()
    local list = W.Reminders()
    shown = math.min(#list, MAX_REMINDERS)
    for i, b in ipairs(lines) do
      local r = list[i]
      if i <= shown and r then
        b.icon:SetTexture(r.icon)
        b.text:SetText(r.text)
        b.tab, b.open = r.tab, r.open
        b:Show()
      else
        b:Hide()
      end
    end
    local key = GetBindingKey and GetBindingKey("TOMEOFFOREVER_LOOKUP")
    local keyText = key and ((GetBindingText and GetBindingText(key) or key) .. " looks up the item under your mouse")
      or "Set a key to look up the item under your mouse: Options, Keybindings, AddOns, Tome of Forever"
    tips:SetText("/tof opens this window  ·  Shift-click a link in chat to open it here\n" .. keyText)
    layout()
  end

  f:SetScript("OnSizeChanged", layout)
  f:SetScript("OnShow", function(self)
    self:Refresh()
    C_Timer.After(0, function() if self:IsVisible() then layout() end end)   -- sized on the next frame
  end)
  return f
end
