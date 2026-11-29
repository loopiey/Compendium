-- The start page: shown the first time the window opens on this account, and again from the book in the title bar.
-- What TOF does, as cards that lead to its tabs.
local _, ns = ...

local T, K = ns.Theme, ns.Kit
local C = T.C
local W = {}
ns.Welcome = W

local CARDS = {
  { tab = "search", icon = "Interface\\Icons\\INV_Misc_Spyglass_02", title = "Search",
    text = "Any item, NPC, object or quest: who drops it and how often, who sells it, what it is made from." },
  { tab = "planner", icon = "Interface\\Icons\\INV_Misc_Note_01", title = "Planner",
    text = "Everything you want to make as one shopping list: craft it, buy it or farm it." },
  { tab = "bank", icon = "Interface\\Icons\\INV_Misc_Bag_08", title = "Bank",
    text = "Bags, bank and mail of every character, from anywhere." },
  { tab = "prices", icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "Prices",
    text = "Every Auctionator scan, kept. Each item's price against its average." },
  { tab = "search", icon = "Interface\\Icons\\INV_Misc_Map_01", title = "Map",
    text = "Show on map on any page: where it drops, who sells it, where a quest starts." },
  { tab = "settings", icon = "Interface\\Icons\\Trade_Engineering", title = "Settings",
    text = "Map pins, chat links, guild sharing, AH prices, keys." },
}

local COLS, GAP, CARD_H, MAX_W = 3, 12, 92, 780

-- onPick(tab): a card was clicked
function W.Create(parent, onPick)
  local f = CreateFrame("Frame", nil, parent)
  f:Hide()

  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetSize(64, 64)
  logo:SetTexture(ns.PATH .. "Media\\Icon")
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
    card:SetScript("OnClick", function() onPick(spec.tab, spec) end)
    cards[i] = card
  end

  local tips = T.Text(f, "regular", 12, C.dim)
  tips:SetJustifyH("CENTER")
  tips:SetWordWrap(true)

  local function layout()
    local w = math.min(f:GetWidth() - 40, MAX_W)
    if w <= 0 then return end
    local rows = math.ceil(#cards / COLS)
    local total = 64 + 14 + 30 + 22 + 28 + rows * CARD_H + (rows - 1) * GAP + 28 + 36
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
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", f, "TOPLEFT", left + col * (cw + GAP), -(y + row * (CARD_H + GAP)))
      card:SetWidth(cw)
    end
    tips:ClearAllPoints()
    tips:SetPoint("TOP", f, "TOP", 0, -(y + rows * CARD_H + (rows - 1) * GAP + 24))
    tips:SetWidth(w)
  end

  function f:Refresh()
    local key = GetBindingKey and GetBindingKey("TOMEOFFOREVER_LOOKUP")
    local keyText = key and ((GetBindingText and GetBindingText(key) or key) .. " looks up the item under your mouse")
      or "Set a key to look up the item under your mouse: Options, Keybindings, AddOns, Tome of Forever"
    tips:SetText("/tof opens this window  ·  Shift-click a link in chat to open it here\n" .. keyText
      .. "\nThe book in the title bar brings this page back.")
    layout()
  end

  f:SetScript("OnSizeChanged", layout)
  f:SetScript("OnShow", function(self)
    self:Refresh()
    C_Timer.After(0, function() if self:IsVisible() then layout() end end)   -- sized on the next frame
  end)
  return f
end
