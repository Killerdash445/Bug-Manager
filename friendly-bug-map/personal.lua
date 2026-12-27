local Display = require("display")
local Plan = require("order-plan")
local Rules = require("rules")
local L = require("ui-text").get

local Icons = require("map-icons")
local Personal = {}
local levels = { "team", "line", "count", "icon", "auto" }
local badges = { L("auto-badges"), L("show-badges"), L("jobs-only") }
local filters = {}
for _, action in ipairs(Icons.actions) do
  local title = action == "idle" and L("idle-groups") or L("orders-" .. action)
  badges[#badges + 1] = { "", Icons[action], " ", title }
  filters[#badges] = action
end

local plain = #badges + 1
badges[plain] = L("no-badges")
for _, action in ipairs({ "priority", "area" }) do
  badges[#badges + 1] = Icons.order(action)
  filters[#badges] = action
end

local styles = {
  { name = "mine_scale", key = "scale", items = { "100%", "75%", "125%" } },
  { name = "mine_alpha", key = "alpha", items = { "100%", "75%", "50%" } },
}

local function mission_choices(saved)
  local keys, labels = {}, {}
  local function add(id, title)
    keys[#keys + 1], labels[#labels + 1] = id, title
  end
  for id, title in ipairs(badges) do
    if id ~= plain and not Plan.legacy[filters[id]] then add(id, title) end
  end
  if Plan.legacy[filters[saved]] then add(saved, L("legacy-filter", badges[saved])) end
  add(plain, badges[plain])
  return keys, labels
end

local mission_keys, mission_labels = mission_choices()

function Personal.zoom(p)
  if p.controller_type ~= defines.controllers.remote then return "count" end
  local zoom = p.zoom
  return zoom < 0.035 and "icon" or zoom < 0.09 and "count" or "team"
end

function Personal.activity(mode, action, kind)
  if mode == plain then return true end
  if not mode then return true, action end
  if mode == 3 and not action then return false end
  local state = kind == "bug" and (action or "idle") or nil
  if filters[mode] and filters[mode] ~= state then return false end
  return true, state
end

local minimums = { 1, 2, 5, 10, 25, 50, 100, 250, 500, 1000 }
local policies = { "custom", "filters", "locked" }

local function current(p)
  local teams = storage.personal_maps[p.index]
  return teams and teams[p.force.index]
end

function Personal.routes(p, policy)
  local view = policy ~= "locked" and current(p)
  return not view or not view.hide_route
end

local function filter_count(view)
  local count = view.minimum and 1 or 0
  if view.jobs and view.jobs >= 3 and view.jobs ~= plain then count = count + 1 end
  for _, category in ipairs(Rules.categories) do
    if view[category] then count = count + 1 end
  end
  if view.excluded then count = count + table_size(view.excluded) end
  return count
end

local function edit(p)
  local teams = storage.personal_maps[p.index] or {}
  storage.personal_maps[p.index] = teams
  local id = p.force.index
  teams[id] = teams[id] or { excluded = {} }
  return teams[id]
end

function Personal.viewer(p, policy, active, preset)
  if not p.connected then return end
  local responsive = preset == "Balanced" or preset == "Detailed" or preset == "Tactical"
  local view = policy ~= "locked" and current(p) or nil
  if not view and not active and not responsive then return end
  view = view or { excluded = {} }
  local level = policy ~= "filters" and view.level or (responsive and "auto" or nil)
  local scale = policy ~= "filters" and view.scale or nil
  local alpha = policy ~= "filters" and view.alpha or nil
  local direction = policy ~= "filters" and view.direction or nil
  if
    not active
    and not level
    and not scale
    and not alpha
    and not direction
    and (not view.jobs or view.jobs == plain)
    and filter_count(view) == 0
  then
    return
  end
  return {
    index = p.index,
    level = level == "auto" and Personal.zoom(p) or level,
    view = view,
    badges = view.jobs and view.jobs ~= plain,
    automatic = level == "auto",
    scale = scale,
    alpha = alpha,
    direction = direction,
    player = p,
  }
end

function Personal.mode(viewer, rec)
  local view = viewer.view
  if view.excluded[rec.source] then return end
  if rec.kind == "bug" then
    if view.minimum and (rec.count or 1) < view.minimum then return end
    if
      (rec.biters or rec.spitters or rec.other)
      and not (rec.biters and not view.biters)
      and not (rec.spitters and not view.spitters)
      and not (rec.other and not view.other)
    then
      return
    end
  elseif (rec.kind == "nest" and view.nests) or (rec.kind == "turret" and view.worms) then
    return
  end
  if rec.label == "" or rec.preset == "Minimal" then return "icon" end
  if viewer.level == "count" then return rec.show_count and "count" or "icon" end
  return viewer.level or "team"
end

function Personal.cycle(p)
  if (Display.preferences(p.force).policy or "custom") ~= "custom" then return false end
  local view = edit(p)
  for i, level in ipairs(levels) do
    if level == (view.level or "team") then
      view.level = levels[i + 1]
      return L("view-" .. (view.level or "team"))
    end
  end
end

local function index(items, value)
  for i, item in ipairs(items) do
    if item == value then return i end
  end
  return 1
end

local function menu(grid, add, name, items, hint)
  grid.add { type = "label", caption = L(name), tooltip = hint }.style.horizontally_stretchable =
    true
  local box = add(grid, name, { type = "drop-down", items = items, tooltip = hint })
  box.style.width = 248
end

local function grid(parent, name)
  local box = parent.add { type = "table", name = name, column_count = 2 }
  box.style.horizontally_stretchable = true
  box.style.vertical_spacing = 5
  return box
end

function Personal.build(overview, options, add)
  local box =
    overview.add { type = "flow", name = "filters", direction = "vertical", visible = false }
  box.style.horizontally_stretchable = true
  box.style.vertical_spacing = 4
  box.add { type = "label", name = "summary", style = "heading_2_label" }
  local controls = grid(box, "controls")
  controls.style.vertical_spacing = 4
  local labels, sizes, access = {}, {}, {}
  for i, level in ipairs(levels) do
    labels[i] = L("view-" .. level)
  end
  for i, size in ipairs(minimums) do
    sizes[i] = i == 1 and L("any-size") or (size .. "+")
  end
  for i, policy in ipairs(policies) do
    access[i] = L("policy-" .. policy)
  end
  menu(controls, add, "mine_level", labels, L("view-hint"))
  menu(controls, add, "mine_minimum", sizes, L("size-hint"))
  for _, style in ipairs(styles) do
    menu(controls, add, style.name, style.items, L(style.name .. "-help"))
  end
  menu(controls, add, "mine_jobs", {}, L("mine_jobs-help"))
  menu(controls, add, "mine_source", {}, L("source-hint"))
  add(box, "mine_include", {
    type = "checkbox",
    caption = L("mine_include"),
    state = true,
    tooltip = L("source-hint"),
  })
  box.add { type = "line" }
  add(box, "mine_direction", {
    type = "checkbox",
    caption = L("mine-direction"),
    state = false,
    tooltip = L("mine-direction-hint"),
  })
  add(box, "mine_route", {
    type = "checkbox",
    caption = L("mine-route"),
    state = true,
    tooltip = L("mine-route-hint"),
  })
  box.add { type = "line" }
  box.add {
    type = "label",
    caption = L("filter-types"),
    style = "semibold_label",
    tooltip = L("mixed-hint"),
  }
  local types = box.add { type = "table", name = "types", column_count = 3 }
  types.style.horizontal_spacing = 16
  for _, category in ipairs(Rules.categories) do
    add(types, "mine_" .. category, {
      type = "checkbox",
      caption = L("view-" .. category),
      state = true,
      tooltip = L("mixed-hint"),
    })
  end
  box.add { type = "line" }
  local reset = add(box, "mine_reset", {
    type = "button",
    caption = L("mine_reset"),
    tooltip = L("reset-filters-hint"),
  })
  reset.style.horizontally_stretchable = true
  local policy = grid(options, "access")
  menu(policy, add, "map_policy", access, L("policy-hint"))
  options.add { type = "label", name = "load_info" }.style.single_line = false
end

function Personal.refresh(p, overview, pref, sources, choices, selected)
  local box, policy = overview.filters, pref.policy or "custom"
  local view = current(p) or {}
  local level = policy == "custom" and view.level or "team"
  local locked = policy == "locked"
  local count = filter_count(view)
  local title = L("filters-title", L("view-" .. level))
  if count > 0 then title = L("filters-active", title, count) end
  if locked then box.visible = false end
  box.summary.caption = title
  box.summary.tooltip = L("saved-hint")
  if not box.visible then return end
  local controls = box.controls
  local keys, labels = mission_keys, mission_labels
  if Plan.legacy[filters[view.jobs]] then
    keys, labels = mission_choices(view.jobs)
  end
  choices(controls.mine_jobs, keys, labels, keys)
  controls.mine_jobs.selected_index = index(keys, view.jobs)
  controls.mine_level.enabled = policy == "custom"
  box.mine_direction.enabled = policy == "custom"
  box.mine_route.state = Personal.routes(p, policy)
  box.mine_direction.state = box.mine_direction.enabled and view.direction == true
  controls.mine_level.tooltip = L(policy == "filters" and "labels-fixed" or "view-hint")
  controls.mine_level.selected_index = index(levels, level)
  controls.mine_minimum.selected_index = index(minimums, view.minimum)
  for _, style in ipairs(styles) do
    controls[style.name].enabled = policy == "custom"
    controls[style.name].selected_index = controls[style.name].enabled and view[style.key] or 1
  end
  local source = controls.mine_source
  if #sources == 0 then
    choices(source, { "" }, { L("no-active-sources") })
  else
    choices(source, sources, sources)
  end
  local name = selected(source)
  source.enabled = #sources > 0
  box.mine_include.enabled = source.enabled and not pref.excluded[name]
  box.mine_include.tooltip = L(pref.excluded[name] and "source-disabled" or "source-hint")
  box.mine_include.state = box.mine_include.enabled and not (view.excluded and view.excluded[name])
  for _, key in ipairs(Rules.categories) do
    local field = box.types["mine_" .. key]
    field.enabled = key ~= "nests" or pref.nests
    field.state = field.enabled and not view[key]
  end
end

function Personal.change(p, event, box, action, selected)
  local pref = Display.preferences(p.force)
  local policy = pref.policy or "custom"
  if policy == "locked" or not box.visible then return end
  local el, ev = event.element, defines.events
  local controls = box.controls
  if event.name == ev.on_gui_click and el == box.mine_reset then
    local teams = storage.personal_maps[p.index]
    if teams then teams[p.force.index] = nil end
  elseif event.name == ev.on_gui_selection_state_changed then
    local i = el.selected_index
    for _, style in ipairs(styles) do
      if el == controls[style.name] and style.items[i] and policy == "custom" then
        edit(p)[style.key] = i > 1 and i or nil
        return true
      end
    end
    if el == controls.mine_jobs then
      local mode = selected(el)
      if not badges[mode] then return end
      edit(p).jobs = mode > 1 and mode or nil
    elseif el == controls.mine_level and levels[i] and policy == "custom" then
      edit(p).level = i > 1 and levels[i] or nil
    elseif el == controls.mine_minimum and minimums[i] then
      edit(p).minimum = i > 1 and minimums[i] or nil
    else
      return
    end
  elseif event.name == ev.on_gui_checked_state_changed and el.enabled then
    if el == box.mine_route then
      edit(p).hide_route = not el.state or nil
    elseif el == box.mine_direction and policy == "custom" then
      edit(p).direction = el.state or nil
    elseif el == box.mine_include then
      local name = selected(controls.mine_source)
      if not name or name == "" or pref.excluded[name] then return end
      edit(p).excluded[name] = not el.state or nil
    else
      for _, key in ipairs(Rules.categories) do
        if action == "mine_" .. key and el == box.types[action] then
          edit(p)[key] = not el.state or nil
          return true
        end
      end
      return
    end
  else
    return
  end
  return true
end

function Personal.team(options, pref, team, style)
  options.access.map_policy.selected_index = index(policies, pref.policy)
  options.load_info.caption = L("load-info", team.total, Rules.option("cap"))
  options.load_info.tooltip = L("load-hint", style.cap, team.extra)
end

function Personal.policy(i)
  return policies[i]
end

return Personal
