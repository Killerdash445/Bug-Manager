local Text = require("ui-text")
local L = Text.get
local Display = require("display")
local Personal = require("personal")
local StyleEditor = require("map-style-editor")
local Rules = require("rules")
local Tracker = require("tracker")
local RuleEditor = require("gui")
local Markers = require("markers")
local Traitor = require("traitor")
local Controls = require("order-controls")
local Icons = require("map-icons")
local mod_gui = require("__core__/lualib/mod-gui")

local Dashboard = require("dashboard")
local Orders = require("swarm-orders")
local Pins = require("order-pins")
local Panel = {}
local window = "fbm_quick_panel"
local map_button = "fbm_map_visibility"
local scope = L("team-scope")

local function add(parent, action, spec)
  spec.name = action
  spec.tags = { fbm_quick = action }
  return parent.add(spec)
end

local function choices(menu, keys, labels, signatures)
  signatures = signatures or labels
  local saved = menu.tags
  local previous = saved.keys or {}
  if Text.same(keys, previous) and Text.same(signatures, saved.signatures) then return end
  local selected = previous[menu.selected_index]
  local index = 1
  for i, k in ipairs(keys) do
    if k == selected then index = i end
  end
  menu.items = labels
  menu.selected_index = #keys > 0 and index or 0
  menu.tags = { fbm_quick = saved.fbm_quick, keys = keys, signatures = signatures }
end

local function selected(menu)
  return (menu.tags.keys or {})[menu.selected_index]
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
  if body.selection.visible then
    local pos = record.position
    local detail = record.breakdown or record.label
    if record.families then
      local parts = {}
      for _, family in ipairs({ "biters", "spitters", "other" }) do
        if record.families[family] then
          parts[#parts + 1] = L("map-" .. family, record.families[family])
        end
      end
      detail = Text.join(parts, " · ")
    end
    local coordinates = L("position", math.floor(pos.x), math.floor(pos.y))
    body.selection.caption = detail and detail ~= "" and L("pair", coordinates, detail)
      or coordinates
    local dx, dy = pos.x - p.position.x, pos.y - p.position.y
    local distance = math.floor(math.sqrt(dx * dx + dy * dy))
    local job = record.source and Orders.current(p, record.source)
    local mission = job and job.groups and job.groups[key]
    local activity = mission and L("orders-" .. job.action) or ""
    body.selection.caption = L("swarm-detail", body.selection.caption, distance, activity)
    return record
  end
end

local function group_choices(query, keys, force, surface)
  local aliases = Display.preferences(force).aliases
  local result = { keys = { "" }, labels = { L("choose-group") }, signatures = { "choose" } }
  for _, key in ipairs(keys) do
    local rec = storage.tags[key]
    if charted_group(force, surface, rec) then
      local source = rec.source or ""
      local alias = aliases[source] or source
      local id = key:match("/g?(%d+)$") or tostring(rec.marker.id)
      if
        query == ""
        or query == id
        or query == "#" .. id
        or (rec.kind or "bug"):find(query, 1, true)
        or source:lower():find(query, 1, true)
        or alias:lower():find(query, 1, true)
      then
        local kind = rec.kind or "bug"
        local sig = alias .. "\0" .. kind .. "\0" .. tostring(rec.count)
        local size = rec.count and L("count-" .. kind, rec.count) or L("pending-count")
        local index = #result.keys + 1
        result.keys[index] = key
        result.labels[index] = L("group-number", L("group-entry", alias, size), id)
        result.signatures[index] = sig .. "#" .. id
      end
    end
  end
  if #result.keys == 1 then
    result.labels[1] = L(query ~= "" and "no-matches" or "no-groups")
    result.signatures[1] = query ~= "" and "empty" or "none"
  end
  return result
end

local function show_groups(p, body, keys, cache)
  local allowed = Orders.remote_allowed(p)
  if not allowed then
    choices(body.actions.group_list, { "" }, { L("choose-group") }, { "choose" })
    body.actions.group_list.enabled = false
    body.selection.caption = ""
    refresh_locate(p, body, false)
    return
  end
  local query = body.group_search.text:lower():match("^%s*(.-)%s*$")
  local items = cache and cache[query]
  if not items then
    items = group_choices(query, keys, p.force, p.surface)
    if cache then cache[query] = items end
  end
  choices(body.actions.group_list, items.keys, items.labels, items.signatures)
  body.actions.group_list.enabled = #items.keys > 1
  body.actions.visible = #items.keys > 1
  body.empty.visible = not body.actions.visible
  body.empty.caption = items.labels[1]
  body.group_search.visible = #keys > 0 or query ~= ""
  refresh_locate(p, body, true)
end

local function tab_for(p)
  return storage.player_pages[p.index] or "home"
end

local function panel_views(players)
  local teams, count_markers, need_sources = {}, false, false
  for _, p in pairs(players) do
    local frame = p.gui.screen[window]
    if frame then
      local id = p.force.index
      teams[id] = teams[id]
        or { total = 0, bugs = 0, groups = 0, extra = 0, surfaces = {}, sources = {} }
      local page = p.admin and storage.expanded_team_settings[p.index]
      local tab = tab_for(p)
      if page == true or (not page and tab == "home") then count_markers = true end
      if page == true or page == "sources" or (not page and (tab == "home" or tab == "map")) then
        need_sources = true
      end
      if not page and tab_for(p) == "groups" then
        count_markers = true
        local surfaces, index = teams[id].surfaces, p.surface.index
        surfaces[index] = surfaces[index] or { rows = {} }
      end
    end
  end
  if not next(teams) then return teams end
  for source, routes in pairs(need_sources and storage.routes or {}) do
    local added = {}
    for _, route in ipairs(routes) do
      local force = game.forces[route.target]
      local team = force and teams[force.index]
      if team and route.rule.marker and not added[force.index] then
        team.sources[#team.sources + 1] = source
        added[force.index] = true
      end
    end
  end
  for key, rec in pairs(count_markers and storage.tags or {}) do
    if rec.marker.valid and rec.force.valid then
      local team = teams[rec.force.index]
      if team then
        team.total = team.total + 1
        if rec.kind == "bug" then team.bugs = team.bugs + (rec.count or 1) end
        if rec.compact then team.extra = team.extra + 1 end
        if rec.symbol then team.extra = team.extra + 1 end
        if rec.styles then team.extra = team.extra + table_size(rec.styles) end
        if rec.group then
          team.groups = team.groups + 1
          local view = team.surfaces[rec.marker.surface.index]
          if view then
            local rows = view.rows
            rows[#rows + 1] = { key = key, record = rec }
          end
        end
      end
    end
  end
  for _, team in pairs(teams) do
    table.sort(team.sources)
    for _, view in pairs(team.surfaces) do
      table.sort(view.rows, function(a, b)
        local ac, bc = a.record.count or 0, b.record.count or 0
        if ac ~= bc then return ac > bc end
        return a.key < b.key
      end)
      view.keys, view.searches = {}, {}
      for i, row in ipairs(view.rows) do
        view.keys[i] = row.key
      end
    end
  end
  return teams
end

local function refresh_options(options, force, pref, sources, style)
  options.show.enabled = true
  options.nests.enabled = true
  options.preset.enabled = true
  options.show.state = pref.show
  options.nests.state = pref.nests
  for i, name in ipairs(Display.names) do
    if name == pref.preset then
      if options.preset.selected_index ~= i then options.preset.selected_index = i end
      break
    end
  end
  local labels = {}
  if style.team then labels[#labels + 1] = L("label-source") end
  if style.count then labels[#labels + 1] = L("label-count") end
  if style.kind then labels[#labels + 1] = L("label-type") end
  options.settings.caption = L(
    "display-settings",
    style.group and L("grouped") or L("individual"),
    style.cap,
    #labels > 0 and Text.join(labels, " + ") or L("no-labels")
  )
  options.example.caption =
    L("example-" .. (pref.preset == "Server settings" and "server" or pref.preset))
  if #sources == 0 then
    choices(options.source, { "" }, { L("no-active-sources") })
  else
    choices(options.source, sources, sources)
  end
  options.source.enabled = #sources > 0
  local source = selected(options.source)
  StyleEditor.refresh(options, force, source, pref)
  options.include.enabled = #sources > 0
  options.include.state = #sources > 0 and not pref.excluded[source]
end

local function select_page(admin, page, force)
  local options = admin.options
  options.visible = page == true or page == "sources"
  if not options.visible then return end
  options.scope.caption = L("team-page", force.name)
  if options.tags.page == page then return end
  options.tags = { page = page }
  for _, name in ipairs({
    "show",
    "nests",
    "preset_title",
    "preset",
    "settings",
    "example",
    "limits",
    "separator",
    "access",
    "load_info",
  }) do
    options[name].visible = page == true
  end
  for _, name in ipairs({
    "source_title",
    "source",
    "include",
    "alias_title",
    "alias_row",
    "identity",
  }) do
    options[name].visible = page == "sources"
  end
end

local function refresh(p, frame, teams)
  if not frame.body or not frame.body.orders then
    frame.destroy()
    return
  end
  local b = frame.body
  local team = (teams or panel_views({ p }))[p.force.index]
  local pref = Display.preferences(p.force)
  local overview, finder, admin = b.overview, b.finder, b.admin
  local options = admin.options
  local page = p.admin and storage.expanded_team_settings[p.index] or nil
  local tab = tab_for(p)
  local home = not page and tab == "home"
  local editing = not page and tab == "map"
  frame.header.heading.caption = page and L("config-title") or L("title")
  frame.tags = { force = p.force.index, surface = p.surface.index }
  admin.visible = page ~= nil
  select_page(admin, page, p.force)
  overview.visible = home or editing
  overview.filters.visible = editing
  finder.visible = false
  b.orders.visible = false
  if home or (not page and tab == "missions") then
    Controls.refresh(p, b.orders, choices, selected)
  end
  Dashboard.refresh(p, frame, page, tab, choices, selected, Orders.remote_allowed(p))
  local tools = b.tools
  local allowed, reason
  if home then
    allowed, reason = Traitor.available(p, tools.traitor_scope)
  end
  b.traitor_notice.visible = reason ~= nil
  b.traitor_notice.caption = reason or ""
  tools.visible, tools.traitor.visible = not not allowed, not not allowed
  if allowed then
    local hint =
      L(p.controller_type == defines.controllers.remote and "traitor-remote-hint" or "traitor-hint")
    tools.instructions.visible = not page and not editing
    tools.traitor_scope.visible = tools.instructions.visible
    tools.instructions.caption = hint
    tools.traitor.tooltip = Text.join({ tools.traitor_scope.caption, hint }, "\n")
  else
    tools.traitor_scope.caption = ""
    tools.traitor.tooltip = ""
  end
  local hidden_details = storage.hidden_details[p.index]
  overview.personal.caption = L(hidden_details and "personal-show" or "personal-hide")
  overview.personal.tooltip = L("personal-help")
  if options.visible then
    local style = Display.style(p.force)
    refresh_options(options, p.force, pref, team.sources, style)
    if page == true then Personal.team(options, pref, team, style) end
  end
  if not page and tab == "groups" then
    local view = team.surfaces[p.surface.index]
    finder.search_label.caption = L("surface-search", p.surface.name)
    finder.search_label.tooltip = p.surface.name
    local search = finder.group_search
    if not Text.same(search.tags.keys, view.keys) then
      search.tags = { fbm_quick = "group_search", keys = view.keys }
    end
    show_groups(p, finder, view.keys, view.searches)
  end
  if not overview.visible then return end
  overview.head.team.caption = L("receiving-team", p.force.name)
  overview.head.team.tooltip = p.force.name
  if editing then Personal.refresh(p, overview, pref, team.sources, choices, selected) end
  overview.lock_hint.visible = editing and pref.policy == "locked"
  overview.count.visible, overview.update.visible = not editing, not editing
  if overview.help then overview.help.visible = not editing end
  local state = "icons-on"
  if not storage.enabled then
    state = "paused"
  elseif not Rules.option("show") then
    state = "master-off"
  elseif not pref.show then
    state = "team-off"
  end
  local sources = team.sources
  if #sources == 0 and state == "icons-on" then state = "no-incoming" end
  if state == "icons-on" and hidden_details then state = "personal-off" end
  overview.head.visibility.caption = L(state)
  if editing then
    overview.reasons.visible = false
    finder.visible = false
    return
  end
  local pass = storage.pass
  if not storage.enabled then
    overview.update.caption = L("updates-paused")
  elseif not storage.tracking then
    overview.update.caption = L("idle-outputs")
  elseif
    pass
    and (
      (storage.chart_active and game.tick > storage.next_chart)
      or (storage.markers_active and game.tick > storage.next_marker)
    )
  then
    overview.update.caption = L("update-delayed", L("phase-" .. pass.phase))
  elseif pass then
    overview.update.caption = L("updating", L("phase-" .. pass.phase))
  else
    overview.update.caption = ""
  end
  if storage.enabled and storage.tracking then
    local age = storage.last_update
        and L("update-age", math.floor((game.tick - storage.last_update) / 60))
      or L("waiting")
    overview.update.caption = pass and L("pair", overview.update.caption, age) or age
  end
  local filtered = {}
  for _, name in ipairs(sources) do
    if pref.excluded[name] then filtered[#filtered + 1] = name end
  end
  local reasons = {}
  if #filtered > 0 then reasons[1] = L("filtered-sources", table.concat(filtered, ", ")) end
  local stats = storage.marker_stats
  local hidden = stats
    and stats.hidden_by_bucket
    and stats.hidden_by_bucket[p.force.index .. "/" .. p.surface.index]
  if hidden then
    local style = Display.style(p.force)
    reasons[#reasons + 1] =
      L(style.group and "hidden-groups" or "hidden-markers", hidden, p.surface.name)
  end
  overview.reasons.caption = Text.join(reasons, "\n")
  overview.reasons.visible = #reasons > 0
  overview.count.caption = L("map-totals", team.bugs, team.groups, team.total, #sources)
end

local function stretch(el)
  el.style.horizontally_stretchable = true
  return el
end

local function section(parent, name)
  local frame = stretch(parent.add {
    type = "frame",
    name = name,
    direction = "vertical",
    style = "inside_shallow_frame_with_padding",
  })
  frame.style.bottom_margin = 4
  return frame
end

local function fit(p, frame)
  local b = frame.body
  local size, scale = p.display_resolution, p.display_scale
  local width = math.min(576, math.max(240, math.floor(size.width / scale) - 70))
  b.style.width = width
  b.style.maximal_height = math.max(100, math.floor(size.height / scale) - 166)
  local inner = width - 40
  b.overview.lock_hint.style.maximal_width = inner
  Dashboard.fit(frame, inner)
  b.overview.count.style.maximal_width = inner
  local overview, finder, options = b.overview, b.finder, b.admin.options
  for _, label in ipairs({
    overview.update,
    overview.reasons,
    options.load_info,
    options.settings,
    options.example,
    finder.search_label,
    finder.selection,
    options.scope,
    b.traitor_notice,
    b.orders.status,
    b.orders.guide,
    b.tools.traitor_scope,
    b.tools.instructions,
  }) do
    label.style.maximal_width = inner
  end
  overview.head.team.style.maximal_width = math.floor(inner / 2)
  local half = math.floor((inner - 8) / 2)
  local actions = b.orders.actions
  actions.order_source.style.width = half
  actions.team.style.width = half
  for _, button in pairs(b.orders.extra.children) do
    button.style.width = half
  end
  actions.move.style.width, actions.attack.style.width = half, half
  overview.head.visibility.style.maximal_width = math.floor(inner / 2) - 8
  finder.actions.group_list.style.height = math.floor(size.height / scale) < 700 and 156 or 240
  finder.group_search.style.width = inner
  options.source.style.width = inner
  options.preset.style.width = inner
  options.alias_row.alias_field.style.width = math.max(80, inner - 116)
  for _, row in ipairs({ overview.head, finder.actions, options.alias_row }) do
    row.style.horizontal_spacing = 6
  end
end

local function open(p, show_filters)
  local frame = p.gui.screen.add { type = "frame", name = window, direction = "vertical" }
  local title = frame.add { type = "flow", name = "header" }
  title.drag_target = frame
  local heading = title.add {
    type = "label",
    name = "heading",
    caption = L("title"),
    style = "frame_title",
  }
  heading.drag_target = frame
  local spacer = title.add { type = "empty-widget", style = "draggable_space_header" }
  spacer.style.horizontally_stretchable = true
  spacer.drag_target = frame
  add(title, "close", {
    type = "sprite-button",
    sprite = "utility/close",
    style = "frame_action_button",
    tooltip = L("close"),
  })
  local b = frame.add {
    type = "scroll-pane",
    name = "body",
    direction = "vertical",
    horizontal_scroll_policy = "never",
  }
  local admin = stretch(b.add { type = "flow", name = "admin", direction = "vertical" })
  Dashboard.build(frame, add, section)
  local overview = section(b, "overview")
  local head = stretch(overview.add { type = "flow", name = "head" })
  head.style.vertical_align = "center"
  stretch(head.add { type = "label", name = "team", style = "heading_2_label" })
  stretch(head.add { type = "empty-widget" })
  head.add { type = "label", name = "visibility", style = "semibold_label" }.style.single_line =
    false
  overview.add { type = "label", name = "count" }.style.single_line = false
  overview.add { type = "label", name = "update" }.style.single_line = false
  overview.add { type = "label", name = "reasons" }.style.single_line = false
  stretch(add(overview, "personal", { type = "button" })).style.top_margin = 6
  if not storage.quick_help[p.index] then
    local hint = overview.add { type = "label", name = "help", caption = L("personal-hint") }
    hint.style.single_line = false
    hint.style.horizontally_squashable = true
    storage.quick_help[p.index] = true
  end

  local lock_hint =
    overview.add { type = "label", name = "lock_hint", caption = L("filters-locked") }
  lock_hint.style.single_line = false
  local orders = section(b, "orders")
  local function grid(name)
    local box = stretch(orders.add { type = "table", name = name, column_count = 2 })
    box.style.horizontal_spacing = 8
    box.style.vertical_spacing = 4
    return box
  end
  local row = grid("actions")
  row.add { type = "label", name = "team", style = "heading_2_label", caption = L("orders-team") }
  add(row, "order_source", { type = "drop-down", items = {}, tooltip = L("orders-source") })
  local extra = grid("extra")
  local function command(parent, key)
    local caption = { "", Icons[key], "  ", L("command-" .. key) }
    add(parent, key, { type = "button", caption = caption })
  end
  command(row, "move")
  command(row, "attack")
  for _, key in ipairs({ "defend", "patrol", "gather", "escort" }) do
    command(extra, key)
  end
  local guide = orders.add { type = "label", name = "guide", caption = L("order-steps") }
  guide.style.single_line = false
  orders.add { type = "label", name = "status" }.style.single_line = false
  stretch(add(orders, "track_order", { type = "button", caption = L("track-order") }))
  local tools = section(b, "tools")
  stretch(add(tools, "traitor", { type = "button", caption = L("traitor-pick") }))
  tools.add { type = "label", name = "traitor_scope", style = "semibold_label" }.style.single_line =
    false
  tools.add { type = "label", name = "instructions" }.style.single_line = false
  b.add { type = "label", name = "traitor_notice" }.style.single_line = false

  local finder = section(b, "finder")
  finder.add { type = "label", name = "search_label", style = "heading_2_label" }
  finder.add { type = "label", name = "empty" }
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

  local options = section(admin, "options")
  local scope_label = options.add {
    type = "label",
    name = "scope",
    style = "heading_2_label",
    tooltip = scope,
  }
  scope_label.style.single_line = false
  options.add { type = "line" }
  add(
    options,
    "show",
    { type = "checkbox", caption = L("team-icons"), state = true, tooltip = scope }
  )
  add(
    options,
    "nests",
    { type = "checkbox", caption = L("show-nests"), state = true, tooltip = L("nests-hint") }
  )
  options.add {
    type = "label",
    name = "preset_title",
    caption = L("preset"),
    style = "semibold_label",
  }.style.top_margin =
    8
  stretch(add(options, "preset", {
    type = "drop-down",
    tooltip = L("preset-help"),
    items = {
      L("preset-server"),
      L("preset-minimal"),
      L("preset-balanced"),
      L("preset-detailed"),
      L("individual"),
    },
  }))
  options.add { type = "label", name = "settings" }.style.single_line = false
  options.add { type = "label", name = "example", style = "semibold_label" }.style.single_line =
    false
  options.add { type = "line", name = "separator" }.style.top_margin = 6
  Personal.build(overview, options, add)
  if show_filters then storage.player_pages[p.index] = "map" end
  StyleEditor.add_limits(options)
  options.add {
    type = "label",
    name = "source_title",
    caption = L("source-team"),
    style = "semibold_label",
  }
  stretch(
    add(options, "source", { type = "drop-down", items = {}, tooltip = L("sources-tab-help") })
  )
  add(
    options,
    "include",
    { type = "checkbox", caption = L("include-source"), state = true, tooltip = L("include-help") }
  )
  local alias_title = options.add {
    type = "label",
    name = "alias_title",
    caption = L("alias"),
    style = "semibold_label",
  }
  alias_title.style.top_margin = 8
  local alias_row = stretch(options.add { type = "flow", name = "alias_row" })
  local alias = stretch(
    alias_row.add { type = "textfield", name = "alias_field", text = "", tooltip = L("alias-hint") }
  )
  alias.style.minimal_width = 70
  add(alias_row, "apply_alias", {
    type = "button",
    caption = L("apply-name"),
    tooltip = L("alias-hint"),
  })
  StyleEditor.add_identity(options)
  options.identity.style.top_margin = 8
  fit(p, frame)
  refresh(p, frame)
  p.opened = frame
  frame.auto_center = true
  frame.force_auto_center()
end

function Panel.closed(event)
  local el = event.element
  if el and el.valid and el.name == window and el.get_mod() == script.mod_name then el.destroy() end
end

function Panel.toggle(p)
  local frame = p.gui.screen[window]
  if frame then
    frame.destroy()
  else
    open(p)
  end
end

local function sync_map_button(p)
  Pins.sync(p)
  local top = p.gui.top
  local frame = top.mod_gui_top_frame
  local flow = top.mod_gui_button_flow or (frame and frame.mod_gui_inner_frame)
  local button = flow and flow[map_button]
  if p.controller_type ~= defines.controllers.remote then
    if button then button.destroy() end
    return
  end
  if not button then
    flow = mod_gui.get_button_flow(p)
    button = flow.add {
      type = "sprite-button",
      name = map_button,
      style = mod_gui.button_style,
      tags = { fbm_quick = "map_visibility" },
    }
  end
  local shown = not storage.hidden_details[p.index]
  local sprite = shown and "entity/small-biter" or "fbm-map-details-hidden"
  if button.sprite ~= sprite or button.number ~= nil then
    button.number = nil
    button.sprite = sprite
    button.toggled = shown
    button.tooltip = shown and L("hide-details") or L("show-details")
  end
end

local function display_changed(force, change, source)
  if change == "policy" then
    Markers.refresh_audience(force)
  elseif change == "labels" then
    Tracker.relabel(force, source)
  else
    Tracker.display_changed(force)
  end
  local teams = panel_views(force.connected_players)
  for _, mate in pairs(force.connected_players) do
    sync_map_button(mate)
    local panel = mate.gui.screen[window]
    if panel then refresh(mate, panel, teams) end
  end
end

function Panel.sync(p, scroll_to_top)
  if not p.admin then storage.expanded_team_settings[p.index] = nil end
  p.set_shortcut_available("fbm-bug-tracker", true)
  sync_map_button(p)
  local frame = p.gui.screen[window]
  if frame and (not frame.body or not frame.body.orders) then
    frame.destroy()
    return
  end
  if frame then
    fit(p, frame)
    refresh(p, frame)
    if scroll_to_top then frame.body.scroll_to_top() end
  end
end

function Panel.init(replace_old_panels)
  storage.displays = storage.displays or {}
  storage.quick_help = storage.quick_help or {}
  storage.player_pages = storage.player_pages or {}
  storage.expanded_team_settings = storage.expanded_team_settings or {}
  for _, p in pairs(game.players) do
    local top = p.gui.top
    local old_map = top[map_button]
    if old_map and old_map.get_mod() == script.mod_name then old_map.destroy() end
    local toolbar = top.mod_gui_top_frame
    local flow = top.mod_gui_button_flow or (toolbar and toolbar.mod_gui_inner_frame)
    local old_button = flow and flow.fbm_quick_button
    if old_button and old_button.get_mod() == script.mod_name then old_button.destroy() end
    local frame = p.gui.screen[window]
    if frame and replace_old_panels then frame.destroy() end
    Panel.sync(p)
  end
end

function Panel.reset(p, show_filters)
  local frame = p.gui.screen[window]
  if show_filters then storage.expanded_team_settings[p.index] = nil end
  if show_filters then storage.player_pages[p.index] = "map" end
  Panel.sync(p, true)
  if frame and frame.valid then
    frame.force_auto_center()
  else
    open(p, show_filters)
  end
end

function Panel.refresh_open()
  local teams = panel_views(game.connected_players)
  for _, p in pairs(game.connected_players) do
    sync_map_button(p)
    local frame = p.gui.screen[window]
    if frame then refresh(p, frame, teams) end
  end
end

function Panel.event(event)
  local el = event.element
  if not el.valid then return end
  local action = el.tags.fbm_quick
  if not action or el.get_mod() ~= script.mod_name then return end
  local p = game.get_player(event.player_index)
  if action == "map_visibility" or action == "personal" then
    if
      event.name == defines.events.on_gui_click
      and (action == "personal" or p.controller_type == defines.controllers.remote)
    then
      if action == "map_visibility" and event.button == defines.mouse_button_type.right then
        Panel.reset(p, true)
        return true
      elseif action == "map_visibility" and event.shift then
        local level = Personal.cycle(p)
        if not level then
          p.print(L("level-locked"))
          return true
        end
        storage.hidden_details[p.index] = nil
        p.print(L("filters-title", level))
      else
        storage.hidden_details[p.index] = not storage.hidden_details[p.index] or nil
      end
      Markers.refresh_audience(p.force)
      sync_map_button(p)
      local frame = p.gui.screen[window]
      if frame then refresh(p, frame) end
    end
    return true
  end
  local frame = p.gui.screen[window]
  local ev = defines.events
  if not frame then return true end
  if frame.tags.force ~= p.force.index or frame.tags.surface ~= p.surface.index then
    refresh(p, frame)
    return true
  end
  if p.admin and action == "source" and event.name == ev.on_gui_selection_state_changed then
    local options = frame.body.admin.options
    if StyleEditor.pending(options) then
      local old = options.alias_row.alias_field.tags.source
      if options.tags.discard ~= old then
        for i, name in ipairs(el.tags.keys or {}) do
          if name == old then el.selected_index = i end
        end
        options.tags = { page = "sources", discard = old }
        p.print(L("draft-source"))
        return true
      end
      options.tags = { page = "sources" }
    end
  end
  if Dashboard.event(p, frame, el, event, selected, Orders.remote_allowed(p)) then
    if frame.valid then
      refresh(p, frame)
      if
        event.name == ev.on_gui_click
        and action ~= "save"
        and action ~= "stop"
        and action ~= "use_point"
      then
        frame.body.scroll_to_top()
        if frame.auto_center then frame.force_auto_center() end
      end
    end
    return true
  end
  if action == "group_search" and event.name == ev.on_gui_text_changed then
    show_groups(p, frame.body.finder, el.tags.keys or {})
    return true
  end
  if action == "order_source" and event.name == ev.on_gui_selection_state_changed then
    refresh(p, frame)
    return true
  end
  if action:sub(1, 5) == "mine_" then
    if event.name == ev.on_gui_click and action ~= "mine_reset" then return true end
    local overview = frame.body.overview
    if not overview.visible then return true end
    if Personal.change(p, event, overview.filters, action, selected) then
      Markers.refresh_audience(p.force)
    end
    refresh(p, frame)
    return true
  end
  if event.name == ev.on_gui_click then
    if action == "close" then
      frame.destroy()
    elseif action == "move" or action == "attack" or el.parent == frame.body.orders.extra then
      local orders = frame.body.orders
      if
        orders.visible
        and el.visible
        and (el == orders.actions[action] or el == orders.extra[action])
      then
        if Controls.start(p, selected(orders.actions.order_source), action) then frame.destroy() end
      end
    elseif action == "traitor" and el == frame.body.tools.traitor and frame.body.tools.visible then
      if Traitor.start(p) then frame.destroy() end
    elseif action == "apply_identity" or action == "apply_limits" or action == "apply_alias" then
      local options = frame.body.admin.options
      if not p.admin or not options.visible then return true end
      local source = action ~= "apply_limits" and selected(options.source) or nil
      local change = StyleEditor.apply(p, options, source, Display.preferences(p.force), action)
      if change then display_changed(p.force, change, source) end
    elseif action == "locate" then
      local rec = refresh_locate(p, frame.body.finder)
      if rec then
        p.set_controller {
          type = defines.controllers.remote,
          surface = rec.marker.surface,
          position = rec.position,
        }
        frame.destroy()
      else
        refresh(p, frame)
      end
    end
    return true
  end
  if action == "group_list" and event.name == ev.on_gui_selection_state_changed then
    refresh_locate(p, frame.body.finder)
    return true
  end
  if action == "source" or not p.admin then
    refresh(p, frame)
    return true
  end
  if not frame.body.admin.options.visible then return true end
  local pref = Display.preferences(p.force)
  if event.name == ev.on_gui_checked_state_changed then
    if action == "show" then
      pref.show = el.state
    elseif action == "nests" then
      pref.nests = el.state
    elseif action == "include" then
      local source = selected(frame.body.admin.options.source)
      if not source or source == "" then return true end
      pref.excluded[source] = not el.state or nil
    else
      return true
    end
  elseif event.name == ev.on_gui_selection_state_changed and action == "map_policy" then
    local options = frame.body.admin.options
    local policy = Personal.policy(el.selected_index)
    if
      options.tags.page == true
      and el == options.access.map_policy
      and policy
      and policy ~= (pref.policy or "custom")
    then
      pref.policy = policy
      display_changed(p.force, "policy")
    end
    return true
  elseif event.name == ev.on_gui_selection_state_changed and action == "preset" then
    pref.preset = Display.names[el.selected_index] or "Server settings"
  else
    return true
  end
  display_changed(p.force)
  return true
end

return Panel
