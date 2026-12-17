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

local player_tabs = { "home", "map", "groups", "missions", "help" }
local admin_tabs = { "admin_home", "config", "permissions", "team_options", "sources" }
local server_tabs = { "commands", "traitors", "profiles", "performance", "diagnostics" }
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

function Dashboard.build(frame, add, section)
  local b = frame.body
  tabs(frame, "player_nav", player_tabs, add)
  frame.swap_children(2, 3)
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
  local actions = row(mission, "buttons")
  button(actions, add, "locate_target")
  button(actions, add, "recall")
  button(actions, add, "pin")
  button(actions, add, "end_order")
  local tracking = row(mission, "tracking")
  button(tracking, add, "follow_swarm")
  button(tracking, add, "reinforce")
  label(mission, "detail")
  label(mission, "previous")
  label(b, "unavailable")
  local admin = b.admin
  tabs(admin, "bar", admin_tabs, add)
  tabs(admin, "server", server_tabs, add)
  local box = section(admin, "dashboard")
  label(box, "heading", true)
  label(box, "hint")
  add(box, "rule_index", { type = "drop-down", items = {} }).style.horizontally_stretchable = true
  label(box, "details")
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

function Dashboard.fit(frame, width)
  local b = frame.body
  for _, parent in ipairs({ b.guide, b.mission, b.admin.dashboard }) do
    for _, el in pairs(parent.children) do
      if el.type == "label" then el.style.maximal_width = width end
    end
  end
  b.unavailable.style.maximal_width = width
  b.admin.dashboard.rule_index.style.width = width
end

local function mission(p, b, selected, allowed)
  local box = b.mission
  local source = selected(b.orders.actions.order_source)
  local job = b.orders.visible and Orders.current(p, source)
  local previous = Orders.history(p)
  box.previous.visible = previous ~= nil
  if previous then box.previous.caption = L("last-mission", previous) end
  box.buttons.visible = not not job
  box.tracking.visible = not not job
  box.detail.visible = not not job
  box.heading.visible = not not job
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
      L("orders-" .. job.action),
      source,
      status,
      job.count or "?",
      job.initial or "?",
      timer
    )
    local navigation = job.phase == "travelling" and job.navigation
    local route = navigation and L("route-" .. navigation) or L("route-live")
    if phase == "travelling" and job.arrived and not navigation then
      route = L("route-arrived", job.arrived, job.count)
    end
    local budget = math.min(job.grant.replacements or 0, job.initial or 0)
    box.detail.caption = budget > 0 and L("route-state", route, job.added or 0, budget) or route
    box.tracking.reinforce.visible = storage.reinforcements
        and (job.grant.replacements or 0) > 0
        and not job.grant.automatic
        and (p.admin or job.player == p.index)
      or false
    box.tracking.reinforce.enabled = (job.count or 0) < (job.initial or 0)
      and (job.added or 0) < budget
      and phase ~= "returning"
    local follow = box.tracking.follow_swarm
    follow.enabled = allowed and job.lead ~= nil and job.grant.remote == true
    follow.tooltip = L(allowed and "hint-follow_swarm" or "finder-locked")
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
    box.buttons.end_order.visible = job.grant.cancel == true and (p.admin or p.index == job.player)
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

function Dashboard.refresh(p, frame, page, tab, choices, selected, allowed)
  local b = frame.body
  if not p.admin and b.admin.profiles then b.admin.profiles.destroy() end
  frame.footer.visible = p.admin
  frame.footer.administration.visible = not page
  frame.footer.back_player.visible = page ~= nil
  frame.player_nav.visible = not page
  b.mission.visible = not page and tab == "missions"
  b.guide.visible = not page and tab == "help"
  b.unavailable.visible = not page and tab == "groups" and not allowed
  b.unavailable.caption = L("finder-locked")
  if not page then
    for _, el in pairs(frame.player_nav.children) do
      el.toggled = el.name == tab
    end
    if b.mission.visible then mission(p, b, selected, allowed) end
    return
  end
  local admin = b.admin
  for _, bar in ipairs({ admin.bar, admin.server }) do
    for _, el in pairs(bar.children) do
      el.toggled = el.name == (page == true and "team_options" or page)
    end
  end
  local box = admin.dashboard
  if page == "profiles" and not admin.profiles then ProfileEditor.build(p, admin) end
  if admin.profiles then admin.profiles.visible = page == "profiles" end
  box.visible = page ~= true and page ~= "sources" and page ~= "profiles"
  if not box.visible then return end
  box.heading.caption = L("nav-" .. page)
  box.hint.caption = L("hint-" .. page)
  box.details.caption = summary(box, page, choices, selected)
  box.details.visible = page ~= "performance"
  box.retry.visible = page == "diagnostics"
  box.recall_all.visible = page == "commands" and storage.order_recall == true
  local pending = (box.recall_all.tags.until_tick or 0) > game.tick
  box.recall_all.caption = L(pending and "confirm-recall" or "nav-recall_all")
  box.logbook.visible = page == "diagnostics"
  box.activity.visible = box.logbook.visible and box.logbook.toggled
  if box.activity.visible then box.activity.caption = Activity.recent() end
  box.tuning.visible = page == "performance"
  if box.tuning.visible and not box.tuning.tags.snapshot then Performance.load(box.tuning) end
end

function Dashboard.event(p, frame, el, event, selected, allowed)
  local b = frame.body
  local action = el.name
  local page = storage.expanded_team_settings[p.index]
  local box = b.admin.dashboard
  local perf = box.tuning
  if page == "profiles" and p.admin and b.admin.profiles then
    if ProfileEditor.event(p, b.admin.profiles, el, event) then return true end
  end
  if event.name == defines.events.on_gui_selection_state_changed then
    if p.admin and el == perf.choice then
      Performance.custom(perf)
      return true
    end
    return el == box.rule_index
  end
  if event.name ~= defines.events.on_gui_click then return false end
  if el == b.orders.track_order and b.orders.visible and not page then
    storage.player_pages[p.index] = "missions"
  elseif el.parent == frame.player_nav and not page then
    storage.player_pages[p.index] = action
  elseif
    (el.parent == b.mission.buttons or el.parent == b.mission.tracking) and b.mission.visible
  then
    local tags = b.mission.tags
    local job = Orders.current(p, tags.source)
    if not job or job.id ~= tags.id then return true end
    if action == "reinforce" then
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
  elseif not p.admin then
    return false
  elseif el == frame.footer.administration then
    storage.expanded_team_settings[p.index] = "admin_home"
  elseif el == frame.footer.back_player then
    storage.expanded_team_settings[p.index] = nil
  elseif not page then
    return false
  elseif el.parent == b.admin.server or el.parent == b.admin.bar then
    if action == "config" then
      frame.destroy()
      Editor.list(p)
    else
      storage.expanded_team_settings[p.index] = action == "team_options" or action
      box.result.caption = ""
    end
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
  elseif el == box.recall_all and page == "commands" and storage.order_recall then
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

return Dashboard
