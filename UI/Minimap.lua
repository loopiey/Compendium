-- Minimap button, made with the standard minimap button library (LibDBIcon), so button bars and collectors
-- (OneForAll, EllesmereUI, Leatrix...) find it, plus the entry in the game's addon menu by the minimap.
-- Left-click opens or closes the window, right-click the Planner. /db minimap on|off.
local _, ns = ...

local MM = {}
ns.MinimapButton = MM

local NAME = ns.KEY   -- the button is LibDBIcon10_TomeOfForever
local ICON = ns.PATH .. "Media\\Minimap.tga"
local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBI = LibStub and LibStub("LibDBIcon-1.0", true)

local function settings()
  ns.db.minimap = ns.db.minimap or {}
  local m = ns.db.minimap
  if m.minimapPos == nil and m.angle then m.minimapPos = m.angle end   -- 0.4.0's own button kept degrees here
  m.angle = nil
  return m
end

local function tooltipLines(tt)
  tt:AddLine(ns.NAME, 0.88, 0.71, 0.3)
  tt:AddLine("Left-click: open or close", 1, 1, 1)
  tt:AddLine("Right-click: Planner", 1, 1, 1)
end

local function click(button)
  if button == "RightButton" then
    local win = ns.UI.Window()
    if win and win:IsShown() and win.tabs.selected == "planner" then win:Hide() else ns.UI.ShowPlanner() end
  else
    ns.UI.Toggle()
  end
end

local function button()
  return DBI and (DBI.GetMinimapButton and DBI:GetMinimapButton(NAME) or _G["LibDBIcon10_" .. NAME])
end

-- Some UI packs run two button managers at once (EllesmereUI Minimap and the OneForAll bar). One can hide the
-- button or make it see-through after the other moved it into its bar. While it sits in a named bar that isn't
-- the minimap, keep it shown and opaque, unless /db minimap off hid it. Hooks only: no timers.
local function inButtonBar(b)
  local p = b:GetParent()
  local name = p and p.GetName and p:GetName()
  return type(name) == "string" and not name:find("^Minimap") and not name:find("^MiniMap")
end

local function protect(b)
  if not b or b.compendiumProtected then return end
  b.compendiumProtected = true
  local busy, hookedBar
  local function fix()
    if busy or settings().hide or not inButtonBar(b) then return end
    busy = true
    if not b:IsShown() then b:Show() end
    if b:GetAlpha() < 1 then b:SetAlpha(1) end
    busy = false
  end
  local function moved()
    local p = b:GetParent()
    if not hookedBar and p and p ~= Minimap and p.HookScript and inButtonBar(b) then
      hookedBar = true
      p:HookScript("OnShow", fix)
    end
    fix()
  end
  hooksecurefunc(b, "Hide", fix)
  hooksecurefunc(b, "Show", fix)
  hooksecurefunc(b, "SetAlpha", fix)
  hooksecurefunc(b, "SetParent", moved)   -- a bar collecting it
  MM.fix = moved
  moved()
end

function MM.SetShown(shown)
  settings().hide = not shown or nil
  if not DBI then return end
  if shown then DBI:Show(NAME) else DBI:Hide(NAME) end
  if shown and MM.fix then MM.fix() end
end

-- where the button is: for /db minimap
function MM.Status()
  if not (LDB and DBI) then return "the minimap library did not load" end
  local b = button()
  if not b then return "not made yet" end
  local p = b:GetParent()
  return (b:IsShown() and "shown" or "hidden") .. ", inside " .. tostring(p and p.GetName and p:GetName() or "no frame")
end

ns.Listen("LOADED", function()
  if ns.disabled or not (LDB and DBI) or DBI:IsRegistered(NAME) then return end
  local obj = LDB:NewDataObject(NAME, {
    type = "launcher",
    text = ns.NAME,
    icon = ICON,
    OnClick = function(_, b) click(b) end,
    OnTooltipShow = function(tt) tooltipLines(tt); tt:AddLine("Drag: move this button", 0.6, 0.64, 0.7) end,
  })
  DBI:Register(NAME, obj, settings())
  -- button managers collect after login: protect it then
  if IsLoggedIn and IsLoggedIn() then protect(button()) else ns.On("PLAYER_LOGIN", function() protect(button()) end) end
end)

-- the game's addon menu next to the minimap (## AddonCompartmentFunc in the toc)
function TomeOfForever_OnCompartmentClick(_, b) click(b) end
function TomeOfForever_OnCompartmentEnter(_, frame)
  GameTooltip:SetOwner(frame, "ANCHOR_LEFT"); tooltipLines(GameTooltip); GameTooltip:Show()
end
function TomeOfForever_OnCompartmentLeave() GameTooltip:Hide() end
