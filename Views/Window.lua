-- The main window. Built the first time it opens; until then nothing but this file's functions exist.
local _, ns = ...

local T, K = ns.Theme, ns.Kit
local UI = {}
ns.UI = UI

local win

local function build()
  ns.db.window = ns.db.window or {}
  win = K.Window(ns.NAME .. "MainWindow", {
    title = ns.NAME, width = 1040, height = 660, minWidth = 820, minHeight = 480, save = ns.db.window,
  })
  win.hint:SetText("/db")

  win.tabs:Add("search", "Search")
  win.tabs:Select("search")

  win.search = ns.SearchView.Create(win.body)
  win.search:SetPoint("TOPLEFT")
  win.search:SetPoint("BOTTOMLEFT")
  win.search:SetWidth(330)

  win.detail = ns.DetailView.Create(win.body)
  win.detail:SetPoint("TOPLEFT", win.search, "TOPRIGHT", 0, 0)
  win.detail:SetPoint("BOTTOMRIGHT")

  win:SetScript("OnShow", function()
    ns.Index.Build()
    win.search:OnWindowShown()
    -- once drawn, size text-sized widgets again and lay out: a font still loading measures 0 on the first frame
    C_Timer.After(0, function()
      K.RemeasureAll()
      ns.Fire("RELAYOUT")
    end)
  end)
  win:SetScript("OnHide", function()
    if ns.SharePopup then ns.SharePopup.Hide() end
    if ns.GoalPopup then ns.GoalPopup.Hide() end
  end)
end

local function ready()
  if ns.disabled then
    ns.Print("is disabled: " .. tostring(ns.disabled))
    return false
  end
  if not win then build() end
  return true
end

function UI.Window() return win end

function UI.Toggle()
  if not ready() then return end
  win:SetShown(not win:IsShown())
end

function UI.Show()
  if not ready() then return end
  win:Show()
end

-- Open a page: kind "item", "npc", "object" or "quest".
function UI.Open(kind, id)
  if not ready() then return end
  win:Show()
  win.detail:ShowPage(kind, id, true)
end

function UI.Search(text)
  if not ready() then return end
  win:Show()
  win.search:SetQuery(text)
end

-- From the chat name menu: answer a whisper. Share then defaults to whispering them.
function UI.Answer(name)
  if not ready() then return end
  win:Show()
  win.search:SetAnswering(name)
  win.search:Focus()
end
