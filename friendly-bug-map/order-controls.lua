local Orders = require("swarm-orders")
local Permissions = require("permissions")
local Text = require("ui-text")
local L = Text.get
local Controls = {}
local picker = "fbm-order-picker"

local Plan = require("order-plan")
local limits = Plan.limits
local Preview = require("route-preview")
local Grants = require("order-grants")
local Icons = require("map-icons")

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
  local function heading(key)
    grid.add { type = "label", style = "heading_2_label", caption = L(key) }
    grid.add { type = "empty-widget" }
  end
  heading("order-actions")
  grid.style.horizontal_spacing = 16
  for _, key in ipairs(Plan.flags) do
    if key == "admins" then heading("order-access") end
    grid.add {
      type = "checkbox",
      name = key,
      state = grant[key] == true,
      caption = L("orders-" .. key),
      tooltip = L("orders-" .. key .. "-help"),
    }
  end
  grid.escort.enabled = storage.order_escort == true
  if not grid.escort.enabled then grid.escort.tooltip = L("escort-api") end
  Permissions.build(grid, grant)
  heading("order-limits")
  for _, field in ipairs(limits) do
    local key, default, low, high = table.unpack(field)
    local hint = key == "retreat" and L("retreat-hint") or L("orders-bounds", low, high)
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
  Grants.build(section, grant)
  label(section, "help", L("orders-help"))
end

function Controls.direction(box, source, receiver, reset)
  local section = box.orders
  local possible = source and receiver and source ~= receiver or false
  if reset or not possible then
    section.forward.state, section.reverse.state = false, false
    local grid = section.settings
    grid.admins.state = true
    for _, key in ipairs(Plan.flags) do
      grid[key].state = key == "admins"
    end
    grid.allowlist.text = ""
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
  Grants.direction(section, reset or not possible)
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
  local enabled = false
  for _, key in ipairs(Plan.actions) do
    if grid[key].state then enabled = true end
  end
  if not enabled then return L("orders-choose") end
  local grant = { forward = section.forward.state, reverse = section.reverse.state }
  for _, key in ipairs(Plan.flags) do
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
  if grant.minimum > grant.limit then return L("order-min-error") end
  local problem = Permissions.read(grid, grant) or Grants.read(section, grant)
  if problem then return problem end
  rule.orders = grant
end

function Controls.refresh(p, box, choices, selected)
  local names = Orders.sources(p)
  box.visible = #names > 0
  if not box.visible then return end
  local row = box.actions
  local first_open = row.order_source.selected_index == 0
  choices(row.order_source, names, names)
  if first_open then
    local latest = 0
    for i, name in ipairs(names) do
      local job = storage.order_jobs[game.forces[name].index]
      if job and job.player == p.index and job.surface == p.surface and job.id > latest then
        row.order_source.selected_index = i
        latest = job.id
      end
    end
  end
  local grant, reason = Orders.options(p, selected(row.order_source))
  if not grant then
    box.visible = false
    return
  end
  local source = selected(row.order_source)
  local current = Orders.current(p, source)
  local tracking = storage.player_pages[p.index] == "missions"
  local commands = {}
  box.extra.visible = false
  for _, key in ipairs(Plan.actions) do
    local button = row[key] or box.extra[key]
    button.visible = tracking and not current and Plan.granted(grant, key)
    if button.visible and button.parent == box.extra then box.extra.visible = true end
    local supported = Plan.available(grant, key)
    if not tracking and supported then commands[#commands + 1] = Icons.order(key) end
    button.enabled = not reason and supported
    local limit, cooldown = Plan.settings(grant, key)
    button.tooltip = reason
      or (
        supported and L("action-help", L("orders-" .. key .. "-help"), limit, cooldown)
        or L("escort-api")
      )
  end
  local remaining =
    math.ceil(((storage.order_ready[game.forces[source].index] or 0) - game.tick) / 60)
  box.guide.visible = not tracking or (not current and not reason)
  box.guide.caption = L("order-steps")
  box.track_order.visible = not tracking
  box.track_order.caption = L(current and "track-order" or "choose-order")
  box.track_order.tooltip = L(current and "hint-missions" or "first-command")
  if not tracking then box.guide.caption = L("available-actions", Text.join(commands, "    ")) end
  if current then
    box.guide.caption = L(
      "home-mission",
      Icons.order(current.action),
      L("stage-" .. (current.phase or "scheduled")),
      current.count
    )
    reason = remaining > 0 and L("active-cooldown", remaining) or L("orders-busy", source)
  end
  box.status.visible = tracking or reason ~= nil
  box.status.caption = reason
    or L("orders-summary", grant.limit, grant.duration, grant.range, grant.cooldown)
end

local function holding(p)
  local stack = p.cursor_stack
  return stack and stack.valid_for_read and stack.name == picker
end

local function clear_hint(p)
  local frame = p.gui.left.fbm_order_hint
  if frame then frame.destroy() end
end

local function guide(p, req, step, hint, problem)
  local frame = p.gui.left.fbm_order_hint
  if not frame then
    frame = p.gui.left.add { type = "frame", name = "fbm_order_hint", direction = "vertical" }
    label(frame, "title", "").style.font = "default-bold"
    label(frame, "instruction", "").style.maximal_width = 272
    label(frame, "problem", "").style.maximal_width = 272
    frame.problem.style.font_color = { 1, 0.74, 0.42 }
    frame.add { type = "button", name = "undo", caption = L("patrol-undo") }
    frame.add { type = "button", name = "again", caption = L("picker-again") }
    frame.add { type = "button", name = "cancel", caption = L("picker-cancel") }
  end
  local steps = req.action == "patrol" and (req.grant.stops or 2) + 1
    or req.action == "escort" and 1
    or 2
  if not frame.finish then
    local finish = frame.add { type = "button", name = "finish", style = "confirm_button" }
    finish.caption = L("patrol-finish")
  end
  frame.finish.visible = req.points ~= nil and #req.points >= 2
  frame.undo.visible = req.points ~= nil and #req.points > 0
  if req.estimate then hint = L("picker-estimate", hint, req.estimate) end
  local name = { "", Icons[req.action], "  ", L("orders-" .. req.action) }
  frame.title.caption = L("picker-step", name, step, steps)
  if req.points then frame.title.caption = L("patrol-count", #req.points, steps - 1) end
  frame.instruction.caption = hint
  frame.again.visible = step > 1
  frame.problem.visible = problem ~= nil
  frame.problem.caption = problem or ""
end

local function choose(p, req, problem)
  req.amount = nil
  req.origin, req.target, req.points, req.estimate = nil, nil, nil, nil
  local hint = L("orders-origin", req.source, Plan.radius(req.action))
  if not problem and not req.grant.wander then hint = L("picker-idle", hint) end
  guide(p, req, 1, hint, problem)
end

local function draw(p, req)
  local problem = Preview.draw(p, req)
  if problem then
    choose(p, req, problem)
    return false
  end
  return true
end

function Controls.cancel(p)
  clear_hint(p)
  local req = storage.order_requests[p.index]
  if req then Preview.clear(req) end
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

local function request(p, source, action)
  local grant, reason = Orders.options(p, source)
  if not grant or not Plan.available(grant, action) or reason then
    return nil, reason or L("orders-expired")
  end
  return {
    source = source,
    action = action,
    limit = Plan.settings(grant, action),
    grant = grant,
    revision = storage.revision,
    combat_profile = Plan.combat(action) and Plan.profile(source) or nil,
    travel_profile = Plan.navigation(source, action) or "native",
    force = p.force.index,
    surface = p.surface,
    controller = p.controller_type,
  }
end

function Controls.estimate(p, source, action, origin)
  local req, reason = request(p, source, action)
  if not req then return reason end
  req.origin = origin
  local units, problem = Orders.preview(p, req)
  return problem or L("recruit-estimate", #units, Plan.radius(action))
end

function Controls.start(p, source, action, problem)
  local req, reason = request(p, source, action)
  if not req then
    p.print(reason)
    return
  end
  local stack = p.cursor_stack
  if
    not stack
    or stack.valid_for_read
    or p.cursor_ghost
    or storage.order_requests[p.index]
    or not stack.set_stack { name = picker, count = 1 }
  then
    p.print(L("traitor-empty"))
    return
  end
  storage.order_requests[p.index] = req
  choose(p, req, problem)
  return true
end

function Controls.cursor_changed(event)
  local req = storage.order_requests[event.player_index]
  if req and not req.target then
    local p = game.get_player(event.player_index)
    if not holding(p) then Controls.cancel(p) end
  end
end

local function update_size(f, req)
  local n = tonumber(f.size_row.amount.text)
  local grant = req.grant
  local max, cooldown = Plan.settings(grant, req.action)
  local min = grant.minimum or 1
  if not n or n % 1 ~= 0 or n < min or n > max then
    f.warning.caption = L("orders-bad-value", L("orders-limit"), min, max)
    f.actions.send.enabled = false
    return
  end
  local available = Preview.size(req, n)
  local stops = req.points and #req.points
  local duration = Plan.limit(grant, req.action, stops)
  f.terms.caption = L("dispatch-terms", available or "?", duration, cooldown)
  f.actions.send.enabled = true
  if req.blocked then
    f.warning.caption = L("approach-warning", tonumber(req.blocked) or 1)
  else
    f.warning.caption = L("approach-guide")
  end
  return n
end

function Controls.amount(event)
  local req = storage.order_requests[event.player_index]
  if not req or not req.target then return end
  local f = game.get_player(event.player_index).gui.screen.fbm_confirm_order
  if not f or event.element ~= f.size_row.amount then return end
  update_size(f, req)
  return true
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
  local limit = Plan.settings(grant, req.action)
  local stops = req.points and #req.points
  local mode = Plan.navigation(req.source, req.action)
  local guard = Plan.guard_hint(grant, req.action)
  if guard then label(f, "coverage", guard).style.maximal_width = width end
  if req.combat_profile then
    label(f, "combat", Plan.tactic_hint(req.combat_profile, req.action)).style.maximal_width = width
  end
  if mode then
    label(f, "routing", L("routing-preview", L("routing-" .. mode))).style.maximal_width = width
  end
  if stops then label(f, "via", L("patrol-route", stops, grant.laps, grant.duration)) end
  local row = f.add { type = "flow", name = "size_row" }
  row.style.vertical_align = "center"
  label(row, "title", L("dispatch-count", grant.minimum or 1, limit))
  local amount = row.add { type = "textfield", name = "amount", numeric = true }
  amount.text = req.amount or tostring(req.estimate or limit)
  amount.style.width = 70
  label(f, "terms", "").style.maximal_width = width
  label(f, "warning", "").style.maximal_width = width
  local bar = f.add { type = "flow", name = "actions" }
  bar.style.horizontally_stretchable = true
  bar.add { type = "button", name = "cancel", caption = L("cancel") }
  bar.add { type = "button", name = "again", caption = L("picker-again") }
  if req.action ~= "escort" then
    local back = req.points and "patrol-undo" or "picker-target"
    bar.add { type = "button", name = "retarget", caption = L(back) }
  end
  bar.add { type = "empty-widget" }.style.horizontally_stretchable = true
  bar.add {
    type = "button",
    name = "send",
    caption = { "", Icons[req.action], " ", L("picker-send") },
    style = req.action == "attack" and "red_button" or "confirm_button",
  }
  update_size(f, req)
  f.auto_center = true
  p.opened = f
end

local function review(p, req, point)
  req.target = point
  if not draw(p, req) then return end
  clear_hint(p)
  p.cursor_stack.clear()
  confirm(p, req)
end

function Controls.pick(p, point)
  local req = storage.order_requests[p.index]
  if not req or req.target or not holding(p) then return end
  local reason = Orders.validate(p, req)
  if reason then
    Controls.cancel(p)
    p.print(reason)
    return
  end
  reason = Orders.location_error(p, req.origin, point, req.grant)
  if reason then
    p.print(reason)
    return
  end
  if not req.origin then
    req.origin = point
    if req.action == "escort" then
      point = p.physical_position
      if
        p.physical_surface ~= p.surface or Orders.location_error(p, req.origin, point, req.grant)
      then
        Controls.cancel(p)
        p.print(L("escort-position"))
        return
      end
    else
      if not draw(p, req) then return end
      if req.action == "patrol" then
        req.points = {}
        guide(p, req, 2, L("patrol-first", req.grant.range))
      else
        guide(p, req, 2, L("target-" .. req.action, req.grant.range))
      end
      return
    end
  elseif req.points then
    local points = req.points
    if #points > 0 and Orders.location_error(p, points[#points], point, req.grant) then
      p.print(L("patrol-second", req.grant.range))
      return
    end
    points[#points + 1] = point
    if #points < (req.grant.stops or 2) then
      if not draw(p, req) then return end
      guide(p, req, 2 + #points, L("patrol-next", #points + 1, req.grant.range))
      return
    end
  end
  review(p, req, point)
end

function Controls.selected(event)
  if event.item ~= picker then return end
  local p = game.get_player(event.player_index)
  if event.surface == p.surface then Controls.pick(p, event.cursor_position) end
end

function Controls.closed(event)
  local p = game.get_player(event.player_index)
  if event.element and event.element.valid and event.element == p.gui.screen.fbm_confirm_order then
    Controls.cancel(p)
    return true
  end
end

local function retarget_order(p, req, f)
  local reason = Orders.validate(p, req)
  if reason or Orders.location_error(p, nil, req.origin, req.grant) then
    Controls.cancel(p)
    p.print(reason or L("orders-visibility"))
    return
  end
  local cursor = p.cursor_stack
  if not cursor or cursor.valid_for_read or p.cursor_ghost then
    p.print(L("traitor-empty"))
    return
  end
  if not cursor.set_stack { name = picker, count = 1 } then return end
  req.amount = f.size_row.amount.text
  f.destroy()
  req.target = nil
  if req.points then table.remove(req.points) end
  if draw(p, req) then
    if req.points then
      guide(p, req, #req.points + 2, L("patrol-next", #req.points + 1, req.grant.range))
    else
      guide(p, req, 2, L("target-" .. req.action, req.grant.range))
    end
  end
end

function Controls.click(event)
  local p = game.get_player(event.player_index)
  local req = storage.order_requests[p.index]
  if not req then return end
  if not req.target then
    local hint = p.gui.left.fbm_order_hint
    if hint and event.element == hint.again and req.origin then
      Preview.clear(req)
      choose(p, req)
      return true
    end
    if hint and event.element == hint.undo and req.points and #req.points > 0 then
      table.remove(req.points)
      if draw(p, req) then
        guide(p, req, #req.points + 2, L("patrol-next", #req.points + 1, req.grant.range))
      end
      return true
    end
    if hint and event.element == hint.finish and req.points and #req.points >= 2 then
      local reason = Orders.validate(p, req)
      if reason then
        Controls.cancel(p)
        p.print(reason)
        return true
      end
      review(p, req, req.points[#req.points])
      return true
    end
    if not hint or event.element ~= hint.cancel then return end
    Controls.cancel(p)
    return true
  end
  local f = p.gui.screen.fbm_confirm_order
  if not f or not event.element.valid or event.element.parent ~= f.actions then return end
  local send = event.element == f.actions.send
  local again = event.element == f.actions.again
  local retarget = event.element == f.actions.retarget
  if send then
    local n = update_size(f, req)
    if not n then return true end
    req.limit = n
  end
  if retarget then
    retarget_order(p, req, f)
    return true
  end
  Controls.cancel(p)
  if again then
    Controls.start(p, req.source, req.action)
  elseif send then
    local message, retry = Orders.send(p, req)
    if retry then
      Controls.start(p, req.source, req.action, message)
    else
      p.print(message)
    end
  end
  return true
end

return Controls
