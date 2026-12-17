local Text = require("ui-text")
local L = Text.get
local Profiles = require("team-profiles")
local Editor = {}
local fields = {
  evolution = {
    { "initial", "", 0, 100 },
    { "minimum", 0, 0, 100 },
    { "maximum", 100, 0, 100 },
    { "per_minute", 0, -100, 100 },
    { "per_nest_lost", 0, -100, 100 },
    { "per_pollution", 0, -100, 100 },
    { "interval", 5, 1, 3600 },
  },
  expansion = {
    { "interval", 60, 1, 3600 },
    { "timeout", 60, 1, 3600 },
    { "min_units", 5, 1, 100 },
    { "max_units", 10, 1, 100 },
    { "leave", 2, 0, 155 },
    { "radius", 32, 1, 128 },
    { "min_distance", 32, 16, 256 },
    { "max_distance", 96, 16, 256 },
    { "spacing", 24, 8, 256 },
    { "population_limit", 1000, 1, 1000000 },
    { "colony_limit", 10, 1, 1000 },
    { "limit_radius", 128, 16, 512 },
    { "clearance", 24, 1, 128 },
  },
}

local function add(parent, kind, name, caption)
  local el = parent.add { type = kind, name = name, caption = caption, tags = { fbm_quick = name } }
  if kind == "label" then
    el.style.single_line = false
    el.style.maximal_width = 492
  end
  return el
end

local function menu(row, name, width)
  local item = row.add { type = "drop-down", name = name, items = {}, tags = { fbm_quick = name } }
  item.style.width = width
  return item
end

local function choices(el, list, preferred)
  local names = {}
  for _, item in pairs(list) do
    names[#names + 1] = item.name
  end
  table.sort(names)
  el.items = names
  el.selected_index = 0
  for i, name in ipairs(names) do
    if name == preferred then el.selected_index = i end
  end
end

local function scope(p, box)
  local row = box.scope
  local source = row.source_team
  local surface = row.world
  local force = game.forces[source.items[source.selected_index] or ""]
  local world = game.get_surface(surface.items[surface.selected_index] or "")
  if force and world and not p.force.get_surface_hidden(world) then return force, world end
end

local function field(grid, key, value, tooltip)
  local caption = L("pf-" .. key)
  grid.add { type = "label", caption = caption, tooltip = tooltip }
  local input =
    grid.add { type = "textfield", name = key, text = tostring(value), tooltip = tooltip }
  input.style.width = 190
end

local function populate(box, kind, options)
  local grid = box.inputs
  grid.clear()
  local point = options.origin or options.position or {}
  if kind == "expansion" then
    field(grid, "spawner", options.spawner or "biter-spawner", L("pf-spawner-help"))
    field(grid, "names", table.concat(options.names or {}, ", "), L("pf-names-help"))
    field(grid, "avoid", table.concat(options.avoid_forces or {}, ", "), L("pf-avoid-help"))
  end
  for _, f in ipairs(fields[kind]) do
    local key, default, low, high = table.unpack(f)
    local value = options[key]
    if key == "initial" then value = nil end
    if value and (key == "interval" or key == "timeout") then
      value = value / 60
    elseif value and kind == "evolution" then
      value = value * 100
    end
    local hint = kind == "evolution" and key ~= "interval" and L("pf-percent", low, high)
      or L("orders-bounds", low, high)
    field(grid, key, value or default, hint)
  end
  box.location_row.x.text = tostring(point.x or "")
  box.location_row.y.text = tostring(point.y or "")
  box.wanderers.visible = kind == "expansion"
  box.wanderers.state = options.allow_wander == true
  box.reason.caption = L("pf-" .. kind .. "-hint")
  box.location_row.title.caption = L("pf-" .. kind .. "-point")
end

local function load(p, box)
  local force, surface = scope(p, box)
  local kind = box.scope.mode.selected_index == 1 and "evolution" or "expansion"
  local tags = { kind = kind, revision = storage.profile_revision }
  local info, reason
  if force then
    info, reason = Profiles.read(force, surface)
    tags.key = Profiles.key(force, surface)
  end
  box.tags = tags
  box.result.caption = reason or ""
  box.review.visible = false
  box.commands.save.caption = L("pf-review")
  box.commands.stop.caption = L("pf-stop")
  box.commands.stop.visible = info and info[kind] ~= nil or false
  box.commands.save.visible = info ~= nil
  box.inputs.visible = info ~= nil
  box.location_row.visible = info ~= nil
  box.wanderers.visible = false
  box.reason.visible = info ~= nil
  if not info then
    box.status.caption = L("pf-select")
    return
  end
  local x = info.expansion
  local evolution = L(info.evolution and "pf-active" or "pf-native")
  local expansion = L(x and "pf-active" or "pf-native")
  local current = math.floor(info.current * 10000 + 0.5) / 100
  local status = L("pf-status", current, evolution, expansion)
  if x then
    status = L(
      "pf-attempts",
      status,
      x.built or 0,
      x.attempts or 0,
      x.pending and L("pf-pending", x.pending) or x.reason or "—"
    )
  end
  box.status.caption = status
  local record = storage.team_profiles[tags.key]
  populate(box, kind, record and record[kind] or {})
end

function Editor.build(p, admin)
  local box = admin.add {
    type = "frame",
    name = "profiles",
    direction = "vertical",
    style = "inside_shallow_frame_with_padding",
  }
  box.style.horizontally_stretchable = true
  add(box, "label", "intro", L("pf-intro")).style.font = "default-bold"
  local row = box.add { type = "flow", name = "scope" }
  local team = menu(row, "source_team", 160)
  local world = menu(row, "world", 155)
  local mode = menu(row, "mode", 148)
  team.tooltip = L("pf-team")
  world.tooltip = L("pf-world")
  choices(team, game.forces)
  choices(world, game.surfaces, p.surface.name)
  mode.items = { L("pf-evolution"), L("pf-expansion") }
  mode.selected_index = 1
  add(box, "label", "status", "")
  add(box, "label", "reason", "")
  local location = box.add { type = "flow", name = "location_row" }
  location.style.vertical_align = "center"
  add(location, "label", "title", "")
  for _, key in ipairs({ "x", "y" }) do
    location.add { type = "label", caption = key:upper() }
    location.add { type = "textfield", name = key, text = "" }.style.width = 82
  end
  add(location, "button", "use_point", L("pf-use")).tooltip = L("pf-use-hint")
  local grid = box.add { type = "table", name = "inputs", column_count = 2 }
  grid.style.horizontal_spacing = 14
  box.add {
    type = "checkbox",
    name = "wanderers",
    caption = L("orders-wander"),
    state = false,
    tooltip = L("orders-wander-help"),
  }
  add(box, "label", "review", "").style.font = "default-bold"
  add(box, "label", "result", "")
  local bar = box.add { type = "flow", name = "commands" }
  add(bar, "button", "reload_profile", L("pf-reload")).tooltip = L("pf-reload-hint")
  add(bar, "button", "stop", L("pf-stop"))
  add(bar, "button", "save", L("pf-review")).style = "confirm_button"
  load(p, box)
  return box
end

local function csv(text)
  if not text:find("%S") then return nil end
  local result = {}
  for part in (text .. ","):gmatch("(.-),") do
    result[#result + 1] = part:match("^%s*(.-)%s*$")
  end
  return result
end

local function read(box, force, surface)
  local kind = box.tags.kind
  local grid = box.inputs
  local options = {}
  local signature = {}
  for _, f in ipairs(fields[kind]) do
    local key, _, low, high = table.unpack(f)
    local raw = grid[key].text
    local value = tonumber(raw)
    signature[#signature + 1] = raw
    if key ~= "initial" or raw ~= "" then
      local percent = kind == "evolution" and key ~= "interval"
      if not value or not (value >= low and value <= high) or (not percent and value % 1 ~= 0) then
        return nil, L("pf-invalid", L("pf-" .. key), low, high)
      end
      if percent then
        value = value / 100
      elseif key == "interval" or key == "timeout" then
        value = value * 60
      end
      options[key] = value
    end
  end
  if kind == "expansion" or options.per_pollution ~= 0 then
    local x, y = tonumber(box.location_row.x.text), tonumber(box.location_row.y.text)
    if
      not x
      or not y
      or not (math.abs(x) <= 1000000 and math.abs(y) <= 1000000)
      or not surface.is_chunk_generated({ math.floor(x / 32), math.floor(y / 32) })
    then
      return nil, L("pf-point-error")
    end
    local pos = { x = x, y = y }
    signature[#signature + 1] = x
    signature[#signature + 1] = y
    if kind == "expansion" then
      if
        surface.count_entities_filtered {
          force = force,
          type = "unit-spawner",
          position = pos,
          radius = 2,
          limit = 1,
        } == 0
      then
        return nil, L("pf-nest-error")
      end
      options.origin = pos
      options.spawner = grid.spawner.text
      options.names = csv(grid.names.text)
      options.avoid_forces = csv(grid.avoid.text)
      options.allow_wander = box.wanderers.state
      for _, name in ipairs({ "spawner", "names", "avoid" }) do
        signature[#signature + 1] = grid[name].text
      end
      signature[#signature + 1] = options.allow_wander
    else
      options.position = pos
    end
  end
  if kind == "evolution" and options.minimum > options.maximum then return nil, L("pf-bounds") end
  if
    kind == "expansion"
    and (options.min_distance > options.max_distance or options.min_units > options.max_units)
  then
    return nil, L("pf-bounds")
  end
  return options, nil, signature
end

local function apply(p, box, stop)
  local force, surface = scope(p, box)
  local tags = box.tags
  if
    not force
    or tags.key ~= Profiles.key(force, surface)
    or tags.revision ~= storage.profile_revision
  then
    return L("pf-stale")
  end
  local options, err, signature = false, nil, { "stop" }
  if not stop then
    options, err, signature = read(box, force, surface)
  end
  if err then return err end
  if not Text.same(tags.pending, signature) then
    tags.pending = signature
    box.tags = tags
    box.review.visible = true
    box.review.caption = L(
      stop and "pf-confirm-stop" or "pf-confirm-save",
      L("pf-" .. tags.kind),
      force.name,
      surface.name
    )
    box.commands.save.caption = L(stop and "pf-review" or "pf-confirm")
    box.commands.stop.caption = L(stop and "pf-confirm-stop-button" or "pf-stop")
    return nil
  end
  local result, reason = Profiles.change(force, surface, tags.kind, options)
  if not result then return reason end
  load(p, box)
  return L(stop and "pf-stopped" or "pf-saved", force.name, surface.name)
end

function Editor.event(p, box, el, event)
  if not p.admin or not box.visible then return false end
  if event.name == defines.events.on_gui_selection_state_changed and el.parent == box.scope then
    load(p, box)
  elseif event.name ~= defines.events.on_gui_click then
    return false
  elseif el == box.commands.reload_profile then
    local team, world = box.scope.source_team, box.scope.world
    choices(team, game.forces, team.items[team.selected_index])
    choices(world, game.surfaces, world.items[world.selected_index])
    load(p, box)
  elseif el == box.location_row.use_point then
    local force, surface = scope(p, box)
    if force and surface == p.surface then
      box.location_row.x.text = tostring(p.position.x)
      box.location_row.y.text = tostring(p.position.y)
      box.result.caption = ""
    else
      box.result.caption = L("pf-other-world")
    end
  elseif el == box.commands.save or el == box.commands.stop then
    box.result.caption = apply(p, box, el == box.commands.stop) or ""
  else
    return false
  end
  return true
end

return Editor
