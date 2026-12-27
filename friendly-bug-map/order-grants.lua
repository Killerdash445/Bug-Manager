local Plan = require("order-plan")
local L = require("ui-text").get
local Grants = {}
local presets = {
  { escort = true },
  { priority = true, area = true },
  { priority = true, area = true, escort = true },
}
local pages = { "recruitment", "intelligence", "targets", "escorts", "overrides" }
local switches = {
  recruitment = { "automatic", "team_cancel", "return_home" },
  intelligence = { "memory" },
  targets = { "charted" },
  escorts = { "hold", "allow_passive" },
}
local page_for = {
  retries = "intelligence",
  squad_size = "intelligence",
  max_span = "targets",
  pursuit = "targets",
  clear_seconds = "targets",
  escort_distance = "escorts",
  grace = "escorts",
}
local function menu(parent, key, items)
  local labels = {}
  for _, item in ipairs(items) do
    labels[#labels + 1] = L("grant-" .. item)
  end
  return parent.add {
    name = key,
    type = "drop-down",
    items = labels,
    selected_index = 1,
    tags = { fbm_field = key == "profile" and "preview" or "browse" },
  }
end

local function inputs(parent, name, columns)
  local grid = parent.add { type = "table", name = name, column_count = columns or 2 }
  grid.style.horizontal_spacing = 12
  grid.style.vertical_spacing = 4
  return grid
end

local function fields(box, list, grant, page)
  for _, spec in ipairs(list) do
    local key, default, low, high = table.unpack(spec)
    if not page or (page_for[key] or "recruitment") == page then
      local hint = L("grant-bound", L("grant-tip-" .. key), default, low, high)
      box.add { type = "label", caption = L("grant-opt-" .. key), tooltip = hint }
      box.add {
        type = "textfield",
        numeric = true,
        name = key,
        text = tostring(grant[key] or default),
        tooltip = hint,
      }.style.width =
        86
    end
  end
end

local function extras(section, grant)
  for _, page in ipairs(pages) do
    local row = inputs(section, page, page == "overrides" and 3 or 2)
    if page == "intelligence" then
      row.add { type = "label", caption = L("grant-profile"), tooltip = L("grant-profiles-tip") }
      local list = menu(row, "profile", Plan.profiles)
      for i, name in ipairs(Plan.profiles) do
        if name == (grant.intelligence or "coordinated") then list.selected_index = i end
      end
    end
    fields(row, Plan.advanced, grant, page)
    for _, key in ipairs(switches[page] or {}) do
      local hint = L("grant-tip-" .. key)
      row.add { type = "label", caption = L("grant-opt-" .. key), tooltip = hint }
      row.add { type = "checkbox", name = key, state = grant[key] == true, tooltip = hint }
    end
  end
  fields(section.targets, Plan.categories, grant)
  fields(inputs(section, "budget"), Plan.budget, grant)
  local grid = section.overrides
  for _, key in ipairs({ "command", "units", "cooldown" }) do
    grid.add { type = "label", caption = L("adv-" .. key), tooltip = L("adv-inherit") }
  end
  for _, action in ipairs(Plan.actions) do
    grid.add { type = "label", caption = L("orders-" .. action) }
    local spec = grant.overrides and grant.overrides[action] or {}
    for _, key in ipairs({ "limit", "cooldown" }) do
      local field = grid.add { type = "textfield", name = action .. key, numeric = true }
      field.style.width = 94
      field.text, field.tooltip = tostring(spec[key] or ""), L("adv-inherit")
    end
  end
end

function Grants.build(section, grant)
  local legacy = {}
  for key in pairs(Plan.legacy) do
    if grant[key] then legacy[key] = true end
  end
  if next(legacy) then
    legacy.laps, legacy.stops = grant.laps, grant.stops
    legacy.guard_radius, legacy.aggression = grant.guard_radius, grant.aggression
    section.tags = { legacy = legacy }
  end
  local row = section.add { type = "flow", name = "templates" }
  menu(row, "list", { "support", "assault", "everything" })
  row.add {
    type = "button",
    name = "use",
    caption = L("preset-use"),
    tooltip = L("preset-info"),
    tags = { fbm = "order_preset" },
  }
  section.swap_children(4, #section.children)
  section.add {
    type = "checkbox",
    name = "more",
    state = false,
    caption = L("order-advanced"),
    tags = { fbm_field = "preview" },
  }
  section.swap_children(5, #section.children)
  local mode = menu(section, "mode", pages)
  mode.tags = { fbm_field = "order_page" }
  section.add {
    type = "button",
    name = "defaults",
    caption = L("restore-section"),
    tooltip = L("restore-section-help"),
    tags = { fbm = "order_defaults" },
  }
  extras(section, grant)
end

function Grants.direction(section, reset)
  local show = section.forward.state or section.reverse.state
  section.more.visible = show
  section.more.tags = { fbm_field = "order_page" }
  section.settings.visible = show and not section.more.state
  section.templates.visible = section.settings.visible
  section.help.visible = section.settings.visible
  if reset then
    section.more.state = false
    section.tags = {}
    for page, keys in pairs(switches) do
      for _, key in ipairs(keys) do
        section[page][key].state = false
      end
    end
  end
  section.mode.visible = show and section.more.state
  section.defaults.visible = section.mode.visible
  for i, page in ipairs(pages) do
    section[page].visible = section.mode.visible and section.mode.selected_index == i
  end
  section.budget.visible = section.intelligence.visible
    and Plan.profiles[section.intelligence.profile.selected_index] == "custom"
end

function Grants.defaults(section)
  local page = pages[section.mode.selected_index]
  if not page or not section.mode.visible then return end
  local row = section[page]
  local function reset(box, list)
    for _, spec in ipairs(list) do
      local field = box[spec[1]]
      if field and field.type == "textfield" then field.text = tostring(spec[2]) end
    end
  end
  reset(row, Plan.advanced)
  for _, key in ipairs(switches[page] or {}) do
    row[key].state = false
  end
  if page == "intelligence" then
    row.profile.selected_index = 2
    reset(section.budget, Plan.budget)
  elseif page == "targets" then
    reset(row, Plan.categories)
  elseif page == "overrides" then
    for _, key in ipairs(Plan.actions) do
      row[key .. "limit"].text = ""
      row[key .. "cooldown"].text = ""
    end
  end
end

function Grants.apply(section)
  local g = presets[section.templates.list.selected_index]
  if not g then return end
  for _, action in ipairs(Plan.actions) do
    local el = section.settings[action]
    el.state = g[action] == true and el.enabled
  end
end

local function number(field, low, high)
  local n = tonumber(field.text)
  if n and n % 1 == 0 and n >= low and n <= high then return n end
end

local function invalid(section, page, message)
  section.more.state = true
  for i, key in ipairs(pages) do
    if key == page then section.mode.selected_index = i end
  end
  Grants.direction(section)
  return message
end

local function read(section, g, specs, group)
  for _, spec in ipairs(specs) do
    local k, _, low, high = table.unpack(spec)
    local page = group or page_for[k] or "recruitment"
    local input = section[page][k]
    g[k] = number(input, low, high)
    if not g[k] then
      local message = L("orders-bad-value", L("grant-opt-" .. k), low, high)
      return invalid(section, page == "budget" and "intelligence" or page, message)
    end
  end
end

function Grants.read(section, g)
  for k, v in pairs(section.tags.legacy or {}) do
    g[k] = v
  end
  for page, keys in pairs(switches) do
    for _, key in ipairs(keys) do
      g[key] = section[page][key].state
    end
  end
  if g.team_cancel and not g.cancel then
    return invalid(section, "recruitment", L("team-cancel-error"))
  end
  g.intelligence = Plan.profiles[section.intelligence.profile.selected_index]
  if not g.intelligence then return L("advanced-error") end
  local issue = read(section, g, Plan.advanced)
    or read(section, g, Plan.categories, "targets")
    or g.intelligence == "custom" and read(section, g, Plan.budget, "budget")
  if issue then return issue end
  if g.priority or g.area then
    if g.unit + g.structure + g.spawner + g.turret == 0 then
      return invalid(section, "targets", L("no-targets"))
    end
  end
  if g.replacements > 0 and not storage.reinforcements then
    return invalid(section, "recruitment", L("new-api"))
  end
  local grid = section.overrides
  for _, key in ipairs(Plan.actions) do
    local a, b = grid[key .. "limit"], grid[key .. "cooldown"]
    if a.text ~= "" or b.text ~= "" then
      local cap = number(a, g.minimum, g.limit)
      local seconds = number(b, 1, 3600)
      if a.text ~= "" and not cap or b.text ~= "" and not seconds then
        return invalid(
          section,
          "overrides",
          L("override-error", L("orders-" .. key), g.minimum, g.limit)
        )
      end
      g.overrides = g.overrides or {}
      g.overrides[key] = { limit = cap, cooldown = seconds }
    end
  end
end

return Grants
