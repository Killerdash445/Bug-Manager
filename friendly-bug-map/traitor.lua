local Rules = require("rules")
local Permissions = require("permissions")
local Bridge = require("api-bridge")
local Text = require("ui-text")
local L = Text.get
local Traitor = {}
local tool = "fbm-traitor-picker"

local function holding(p)
  local stack = p.cursor_stack
  return stack and stack.valid_for_read and stack.name == tool
end

function Traitor.remove(index)
  storage.traitor_requests[index] = nil
  storage.traitor_last[index] = nil
end

function Traitor.cancel(p)
  storage.traitor_requests[p.index] = nil
  local dialog = p.gui.screen.fbm_confirm_traitor
  if dialog then dialog.destroy() end
  if holding(p) then p.cursor_stack.clear() end
end

function Traitor.init()
  storage.traitor_requests = {}
  storage.traitor_last = storage.traitor_last or {}
  for _, p in pairs(game.players) do
    Traitor.cancel(p)
  end
end

local function shares(p, r, source)
  local grant = r.traitor
  if not r.enabled or not grant then return false end
  if source == p.force.name then return false end
  return (grant.forward and r.source == source and r.receiver == p.force.name)
    or (grant.reverse and r.two and r.receiver == source and r.source == p.force.name)
end

function Traitor.destination_error(actor, source, name)
  if name ~= "traitor" and name ~= "enemy" then return L("traitor-denied") end
  local target = game.forces[name]
  if name == "traitor" then
    if target and (target ~= storage.traitor_force or #target.players > 0) then
      return L("traitor-conflict")
    end
    if not target and #game.forces >= 64 then return L("traitor-full") end
  elseif not target then
    return L("traitor-denied")
  end
  if
    name == source
    or name == actor.name
    or actor.name == "neutral"
    or (
      target
      and (
        not actor.is_enemy(target)
        or not target.is_enemy(actor)
        or actor.get_friend(target)
        or target.get_friend(actor)
      )
    )
  then
    return L("traitor-friendly", name)
  end
end

local function selection_error(p)
  if not storage.enabled then return L("updates-paused") end
  if not p.connected or p.force.get_surface_hidden(p.surface) then return L("traitor-surface") end
  if p.controller_type == defines.controllers.character and p.character and p.character.valid then
    return
  end
  if
    p.controller_type ~= defines.controllers.remote
    or p.physical_controller_type ~= defines.controllers.character
  then
    return L("traitor-character")
  end
  local permissions = p.permission_group or game.permissions.get_group(0)
  if not permissions.allows_action(defines.input_action.remote_view_surface) then
    return L("traitor-permission")
  end
end

local function claim_units(route, claimed)
  local found = false
  for _, name in ipairs(route.filter.units or {}) do
    if not claimed[name] and (route.rule.traitor.others or Rules.family(name) ~= "other") then
      claimed[name] = true
      found = true
    end
  end
  return found
end

function Traitor.available(p, label, rule)
  local lines, blocked = {}, nil
  local unavailable = selection_error(p)
  local remote_view = p.controller_type == defines.controllers.remote
  for source, routes in pairs(storage.routes) do
    local claimed
    for _, route in ipairs(routes) do
      if route.target == p.force.name and shares(p, route.rule, source) then
        local g = route.rule.traitor
        claimed = claimed or {}
        local reason = unavailable
          or (not Rules.surface(route.filter, p.surface) and L("traitor-surface"))
          or (not claim_units(route, claimed) and L("traitor-filtered"))
          or (remote_view and g.remote ~= true and L("traitor-nearby-only"))
          or Traitor.destination_error(p.force, source, g.destination)
        if Permissions.allowed(g, p) and (not rule or rule == route.rule) then
          if reason then
            blocked = blocked or L("traitor-unavailable", source, reason)
          elseif not label then
            return true
          else
            lines[#lines + 1] =
              L("traitor-scope", source, g.destination, g.range, g.limit, g.cooldown)
          end
        end
      end
    end
  end
  if #lines == 0 then return false, blocked end
  label.caption = Text.join(lines, "\n")
  return true
end

function Traitor.start(p)
  local available, reason = Traitor.available(p)
  if not available then
    p.print(reason or L("traitor-denied"))
    return
  end
  local stack = p.cursor_stack
  if not stack or stack.valid_for_read or p.cursor_ghost then
    p.print(L("traitor-empty"))
    return
  end
  if not stack.set_stack { name = tool, count = 1 } then
    p.print(L("traitor-empty"))
    return
  end
  storage.traitor_requests[p.index] = {
    revision = storage.revision,
    force = p.force.index,
    surface = p.surface.index,
    controller = p.controller_type,
  }
  p.print(L("traitor-prompt"))
  return true
end

function Traitor.cursor_changed(event)
  local req = storage.traitor_requests[event.player_index]
  if req and not req.units and not holding(game.get_player(event.player_index)) then
    storage.traitor_requests[event.player_index] = nil
  end
end

local function visible(p, position)
  return p.force.is_chunk_visible(
    p.surface,
    { math.floor(position.x / 32), math.floor(position.y / 32) }
  )
end

local function validate(p, req, entity, origin)
  if
    not entity
    or not entity.valid
    or entity.type ~= "unit"
    or entity.surface ~= p.surface
    or (req.source and req.source ~= entity.force.index)
  then
    return nil, L("traitor-gone")
  end
  local pos = entity.position
  if not visible(p, pos) then return nil, L("traitor-visibility") end
  local source = entity.force.name
  local dx, dy = origin.x - pos.x, origin.y - pos.y
  local grant
  for _, route in ipairs(storage.routes[source] or {}) do
    if
      route.target == p.force.name
      and shares(p, route.rule, source)
      and Rules.surface(route.filter, entity.surface)
      and Rules.entity(route.filter, entity)
      and (route.rule.traitor.others or Rules.family(entity.name) ~= "other")
    then
      grant = route.rule.traitor
      break
    end
  end
  if not Permissions.allowed(grant, p) or req.grant and req.grant ~= grant then
    return nil, L("traitor-denied")
  end
  local remote_view = req.controller == defines.controllers.remote
  if remote_view and grant.remote ~= true then return nil, L("traitor-denied") end
  if dx * dx + dy * dy > grant.range ^ 2 then
    return nil, L(remote_view and "traitor-remote-range" or "traitor-range", grant.range)
  end
  local last = storage.traitor_last[p.index]
  if last and game.tick < last + grant.cooldown * 60 then
    return nil, L("traitor-wait", math.ceil((last + grant.cooldown * 60 - game.tick) / 60))
  end
  local result = Bridge.call("get_unit", entity.unit_number)
  if result.ok then
    if result.unit.reserved ~= false then return nil, L("traitor-reserved") end
  elseif result.error ~= "unit_not_found" then
    return nil, L("traitor-unverified")
  end
  return grant
end

local function check_selection(p, req, units)
  if
    not storage.enabled
    or req.revision ~= storage.revision
    or req.force ~= p.force.index
    or req.surface ~= p.surface.index
    or req.controller ~= p.controller_type
  then
    return nil, L("traitor-denied")
  end
  local unavailable = selection_error(p)
  if unavailable then return nil, unavailable end
  local origin = p.position
  for _, entity in ipairs(units) do
    local grant, reason = validate(p, req, entity, origin)
    if not grant then return nil, reason end
    if #units > grant.limit then return nil, L("traitor-limit", grant.limit) end
    req.source, req.grant = entity.force.index, grant
  end
  local reason = Traitor.destination_error(p.force, units[1].force.name, req.grant.destination)
  if reason then return nil, reason end
  return req.grant
end

local function selected_units(p, event)
  local start, cursor = event.position, event.cursor_position
  local units = event.entities
  if
    not start
    or not cursor
    or math.abs(start.x - cursor.x) > 0.2
    or math.abs(start.y - cursor.y) > 0.2
  then
    return units
  end
  if #units == 1 then return units end
  if #units == 0 then
    if not visible(p, cursor) then return {} end
    units = event.surface.find_entities_filtered { position = cursor, type = "unit", limit = 2 }
  end
  if #units == 1 then return units end
  for _, unit in ipairs(units) do
    if unit == p.selected then return { unit } end
  end
  return {}
end

function Traitor.selected(event)
  if event.item ~= tool then return end
  local p = game.get_player(event.player_index)
  local req = storage.traitor_requests[p.index]
  if not req or req.units or not holding(p) or event.surface ~= p.surface then return end
  local units = selected_units(p, event)
  if #units == 0 then
    p.print(L("traitor-prompt"))
    return
  end
  if #units > 50 then
    p.print(L("traitor-limit", 50))
    return
  end
  local entity = units[1]
  local grant, reason = check_selection(p, req, units)
  if not grant then
    Traitor.cancel(p)
    p.print(reason)
    return
  end
  req.units = units
  p.cursor_stack.clear()
  local caption = #units == 1 and L("traitor-confirm") or L("traitor-confirm-many", #units)
  local dialog = p.gui.screen.add {
    type = "frame",
    name = "fbm_confirm_traitor",
    caption = caption,
    direction = "vertical",
  }
  local card = dialog.add {
    type = "frame",
    direction = "vertical",
    style = "inside_shallow_frame_with_padding",
  }
  local title = card.add {
    type = "label",
    style = "heading_2_label",
    caption = #units == 1 and { "", "[img=entity/" .. entity.name .. "] ", entity.localised_name }
      or L("traitor-selected", #units, entity.force.name),
  }
  title.style.single_line = false
  local width =
    math.max(220, math.min(412, math.floor(p.display_resolution.width / p.display_scale) - 90))
  title.style.maximal_width = width
  for _, msg in ipairs({
    L("traitor-move", entity.force.name, grant.destination),
    L("traitor-warning"),
  }) do
    local label = card.add { type = "label", caption = msg }
    label.style.single_line = false
    label.style.maximal_width = width
  end
  local row = dialog.add { type = "flow", name = "actions" }
  row.style.top_margin = 4
  row.style.horizontally_stretchable = true
  row.add { type = "button", name = "cancel", caption = L("cancel") }
  row.add { type = "empty-widget" }.style.horizontally_stretchable = true
  row.add { type = "button", name = "confirm", caption = caption, style = "red_button" }
  dialog.auto_center = true
  p.opened = dialog
end

function Traitor.closed(event)
  local p = game.get_player(event.player_index)
  if
    event.element
    and event.element.valid
    and event.element == p.gui.screen.fbm_confirm_traitor
  then
    Traitor.cancel(p)
    return true
  end
end

function Traitor.click(event)
  local el = event.element
  if not el.valid or (el.name ~= "confirm" and el.name ~= "cancel") then return end
  if el.get_mod() ~= script.mod_name then return end
  local p = game.get_player(event.player_index)
  local dialog = p.gui.screen.fbm_confirm_traitor
  if not dialog or el.parent ~= dialog.actions then return end
  local confirm = el == dialog.actions.confirm
  local req = storage.traitor_requests[p.index]
  Traitor.cancel(p)
  if not confirm or not req or not req.units then return true end
  local grant, reason = check_selection(p, req, req.units)
  if not grant then
    p.print(reason)
    return true
  end
  local target = game.forces[grant.destination]
  if not target then
    target = game.create_force("traitor")
    storage.traitor_force = target
    req.revision = storage.revision
    grant, reason = check_selection(p, req, req.units)
    if not grant then
      p.print(reason)
      return true
    end
  end
  local source, ids = req.units[1].force.name, {}
  for i, entity in ipairs(req.units) do
    ids[i] = entity.unit_number
    entity.force = target
  end
  storage.traitor_last[p.index] = game.tick
  storage.next_marker = 0
  log(
    "Bug Manager: "
      .. p.name
      .. " moved units "
      .. table.concat(ids, ",")
      .. " from "
      .. source
      .. " to "
      .. target.name
  )
  p.print(L("traitor-done", #ids, target.name))
  return true
end

return Traitor
