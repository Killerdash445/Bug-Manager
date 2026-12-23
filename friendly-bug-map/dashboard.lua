local L = require("ui-text").get
local Rules = require("rules")
local Orders = require("swarm-orders")
local Bridge = require("api-bridge")
local Editor = require("gui")
local Summary = require("rule-summary")
local Performance = require("performance")
local Pins = require("order-pins")
local ProfileEditor = require("profile-editor")
local Dashboard = {}
local Guard = require("colony-guard")
local Activity = require("activity")
local Icons = require("map-icons")
local Routing = require("navigation-settings")
local Combat = require("combat-settings")
local Traitor = require("traitor")
local Text = require("ui-text")

local player_tabs = { "home", "missions", "groups", "map", "help" }
local sections = { "admin_home", "admin_teams", "admin_swarms", "admin_map", "admin_system" }
local landing = {
  admin_home = "admin_home",
  admin_teams = "permissions",
  admin_swarms = "commands",
  admin_map = "team_options",
  admin_system = "diagnostics",
}
local parents = {
  admin_home = "admin_home",
  config = "admin_teams",
  permissions = "admin_teams",
  team_options = "admin_map",
  sources = "admin_map",
  commands = "admin_swarms",
  traitors = "admin_swarms",
  profiles = "admin_swarms",
  routing = "admin_swarms",
  combat = "admin_swarms",
  performance = "admin_system",
  diagnostics = "admin_system",
}
local admin_tabs = { "config", "permissions", "team_options", "sources" }
local server_tabs = {
  "commands",
  "traitors",
  "profiles",
  "routing",
  "combat",
  "performance",
  "diagnostics",
}
local rules_pages = { permissions = "sharing", commands = "orders", traitors = "traitor" }

local function row(parent, name)
  local flow = parent.add { type = "flow", name = name }
  flow.style.horizontally_stretchable = true
  flow.style.horizontal_spacing = 3
  return flow
end

local function button(parent, add, key)
  local el =
    add(parent, key, { type = "button", caption = L("nav-" .. key), tooltip = L("hint-" .. key) })
  el.style.minimal_width = 54
  el.style.horizontally_stretchable = true
  return el
end

local function tabs(parent, name, keys, add)
  local bar = row(parent, name)
  for _, key in ipairs(keys) do
    button(bar, add, key)
  end
end

local function label(box, name, heading)
  local el =
    box.add { type = "label", name = name, style = heading and "heading_2_label" or "label" }
  if heading then el.style.top_margin = 5 end
  el.style.single_line = false
  el.style.horizontally_squashable = true
  return el
end

local function navigation(frame, width, add)
  local columns = width < 560 and 3 or 5
  local nav = frame.player_nav
  if nav and nav.tags.columns == columns then return end
  if nav then nav.destroy() end
  nav = frame.add {
    type = "table",
    name = "player_nav",
    column_count = columns,
    tags = { columns = columns },
  }
  nav.style.horizontally_stretchable = true
  nav.style.horizontal_spacing = 3
  nav.style.vertical_spacing = 3
  for _, key in ipairs(player_tabs) do
    local el = button(nav, add, key)
    el.style.minimal_width = 60
  end
  for index = #frame.children, 3, -1 do
    frame.swap_children(index, index - 1)
  end
end

function Dashboard.build(frame, add, section)
  local b = frame.body
  local footer = row(frame, "footer")
  button(footer, add, "administration")
  button(footer, add, "back_player")
  local help = section(b, "guide")
  for _, key in ipairs({ "visibility", "find", "issue", "permissions", "manual" }) do
    label(help, "title_" .. key, true).caption = L("guide-" .. key)
    label(help, key).caption = L("guide-" .. key .. "-text")
  end
  local mission = section(b, "mission")
  label(mission, "heading", true).caption = L("mission-heading")
  label(mission, "info")
  label(mission, "target_details")
  label(mission, "detail")
  label(mission, "progress")
  label(mission, "timeline")
  local actions = row(mission, "buttons")
  button(actions, add, "locate_target")
  button(actions, add, "recall")
  button(actions, add, "pin")
  button(actions, add, "end_order")
  local tracking = row(mission, "tracking")
  button(tracking, add, "follow_swarm")
  button(tracking, add, "reinforce")
  button(tracking, add, "hold")
  label(mission, "previous")
  local activity = section(b, "activity")
  label(activity, "heading", true).caption = L("recent-orders")
  label(activity, "summary")
  label(activity, "history")
  label(b, "unavailable")
  local admin = b.admin
  tabs(admin, "sections", sections, add)
  tabs(admin, "bar", admin_tabs, add)
  tabs(admin, "server", server_tabs, add)
  local box = section(admin, "dashboard")
  label(box, "heading", true)
  label(box, "hint")
  add(box, "rule_index", { type = "drop-down", items = {} }).style.horizontally_stretchable = true
  button(box, add, "inspect_access")
  add(box, "member", { type = "drop-down", items = {} })
  label(box, "access")
  label(box, "details")
  Routing.build(box)
  local edit = row(box, "edit")
  button(edit, add, "wizard")
  button(edit, add, "edit_grant")
  button(box, add, "retry")
  local perf = box.add { type = "flow", name = "tuning", direction = "vertical" }
  Performance.build(perf, add)
  button(box, add, "recall_all")
  label(box, "result")
  button(box, add, "logbook")
  label(box, "activity")
end

function Dashboard.fit(frame, width, add)
  navigation(frame, width + 40, add)
  local b = frame.body
  for _, parent in ipairs({ b.guide, b.mission, b.activity, b.admin.dashboard }) do
    for _, el in pairs(parent.children) do
      if el.type == "label" then el.style.maximal_width = width end
    end
  end
  b.unavailable.style.maximal_width = width
  b.admin.dashboard.rule_index.style.width = width
  b.admin.dashboard.member.style.width = width
  local routing = b.admin.dashboard.routing
  routing.team.style.width = width
  for _, el in pairs(routing.children) do
    if el.type == "label" then el.style.maximal_width = width end
  end
end

local function mission(p, b, selected, allowed)
  local box = b.mission
  local source = selected(b.orders.actions.order_source)
  local job = b.orders.visible and Orders.current(p, source)
  local previous = Orders.history(p, true)
  box.previous.visible = previous ~= nil and not job
  if previous then box.previous.caption = L("last-mission", previous) end
  box.buttons.visible = not not job
  box.tracking.visible = not not job
  box.detail.visible = not not job
  box.target_details.visible = job and job.target ~= nil or false
  box.heading.visible = not not job
  box.progress.visible = job and job.objective or false
  box.timeline.visible = job and job.events and #job.events > 0 or false
  if not storage.order_api then
    box.info.caption = L("orders-api")
  elseif not job then
    box.info.caption = L(b.orders.visible and "mission-start" or "mission-locked")
  else
    local phase = job.phase or "scheduled"
    local end_tick = job.until_tick or job.deadline
    local time = end_tick and math.max(0, math.ceil((end_tick - game.tick) / 60))
    local at_target = job.phase == "holding" or job.phase == "attacking"
    local timer = time and L(at_target and "time-left" or "time-limit", time)
      or L("stage-scheduled")
    local status = { "?", L("stage-" .. phase), L("stage-scheduled") }
    box.info.caption = L(
      "mission-now",
      Icons.order(job.action),
      source,
      status,
      job.count or "?",
      job.initial or "?",
      timer
    )
    local navigation = job.phase == "travelling" and job.navigation
    local route = navigation and L("route-" .. navigation) or L("route-live")
    if job.decision then route = L("combat-" .. job.decision) end
    if phase == "travelling" and job.arrived and not navigation then
      route = L("route-arrived", job.arrived, job.count)
    end
    local budget = Orders.reinforcement_limit(job)
    if job.target then
      local squads = job.sizes and L("squad-progress", job.departed, job.squads, job.sizes) or 1
      box.target_details.caption = L(
        "mission-target",
        math.floor(job.target.x),
        math.floor(job.target.y),
        job.surface.name,
        job.detached or 0,
        squads
      )
    end
    box.detail.caption = budget > 0 and L("route-state", route, job.added or 0, budget) or route
    if job.objective then
      local progress = L("progress-loss", job.losses or 0, math.max(0, budget - (job.added or 0)))
      if job.sectors then
        progress = L("progress-sector", job.sector, job.sectors, progress)
      elseif job.target_name then
        progress =
          { "", { "?", { "entity-name." .. job.target_name }, job.target_name }, " · ", progress }
      end
      box.progress.caption = progress
      local timeline = {}
      for i = math.max(1, #(job.events or {}) - 2), #(job.events or {}) do
        timeline[#timeline + 1] = L("stage-" .. job.events[i].phase)
      end
      box.timeline.caption = Text.join(timeline, "  →  ")
    end
    box.tracking.hold.visible = Orders.can_hold(p, job) == true
    box.tracking.hold.caption = L(job.holding and "resume-escort" or "nav-hold")
    local reinforce = box.tracking.reinforce
    reinforce.visible, reinforce.enabled = Orders.reinforcement_access(p, job)
    reinforce.tooltip = L(reinforce.enabled and "hint-reinforce" or "refill-none")
    local follow = box.tracking.follow_swarm
    follow.enabled = allowed and job.lead ~= nil and job.grant.remote == true
    follow.tooltip = L(follow.enabled and "hint-follow_swarm" or "follow-unavailable")
    local actor = not job.sender and job.player > 0 and game.get_player(job.player)
    local sender = job.sender or (actor and actor.name) or "?"
    box.heading.caption = L("job-title", source, job.id, sender)
    if job.action == "patrol" then
      box.info.caption = L(
        "patrol-progress",
        box.info.caption,
        job.cycle or 1,
        job.grant.laps,
        job.step or 1,
        job.stops or 2
      )
    end
    box.buttons.recall.visible = Orders.can_recall(p, job)
    local pin = storage.order_pins[p.index]
    box.buttons.pin.visible = job.phase ~= "returning" and job.target ~= nil
    box.buttons.pin.toggled = pin and pin.id == job.id or false
    box.buttons.end_order.visible = Orders.can_stop(p, job)
    box.buttons.locate_target.enabled = allowed and job.target ~= nil
    box.buttons.locate_target.tooltip = L(allowed and "hint-locate_target" or "finder-locked")
    box.tags = { source = source, id = job.id }
  end
end

local function summary(box, page, choices, selected)
  if box.tags.rev ~= storage.revision then
    local keys, labels = {}, {}
    local active = 0
    for i, r in ipairs(storage.rules) do
      if Summary.active(r) then active = active + 1 end
      keys[i] = i
      local arrow = r.two and " ↔ " or " → "
      labels[i] = i .. "  ·  " .. r.name .. "   (" .. r.source .. arrow .. r.receiver .. ")"
    end
    choices(box.rule_index, keys, labels)
    box.tags = { rev = storage.revision, active = active }
  end
  local rule = storage.rules[selected(box.rule_index)]
  box.rule_index.visible = rule ~= nil and rules_pages[page] ~= nil
  box.edit.edit_grant.visible = box.rule_index.visible
  box.edit.visible = page == "admin_home" or rules_pages[page] ~= nil
  box.edit.wizard.visible = page == "admin_home" or not rule
  if box.rule_index.visible then return Summary.describe(rule, page) end
  local api = script.active_mods["bug-api"]
  local status = storage.order_api and L("api-connected", api)
    or L("api-paused", api, storage.order_error or "?")
  local jobs = 0
  for _ in pairs(storage.order_jobs) do
    jobs = jobs + 1
  end
  local counts = L("admin-counts", box.tags.active, #storage.rules, jobs)
  local tracking = L(storage.enabled and "status-enabled" or "status-stopped")
  local phase = L("phase-" .. (storage.pass and storage.pass.phase or "idle"))
  local stats = L("admin-status", tracking, phase, storage.last_update or "—")
  if page == "diagnostics" then
    local report = Bridge.diagnostics()
    if report then
      status = L(
        "api-load",
        status,
        report.units,
        report.routes,
        report.regions,
        report.pending,
        report.missed
      )
    end
    if report and report.waiting then
      status = L("api-orders", status, report.waiting, report.detached, report.repairs)
    end
    local profile = Rules.profile()
    local load = L("run-profile", profile[1], profile[2], profile[3], profile[4])
    local census = storage.marker_stats
    local bugs = census
        and L("run-markers", census.bugs, census.hidden_groups or 0, census.hidden_individuals or 0)
      or L("no-census")
    return L(
      "system-health",
      script.active_mods[script.mod_name],
      status,
      counts,
      stats,
      load,
      bugs,
      storage.notice or ""
    )
  end
  return L("admin-summary", counts, status, tracking)
end

local function access(box, page, choices, selected)
  local rule = storage.rules[selected(box.rule_index)]
  box.inspect_access.visible = page == "permissions" and rule ~= nil
  local show = box.inspect_access.visible and box.inspect_access.toggled
  box.member.visible, box.access.visible = show, show
  if not show then return end
  local keys, labels = {}, {}
  for i, player in ipairs(game.connected_players) do
    keys[i] = player.index
    labels[i] = player.name .. "  ·  " .. player.force.name
  end
  choices(box.member, keys, labels)
  local index = selected(box.member)
  local player = index and game.get_player(index)
  if not player or not player.connected then
    box.access.caption = L("access-offline")
    return
  end
  local orders, block = Orders.preview_access(player, rule)
  local traitors, reason = Traitor.available(player, nil, rule)
  local lines = {
    L("access-orders", orders or L("access-none")),
    L("access-transfer", traitors and L("access-yes") or L("access-none")),
  }
  if block then lines[#lines + 1] = block end
  if reason then lines[#lines + 1] = reason end
  box.access.caption = Text.join(lines, "\n")
end

function Dashboard.refresh(p, frame, page, tab, choices, selected, allowed)
  local b = frame.body
  if not p.admin and b.admin.profiles then b.admin.profiles.destroy() end
  if not p.admin and b.admin.combat then b.admin.combat.destroy() end
  frame.footer.visible = p.admin
  frame.footer.administration.visible = not page
  frame.footer.back_player.visible = page ~= nil
  frame.player_nav.visible = not page
  b.mission.visible = not page and tab == "missions"
  b.guide.visible = not page and tab == "help"
  b.activity.visible = b.mission.visible and Orders.history(p, true) ~= nil
  if b.activity.visible then
    b.activity.summary.caption = L("activity-team", p.force.name)
    b.activity.history.caption = Orders.history(p) or L("activity-empty-player")
  end
  b.unavailable.visible = not page and tab == "groups" and not allowed
  b.unavailable.caption = L("finder-locked")
  if not page then
    local access = b.orders.visible or Orders.has_access(p)
    frame.player_nav.missions.visible = access or Orders.history(p, true) ~= nil
    b.guide.title_issue.visible, b.guide.issue.visible = access, access
    for _, el in pairs(frame.player_nav.children) do
      el.toggled = el.name == tab
    end
    if b.mission.visible then mission(p, b, selected, allowed) end
    return
  end
  local admin = b.admin
  local current = page == true and "team_options" or page
  local section = parents[current]
  for _, el in pairs(admin.sections.children) do
    el.toggled = el.name == section
  end
  for _, bar in ipairs({ admin.bar, admin.server }) do
    local active = false
    for _, el in pairs(bar.children) do
      el.visible = parents[el.name] == section
      el.toggled = el.name == current
      active = active or el.visible
    end
    bar.visible = active
  end
  local box = admin.dashboard
  if page == "profiles" and not admin.profiles then ProfileEditor.build(p, admin) end
  if admin.profiles then admin.profiles.visible = page == "profiles" end
  if page == "combat" and not admin.combat then Combat.build(admin) end
  if admin.combat then
    admin.combat.visible = page == "combat"
    if admin.combat.visible then Combat.refresh(admin.combat) end
  end
  box.visible = page ~= true and page ~= "sources" and page ~= "profiles" and page ~= "combat"
  if not box.visible then return end
  box.heading.caption = L("nav-" .. page)
  box.hint.caption = L("hint-" .. page)
  box.details.caption = summary(box, page, choices, selected)
  access(box, page, choices, selected)
  box.details.visible = page ~= "performance" and page ~= "routing"
  box.routing.visible = page == "routing"
  if box.routing.visible then Routing.refresh(box.routing) end
  box.retry.visible = page == "diagnostics"
  box.recall_all.visible = page == "commands" and Guard.can_recall_all(p)
  local pending = (box.recall_all.tags.until_tick or 0) > game.tick
  box.recall_all.caption = L(pending and "confirm-recall" or "nav-recall_all")
  box.logbook.visible = page == "diagnostics"
  box.activity.visible = box.logbook.visible and box.logbook.toggled
  if box.activity.visible then box.activity.caption = Activity.recent() end
  box.tuning.visible = page == "performance"
  if box.tuning.visible and not box.tuning.tags.snapshot then Performance.load(box.tuning) end
end

local function mission_click(p, frame, action, allowed)
  local tags = frame.body.mission.tags
  local job = Orders.current(p, tags.source)
  if not job or job.id ~= tags.id then return true end
  if action == "hold" then
    p.print(Orders.hold(p, tags.source, tags.id))
  elseif action == "reinforce" then
    p.print(Orders.reinforce(p, tags.source, tags.id))
  elseif action == "follow_swarm" then
    if allowed and Orders.follow(p, job) then
      if frame.valid then frame.destroy() end
    else
      p.print(L("follow-unavailable"))
    end
  elseif action == "pin" then
    Pins.toggle(p, job)
  elseif action == "end_order" then
    p.print(Orders.stop(p, tags.source, tags.id))
  elseif action == "recall" then
    p.print(Orders.recall(p, tags.source, tags.id))
  elseif action == "locate_target" and allowed and job.target then
    local pos = job.target
    local chunk = { math.floor(pos.x / 32), math.floor(pos.y / 32) }
    if p.force.is_chunk_charted(p.surface, chunk) then
      p.set_controller { type = defines.controllers.remote, surface = p.surface, position = pos }
      frame.destroy()
    end
  end
  return true
end

local function admin_event(p, frame, el, event, selected, page)
  local b = frame.body
  local action = el.name
  local box = b.admin.dashboard
  local perf = box.tuning
  if page == "routing" and Routing.event(p, box.routing, el, event) then return true end
  if page == "combat" and b.admin.combat then
    if Combat.event(p, b.admin.combat, el, event) then return true end
  end
  if page == "profiles" and b.admin.profiles then
    if ProfileEditor.event(p, b.admin.profiles, el, event) then return true end
  end
  if event.name == defines.events.on_gui_selection_state_changed then
    if page == "performance" and el == perf.choice then
      Performance.custom(perf)
      return true
    end
    return page and (el == box.rule_index or el == box.member)
  end
  if event.name ~= defines.events.on_gui_click then return false end
  if el == frame.footer.administration then
    storage.expanded_team_settings[p.index] = "admin_home"
  elseif el == frame.footer.back_player then
    storage.expanded_team_settings[p.index] = nil
  elseif not page then
    return false
  elseif
    el.parent == b.admin.sections
    or el.parent == b.admin.server
    or el.parent == b.admin.bar
  then
    if el.parent == b.admin.sections then action = landing[action] end
    if action == "config" then
      frame.destroy()
      Editor.list(p)
    else
      storage.expanded_team_settings[p.index] = action == "team_options" or action
      box.result.caption = ""
    end
  elseif el == box.inspect_access and page == "permissions" then
    el.toggled = not el.toggled
  elseif el == box.edit.wizard then
    frame.destroy()
    Editor.add(p, true)
  elseif el == box.edit.edit_grant and rules_pages[page] then
    local i = selected(box.rule_index)
    if not storage.rules[i] or box.tags.rev ~= storage.revision then
      p.print(L("stale-list"))
    else
      frame.destroy()
      Editor.open(p, i, rules_pages[page])
    end
  elseif el == box.logbook and page == "diagnostics" then
    el.toggled = not el.toggled
  elseif el == box.recall_all and page == "commands" and Guard.can_recall_all(p) then
    if (el.tags.until_tick or 0) > game.tick then
      el.tags = { fbm_quick = action }
      box.result.caption = L("recall-total", Guard.recall_all(p))
    else
      el.tags = { fbm_quick = action, until_tick = game.tick + 300 }
      box.result.caption = L("recall-warning")
    end
  elseif el == box.retry and page == "diagnostics" then
    Bridge.connect()
    Orders.check()
    box.result.caption = L(storage.order_api and "api-restored" or "orders-api")
  elseif page == "performance" and action == "save_perf" then
    box.result.caption = Performance.save(p, perf)
    Activity.log(p, "performance", box.result.caption)
  elseif page == "performance" and (action == "defaults" or action == "reload") then
    Performance.load(perf, action == "defaults")
    box.result.caption = action == "defaults" and L("perf-pending") or ""
  else
    return false
  end
  return true
end

function Dashboard.event(p, frame, el, event, selected, allowed)
  local page = p.admin and storage.expanded_team_settings[p.index]
  if not page and event.name == defines.events.on_gui_click then
    local b = frame.body
    if el == b.orders.track_order and b.orders.visible and el.visible then
      storage.player_pages[p.index] = "missions"
      return true
    elseif el.parent == frame.player_nav and el.visible then
      storage.player_pages[p.index] = el.name
      return true
    elseif
      b.mission.visible and (el.parent == b.mission.buttons or el.parent == b.mission.tracking)
    then
      return mission_click(p, frame, el.name, allowed)
    end
  end
  return p.admin and admin_event(p, frame, el, event, selected, page)
end

return Dashboard
