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
  local intro = storage.objective_api and "orders-intro" or "orders-api"
  label(section, "intro", L(intro))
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
    if key == "admins" then
      grid.add { type = "empty-widget" }
      heading("order-access")
    end
    grid.add {
      type = "checkbox",
      name = key,
      state = grant[key] == true,
      caption = L("orders-" .. key),
      tooltip = L("orders-" .. key .. "-help"),
    }
  end
  for _, key in ipairs(Plan.actions) do
    grid[key].enabled = storage.objective_api and storage.objective_api[key] == true or false
    if not grid[key].enabled then grid[key].tooltip = L("objectives-missing") end
  end
  Permissions.build(grid, grant)
  heading("order-limits")
  for _, field in ipairs(limits) do
    local key, default, low, high = table.unpack(field)
    local hint = L("order-default", default, low, high)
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
  local function invalid(reason)
    section.more.state = false
    Grants.direction(section)
    return reason
  end
  local grid = section.settings
  local enabled = false
  for _, key in ipairs(Plan.actions) do
    if grid[key].state then enabled = true end
  end
  if not enabled and not section.tags.legacy then return invalid(L("orders-choose")) end
  local grant = { forward = section.forward.state, reverse = section.reverse.state }
  for _, key in ipairs(Plan.flags) do
    grant[key] = grid[key].state
  end
  for _, field in ipairs(limits) do
    local key, _, low, high = table.unpack(field)
    local value = tonumber(grid[key].text)
    if not value or value % 1 ~= 0 or value < low or value > high then
      return invalid(L("orders-bad-value", L("orders-" .. key), low, high))
    end
    grant[key] = value
  end
  if grant.minimum > grant.limit then return invalid(L("order-min-error")) end
  local permissions = Permissions.read(grid, grant)
  if permissions then return invalid(permissions) end
  local problem = Grants.read(section, grant)
  if problem then return problem end
  rule.orders = grant
end

local function report(problem, count, d, partial)
  if problem then return problem end
  if not d then return L("recruit-estimate", count, 16) end
  local active = (d.commanded or 0) + (d.grouped or 0) + (d.distracted or 0)
  local unavailable = active + (d.inactive or 0) + (d.wandering or 0) + (d.unknown or 0)
  return L(
    "roster-counts",
    d.available,
    d.nearby,
    d.defenders,
    unavailable,
    d.assigned or 0,
    d.protected or 0,
    partial and L("sample-only") or "",
    d.incompatible or 0
  )
end

local function availability(p, field, source, sample)
  field.visible = false
  if not sample or not storage.visible_previews then return end
  local point = sample.record.position
  if Orders.location_error(p, nil, point) then return end
  local tags = field.tags
  if
    tags.key ~= sample.key
    or tags.revision ~= storage.revision
    or tags.source ~= source
    or game.tick >= (tags.expires or 0)
  then
    local d, partial = Orders.sample(p, source, point)
    tags = {
      key = sample.key,
      source = source,
      revision = storage.revision,
      expires = game.tick + 180,
    }
    if d then
      field.caption = L("sample-size", d.available, d.nearby, partial and L("sample-only") or "")
      tags.known = true
    end
    field.tags = tags
  end
  field.visible = tags.known == true
end

function Controls.refresh(p, box, choices, selected, aliases, samples)
  local names = Orders.sources(p)
  local active = storage.player_pages[p.index] == "missions"
  box.visible = #names > 0
  if not box.visible then return end
  local row = box.actions
  local first = row.order_source.selected_index == 0
  local labels = {}
  for i, name in ipairs(names) do
    local alias = aliases and aliases[name]
    labels[i] = alias and alias .. " (" .. name .. ")" or name
  end
  choices(row.order_source, names, labels)
  local saved = storage.objective_preferences[p.index] or {}
  if first then
    for i, name in ipairs(names) do
      if name == saved.source then row.order_source.selected_index = i end
    end
    row.amount.text = saved.amount or ""
  end
  local source = selected(row.order_source)
  local grant, reason = Orders.options(p, source)
  if not grant then
    box.visible = false
    return
  end
  local current = Orders.current(p, source)
  local count = 0
  for _, action in ipairs(Plan.actions) do
    local card = box.extra[action]
    card.visible = not active and not current and grant[action] == true
    if card.visible then
      count = count + 1
      local launch = card[action]
      launch.enabled = not reason and Plan.available(grant, action) == true
      local limit, cooldown = Plan.settings(grant, action)
      launch.tooltip = reason
        or L("action-help", L("orders-" .. action .. "-help"), limit, cooldown)
    end
  end
  local creating = not active and not current and count > 0
  local sample = creating and not reason and samples and samples[source]
  availability(p, box.available, source, sample)
  row.amount.visible, row.quantity.visible = creating, creating
  box.extra.visible, box.guide.visible = creating, creating
  box.track_order.visible = current ~= nil and not active
  box.status.visible = not active
  if current then
    box.status.caption = L(
      "home-mission",
      Icons.order(current.action),
      L("stage-" .. (current.phase or "scheduled")),
      current.count
    )
  else
    box.status.caption = reason
      or (count == 0 and L("legacy-grant"))
      or L("orders-summary", grant.limit, grant.duration, grant.range, grant.cooldown)
  end
end

local function holding(p)
  local stack = p.cursor_stack
  return stack
    and stack.valid_for_read
    and (stack.name == picker or stack.name == "fbm-target-picker")
end

local function clear_hint(p)
  local frame = p.gui.left.fbm_order_hint
  if frame then frame.destroy() end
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
    combat_profile = Plan.profile(source),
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
  local units, problem, stats, partial = Orders.preview(p, req)
  return report(problem, #units, stats, partial)
end

local function hint(p, req, message)
  local frame = p.gui.left.fbm_order_hint
  if not frame then
    frame = p.gui.left.add { type = "frame", name = "fbm_order_hint", direction = "vertical" }
    label(frame, "title", Icons.order(req.action)).style.font = "default-bold"
    label(frame, "instruction", L("target-" .. req.action, req.grant.max_span or 64)).style.maximal_width =
      264
    label(frame, "problem", "").style.maximal_width = 264
    frame.problem.style.font_color = { 1, 0.74, 0.42 }
    frame.add { type = "button", name = "cancel", caption = L("picker-cancel") }
  end
  frame.problem.visible = message ~= nil
  frame.problem.caption = message or ""
end

local function size(req, value)
  local n = tonumber(value)
  local min = req.grant.minimum or 1
  if value ~= "" and (not n or n % 1 ~= 0 or n < min or n > req.limit) then
    return L("orders-bad-value", L("orders-limit"), min, req.limit)
  end
  req.quantity = n
end

local function review(p, req)
  local title = L("orders-confirm", L("orders-" .. req.action), req.source)
  local f = p.gui.screen.add {
    type = "frame",
    name = "fbm_confirm_order",
    direction = "vertical",
    caption = title,
  }
  local width = math.min(418, math.floor(p.display_resolution.width / p.display_scale) - 96)
  local function line(key, caption)
    local el = label(f, key, caption)
    el.style.maximal_width = width
    return el
  end
  local o = req.assessment
  line(
    "route",
    L(
      "orders-route",
      math.floor(req.origin.x),
      math.floor(req.origin.y),
      math.floor(req.target.x),
      math.floor(req.target.y)
    )
  )
  local _, cooldown = Plan.settings(req.grant, req.action)
  line("terms", L("dispatch-terms", req.estimate, req.grant.duration, cooldown))
  line("roster", report(nil, req.estimate, o.recruitment, req.partial))
  if req.entity then
    line("chosen_target", L("target-confirm", req.entity.localised_name, o.distance))
  elseif req.area then
    line("area", L("sectors-confirm", o.sectors, o.distance))
  else
    local g = req.grant
    local row = f.add { type = "flow", name = "escort" }
    local max = math.max(4, g.escort_distance or 8)
    label(row, "label", L("escort-gap", max))
    local gap = row.add { type = "textfield", name = "gap", numeric = true, text = tostring(max) }
    gap.style.width = 54
    if g.allow_passive then
      row.add {
        type = "checkbox",
        name = "passive",
        caption = L("escort-passive"),
        state = false,
        tooltip = L("escort-passive-tip"),
      }
    end
  end
  if
    req.grant.automatic
    and (req.grant.replacements or 0) > 0
    and not (req.combat_profile and req.combat_profile.refill ~= "rule")
  then
    f.add { type = "checkbox", name = "replace", caption = L("escort-replace"), state = true }
  end
  line("warning", L("route-estimate"))
  local bar = f.add { type = "flow", name = "actions" }
  bar.style.horizontally_stretchable = true
  bar.add { type = "button", name = "cancel", caption = L("cancel") }
  if req.action ~= "escort" then
    bar.add { type = "button", name = "retarget", caption = L("picker-target") }
  end
  bar.add { type = "empty-widget" }.style.horizontally_stretchable = true
  bar.add {
    type = "button",
    name = "send",
    caption = L("picker-send"),
    style = "confirm_button",
  }
  f.auto_center = true
  p.opened = f
end

local function assess(p, req)
  local reason = Preview.draw(p, req)
  if reason then
    req.target, req.entity, req.area = nil, nil, nil
    if req.action == "escort" then
      Controls.cancel(p)
      p.print(reason)
    else
      hint(p, req, reason)
    end
    return false
  end
  clear_hint(p)
  if holding(p) then p.cursor_stack.clear() end
  review(p, req)
  return true
end

local function equip(p, req)
  local name = req.action == "priority" and "fbm-target-picker" or picker
  local stack = p.cursor_stack
  if
    not stack
    or stack.valid_for_read
    or p.cursor_ghost
    or not stack.set_stack { name = name, count = 1 }
  then
    p.print(L("traitor-empty"))
    return false
  end
  hint(p, req)
  return true
end

function Controls.start(p, source, action, origin, amount)
  local req, reason = request(p, source, action)
  if not req or storage.order_requests[p.index] then
    p.print(reason or L("orders-expired"))
    return
  end
  reason = size(req, amount or "")
  if reason then
    p.print(reason)
    return
  end
  req.origin, req.fixed = origin, origin ~= nil
  storage.objective_preferences[p.index] = { source = source, amount = amount }
  if action ~= "escort" and not equip(p, req) then return end
  storage.order_requests[p.index] = req
  if action == "escort" then return assess(p, req) end
  return true
end

function Controls.cursor_changed(event)
  local req = storage.order_requests[event.player_index]
  if req and not req.target then
    local p = game.get_player(event.player_index)
    if not holding(p) then Controls.cancel(p) end
  end
end

function Controls.selected(e)
  if e.item ~= picker and e.item ~= "fbm-target-picker" then return end
  local p = game.get_player(e.player_index)
  local req = storage.order_requests[e.player_index]
  if not req or req.target or not holding(p) or e.surface ~= p.surface then return end
  local reason = Orders.validate(p, req)
  if reason then
    Controls.cancel(p)
    p.print(reason)
    return
  end
  if req.action == "priority" and e.item == "fbm-target-picker" then
    local matches = e.entities
    if not matches or #matches ~= 1 or not matches[1].valid then
      hint(p, req, L("single-target"))
      return
    end
    local t = matches[1]
    req.entity, req.entity_id, req.selected_force = t, t.unit_number, t.force
    req.target = t.position
  elseif req.action == "area" and e.item == picker then
    local a, b = e.area.left_top, e.area.right_bottom
    req.area = { left_top = a, right_bottom = b }
    req.target = { x = (a.x + b.x) / 2, y = (a.y + b.y) / 2 }
  else
    return
  end
  assess(p, req)
end

function Controls.closed(e)
  local p = game.get_player(e.player_index)
  if e.element and e.element.valid and e.element == p.gui.screen.fbm_confirm_order then
    Controls.cancel(p)
    return true
  end
end

function Controls.click(e, back)
  local p = game.get_player(e.player_index)
  local req = storage.order_requests[p.index]
  if not req then return end
  local el = e.element
  if not req.target then
    local frame = p.gui.left.fbm_order_hint
    if not frame or el ~= frame.cancel then return end
    Controls.cancel(p)
    back(p)
    return true
  end
  local f = p.gui.screen.fbm_confirm_order
  if not f or not el.valid or el.parent ~= f.actions then return end
  if el == f.actions.retarget then
    local reason = Orders.validate(p, req)
    if reason then
      Controls.cancel(p)
      p.print(reason)
    elseif equip(p, req) then
      Preview.clear(req)
      if not req.fixed then req.origin = nil end
      req.target, req.entity, req.area = nil, nil, nil
      f.destroy()
    end
    return true
  end
  if el ~= f.actions.send then
    Controls.cancel(p)
    back(p)
    return true
  end
  if f.escort then
    req.follow = tonumber(f.escort.gap.text)
    if
      not req.follow
      or req.follow < 4
      or req.follow > math.max(4, req.grant.escort_distance or 8)
      or req.follow % 1 ~= 0
    then
      f.warning.caption = L("escort-limits")
      return true
    end
    req.passive = f.escort.passive and f.escort.passive.state
  end
  if f.replace then req.replace = f.replace.state end
  Controls.cancel(p)
  local message = Orders.send(p, req)
  p.print(message)
  return true
end

return Controls
