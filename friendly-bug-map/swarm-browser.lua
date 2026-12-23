local Text = require("ui-text")
local L = Text.get
local UI = require("ui-controls")
local Display = require("display")
local Orders = require("swarm-orders")
local Controls = require("order-controls")
local Plan = require("order-plan")
local Icons = require("map-icons")
local Markers = require("markers")
local Browser = {}
local add, selected, choices = UI.add, UI.selected, UI.choices
local filters = { "all", "named", "active", "biters", "spitters", "nest", "turret" }

local function button(parent, key)
  local el = add(parent, key, {
    type = "button",
    caption = L(key),
    tooltip = L(key .. "-help"),
  })
  el.style.minimal_width = 64
  return el
end

function Browser.build(finder, stretch)
  finder.add { type = "label", name = "search_label", style = "heading_2_label" }
  local menu = {}
  for i, name in ipairs(filters) do
    menu[i] = L("find-" .. name)
  end
  local filter = stretch(add(finder, "group_filter", {
    type = "drop-down",
    items = menu,
    tooltip = L("find-hint"),
  }))
  filter.selected_index = 1
  add(finder, "group_sort", {
    type = "drop-down",
    items = { L("largest-first"), L("nearest-first"), L("by-source") },
    selected_index = 1,
    tooltip = L("sort-help"),
  })
  finder.add { type = "label", name = "empty" }
  finder.add { type = "label", name = "search_for", caption = L("search-for") }
  stretch(
    add(finder, "group_search", { type = "textfield", text = "", tooltip = L("search-help") })
  )
  local actions = stretch(finder.add { type = "flow", name = "actions" })
  actions.style.top_margin = 4
  actions.style.vertical_align = "center"
  local groups = stretch(add(actions, "group_list", {
    type = "list-box",
    items = {},
    tooltip = L("group-help"),
  }))
  groups.style.minimal_width = 80
  groups.style.horizontally_squashable = true
  add(actions, "locate", { type = "button", caption = L("locate"), tooltip = L("locate-help") })
  local selection =
    finder.add { type = "label", name = "selection", style = "semibold_caption_label" }
  selection.style.single_line = false
  selection.style.top_margin = 4
  local naming = stretch(finder.add { type = "flow", name = "naming" })
  local edit = naming.add { type = "textfield", name = "personal_name", tooltip = L("rename-help") }
  edit.style.horizontally_stretchable = true
  edit.style.minimal_width = 60
  edit.style.horizontally_squashable = true
  button(naming, "save-name")
  local commands = stretch(finder.add { type = "flow", name = "commands" })
  local menu = add(commands, "swarm_order", { type = "drop-down", items = {} })
  menu.style.horizontally_stretchable = true
  menu.style.minimal_width = 74
  menu.style.horizontally_squashable = true
  button(commands, "check-recruits")
  button(commands, "use-group")
  stretch(button(finder, "follow-group"))
  local report = finder.add { type = "label", name = "report" }
  report.style.single_line = false
end

local function save_name(p, key, text)
  local name = text:match("^%s*(.-)%s*$")
  local _, length = name:gsub("[^\128-\191]", "")
  if length > 32 or name:find("[%[%]%c]") then return L("rename-invalid") end
  local names = storage.swarm_names[p.index] or {}
  for id in pairs(names) do
    if not storage.tags[id] then names[id] = nil end
  end
  if name ~= "" and not names[key] and table_size(names) >= 32 then return L("rename-limit") end
  names[key] = name ~= "" and name or nil
  storage.swarm_names[p.index] = next(names) and names or nil
end

local function commands(p, body, rec, job)
  local follow = body["follow-group"]
  follow.visible = job and job.grant.remote and job.lead ~= nil or false
  local row = body.commands
  row.visible = false
  if not rec or rec.kind ~= "bug" or job then return end
  local grant, reason = Orders.options(p, rec.source)
  if not grant then return end
  local keys, labels = {}, {}
  for _, key in ipairs(Plan.actions) do
    if Plan.available(grant, key) then
      keys[#keys + 1] = key
      labels[#labels + 1] = Icons.order(key)
    end
  end
  if #keys == 0 then return end
  row.visible = true
  choices(row.swarm_order, keys, labels, keys)
  local action = selected(row.swarm_order)
  row.swarm_order.tooltip = L("orders-" .. action .. "-help")
  reason = reason or Orders.location_error(p, nil, rec.position, grant)
  for _, key in ipairs({ "check-recruits", "use-group" }) do
    row[key].enabled = not reason
    row[key].tooltip = reason or L(key .. "-help")
  end
  if reason then
    body.report.visible = true
    body.report.caption = reason
    body.report.tags = {}
  end
end

local function charted_group(force, surface, rec)
  if not rec or not rec.group or not rec.marker.valid then return false end
  if rec.force ~= force or rec.marker.surface ~= surface then return false end
  local pos = rec.position
  return force.is_chunk_charted(surface, { math.floor(pos.x / 32), math.floor(pos.y / 32) })
end

local function refresh_locate(p, body, allowed)
  if allowed == nil then allowed = Orders.remote_allowed(p) end
  body.visible = allowed
  local key = selected(body.actions.group_list)
  local record = storage.tags[key]
  local controller = p.controller_type
  body.actions.locate.enabled = allowed
    and (controller == defines.controllers.remote or controller == defines.controllers.character)
    and charted_group(p.force, p.surface, record)
  body.selection.visible = body.actions.locate.enabled
  local naming, report = body.naming, body.report
  naming.visible = body.selection.visible
  report.visible = false
  if not naming.visible then
    naming.tags = {}
    commands(p, body)
    return
  end
  if naming.tags.key ~= key then
    naming.tags = { key = key }
    naming.personal_name.text = (storage.swarm_names[p.index] or {})[key] or ""
    local menu = body.commands.swarm_order
    if #menu.items > 0 then menu.selected_index = 1 end
    report.tags = {}
  end
  local pos = record.position
  local detail = record.breakdown
  if not detail and record.families then
    local parts = {}
    for _, family in ipairs({ "biters", "spitters", "other" }) do
      if record.families[family] then
        parts[#parts + 1] = L("map-" .. family, record.families[family])
      end
    end
    detail = Text.join(parts, " · ")
  end
  local coordinates = L("position", math.floor(pos.x), math.floor(pos.y))
  body.selection.caption = detail and detail ~= "" and L("pair", coordinates, detail) or coordinates
  local same_surface = p.physical_surface == p.surface
  local origin = same_surface and p.physical_position or p.position
  local dx, dy = pos.x - origin.x, pos.y - origin.y
  local distance = math.floor(math.sqrt(dx * dx + dy * dy))
  local job = record.source and Orders.current(p, record.source)
  local mission = job and job.groups and job.groups[key]
  local activity = mission
      and L("active-group", Icons.order(job.action), job.id, L("stage-" .. job.phase))
    or ""
  local range = L(same_surface and "from-player" or "from-centre", distance)
  body.selection.caption = L("swarm-detail", body.selection.caption, range, activity, record.source)
  local saved = report.tags
  if
    saved.expires
    and saved.expires > game.tick
    and saved.revision == storage.revision
    and saved.x == pos.x
    and saved.y == pos.y
    and saved.action == selected(body.commands.swarm_order)
  then
    report.visible = true
  end
  commands(p, body, record, mission and job)
  if not body.commands.visible then report.visible = false end
  return record
end

local function matches(rec, query)
  if (rec.kind or "bug"):find(query, 1, true) then return true end
  if rec.species and rec.species:lower():find(query, 1, true) then return true end
  for family in pairs(rec.families or {}) do
    if family:find(query, 1, true) then return true end
  end
  for name in pairs(rec.types or {}) do
    if name:lower():find(query, 1, true) then return true end
  end
  return false
end

local function include(p, filter, rec, key, names, missions)
  if filter == "all" then return true end
  if filter == "named" then return names and names[key] end
  if filter == "active" then
    if not rec.source or rec.kind ~= "bug" then return false end
    if missions[rec.source] == nil then
      missions[rec.source] = Orders.current(p, rec.source) or false
    end
    local job = missions[rec.source]
    return job and job.groups and job.groups[key]
  end
  return rec.kind == filter or rec.families and rec.families[filter]
end

local function order_groups(p, keys, sort)
  if sort == 1 then return keys end
  local origin = p.physical_surface == p.surface and p.physical_position or p.position
  local ranks, ordered = {}, {}
  for _, key in ipairs(keys) do
    local rec = storage.tags[key]
    if rec then
      local pos = rec.position
      ranks[key] = sort == 2 and ((pos.x - origin.x) ^ 2 + (pos.y - origin.y) ^ 2)
        or rec.source
        or ""
      ordered[#ordered + 1] = key
    end
  end
  table.sort(ordered, function(a, b)
    if ranks[a] == ranks[b] then return a < b end
    return ranks[a] < ranks[b]
  end)
  return ordered
end

local function group_choices(p, filter, query, keys, names)
  local aliases = Display.preferences(p.force).aliases
  local missions = {}
  local result = { keys = { "" }, labels = { L("choose-group") }, signatures = { "choose" } }
  for _, key in ipairs(keys) do
    local rec = storage.tags[key]
    if charted_group(p.force, p.surface, rec) and include(p, filter, rec, key, names, missions) then
      local source = rec.source or ""
      local alias = aliases[source] or source
      local nickname = names and names[key]
      local id = key:match("/g?(%d+)$") or tostring(rec.marker.id)
      if
        query == ""
        or (nickname and nickname:lower():find(query, 1, true))
        or query == id
        or query == "#" .. id
        or matches(rec, query)
        or source:lower():find(query, 1, true)
        or alias:lower():find(query, 1, true)
      then
        local kind = rec.kind or "bug"
        local x, y = math.floor(rec.position.x / 32), math.floor(rec.position.y / 32)
        local cell = x .. ", " .. y
        local sig = alias .. "\0" .. kind .. "\0" .. tostring(rec.count) .. "/" .. cell
        local size = rec.count and L("count-" .. kind, rec.count) or L("pending-count")
        local index = #result.keys + 1
        result.keys[index] = key
        local title = L("group-number", L("group-entry", nickname or alias, size), id)
        result.labels[index] = L("group-cell", title, cell)
        if filter == "active" then
          local action = missions[source].action
          result.labels[index] = { "", Icons[action], " ", result.labels[index] }
          sig = sig .. "/" .. action
        end
        result.signatures[index] = sig .. "#" .. id .. "\0" .. (nickname or "")
      end
    end
  end
  if #result.keys == 1 then
    local filtered = query ~= "" or filter ~= "all"
    result.labels[1] = L(filtered and "no-matches" or "no-groups")
    result.signatures[1] = filtered and "empty" or "none"
  end
  return result
end

function Browser.refresh(p, body, keys, cache)
  local allowed = Orders.remote_allowed(p)
  if not allowed then
    choices(body.actions.group_list, { "" }, { L("choose-group") }, { "choose" })
    body.actions.group_list.enabled = false
    body.selection.caption = ""
    refresh_locate(p, body, false)
    return
  end
  local query = body.group_search.text:lower():match("^%s*(.-)%s*$")
  local names = storage.swarm_names[p.index]
  local filter = filters[body.group_filter.selected_index] or "all"
  local sort = body.group_sort.selected_index
  if names or filter == "named" or filter == "active" or sort == 2 then cache = nil end
  local cache_key = sort .. "/" .. filter .. "/" .. query
  local items = cache and cache[cache_key]
  if not items then
    items = group_choices(p, filter, query, order_groups(p, keys, sort), names)
    if cache then cache[cache_key] = items end
  end
  choices(body.actions.group_list, items.keys, items.labels, items.signatures)
  local rows = math.floor(p.display_resolution.height / p.display_scale) < 700 and 4 or 6
  local height = 12 + math.min(rows, #items.keys) * 26
  local style = body.actions.group_list.style
  if style.minimal_height ~= height then style.height = height end
  body.actions.group_list.enabled = #items.keys > 1
  body.actions.visible = #items.keys > 1
  body.empty.visible = not body.actions.visible
  body.empty.caption = items.labels[1]
  body.group_search.visible = #keys > 0 or query ~= ""
  body.search_for.visible = body.group_search.visible
  body.group_filter.visible = #keys > 0 or filter ~= "all"
  body.group_sort.visible = body.group_filter.visible
  refresh_locate(p, body, true)
end

local function activate(p, frame, el)
  local body = frame.body.finder
  local key = body.naming.tags.key
  local action = selected(body.commands.swarm_order)
  local rec = refresh_locate(p, body)
  if not rec or not key or key ~= body.naming.tags.key then return end
  if el == body.actions.locate then
    p.set_controller {
      type = defines.controllers.remote,
      surface = rec.marker.surface,
      position = rec.position,
    }
    Markers.highlight(p, key)
    if frame.valid then frame.destroy() end
  elseif el == body.naming["save-name"] then
    local error = save_name(p, key, body.naming.personal_name.text)
    if error then
      p.print(error)
      return
    end
    body.naming.personal_name.text = (storage.swarm_names[p.index] or {})[key] or ""
    Browser.refresh(p, body, body.group_search.tags.keys or {})
  elseif el == body["follow-group"] and el.visible then
    local job = Orders.current(p, rec.source)
    if job and job.groups and job.groups[key] and Orders.follow(p, job) then
      if frame.valid then frame.destroy() end
    else
      p.print(L("follow-unavailable"))
    end
  elseif body.commands.visible and el.enabled and action == selected(body.commands.swarm_order) then
    if el == body.commands["check-recruits"] then
      local report = body.report
      local pos = rec.position
      report.caption = Controls.estimate(p, rec.source, action, pos)
      report.tags = {
        action = action,
        expires = game.tick + 300,
        revision = storage.revision,
        x = pos.x,
        y = pos.y,
      }
      report.visible = true
    elseif
      el == body.commands["use-group"] and Controls.start(p, rec.source, action, rec.position)
    then
      if frame.valid then frame.destroy() end
    end
  end
end

function Browser.event(p, frame, event)
  local body, el = frame.body.finder, event.element
  if not body.visible then return false end
  local ev = defines.events
  if event.name == ev.on_gui_text_changed and el == body.group_search then
    Browser.refresh(p, body, el.tags.keys or {})
  elseif
    event.name == ev.on_gui_selection_state_changed
    and (el == body.group_filter or el == body.group_sort)
  then
    Browser.refresh(p, body, body.group_search.tags.keys or {})
  elseif
    event.name == ev.on_gui_selection_state_changed
    and (el == body.actions.group_list or el == body.commands.swarm_order)
  then
    body.report.tags = {}
    refresh_locate(p, body)
    if body.commands.visible and body.commands["check-recruits"].enabled then
      activate(p, frame, body.commands["check-recruits"])
    end
  elseif
    event.name == ev.on_gui_click
    and el.type == "button"
    and (el.parent == body or el.parent.parent == body)
  then
    activate(p, frame, el)
  else
    return false
  end
  return true
end

return Browser
