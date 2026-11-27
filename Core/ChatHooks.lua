-- Chat: modifier-click an item or quest link to open it here, and "Answer with Compendium" on a chat name.
-- Post-hooks only (hooksecurefunc, Menu.ModifyMenu); no Blizzard frame gets a new script.
local _, ns = ...

local U = ns.Util

local MOD_DOWN = {
  SHIFT = IsShiftKeyDown,
  ALT = IsAltKeyDown,
  CTRL = IsControlKeyDown,
}

local function onItemRef(link)
  if ns.disabled or type(link) ~= "string" or not U.Readable(link) then return end
  local down = MOD_DOWN[ns.db and ns.db.openModifier or "SHIFT"]
  if not down or not down() then return end
  -- Shift-click with the chat box open puts the link in chat: Blizzard did that, leave it be.
  if ns.db.openModifier == "SHIFT" and U.ActiveChatBox() then return end
  local kind, id = link:match("^(%a+):(%d+)")
  id = tonumber(id)
  if not id then return end
  if kind == "item" then
    ns.UI.Open("item", id)
  elseif kind == "quest" and ns.Data.Exists("quest", id) then
    ns.UI.Open("quest", id)
  end
end

ns.Listen("LOADED", function()
  if SetItemRef then hooksecurefunc("SetItemRef", onItemRef) end

  if Menu and Menu.ModifyMenu then
    Menu.ModifyMenu("MENU_UNIT_FRIEND", function(_, root, context)
      if ns.disabled or not ns.db.answerMenu or type(context) ~= "table" then return end
      local name, server = context.name, context.server
      if not name or not U.Readable(name) or not U.Readable(server) then return end
      if server and server ~= "" then name = name .. "-" .. server end
      root:CreateDivider()
      root:CreateButton("Answer with " .. ns.NAME, function()
        ns.Share.answerTo = name
        ns.UI.Answer(name)
      end)
    end)
  end
end)
