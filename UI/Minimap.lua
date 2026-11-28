-- Minimap button: left-click opens or closes the window, right-click the Planner. Drag it around the minimap
-- edge (it snaps to the edge when you let go). /db minimap on|off. Also a LibDataBroker launcher when a broker
-- display is installed.
local _, ns = ...

local MM = {}
ns.MinimapButton = MM

local ICON = ns.PATH .. "Media\\Minimap"
local btn

local function settings()
  ns.db.minimap = ns.db.minimap or {}
  return ns.db.minimap
end

-- angle in degrees -> a spot on the minimap's edge (round or square)
local function place()
  local a = math.rad(settings().angle or 205)
  local x, y = math.cos(a), math.sin(a)
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  if shape == "SQUARE" then
    local m = math.max(math.abs(x), math.abs(y))
    x, y = x / m, y / m
  end
  local rx, ry = Minimap:GetWidth() / 2 + 8, Minimap:GetHeight() / 2 + 8
  if shape == "SQUARE" then rx, ry = rx - 6, ry - 6 end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x * rx, y * ry)
end

local function tooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetText(ns.NAME, 0.88, 0.71, 0.3)
  GameTooltip:AddLine("Left-click: open or close", 1, 1, 1)
  GameTooltip:AddLine("Right-click: Planner", 1, 1, 1)
  GameTooltip:AddLine("Drag: move around the minimap", 0.6, 0.64, 0.7)
  GameTooltip:Show()
end

local function onClick(_, button)
  if button == "RightButton" then
    local win = ns.UI.Window()
    if win and win:IsShown() and win.tabs.selected == "planner" then win:Hide() else ns.UI.ShowPlanner() end
  else
    ns.UI.Toggle()
  end
end

local function build()
  btn = CreateFrame("Button", ns.NAME .. "MinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetMovable(true)
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(20, 20)
  bg:SetPoint("CENTER")
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  local mask = btn:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(icon)
  icon:AddMaskTexture(mask)
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")

  btn:SetScript("OnClick", onClick)
  btn:SetScript("OnEnter", tooltip)
  btn:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
  -- dragging moves it freely; letting go snaps it to the edge at that angle (no per-frame code)
  btn:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:StartMoving()
  end)
  btn:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local mx, my = Minimap:GetCenter()
    local bx, by = self:GetCenter()
    if mx and bx then
      settings().angle = math.floor(math.deg((math.atan2 or math.atan)(by - my, bx - mx)) + 0.5) % 360
    end
    place()
  end)
  place()
end

function MM.SetShown(shown)
  settings().hide = not shown or nil
  if shown and not btn then build() end
  if btn then btn:SetShown(shown) end
end

-- a launcher for LibDataBroker displays (Titan, ElvUI data texts...), when one is installed
local function broker()
  local stub = _G.LibStub
  local ldb = stub and stub("LibDataBroker-1.1", true)
  if not ldb then return end
  ldb:NewDataObject(ns.NAME, {
    type = "launcher",
    label = ns.NAME,
    icon = ICON,
    OnClick = onClick,
    OnTooltipShow = function(tt)
      tt:AddLine(ns.NAME, 0.88, 0.71, 0.3)
      tt:AddLine("Left-click: open or close", 1, 1, 1)
      tt:AddLine("Right-click: Planner", 1, 1, 1)
    end,
  })
end

ns.Listen("LOADED", function()
  if ns.disabled then return end
  if not settings().hide then build() end
  pcall(broker)
end)
