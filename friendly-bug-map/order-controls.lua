local Orders = require("swarm-orders")
local L = require("ui-text").get
local Controls = {}
local picker = "fbm-order-picker"

local limits = {
  { "limit", 10, 1, 100 },
  { "duration", 30, 1, 300 },
  { "range", 256, 16, 1024 },
  { "cooldown", 120, 1, 3600 },
}

local function label(parent, name, caption)
  local item = parent.add { type = "label", name = name, caption = caption }
  item.style.single_line = false
  item.style.horizontally_squashable = true
  return item
end

function Controls.editor(box, grant)
  grant = grant or { admins = true }
  local section = box.add { type = "flow", name = "orders", direction = "vertical" }
  section.style.horizontally_stretchable = true
  local heading = storage.order_api and "orders-intro" or "orders-api"
  label(section, "intro", L(heading))
  for _, key in ipairs({ "forward", "reverse" }) do
    section.add {
      type = "checkbox",
      name = key,
      state = grant[key] == true,
      tags = { fbm_field = "preview" },
    }
  end
  local grid = section.add { type = "table", name = "settings", column_count = 2 }
  grid.style.horizontal_spacing = 16
  for _, key in ipairs({ "move", "attack", "admins", "remote", "wander" }) do
    grid.add {
      type = "checkbox",
      name = key,
      state = grant[key] == true,
      caption = L("orders-" .. key),
      tooltip = L("orders-" .. key .. "-help"),
    }
  end
  grid.add { type = "empty-widget" }
  for _, field in ipairs(limits) do
    local key, default, low, high = table.unpack(field)
    local hint = L("orders-bounds", low, high)
    grid.add { type = "label", caption = L("orders-" .. key), tooltip = hint }
    local input = grid.add {
      type = "textfield",
      name = key,
      numeric = true,
      text = tostring(grant[key] or default),
      tooltip = hint,
    }
    input.style.width = 92
  end
  label(section, "help", L("orders-help"))
end

function Controls.direction(box, source, receiver, reset)
  local section = box.orders
  local possible = source and receiver and source ~= receiver or false
  if reset or not possible then
    section.forward.state, section.reverse.state = false, false
    local grid = section.settings
    grid.admins.state = true
    grid.remote.state, grid.wander.state = false, false
    grid.move.state, grid.attack.state = false, false
  end
  section.reverse.visible = box.fields.field_two.state
  if not section.reverse.visible then section.reverse.state = false end
  section.forward.enabled = possible
  section.reverse.enabled = possible and section.reverse.visible
  section.forward.caption = possible and L("orders-allow", receiver, source) or L("traitor-choose")
  section.reverse.caption = possible and L("orders-allow", source, receiver) or L("traitor-choose")
  section.forward.tooltip = section.forward.caption
  section.reverse.tooltip = section.reverse.caption
  section.settings.visible = section.forward.state or section.reverse.state
  section.help.visible = section.settings.visible
end

function Controls.read(section, rule)
  if not section.forward.state and not section.reverse.state then return end
  if
    rule.source == rule.receiver
    or (section.reverse.state and not rule.two)
    or not game.forces[rule.source]
    or not game.forces[rule.receiver]
    or not (rule.marker or rule.discover or rule.refresh)
  then
    return L("orders-invalid")
  end
  local grid = section.settings
  if not grid.move.state and not grid.attack.state then return L("orders-choose") end
  local grant = { forward = section.forward.state, reverse = section.reverse.state }
  for _, key in ipairs({ "move", "attack", "admins", "remote", "wander" }) do
    grant[key] = grid[key].state
  end
  for _, field in ipairs(limits) do
    local key, _, low, high = table.unpack(field)
    local value = tonumber(grid[key].text)
    if not value or value % 1 ~= 0 or value < low or value > high then
      return L("orders-bad-value", L("orders-" .. key), low, high)
    end
    grant[key] = value
  end
  rule.orders = grant
end

function Controls.refresh(p, box, choices, selected)
  local names = Orders.sources(p)
  box.visible = #names > 0
  if not box.visible then return end
  local row = box.actions
  choices(row.order_source, names, names)
  local grant, reason = Orders.options(p, selected(row.order_source))
  if not grant then
    box.visible = false
    return
  end
  for _, key in ipairs({ "move", "attack" }) do
    row[key].visible = grant[key]
    row[key].enabled = not reason
    row[key].tooltip = reason or L("orders-" .. key .. "-help")
  end
  box.status.caption = reason
    or L("orders-summary", grant.limit, grant.duration, grant.range, grant.cooldown)
end

local function holding(p)
  local stack = p.cursor_stack
  return stack and stack.valid_for_read and stack.name == picker
end

function Controls.cancel(p)
  storage.order_requests[p.index] = nil
  local dialog = p.gui.screen.fbm_confirm_order
  if dialog then dialog.destroy() end
  if holding(p) then p.cursor_stack.clear() end
end

function Controls.init()
  Orders.init()
  for _, p in pairs(game.players) do
    Controls.cancel(p)
  end
end

function Controls.start(p, source, action)
  local grant, reason = Orders.options(p, source)
  if not grant or not grant[action] or reason then
    p.print(reason or L("orders-expired"))
    return
  end
  local stack = p.cursor_stack
  if
    not stack
    or stack.valid_for_read
    or p.cursor_ghost
    or not stack.set_stack { name = picker, count = 1 }
  then
    p.print(L("traitor-empty"))
    return
  end
  storage.order_requests[p.index] = {
    source = source,
    action = action,
    grant = grant,
    revision = storage.revision,
    force = p.force.index,
    surface = p.surface,
    controller = p.controller_type,
  }
  p.print(L("orders-origin", source))
  return true
end

function Controls.cursor_changed(event)
  local req = storage.order_requests[event.player_index]
  if req and not req.target and not holding(game.get_player(event.player_index)) then
    storage.order_requests[event.player_index] = nil
  end
end

local function confirm(p, req)
  local action = L("orders-" .. req.action)
  local f = p.gui.screen.add {
    type = "frame",
    name = "fbm_confirm_order",
    direction = "vertical",
    caption = L("orders-confirm", action, req.source),
  }
  local width = math.min(420, math.floor(p.display_resolution.width / p.display_scale) - 96)
  local a, b = req.origin, req.target
  label(
    f,
    "route",
    L("orders-route", math.floor(a.x), math.floor(a.y), math.floor(b.x), math.floor(b.y))
  ).style.maximal_width =
    width
  local grant = req.grant
  local terms = L("orders-review", grant.limit, grant.duration, grant.cooldown)
  label(f, "terms", terms).style.maximal_width = width
  local bar = f.add { type = "flow", name = "actions" }
  bar.style.horizontally_stretchable = true
  bar.add { type = "button", name = "cancel", caption = L("cancel") }
  bar.add { type = "empty-widget" }.style.horizontally_stretchable = true
  bar.add {
    type = "button",
    name = "send",
    caption = action,
    style = req.action == "attack" and "red_button" or "confirm_button",
  }
  f.auto_center = true
  p.opened = f
end

function Controls.selected(event)
  if event.item ~= picker then return end
  local p = game.get_player(event.player_index)
  local req = storage.order_requests[p.index]
  if not req or req.target or not holding(p) or event.surface ~= p.surface then return end
  local reason = Orders.validate(p, req)
  if reason then
    Controls.cancel(p)
    p.print(reason)
    return
  end
  local point = event.cursor_position
  reason = Orders.location_error(p, req.origin, point, req.grant)
  if reason then
    p.print(reason)
    return
  end
  if not req.origin then
    req.origin = point
    p.print(L("orders-target", L("orders-" .. req.action), req.grant.range))
    return
  end
  req.target = point
  p.cursor_stack.clear()
  confirm(p, req)
end

function Controls.closed(event)
  local p = game.get_player(event.player_index)
  if event.element and event.element.valid and event.element == p.gui.screen.fbm_confirm_order then
    Controls.cancel(p)
    return true
  end
end

function Controls.click(event)
  local p = game.get_player(event.player_index)
  local req = storage.order_requests[p.index]
  if not req or not req.target then return end
  local f = p.gui.screen.fbm_confirm_order
  if not f or not event.element.valid or event.element.parent ~= f.actions then return end
  local send = event.element == f.actions.send
  Controls.cancel(p)
  if send then p.print(Orders.send(p, req)) end
  return true
end

return Controls
