local Text = require("ui-text")
local L = Text.get
local Summary = {}

local function grant(r, g, title)
  if not g then return L("grant-off", title) end
  local directions = {}
  if g.forward then directions[1] = L("grant-direction", r.receiver, r.source) end
  if g.reverse then directions[#directions + 1] = L("grant-direction", r.source, r.receiver) end
  local access = L(g.admins and "grant-admins" or "grant-all")
  local view = L(g.remote and "grant-remote" or "grant-local")
  local limits = L("grant-limits", g.limit, g.range, g.cooldown)
  local actions = {}
  if g.move then actions[#actions + 1] = L("orders-move") end
  if g.attack then actions[#actions + 1] = L("orders-attack") end
  local detail = g.destination and L("grant-destination", g.destination)
    or L("grant-time", Text.join(actions, " / "), g.duration)
  return Text.join(
    { title, Text.join(directions, "  ·  "), L("pair", access, view), detail, limits },
    "\n"
  )
end

function Summary.active(r)
  return r.enabled and game.forces[r.source] and game.forces[r.receiver]
end

function Summary.describe(r, page)
  local outputs = {}
  for _, key in ipairs({ "marker", "discover", "refresh" }) do
    if r[key] then outputs[#outputs + 1] = L("output-" .. key) end
  end
  local route = L("summary-route", r.source, r.two and "↔" or "→", r.receiver)
  local status = L(Summary.active(r) and "summary-enabled" or "summary-inactive")
  local lines =
    { L("pair", route, status), #outputs > 0 and Text.join(outputs, "  ·  ") or L("idle-outputs") }
  if not page then
    local units = r.entity_override and L("custom-units") or L("inherited-units")
    local surfaces = r.surface_override and L("custom-surfaces", r.mode, r.surfaces)
      or L("inherited-surfaces")
    lines[#lines + 1] = L("review-scope", r.radius, units, surfaces)
  end
  if page ~= "traitors" then lines[#lines + 1] = grant(r, r.orders, L("tab-orders")) end
  if page ~= "commands" then lines[#lines + 1] = grant(r, r.traitor, L("tab-traitor")) end
  return Text.join(lines, "\n\n")
end

return Summary
