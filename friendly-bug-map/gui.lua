local Text = require("ui-text")
local L = Text.get
local Rules = require("rules")
local Tracker = require("tracker")
local Traitor = require("traitor")
local Orders = require("swarm-orders")
local Controls = require("order-controls")
local Permissions = require("permissions")

local Summary = require("rule-summary")
local steps = { "sharing", "outputs", "orders", "traitor", "filters", "surfaces", "review" }
local templates = { "icons", "explore", "full", "reset" }
local Plan = require("order-plan")
local RuleEditor = {}
local root = "fbm_window"

local Activity = require("activity")
local Grants = require("order-grants")
local function close(p)
  local f = p.gui.screen[root]
  if f then f.destroy() end
  storage.editors[p.index] = nil
end

local function button(parent, label, id, extra)
  local tags = extra or {}
  tags.fbm = id
  return parent.add { type = "button", caption = label, tags = tags, tooltip = L("action-" .. id) }
end

local function window(p, title)
  close(p)
  local f =
    p.gui.screen.add { type = "frame", name = root, caption = title, direction = "vertical" }
  p.opened = f
  f.auto_center = true
  return f
end

local function stretch(el)
  el.style.horizontally_stretchable = true
  return el
end

local function action_bar(frame)
  local row = stretch(frame.add { type = "flow", name = "action_bar" })
  row.style.top_margin = 4
  return row
end

local function table_section(box, name)
  local grid = stretch(box.add { type = "table", name = name, column_count = 2 })
  grid.style.horizontal_spacing = 12
  grid.style.vertical_spacing = 4
  return grid
end

function RuleEditor.fit(p)
  local f = p.gui.screen[root]
  if not f or not f.body then return end
  local width =
    math.min(560, math.max(240, math.floor(p.display_resolution.width / p.display_scale) - 56))
  local height = math.floor(p.display_resolution.height / p.display_scale)
  local box = f.body
  box.style.width = width
  local available = math.max(90, height - (f.error and 230 or 144))
  box.style.maximal_height = available
  local inner = width - 48
  if f.error then
    if not f.navigation then
      close(p)
      return
    end
    box.style.minimal_height = math.min(300, available)
    local column = math.floor((inner - 12) / 2)
    for _, field in ipairs({
      box.fields.field_source,
      box.fields.field_receiver,
      box.surfaces.field_mode,
      box.filters.field_include,
      box.filters.field_exclude,
      box.surfaces.field_surfaces,
    }) do
      field.style.width = column
    end
    box.identity.field_name.style.width = math.max(72, width - 232)
    f.preview.style.maximal_width = width - 8
    f.error.style.maximal_width = width - 8
    box.review.style.maximal_width = inner
    box.surface_summary.style.maximal_width = inner
    box.traitor.direction_hint.style.maximal_width = inner
    box.traitor.settings.destination.style.width = column
    box.traitor.settings.allowlist.style.width = column
    for _, label in ipairs({
      box.filters_hint,
      box.surfaces_hint,
      box.output_hint,
      box.traitor.info,
      box.orders.intro,
      box.orders.help,
    }) do
      label.style.maximal_width = inner
    end
    for _, key in ipairs({ "forward", "reverse" }) do
      box.traitor[key].style.maximal_width = inner
      box.orders[key].style.maximal_width = inner
    end
  else
    for _, block in pairs(box.children) do
      if block.route then
        block.route.style.maximal_width = inner - 18
        block.header.rule_name.style.maximal_width = math.floor(inner * 0.57)
        block.header.status.style.maximal_width = math.floor(inner * 0.38)
      end
    end
  end
end

function RuleEditor.list(p)
  local f = window(p, L("sharing-rules"))
  local pane = f.add {
    type = "scroll-pane",
    name = "body",
    direction = "vertical",
    horizontal_scroll_policy = "never",
  }
  local bar = stretch(pane.add { type = "flow", name = "summary" })
  bar.style.vertical_align = "center"
  stretch(bar.add {
    type = "label",
    style = "heading_2_label",
    caption = storage.enabled and L("processing-enabled") or L("processing-stopped"),
  })
  stretch(bar.add { type = "empty-widget" })
  button(bar, L("marker-settings"), "marker_settings")
  local hint = pane.add { type = "label", caption = L("rules-scope") }
  hint.style.single_line = false
  hint.style.horizontally_squashable = true
  if #storage.rules == 0 then
    pane.add { type = "label", caption = L("no-rules") }.style.single_line = false
  end
  if storage.notice then
    pane.add { type = "label", caption = storage.notice }.style.single_line = false
  end
  for i, r in ipairs(storage.rules) do
    local block = pane.add {
      type = "frame",
      direction = "vertical",
      style = "inside_shallow_frame_with_padding",
    }
    stretch(block)
    local header = stretch(block.add { type = "flow", name = "header" })
    stretch(
      header.add { type = "label", name = "rule_name", caption = r.name, style = "heading_2_label" }
    ).style.single_line =
      false
    stretch(header.add { type = "empty-widget" })
    header.add {
      type = "label",
      name = "status",
      caption = Rules.description(r),
      style = "semibold_label",
    }.style.single_line =
      false
    block.add {
      type = "label",
      name = "route",
      caption = { "", r.source, r.two and " ↔ " or " → ", r.receiver },
      style = "semibold_label",
    }.style.single_line =
      false
    local outputs = {}
    for _, key in ipairs({ "marker", "discover", "refresh" }) do
      if r[key] then outputs[#outputs + 1] = L("output-" .. key) end
    end
    block.add {
      type = "label",
      caption = #outputs > 0 and L("outputs", Text.join(outputs, "  ·  ")) or L("no-output"),
    }
    if r.orders then
      local g = r.orders
      local actions = Plan.names(g)
      local note = block.add {
        type = "label",
        caption = L("orders-rule", actions, g.limit, g.cooldown),
      }
      note.style.single_line = false
    end
    if r.traitor then
      local g = r.traitor
      local actors = g.forward and (g.reverse and r.receiver .. " + " .. r.source or r.receiver)
        or r.source
      local note = block.add {
        type = "label",
        caption = L(
          "traitor-summary",
          actors,
          g.destination,
          g.players and L(g.admins and "named-admins" or "named-members")
            or g.admins and L("traitor-admins")
            or L("all-members"),
          g.remote and L("traitor-both-views") or L("traitor-nearby")
        ),
      }
      note.style.single_line = false
      note.style.horizontally_squashable = true
    end
    local row = stretch(block.add { type = "flow" })
    row.style.top_margin = 4
    for _, action in ipairs({
      { "edit-rule", "edit" },
      { "duplicate", "copy" },
      { r.enabled and "disable" or "enable", "toggle" },
    }) do
      button(row, L(action[1]), action[2], { i = i }).style.minimal_width = 48
    end
    stretch(row.add { type = "empty-widget" })
    button(row, L("delete"), "delete", { i = i }).style.minimal_width = 48
    local warning = block.add { type = "label", name = "warning", visible = false }
    warning.style.single_line = false
    warning.style.horizontally_squashable = true
  end
  local row = action_bar(f)
  button(row, L("close"), "close")
  button(row, L("status"), "status")
  stretch(row.add { type = "empty-widget" })
  button(row, L("nav-wizard"), "wizard").style = "confirm_button"
  button(row, L("add-rule"), "add")
  storage.editors[p.index] = { rev = storage.revision, mode = "list" }
  RuleEditor.fit(p)
end

local function surface_names(text)
  local names, seen = {}, {}
  if text:match("^%s*$") then return names, seen end
  for token in (text .. ","):gmatch("(.-),") do
    local name = token:match("^%s*(.-)%s*$")
    if name == "" then return nil end
    if not seen[name] then
      names[#names + 1] = name
      seen[name] = true
    end
  end
  return names, seen
end

local function inherit_checkbox(fields, key, override)
  local field = fields["field_" .. key]
  if not override then
    if field.enabled then
      local tags = field.tags
      tags.custom = field.state
      field.tags = tags
    end
    field.state = Rules.option(key)
  elseif not field.enabled and field.tags.custom ~= nil then
    field.state = field.tags.custom
  end
  field.enabled = override
end

local function show_surfaces(box)
  local fields = box.surfaces
  local override = fields.field_surface_override.state
  local mode = fields.field_mode.selected_index
  local choose = override and mode ~= 1
  fields.field_mode.enabled = override
  fields.field_surfaces.enabled = choose
  inherit_checkbox(fields, "platform", override)
  inherit_checkbox(fields, "sandbox", override)
  local names, seen = surface_names(fields.field_surfaces.text)
  box.surface_choices.visible = fields.visible and choose
  for _, el in pairs(box.surface_choices.children) do
    el.state = seen and seen[el.tags.surface] == true or false
    el.enabled = names ~= nil
  end
  local summary
  if not override then
    summary = L("surface-defaults")
  elseif mode == 1 then
    summary = L("all-surfaces")
  elseif not names then
    summary = L("invalid-surface")
  elseif mode == 2 then
    summary = #names > 0 and L("surface-only", table.concat(names, ", ")) or L("no-surfaces")
  else
    summary = #names > 0 and L("surface-except", table.concat(names, ", ")) or L("all-surfaces")
  end
  if override then
    if fields.field_platform.state then summary = L("without-platforms", summary) end
    if fields.field_sandbox.state then summary = L("without-sandboxes", summary) end
  end
  box.surface_summary.caption = summary
end

local function update_grant(box, names, reset)
  local section, fields = box.traitor, box.fields
  local source = names[fields.field_source.selected_index]
  local receiver = names[fields.field_receiver.selected_index]
  Controls.direction(box, source, receiver, reset)
  local possible = source and receiver and source ~= receiver or false
  if reset or not possible then
    section.forward.state, section.reverse.state = false, false
    section.settings.allowlist.text = ""
  end
  section.forward.enabled = possible
  section.reverse.visible = fields.field_two.state
  section.reverse.enabled = possible and fields.field_two.state
  if not section.reverse.enabled then section.reverse.state = false end
  section.forward.caption = possible and L("traitor-allow", receiver, source) or L("traitor-choose")
  section.reverse.caption = possible and L("traitor-allow", source, receiver) or L("traitor-choose")
  section.forward.tooltip = section.forward.caption
  section.reverse.tooltip = section.reverse.caption
  local enabled = section.forward.state or section.reverse.state
  if not enabled then section.settings.remote.state = false end
  section.settings.visible = enabled
  section.direction_hint.visible = enabled
end

local function grant_controls(box, grant)
  local section = stretch(box.add { type = "flow", name = "traitor", direction = "vertical" })
  section.add { type = "label", caption = L("traitor-heading"), style = "heading_2_label" }
  section.add { type = "label", name = "info", caption = L("traitor-info") }.style.single_line =
    false
  section.style.vertical_spacing = 6
  grant = grant or {}
  for _, key in ipairs({ "forward", "reverse" }) do
    section.add {
      type = "checkbox",
      name = key,
      state = grant[key] or false,
      tags = { fbm_field = "preview" },
      tooltip = L("traitor-rule-help"),
    }
  end
  local grid = table_section(section, "settings")
  grid.add { type = "label", caption = L("traitor-destination"), tooltip = L("destination-help") }
  grid.add {
    type = "drop-down",
    name = "destination",
    items = { L("traitor-new"), L("traitor-enemy") },
    tooltip = L("destination-help"),
    selected_index = grant.destination == "enemy" and 2 or 1,
  }
  Permissions.build(grid, grant)
  local defaults = { range = 16, cooldown = 5, limit = 10 }
  for _, key in ipairs({ "range", "limit", "cooldown" }) do
    grid.add { type = "label", caption = L("traitor-" .. key .. "-field") }
    grid.add {
      type = "textfield",
      name = key,
      numeric = true,
      text = tostring(grant[key] or defaults[key]),
    }.style.width =
      78
  end
  grid.add {
    type = "checkbox",
    name = "admins",
    state = grant.admins or false,
    caption = L("traitor-admins"),
    tooltip = L("traitor-admin-help"),
  }
  grid.add {
    type = "checkbox",
    name = "others",
    state = grant.others or false,
    caption = L("traitor-others"),
    tooltip = L("traitor-others-help"),
  }
  grid.add {
    type = "checkbox",
    name = "remote",
    state = grant.remote == true,
    caption = L("traitor-remote"),
    tooltip = L("traitor-remote-help"),
  }
  local hint = section.add {
    type = "label",
    name = "direction_hint",
    caption = L("traitor-rule-help"),
  }
  hint.style.single_line = false
end

local function preview(frame, names)
  local box = frame.body
  update_grant(box, names)
  local fields, outputs = box.fields, box.outputs
  local enabled = {}
  for _, key in ipairs({ "marker", "discover", "refresh" }) do
    if outputs["field_" .. key].state then enabled[#enabled + 1] = L("output-" .. key) end
  end
  local radius = tonumber(outputs.field_radius.text)
  local range = radius and radius % 1 == 0 and radius >= 0 and radius <= 128 and L("tiles", radius)
    or L("invalid-radius")
  local summary = L(
    "preview",
    names[fields.field_source.selected_index] or L("choose-source"),
    fields.field_two.state and "↔" or "→",
    names[fields.field_receiver.selected_index] or L("choose-receiver"),
    #enabled > 0 and Text.join(enabled, ", ") or L("no-output"),
    range
  )
  frame.preview.caption = box.identity.field_enabled.state and summary
    or L("preview-disabled", summary)
end

local function show_filters(box)
  local fields = box.filters
  local override = fields.field_entity_override.state
  for _, key in ipairs(Rules.categories) do
    inherit_checkbox(fields, key, override)
  end
  for _, key in ipairs({ "include", "exclude" }) do
    local field = fields["field_" .. key]
    if not override and field.enabled then
      field.tags = { custom = field.text }
      field.text = ""
    elseif override and not field.enabled then
      field.text = field.tags.custom
    end
    field.enabled = override
  end
  show_surfaces(box)
end

local function select_page(frame, page)
  local box = frame.body
  local wizard = frame.progress and frame.progress.visible
  box.review.visible = page == "review"
  if wizard then
    frame.progress.caption = L("wizard-step", frame.tags.step, #steps, L("tab-" .. page))
    local bar = frame.action_bar
    bar.previous.enabled = frame.tags.step > 1
    bar.next_step.visible = not box.review.visible
    bar.commit.visible = box.review.visible
    frame.preview.visible = not box.review.visible
    frame.error.visible = false
  end
  for _, tab in pairs(frame.navigation.children) do
    tab.toggled = tab.name == page
  end
  for _, name in ipairs({
    "identity",
    "fields",
    "outputs",
    "output_hint",
    "teams_title",
    "outputs_title",
  }) do
    box[name].visible = page == "sharing"
  end
  if wizard then
    for _, name in ipairs({ "outputs", "output_hint", "outputs_title" }) do
      box[name].visible = page == "outputs"
    end
  end
  box.templates.visible = box.outputs.visible
  box.traitor.visible = page == "traitor"
  box.orders.visible = page == "orders"
  box.filters.visible = page == "filters"
  box.filters_hint.visible = box.filters.visible
  box.surfaces.visible = page == "surfaces"
  box.surfaces_hint.visible = box.surfaces.visible
  box.surface_summary.visible = box.surfaces.visible
  show_surfaces(box)
  box.scroll_to_top()
end

local function changed(frame, d)
  d.discard, d.dirty = nil, true
  frame.action_bar.children[1].caption = L("cancel")
  frame.caption = L("editing-draft", L(d.i and "edit-title" or "new-title"))
  frame.error.visible = false
end

function RuleEditor.field_event(event)
  local el = event.element
  if not el or not el.valid or el.get_mod() ~= script.mod_name then return end
  local p = game.get_player(event.player_index)
  local d = storage.editors[p.index]
  if not p.admin or not d or d.rev ~= storage.revision or d.mode ~= "edit" then return end
  local frame = p.gui.screen[root]
  if not frame then return end
  local box = frame.body
  local parent = el.parent
  while parent and parent ~= box do
    parent = parent.parent
  end
  if not parent or el.tags.fbm_field == "browse" then return end
  if el.tags.fbm_field == "order_page" then
    Grants.direction(box.orders)
    box.scroll_to_top()
    return
  end
  changed(frame, d)
  if not el.tags.fbm_field then return end
  if el.tags.fbm_field == "preview" then
    if el == box.fields.field_source or el == box.fields.field_receiver then
      update_grant(box, d.names, true)
    end
    preview(frame, d.names)
    return
  end
  if el.tags.fbm_field == "filters" then
    show_filters(box)
    return
  end
  if el.tags.surface then
    local field = box.surfaces.field_surfaces
    local names, seen = surface_names(field.text)
    if not names or not field.enabled then return end
    local name = el.tags.surface
    if el.state and not seen[name] then
      names[#names + 1] = name
    elseif not el.state then
      for i, v in ipairs(names) do
        if v == name then
          table.remove(names, i)
          break
        end
      end
    end
    field.text = table.concat(names, ", ")
  end
  show_surfaces(box)
end

local function edit(p, r, i, page, guided)
  local f = window(p, i and L("edit-title") or L("new-title"))
  local progress = f.add { type = "label", name = "progress", style = "heading_2_label" }
  progress.visible = guided == true
  local tabs = stretch(f.add { type = "flow", name = "navigation" })
  tabs.visible = not guided
  tabs.style.horizontal_spacing = 2
  for _, key in ipairs({ "sharing", "orders", "traitor", "filters", "surfaces" }) do
    local tab = stretch(tabs.add {
      type = "button",
      name = key,
      caption = L("tab-" .. key),
      tags = { fbm = "page" },
      tooltip = L("tab-help-" .. key),
    })
    tab.style.minimal_width = 56
  end
  local box = f.add {
    type = "scroll-pane",
    name = "body",
    style = "deep_scroll_pane_with_padding",
    direction = "vertical",
    horizontal_scroll_policy = "never",
  }
  local function heading(name)
    local title =
      box.add { type = "label", name = name, caption = L(name), style = "heading_2_label" }
    title.style.top_margin = 6
  end
  local function hint(name)
    box.add { type = "label", name = name, caption = L(name) }.style.single_line = false
  end
  local fields = stretch(box.add { type = "flow", name = "identity" })
  fields.style.vertical_align = "center"
  local function label(key)
    fields.add { type = "label", caption = L(key), style = "semibold_label" }
  end
  local function check(k, caption)
    return fields.add { type = "checkbox", name = "field_" .. k, state = r[k], caption = caption }
  end
  local function entry(k, caption)
    fields.add { type = "label", caption = caption }
    return fields.add { type = "textfield", name = "field_" .. k, text = tostring(r[k]) }
  end
  local function choice(k, items, value)
    local index = 0
    for n, v in ipairs(items) do
      if v == value then index = n end
    end
    local labels = items
    if k == "mode" then labels = { L("mode-all"), L("mode-allow"), L("mode-block") } end
    return fields.add {
      type = "drop-down",
      name = "field_" .. k,
      items = labels,
      selected_index = index,
    }
  end
  entry("name", L("rule-name"))
  stretch(fields.add { type = "empty-widget" })
  check("enabled", L("enabled")).tags = { fbm_field = "preview" }
  heading("teams_title")
  fields = table_section(box, "fields")
  local names = {}
  for _, force in pairs(game.forces) do
    names[#names + 1] = force.name
  end
  for _, k in ipairs({ "source", "receiver" }) do
    if r[k] ~= "" and not game.forces[r[k]] then
      local found = false
      for _, name in ipairs(names) do
        if name == r[k] then found = true end
      end
      if not found then names[#names + 1] = r[k] end
    end
  end
  table.sort(names)
  label("source")
  label("receiver")
  choice("source", names, r.source).tags = { fbm_field = "preview" }
  choice("receiver", names, r.receiver).tags = { fbm_field = "preview" }
  fields.field_source.tooltip = L("source-force-help")
  fields.field_receiver.tooltip = L("receiver-force-help")
  button(fields, L("swap"), "swap")
  check("two", L("both")).tags = { fbm_field = "preview" }
  fields.field_two.tooltip = L("both-help")
  heading("outputs_title")
  local choices = stretch(box.add { type = "flow", name = "templates" })
  for _, name in ipairs(templates) do
    local el = stretch(choices.add {
      type = "button",
      name = name,
      caption = L("share-" .. name),
      tooltip = L("share-" .. name .. "-hint"),
      tags = { fbm = "template" },
    })
    el.style.minimal_width = 54
  end
  fields = table_section(box, "outputs")
  for _, key in ipairs({ "marker", "discover", "refresh" }) do
    check(key, L(key)).tags = { fbm_field = "preview" }
  end
  fields.add { type = "empty-widget" }
  entry("radius", L("radius")).tags = { fbm_field = "preview" }
  fields.field_radius.style.width = 76
  fields.field_radius.tooltip = L("radius-help")
  hint("output_hint")
  grant_controls(box, r.traitor)
  Controls.editor(box, r.orders)
  hint("filters_hint")
  fields = table_section(box, "filters")
  check("entity_override", L("entity-override"))
  fields.add { type = "empty-widget" }
  for _, k in ipairs(Rules.categories) do
    check(k, L("category-" .. k))
  end
  fields.add { type = "empty-widget" }
  fields.field_entity_override.tags = { fbm_field = "filters" }
  entry("include", L("field-include"))
  entry("exclude", L("field-exclude"))
  fields.field_include.tooltip = L("include-units-help")
  fields.field_exclude.tooltip = L("exclude-units-help")
  hint("surfaces_hint")
  fields = table_section(box, "surfaces")
  check("surface_override", L("surface-override"))
  fields.add { type = "empty-widget" }
  label("surface-mode")
  choice("mode", { "All", "Allowlist", "Blocklist" }, r.mode)
  fields.field_mode.tooltip = L("surfaces_hint")
  entry("surfaces", L("field-surfaces"))
  fields.field_surfaces.tooltip = L("surfaces-help")
  check("platform", L("platform"))
  check("sandbox", L("sandbox"))
  fields.field_sandbox.tooltip = L("sandbox-help")
  local surfaces = {}
  for _, s in pairs(game.surfaces) do
    if not s.name:find(",", 1, true) and s.name == s.name:match("^%s*(.-)%s*$") then
      surfaces[#surfaces + 1] = s.name
    end
  end
  table.sort(surfaces)
  for _, key in ipairs({ "surface_override", "mode", "surfaces", "platform", "sandbox" }) do
    fields["field_" .. key].tags = { fbm_field = "surface" }
  end
  local picker = table_section(box, "surface_choices")
  picker.style.top_margin = 6
  for _, name in ipairs(surfaces) do
    picker.add {
      type = "checkbox",
      caption = name,
      state = false,
      tags = {
        fbm_field = "surface",
        surface = name,
      },
    }
  end
  local surface_summary =
    box.add { type = "label", name = "surface_summary", style = "semibold_caption_label" }
  surface_summary.style.single_line = false
  surface_summary.style.top_margin = 6
  box.add { type = "label", name = "review" }.style.single_line = false
  show_filters(box)
  local summary = f.add { type = "label", name = "preview", style = "semibold_caption_label" }
  summary.style.single_line = false
  summary.style.top_margin = 4
  preview(f, names)
  local error_label = f.add { type = "label", name = "error", caption = "" }
  error_label.style.single_line = false
  error_label.style.font_color = { 1, 0.57, 0.38 }
  error_label.visible = false
  local row = action_bar(f)
  button(row, L("cancel"), "cancel")
  stretch(row.add { type = "empty-widget" })
  if guided then
    button(row, L("advanced-editor"), "advanced")
    button(row, L("wizard-back"), "previous").name = "previous"
    local next_step = button(row, L("wizard-next"), "next_step")
    next_step.name = "next_step"
    next_step.style = "confirm_button"
    f.tags = { step = 1 }
  end
  local commit = button(row, L("apply"), "apply")
  commit.name = "commit"
  commit.style = "confirm_button"
  select_page(f, page or "sharing")
  storage.editors[p.index] = { rev = storage.revision, mode = "edit", i = i, names = names }
  RuleEditor.fit(p)
end

function RuleEditor.open(p, i, page)
  if p.admin and storage.rules[i] then edit(p, storage.rules[i], i, page) end
end

function RuleEditor.add(p, guided)
  local rule = Rules.new()
  rule.platform, rule.sandbox = Rules.option("platform"), Rules.option("sandbox")
  for _, key in ipairs(Rules.categories) do
    rule[key] = Rules.option(key)
  end
  edit(p, rule, nil, nil, guided)
end

function RuleEditor.changed(event)
  storage.revision = storage.revision + 1
  Tracker.reset(event and event.surface_index)
  Orders.check()
  for _, p in pairs(game.connected_players) do
    if storage.order_requests[p.index] then
      Controls.cancel(p)
      p.print(L("orders-expired"))
    end
    if storage.traitor_requests[p.index] then
      Traitor.cancel(p)
      p.print(L("traitor-expired"))
    end
    local d = storage.editors[p.index]
    if d then
      if not p.admin or not p.gui.screen[root] then
        close(p)
      elseif d.mode == "list" then
        RuleEditor.list(p)
      else
        local message = p.gui.screen[root].error
        message.caption = L("stale-edit")
        message.visible = true
      end
    end
  end
end

local function read_rule(box, d)
  local r = Rules.new()
  for k, default in pairs(r) do
    local name = "field_" .. k
    local f = box.fields[name]
      or box.identity[name]
      or box.outputs[name]
      or box.filters[name]
      or box.surfaces[name]
    if not f.enabled and f.tags.custom ~= nil then
      r[k] = f.tags.custom
    elseif type(default) == "boolean" then
      r[k] = f.state
    elseif k == "source" or k == "receiver" then
      r[k] = d.names[f.selected_index]
    elseif k == "mode" then
      r[k] = ({ "All", "Allowlist", "Blocklist" })[f.selected_index]
    else
      r[k] = f.text:match("^%s*(.-)%s*$")
    end
  end
  if not r.source or not r.receiver then return nil, L("need-teams") end
  local order_error = Controls.read(box.orders, r)
  if order_error then return nil, order_error, "orders" end
  local section = box.traitor
  if section.forward.state or section.reverse.state then
    if
      r.source == r.receiver
      or (section.reverse.state and not r.two)
      or not game.forces[r.source]
      or not game.forces[r.receiver]
      or not (r.marker or r.discover or r.refresh)
    then
      return nil, L("traitor-invalid"), "sharing"
    end
    local grid = section.settings
    local range, cooldown = tonumber(grid.range.text), tonumber(grid.cooldown.text)
    local limit = tonumber(grid.limit.text)
    if not limit or limit % 1 ~= 0 or limit < 1 or limit > 50 then
      return nil, L("traitor-limit-error"), "traitor"
    end
    if
      not range
      or range % 1 ~= 0
      or range < 1
      or range > 128
      or not cooldown
      or cooldown % 1 ~= 0
      or cooldown < 0
      or cooldown > 3600
    then
      return nil, L("traitor-limits"), "traitor"
    end
    local destination = grid.destination.selected_index == 2 and "enemy" or "traitor"
    local reason = section.forward.state
      and Traitor.destination_error(game.forces[r.receiver], r.source, destination)
    if not reason and section.reverse.state then
      reason = Traitor.destination_error(game.forces[r.source], r.receiver, destination)
    end
    if reason then return nil, reason, "traitor" end
    r.traitor = {
      forward = section.forward.state,
      reverse = section.reverse.state,
      destination = destination,
      admins = grid.admins.state,
      others = grid.others.state,
      range = range,
      cooldown = cooldown,
      limit = limit,
      remote = grid.remote.state,
    }
    local invalid = Permissions.read(grid, r.traitor)
    if invalid then return nil, invalid, "traitor" end
  end
  if #r.name < 1 or #r.name > 80 then return nil, L("invalid-name") end
  r.radius = tonumber(r.radius)
  if not r.radius or r.radius % 1 ~= 0 or r.radius < 0 or r.radius > 128 then
    return nil, L("radius-error")
  end
  for _, k in ipairs({ "include", "exclude", "surfaces" }) do
    local value = r[k]
    local page = k == "surfaces" and "surfaces" or "filters"
    if #value > 2048 then return nil, L("too-long", L("field-" .. k)), page end
    if value ~= "" then
      for token in (value .. ","):gmatch("(.-),") do
        local name = token:match("^%s*(.-)%s*$")
        if name == "" then return nil, L("empty-entry", L("field-" .. k)), page end
        if k ~= "surfaces" and r.entity_override and not prototypes.entity[name] then
          return nil, L("unknown-prototype", name), page
        end
      end
    end
  end
  return r
end

local function advance(f, d, action)
  local step = f.tags.step
  if action == "advanced" then
    f.progress.visible = false
    f.navigation.visible = true
    f.action_bar.previous.destroy()
    f.action_bar.next_step.destroy()
    f.action_bar.commit.visible = true
    f.preview.visible = true
    f.error.visible = false
    select_page(f, "sharing")
    return
  end
  local next_step = step + (action == "previous" and -1 or 1)
  if not steps[next_step] then return end
  local reason
  if action == "next_step" then
    local rule, err, page = read_rule(f.body, d)
    local invalid = page or "sharing"
    if
      err and (err[1] == "bug-manager.radius-error" or err[1] == "bug-manager.traitor-invalid")
    then
      invalid = "outputs"
    end
    if not rule and (invalid == steps[step] or steps[next_step] == "review") then
      reason = err
      for i, name in ipairs(steps) do
        if name == invalid then next_step = i end
      end
    elseif rule and steps[next_step] == "review" then
      f.body.review.caption = Summary.describe(rule)
    end
  end
  f.tags = { step = next_step }
  select_page(f, steps[next_step])
  if reason then
    f.error.caption = reason
    f.error.visible = true
  end
end

function RuleEditor.click(event, status, open_marker_panel)
  local el = event.element
  if not el.valid or not el.tags.fbm or el.get_mod() ~= script.mod_name then return end
  local p = game.get_player(event.player_index)
  if not p.admin then
    close(p)
    return
  end
  local d = storage.editors[p.index]
  if not d then return end
  local a, i = el.tags.fbm, el.tags.i
  if a == "close" then
    close(p)
    return
  end
  if a == "marker_settings" then
    close(p)
    storage.expanded_team_settings[p.index] = true
    open_marker_panel(p)
    return
  end
  if a == "cancel" then
    if d.mode == "edit" and d.dirty and not d.discard then
      local f = p.gui.screen[root]
      d.discard = true
      f.error.visible = true
      f.error.caption = L("discard-warning")
      el.caption = L("discard")
      return
    end
    RuleEditor.list(p)
    return
  end
  if d.rev ~= storage.revision then
    p.print(L("stale-list"))
    return
  end
  local pending = d.pending
  if pending and pending.valid and pending ~= el then
    pending.caption = L("delete")
    pending.parent.parent.warning.visible = false
    d.pending = nil
  end
  if a == "wizard" then
    RuleEditor.add(p, true)
    return
  end
  if d.mode == "edit" then
    local frame = p.gui.screen[root]
    d.discard = nil
    frame.action_bar.children[1].caption = L("cancel")
    if a == "template" and el.parent == frame.body.templates and el.parent.visible then
      changed(frame, d)
      local outputs = frame.body.outputs
      local mode = el.name
      local defaults = Rules.new()
      outputs.field_marker.state = defaults.marker
      outputs.field_discover.state = mode ~= "icons"
      outputs.field_refresh.state = mode == "full" or mode == "reset"
      if mode == "reset" then outputs.field_radius.text = tostring(defaults.radius) end
      preview(frame, d.names)
      return
    end
    if a == "order_preset" and el == frame.body.orders.templates.use then
      changed(frame, d)
      Grants.apply(frame.body.orders)
      return
    end
    if a == "order_defaults" and el == frame.body.orders.defaults and el.visible then
      changed(frame, d)
      Grants.defaults(frame.body.orders)
      Grants.direction(frame.body.orders)
      return
    end
    if frame.progress.visible then
      if a == "previous" or a == "next_step" or a == "advanced" then
        advance(frame, d, a)
        return
      end
      if a == "apply" and frame.tags.step ~= #steps then return end
    end
  end
  local r = storage.rules[i]
  if a == "page" and d.mode == "edit" then
    select_page(p.gui.screen[root], el.name)
    return
  end
  if a == "status" then
    status(function(line)
      p.print(line)
    end)
    return
  end
  if a == "add" then
    RuleEditor.add(p)
    return
  end
  if a == "edit" then
    edit(p, r, i)
    return
  end
  if a == "copy" then
    local copy = {}
    for k, v in pairs(r) do
      copy[k] = v
    end
    copy.name = copy.name .. " copy"
    copy.traitor = nil
    copy.orders = nil
    edit(p, copy)
    return
  end
  if a == "swap" or a == "apply" then
    local f = p.gui.screen[root]
    local fields = f.body.fields
    if a == "swap" then
      changed(f, d)
      fields.field_source.selected_index, fields.field_receiver.selected_index =
        fields.field_receiver.selected_index, fields.field_source.selected_index
      update_grant(f.body, d.names, true)
      preview(f, d.names)
      return
    end
    local new, err, page = read_rule(f.body, d)
    if not new then
      select_page(f, page or "sharing")
      f.error.caption = err
      f.error.visible = true
      return
    end
    storage.rules[d.i or (#storage.rules + 1)] = new
  elseif a == "delete" then
    if d.mode ~= "list" or not r then return end
    if pending ~= el then
      d.pending = el
      el.caption = L("confirm-delete")
      local warning = el.parent.parent.warning
      warning.caption = L("delete-warning", r.name)
      warning.visible = true
      return
    end
    table.remove(storage.rules, i)
  elseif a == "toggle" then
    r.enabled = not r.enabled
  else
    return
  end
  Activity.log(p, "rule", a == "apply" and storage.rules[d.i or #storage.rules].name or r.name)
  RuleEditor.changed()
  RuleEditor.list(p)
end

function RuleEditor.closed(event)
  if event.element and event.element.valid and event.element.name == root then
    close(game.get_player(event.player_index))
  end
end

RuleEditor.close = close
return RuleEditor
