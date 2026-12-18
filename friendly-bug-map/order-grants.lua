local Plan = require("order-plan")
local L = require("ui-text").get
local Grants = {}
local presets = {
  { move = true, gather = true },
  { move = true, defend = true, patrol = true, escort = true },
  { move = true, attack = true, defend = true, patrol = true, gather = true, escort = true },
}
local attitudes = { -4, 0, 6 }
local guard_fields = { "guard_radius", "escort_distance" }
local function fill(section, g)
  local extra = section.advanced
  extra.stops.text = tostring(g.stops or 2)
  extra.replacements.text = tostring(g.replacements or 0)
  extra.automatic.state = g.automatic == true
  for _, key in ipairs(guard_fields) do
    extra[key].text = tostring(g[key] or "")
  end
  extra.attitude.selected_index = g.aggression == -4 and 1 or g.aggression == 6 and 3 or 2
  for _, action in ipairs(Plan.actions) do
    local spec = g.overrides and g.overrides[action] or {}
    for _, key in ipairs({ "limit", "cooldown" }) do
      section.individual[action .. key].text = tostring(spec[key] or "")
    end
  end
end

function Grants.build(section, g)
  local presets_row = section.add { type = "flow", name = "templates" }
  local items = { L("preset-support"), L("preset-defence"), L("preset-all") }
  for _, rule in ipairs(storage.rules) do
    if rule.orders then items[#items + 1] = L("preset-copy", rule.name) end
  end
  local menu = presets_row.add { type = "drop-down", name = "list", items = items }
  menu.selected_index = 1
  menu.style.width = 232
  presets_row.add {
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
  local extra = section.add { type = "table", name = "advanced", column_count = 2 }
  for _, key in ipairs({ "stops", "replacements" }) do
    extra.add { type = "label", caption = L("adv-" .. key), tooltip = L("adv-" .. key .. "-hint") }
    extra.add { type = "textfield", name = key, numeric = true }.style.width = 78
  end
  extra.add { type = "label", caption = L("adv-automatic") }
  local auto = extra.add { type = "checkbox", name = "automatic", state = false }
  auto.tooltip = L("adv-automatic-hint")
  extra.add { type = "label", caption = L("adv-attitude"), tooltip = L("attitude-help") }
  local attitudes_list = { L("cautious"), L("normal"), L("bold") }
  local attitude = extra.add { type = "drop-down", name = "attitude", items = attitudes_list }
  attitude.tooltip = L("attitude-help")
  for _, key in ipairs(guard_fields) do
    local hint = L("adv-" .. key .. "-hint")
    extra.add { type = "label", caption = L("adv-" .. key), tooltip = hint }
    extra.add { type = "textfield", name = key, numeric = true, tooltip = hint }.style.width = 78
  end
  extra.add { type = "label", caption = L("team-cancel"), tooltip = L("team-cancel-help") }
  extra.add {
    type = "checkbox",
    name = "team_cancel",
    state = g.team_cancel == true,
    tooltip = L("team-cancel-help"),
  }
  local grid = section.add { type = "table", name = "individual", column_count = 3 }
  for _, key in ipairs({ "command", "units", "cooldown" }) do
    grid.add { type = "label", caption = L("adv-" .. key), tooltip = L("adv-inherit") }
  end
  for _, action in ipairs(Plan.actions) do
    grid.add { type = "label", caption = L("orders-" .. action) }
    for _, key in ipairs({ "limit", "cooldown" }) do
      local field = grid.add { type = "textfield", name = action .. key, numeric = true }
      field.style.width = 108
      field.tooltip = L("adv-inherit")
    end
  end
  fill(section, g)
end

function Grants.direction(section, reset)
  local show = section.settings.visible
  section.more.visible = show
  section.templates.visible = show
  section.advanced.visible = show and section.more.state
  section.individual.visible = section.advanced.visible
  if reset then
    section.advanced.team_cancel.state = false
    fill(section, {})
  end
end

function Grants.apply(section)
  local i = section.templates.list.selected_index
  local g = presets[i]
  if not g then
    for _, rule in ipairs(storage.rules) do
      if rule.orders then
        i = i - 1
        if i == #presets then
          g = rule.orders
          break
        end
      end
    end
  end
  if not g then return end
  local grid = section.settings
  for _, action in ipairs(Plan.actions) do
    grid[action].state = g[action] == true and grid[action].enabled
  end
  if g.limit then
    for _, spec in ipairs(Plan.limits) do
      grid[spec[1]].text = tostring(g[spec[1]] or spec[2])
    end
    fill(section, g)
    section.more.state = true
    Grants.direction(section, false)
  end
end

local function number(field, low, high)
  local n = tonumber(field.text)
  if n and n % 1 == 0 and n >= low and n <= high then return n end
end

function Grants.read(section, g)
  local extra = section.advanced
  if extra.team_cancel.state and not g.cancel then return L("team-cancel-error") end
  g.team_cancel = extra.team_cancel.state
  for _, key in ipairs(guard_fields) do
    if extra[key].text ~= "" then
      g[key] = number(extra[key], 3, 24)
      if not g[key] then return L("orders-bad-value", L("adv-" .. key), 3, 24) end
    end
  end
  g.stops = number(extra.stops, 2, 12)
  g.replacements = number(extra.replacements, 0, 100)
  g.aggression = attitudes[extra.attitude.selected_index]
  if not g.stops or not g.replacements or not g.aggression then return L("advanced-error") end
  if g.patrol and Plan.limit(g, "patrol", g.stops) >= 3599 then return L("patrol-time") end
  g.automatic = extra.automatic.state and g.replacements > 0
  if g.replacements > 0 and not storage.reinforcements then return L("new-api") end
  for _, key in ipairs(Plan.actions) do
    local a, b = section.individual[key .. "limit"], section.individual[key .. "cooldown"]
    if a.text ~= "" or b.text ~= "" then
      local cap = number(a, g.minimum, g.limit)
      local seconds = number(b, 1, 3600)
      if a.text ~= "" and not cap or b.text ~= "" and not seconds then
        return L("override-error", L("orders-" .. key), g.minimum, g.limit)
      end
      g.overrides = g.overrides or {}
      g.overrides[key] = { limit = cap, cooldown = seconds }
    end
  end
end
return Grants
