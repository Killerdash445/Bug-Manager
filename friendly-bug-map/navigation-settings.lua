local UI = require("ui-controls")
local L = require("ui-text").get
local Plan = require("order-plan")
local Activity = require("activity")
local Routing = {}
local modes = { "native", "adaptive", "wide", "regional", "column", "front", "memory" }

local function source(name)
  local force = game.forces[name]
  if not force then return end
  for _, route in ipairs(storage.routes[name] or {}) do
    local rule = route.rule
    local grant = rule.orders
    if
      grant
      and (
        (name == rule.source and grant.forward)
        or (rule.two and name == rule.receiver and grant.reverse)
      )
    then
      return force
    end
  end
end

Routing.source = source

function Routing.teams(menu)
  local keys = {}
  for name in pairs(storage.routes) do
    if source(name) then keys[#keys + 1] = name end
  end
  table.sort(keys)
  UI.choices(menu, keys, keys)
end

function Routing.build(parent)
  local box = parent.add { type = "flow", name = "routing", direction = "vertical" }
  box.style.horizontally_stretchable = true
  local function note(name)
    local label = box.add { type = "label", name = name }
    label.style.single_line = false
    label.style.horizontally_squashable = true
  end
  UI.add(box, "team", { type = "drop-down", items = {}, tooltip = L("routing-team") })
  note("status")
  local buttons = box.add { type = "table", name = "modes", column_count = 2 }
  buttons.style.horizontally_stretchable = true
  for _, mode in ipairs(modes) do
    local el = UI.add(buttons, mode, { type = "button", caption = L("routing-" .. mode) })
    el.style.horizontally_stretchable = true
    el.style.minimal_width = 70
  end
  note("detail")
  box.add { type = "line" }.style.horizontally_stretchable = true
  note("policy")
  UI.add(box, "fallback", { type = "button", tooltip = L("routing-fallback-hint") })
end

local function available(mode)
  return mode == "native" or storage.order_api and storage.navigation_modes[mode] == true
end

function Routing.refresh(box)
  if box.tags.rules ~= storage.revision then Routing.teams(box.team) end
  local name = UI.selected(box.team)
  local force = name and source(name)
  box.tags = {
    rules = storage.revision,
    revision = storage.navigation_revision,
    index = force and force.index,
  }
  box.team.visible = force ~= nil
  box.modes.visible = force ~= nil
  box.detail.visible = force ~= nil
  box.policy.caption = L(storage.native_only and "routing-locked" or "routing-enabled")
  box.fallback.caption = L(storage.native_only and "routing-resume" or "routing-fallback")
  if not force then
    box.status.caption = L("routing-empty")
    return
  end
  local profile = storage.navigation_profiles[force.index]
  local saved = profile and profile.force == force and profile.mode or "native"
  local effective = Plan.navigation(name) or "native"
  box.status.caption = L("routing-current", L("routing-" .. effective), L("routing-" .. saved))
  box.detail.caption = L("routing-" .. saved .. "-hint")
  for _, mode in ipairs(modes) do
    local el = box.modes[mode]
    el.toggled = mode == saved
    el.enabled = available(mode)
    el.tooltip = L(el.enabled and "routing-" .. mode .. "-hint" or "routing-missing")
  end
end

function Routing.event(p, box, el, event)
  if not p.admin or not box.visible then return end
  if el == box.team then return event.name == defines.events.on_gui_selection_state_changed end
  if event.name ~= defines.events.on_gui_click then return end
  if el ~= box.fallback and el.parent ~= box.modes then return end
  local tags = box.tags
  if tags.rules ~= storage.revision or tags.revision ~= storage.navigation_revision then
    p.print(L("stale-list"))
    return true
  end
  local message
  if el == box.fallback then
    storage.native_only = not storage.native_only
    message = L(storage.native_only and "routing-locked" or "routing-enabled")
  else
    local name, mode = UI.selected(box.team), el.name
    local force = name and source(name)
    if not force or force.index ~= tags.index or not available(mode) then
      p.print(L("stale-list"))
      return true
    end
    storage.navigation_profiles[force.index] = mode ~= "native" and { force = force, mode = mode }
      or nil
    message = L("routing-saved", name, L("routing-" .. mode))
  end
  storage.navigation_revision = storage.navigation_revision + 1
  Activity.log(p, "routing", message)
  return true
end

return Routing
