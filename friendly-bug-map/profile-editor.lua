local Text = require("ui-text")
local L = Text.get
local Profiles = require("team-profiles")
local Editor = {}
local Activity = require("activity")
local modes = { "evolution", "expansion", "defence" }
local fields = {
  evolution = {
    { "initial", "", 0, 100 },
    { "minimum", 0, 0, 100 },
    { "maximum", 100, 0, 100 },
    { "taper", 0, 0, 100 },
    { "per_minute", 0, -100, 100 },
    { "per_nest_lost", 0, -100, 100 },
    { "per_pollution", 0, -100, 100 },
    { "interval", 5, 1, 3600 },
  },
  defence = {
    { "limit", 8, 1, 100 },
    { "leave", 2, 0, 155 },
    { "radius", 32, 1, 128 },
    { "duration", 30, 1, 300 },
    { "cooldown", 120, 1, 3600 },
    { "aggression", 12, 3, 24 },
    { "retreat", 25, 0, 100 },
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
    { "min_population", 0, 0, 999999 },
    { "min_evolution", 0, 0, 100 },
    { "min_pollution", 0, 0, 1000000 },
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
  if kind == "defence" then
    field(grid, "names", table.concat(options.names or {}, ", "), L("pf-names-help"))
  elseif kind == "expansion" then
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
  box.wanderers.visible = kind ~= "evolution"
  box.location_row.visible = kind ~= "defence"
  box.wanderers.state = options.allow_wander == true
  box.reason.caption = L("pf-" .. kind .. "-hint")
  if kind ~= "defence" then box.location_row.title.caption = L("pf-" .. kind .. "-point") end
end

local templates = {
  evolution = {
    { "steady", { per_minute = "0", per_nest_lost = "0", per_pollution = "0", taper = "0" } },
    { "gradual", { per_minute = "0.05", per_nest_lost = "0", per_pollution = "0", taper = "50" } },
  },
  expansion = {
    { "small", { interval = "180", min_units = "3", max_units = "6", leave = "4" } },
    { "standard", { interval = "60", min_units = "5", max_units = "10", leave = "2" } },
  },
}

local function reset_review(box)
  local tags = box.tags
  tags.pending = nil
  box.tags = tags
  box.review.visible = false
  box.commands.save.caption = L("pf-review")
  box.commands.stop.caption = L("pf-stop")
end

local function load(p, box)
  local force, surface = scope(p, box)
  local kind = modes[box.scope.mode.selected_index] or "evolution"
  local tags = { kind = kind, revision = storage.profile_revision }
  local info, reason
  if force then
    info, reason = Profiles.read(force, surface)
    tags.key = Profiles.key(force, surface)
  end
  box.tags = tags
  box.result.caption = reason or ""
  reset_review(box)
  box.presets.visible = info ~= nil and templates[kind] ~= nil
  if box.presets.visible then
    for i, template in ipairs(templates[kind]) do
      local button = box.presets["preset" .. i]
      button.caption = L("pf-" .. template[1])
      button.tooltip = L("pf-" .. template[1] .. "-hint")
    end
  end
  local record = storage.team_profiles[tags.key]
  box.commands.stop.visible = info ~= nil
    and (info[kind] ~= nil or record ~= nil and record[kind] ~= nil)
  box.templates.visible = info ~= nil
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
  local origin = record and record.expansion and record.expansion.origin
  if not origin and surface == p.surface then origin = p.position end
  if origin then
    local function count(type)
      return surface.count_entities_filtered {
        force = force,
        position = origin,
        radius = 128,
        type = type,
        limit = 10001,
      }
    end
    local units = count("unit")
    local nests = count("unit-spawner")
    box.status.caption = L(
      "pf-census",
      status,
      units > 10000 and "10000+" or units,
      nests > 10000 and "10000+" or nests,
      record and record.defences or 0
    )
  end
  if record and record.defence then
    box.status.caption = L("pf-defending", box.status.caption, record.reason or "—")
  end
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
  mode.items = { L("pf-evolution"), L("pf-expansion"), L("pf-defence") }
  mode.selected_index = 1
  add(box, "label", "status", "")
  local tools = box.add { type = "flow", name = "templates" }
  add(tools, "button", "copy_settings", L("copy-settings")).tooltip = L("copy-help")
  add(tools, "button", "paste_settings", L("paste-settings")).tooltip = L("copy-help")
  local presets = box.add { type = "flow", name = "presets" }
  presets.style.vertical_align = "center"
  add(presets, "label", "title", L("pf-drafts"))
  add(presets, "button", "preset1", "")
  add(presets, "button", "preset2", "")
  local bar = box.add { type = "flow", name = "commands" }
  add(bar, "button", "reload_profile", L("pf-reload")).tooltip = L("pf-reload-hint")
  add(bar, "button", "stop", L("pf-stop"))
  add(bar, "button", "save", L("pf-review")).style = "confirm_button"
  add(box, "label", "review", "").style.font = "default-bold"
  add(box, "label", "result", "")
  box.add { type = "line" }.style.horizontally_stretchable = true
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
  if kind == "defence" then
    options.names = csv(grid.names.text)
    if options.names and #options.names > 64 then return nil, L("orders-types") end
    for _, name in ipairs(options.names or {}) do
      local proto = prototypes.entity[name]
      if not proto or proto.type ~= "unit" then return nil, L("pf-bug-invalid", name) end
    end
    options.allow_wander = box.wanderers.state
    signature[#signature + 1] = grid.names.text
    signature[#signature + 1] = options.allow_wander
  elseif kind == "expansion" or options.per_pollution ~= 0 then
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
  if kind == "evolution" then
    if options.minimum > options.maximum then return nil, L("pf-bounds") end
    if
      options.initial and (options.initial < options.minimum or options.initial > options.maximum)
    then
      return nil, L("pf-initial-outside")
    end
  end
  if
    kind == "expansion"
    and (options.min_distance > options.max_distance or options.min_units > options.max_units)
  then
    return nil, L("pf-bounds")
  end
  if kind == "expansion" and options.min_population >= options.population_limit then
    return nil, L("pf-bounds")
  end
  if not storage.reinforcements then
    for _, key in ipairs({ "taper", "min_population", "min_evolution", "min_pollution" }) do
      if (options[key] or 0) > 0 then return nil, L("new-api") end
      options[key] = nil
    end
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
  if err then
    reset_review(box)
    return err
  end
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
    if not stop and tags.kind == "evolution" then
      local start = options.initial or force.get_evolution_factor(surface)
      local value = math.max(options.minimum, math.min(options.maximum, start))
      box.review.caption = L(
        "pf-preview-evolution",
        box.review.caption,
        math.floor(value * 10000 + 0.5) / 100,
        box.inputs.per_minute.text
      )
    elseif not stop and tags.kind == "expansion" then
      box.review.caption = L(
        "pf-preview-expansion",
        box.review.caption,
        options.min_units,
        options.max_units,
        options.leave,
        options.interval / 60
      )
    end
    return nil
  end
  local result, reason = Profiles.change(force, surface, tags.kind, options)
  if not result then return reason end
  Activity.log(
    p,
    stop and "stop" or "profile",
    L("profile-place", L("pf-" .. tags.kind), force.name, surface.name)
  )
  load(p, box)
  return L(stop and "pf-stopped" or "pf-saved", force.name, surface.name)
end

function Editor.event(p, box, el, event)
  if not p.admin or not box.visible then return false end
  if event.name == defines.events.on_gui_selection_state_changed and el.parent == box.scope then
    load(p, box)
  elseif event.name ~= defines.events.on_gui_click then
    return false
  elseif el.parent == box.presets and box.presets.visible then
    local force, surface = scope(p, box)
    local tags = box.tags
    if
      not force
      or tags.key ~= Profiles.key(force, surface)
      or tags.revision ~= storage.profile_revision
    then
      box.result.caption = L("pf-stale")
      return true
    end
    local options = templates[tags.kind]
    if not options or (el ~= box.presets.preset1 and el ~= box.presets.preset2) then
      return false
    end
    local preset = options[el == box.presets.preset1 and 1 or 2]
    for name, value in pairs(preset[2]) do
      box.inputs[name].text = value
    end
    if box.inputs.initial then box.inputs.initial.text = "" end
    reset_review(box)
    box.result.caption = L("pf-loaded", L("pf-" .. preset[1]))
  elseif el == box.templates.copy_settings or el == box.templates.paste_settings then
    local force, surface = scope(p, box)
    if not force or not box.inputs.visible or box.tags.revision ~= storage.profile_revision then
      box.result.caption = L("pf-stale")
      return true
    end
    local tools = box.templates
    if el == tools.copy_settings then
      local values = {}
      for _, input in pairs(box.inputs.children) do
        if input.type == "textfield" and input.name ~= "initial" then
          values[input.name] = input.text
        end
      end
      tools.tags = { kind = box.tags.kind, values = values, wander = box.wanderers.state }
      box.result.caption = L("copied")
    elseif tools.tags.kind ~= box.tags.kind then
      box.result.caption = L("copy-first")
    else
      for key, value in pairs(tools.tags.values) do
        box.inputs[key].text = value
      end
      box.wanderers.state = tools.tags.wander
      if box.inputs.initial then box.inputs.initial.text = "" end
      box.location_row.x.text = ""
      box.location_row.y.text = ""
      reset_review(box)
      box.result.caption = L("pasted")
    end
  elseif el == box.commands.reload_profile then
    local team, world = box.scope.source_team, box.scope.world
    choices(team, game.forces, team.items[team.selected_index])
    choices(world, game.surfaces, world.items[world.selected_index])
    load(p, box)
  elseif el == box.location_row.use_point then
    local force, surface = scope(p, box)
    if force and surface == p.surface then
      reset_review(box)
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
