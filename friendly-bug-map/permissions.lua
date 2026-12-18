local L = require("ui-text").get
local Permissions = {}

function Permissions.allowed(grant, player)
  if not grant or grant.admins and not player.admin then return false end
  return not grant.players or grant.players[player.name] == true
end

function Permissions.build(grid, grant)
  local names = {}
  for name in pairs(grant.players or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  local hint = L("order-players-help")
  grid.add { type = "label", caption = L("order-players"), tooltip = hint }
  local field = grid.add {
    type = "textfield",
    name = "allowlist",
    text = table.concat(names, ", "),
    tooltip = hint,
  }
  field.style.width = 202
end

function Permissions.read(grid, grant)
  local text = grid.allowlist.text
  if not text:find("%S") then return end
  local names, count = {}, 0
  for part in (text .. ","):gmatch("(.-),") do
    local name = part:match("^%s*(.-)%s*$")
    count = count + 1
    if count > 64 or name == "" or not game.get_player(name) then return L("order-player-error") end
    names[name] = true
  end
  grant.players = names
end

return Permissions
