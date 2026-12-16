local Display = require("display")
local Rules = require("rules")
local L = require("ui-text").get

local Personal = {}
local levels = { "team", "line", "count", "icon" }
local minimums = { 1, 2, 5, 10, 25, 50, 100, 250, 500, 1000 }
local policies = { "custom", "filters", "locked" }

local function current(p)
  local teams = storage.personal_maps[p.index]
  return teams and teams[p.force.index]
end

local function filter_count(view)
  local count = view.minimum and 1 or 0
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

function Personal.viewer(p, policy)
  if policy == "locked" or not p.connected then return end
  local view = current(p)
  if not view then return end
  local level = policy ~= "filters" and view.level or nil
  if not level and filter_count(view) == 0 then return end
  return { index = p.index, level = level, view = view }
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
  if rec.label == "" then return "team" end
  if viewer.level == "count" then
    if rec.preset == "Minimal" then return "team" end
    return rec.show_count and "count" or "icon"
  end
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
  local button = add(overview, "my_filters", { type = "button", tooltip = L("filters-help") })
  button.style.horizontally_stretchable = true
  button.style.top_margin = 4
  local box =
    overview.add { type = "flow", name = "filters", direction = "vertical", visible = false }
  box.style.horizontally_stretchable = true
  box.style.vertical_spacing = 7
  box.add { type = "label", caption = L("filter-heading"), style = "heading_2_label" }
  local controls = grid(box, "controls")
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
  menu(controls, add, "mine_source", {}, L("source-hint"))
  add(box, "mine_include", {
    type = "checkbox",
    caption = L("mine_include"),
    state = true,
    tooltip = L("source-hint"),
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
  overview.my_filters.enabled = not locked
  local count = filter_count(view)
  local title = L("filters-title", L("view-" .. level))
  if count > 0 then title = L("filters-active", title, count) end
  if locked then box.visible = false end
  overview.my_filters.caption = locked and L("view-locked")
    or box.visible and L("map-back")
    or title
  local hint = locked and "filters-locked" or box.visible and "saved-hint" or "filters-help"
  overview.my_filters.tooltip = L(hint)
  overview.my_filters.toggled = box.visible
  if not box.visible then return end
  local controls = box.controls
  controls.mine_level.enabled = policy == "custom"
  controls.mine_level.tooltip = L(policy == "filters" and "labels-fixed" or "view-hint")
  controls.mine_level.selected_index = index(levels, level)
  controls.mine_minimum.selected_index = index(minimums, view.minimum)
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
  if pref.policy == "locked" or not box.visible then return end
  local el, ev = event.element, defines.events
  local controls = box.controls
  if event.name == ev.on_gui_click and el == box.mine_reset then
    local teams = storage.personal_maps[p.index]
    if teams then teams[p.force.index] = nil end
  elseif event.name == ev.on_gui_selection_state_changed then
    local i = el.selected_index
    if el == controls.mine_level and levels[i] and pref.policy ~= "filters" then
      edit(p).level = i > 1 and levels[i] or nil
    elseif el == controls.mine_minimum and minimums[i] then
      edit(p).minimum = i > 1 and minimums[i] or nil
    else
      return
    end
  elseif event.name == ev.on_gui_checked_state_changed and el.enabled then
    if el == box.mine_include then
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
