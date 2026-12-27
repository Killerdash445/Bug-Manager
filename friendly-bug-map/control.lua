local Text = require("ui-text")
local L = Text.get
local Rules = require("rules")
local Tracker = require("tracker")
local RuleEditor = require("gui")
local Panel = require("quick-panel")
local Display = require("display")
local Markers = require("markers")
local Traitor = require("traitor")
local Orders = require("swarm-orders")
local Pins = require("order-pins")
local Profiles = require("team-profiles")
local Controls = require("order-controls")
local options = require("options")

local ev = defines.events
local Guard = require("colony-guard")
local Preview = require("route-preview")
script.on_load(Guard.bind)

if script.active_mods.informatron then require("informatron-guide") end

local function remember_settings()
  storage.approved_settings = {}
  for _, option in ipairs(options) do
    storage.approved_settings["fbm-" .. option[1]] = Rules.option(option[1])
  end
end

script.on_init(function()
  storage.manager_schema = 1
  storage.enabled = true
  storage.rules = {}
  storage.revision = 0
  storage.nodes, storage.tags, storage.editors = {}, {}, {}
  storage.grouped_detail_layout = true
  remember_settings()
  Profiles.init()
  Traitor.init()
  Controls.init()
  Markers.init()
  Tracker.reset()
  Panel.init()
end)

local function migrate(old_version)
  for _, player in pairs(game.players) do
    RuleEditor.close(player)
  end
  storage.editors = {}
  if not storage.grouped_detail_layout then
    for _, pref in pairs(storage.displays or {}) do
      if pref.preset == "Detailed" then pref.preset = "Individual" end
    end
    storage.grouped_detail_layout = true
  end
  if old_version == "1.0.0" then
    local saved = storage.approved_settings or {}
    local cap, team = saved["fbm-cap"], saved["fbm-team"]
    if cap ~= nil then settings.global["fbm-cap"] = { value = cap } end
    if team ~= nil then settings.global["fbm-team"] = { value = team } end
  end
end

script.on_configuration_changed(function(event)
  assert(
    storage.manager_schema == nil or storage.manager_schema == 1,
    "Unsupported Bug Manager save format. Use the matching mod version and save."
  )
  storage.manager_schema = 1
  local change = event.mod_changes and event.mod_changes[script.mod_name]
  local upgrading = change and change.old_version and change.old_version ~= change.new_version
  Profiles.init()
  Traitor.init()
  Controls.init()
  Markers.init(upgrading)
  if upgrading then migrate(change.old_version) end
  remember_settings()
  RuleEditor.changed()
  Panel.init(upgrading)
end)

script.on_event(ev.on_tick, Tracker.tick)
local function observe(e)
  Tracker.observe(e.entity)
end

local filters = {}
for _, kind in ipairs(Rules.types) do
  filters[#filters + 1] = { filter = "type", type = kind }
end
script.on_event({ ev.on_entity_spawned, ev.on_biter_base_built }, observe)
for _, event in ipairs({
  ev.on_built_entity,
  ev.on_robot_built_entity,
  ev.script_raised_built,
  ev.script_raised_revive,
  ev.script_raised_teleported,
}) do
  script.on_event(event, observe, filters)
end
script.on_event(ev.on_entity_cloned, function(e)
  Tracker.observe(e.destination)
end, filters)

script.on_event({
  ev.on_force_created,
  ev.on_surface_created,
  ev.on_surface_imported,
  ev.on_surface_deleted,
  ev.on_surface_renamed,
  ev.on_surface_cleared,
}, function(e)
  Profiles.prune()
  RuleEditor.changed(e)
end)
script.on_event(ev.on_forces_merging, function(e)
  for key, m in pairs(storage.tags) do
    if m.force == e.source then
      Markers.destroy(m)
      storage.tags[key] = nil
    end
  end
end)

script.on_event(ev.on_forces_merged, function(e)
  Orders.merged(e)
  Profiles.prune()
  storage.marker_audiences[e.source_index] = nil
  Display.merged(e)
  Markers.refresh_audience(e.destination)
  if e.source_name == "traitor" then storage.traitor_force = nil end
  local function affected(name)
    return name == e.source_name or name == e.destination.name
  end
  for _, r in ipairs(storage.rules) do
    if affected(r.source) or affected(r.receiver) then r.orders = nil end
    if
      r.traitor and (affected(r.source) or affected(r.receiver) or affected(r.traitor.destination))
    then
      r.traitor = nil
    end
    if r.source == e.source_name then r.source = e.destination.name end
    if r.receiver == e.source_name then r.receiver = e.destination.name end
  end
  storage.notice = L("merged-force", e.source_name, e.destination.name)
  RuleEditor.changed()
end)

script.on_event(ev.on_runtime_mod_setting_changed, function(e)
  if storage.approved_settings[e.setting] == nil then return end
  local p = e.player_index and game.get_player(e.player_index)
  if p and not p.admin then
    settings.global[e.setting] = { value = storage.approved_settings[e.setting] }
    p.print(L("settings-admin"))
    return
  end
  if storage.approved_settings[e.setting] == settings.global[e.setting].value then return end
  storage.approved_settings[e.setting] = settings.global[e.setting].value
  RuleEditor.changed()
end)

local function status(send)
  local lines = {}
  local function reply(line)
    lines[#lines + 1] = line
  end
  reply(L(storage.enabled and "status-enabled" or "status-stopped"))
  if #storage.rules == 0 then reply(L("status-no-rules")) end
  for _, r in ipairs(storage.rules) do
    reply(
      L(
        "rule-summary",
        r.name,
        r.source,
        r.two and "↔" or "→",
        r.receiver,
        Rules.description(r)
      )
    )
  end
  if storage.notice then reply(storage.notice) end
  local counts = {}
  for _, n in pairs(storage.nodes) do
    local e = n.entity
    if e.valid then
      local key = e.force.name .. " / " .. e.surface.name
      counts[key] = (counts[key] or 0) + 1
    end
  end
  local total = 0
  for k, v in pairs(counts) do
    reply(L("indexed-team", k, v))
    total = total + v
  end
  local tags, groups = 0, 0
  for _, v in pairs(storage.tags) do
    if v.marker.valid then
      tags = tags + 1
      if v.group then groups = groups + 1 end
    end
  end
  reply(L("indexed", total, tags, groups))
  local stats = storage.marker_stats
  if stats then
    reply(
      L(
        "last-census",
        stats.tick,
        stats.bugs,
        stats.hidden_groups or 0,
        stats.hidden_individuals or 0
      )
    )
  else
    reply(L("no-census"))
  end
  local p = storage.pass
  reply(L("last-tick", storage.last_update or L("none"), L("phase-" .. (p and p.phase or "idle"))))
  if p then
    local jobs = p.job_count or #p.jobs
    reply(L("pass-counts", p.sampled, jobs, p.ranked, p.candidates or 0, p.pruned))
    local sizes = { chart = jobs, represent = p.members and #p.members or 0, markers = #p.order }
    if sizes[p.phase] then reply(L("items-left", math.max(0, sizes[p.phase] - p.index + 1))) end
  end
  local s = storage.scan
  reply(s and L("scan-progress", s.index, #s.jobs) or L("scan-idle"))
  send(Text.join(lines, "\n"))
end

commands.add_command("bug-map", L("command-help"), function(e)
  local p = e.player_index and game.get_player(e.player_index)
  local function reply(msg)
    if p then
      p.print(msg)
    else
      rcon.print(msg)
      log(msg)
    end
  end
  local a = (e.parameter or "status"):match("^%s*(.-)%s*$")
  if a == "reset-ui" or (a == "config" and p and not p.admin) then
    if p then
      Panel.reset(p)
    else
      reply(L("reset-ingame"))
    end
    return
  end
  if p and not p.admin then
    reply(L("admin-required"))
    return
  end
  if a == "config" then
    if p then
      RuleEditor.list(p)
    else
      reply(L("config-ingame"))
    end
  elseif a == "status" then
    status(reply)
  elseif a == "off" or a == "clear" then
    Tracker.stop()
    RuleEditor.changed()
    reply(L("stopped"))
    if a == "clear" and not Profiles.clear() then reply(L("profile-api")) end
  elseif a == "on" then
    storage.enabled = true
    RuleEditor.changed()
    reply(L("started"))
  elseif a == "refresh" then
    if storage.enabled then
      Tracker.reset()
      reply(L(storage.tracking and "queued" or "idle-outputs"))
    else
      reply(L("start-first"))
    end
  else
    reply(L("usage"))
  end
end)

script.on_event(ev.on_gui_click, function(e)
  if Controls.click(e, Panel.reset) then return end
  if Traitor.click(e) then return end
  if not Panel.event(e) then RuleEditor.click(e, status, Panel.reset) end
end)

script.on_event({ ev.on_player_selected_area, ev.on_player_alt_selected_area }, function(e)
  Controls.selected(e)
  Traitor.selected(e)
end)
script.on_event(ev.on_player_cursor_stack_changed, function(e)
  Controls.cursor_changed(e)
  Traitor.cursor_changed(e)
end)
script.on_event(ev.on_player_died, function(e)
  Controls.cancel(game.get_player(e.player_index))
  Traitor.cancel(game.get_player(e.player_index))
end)

script.on_event(ev.on_lua_shortcut, function(e)
  if e.prototype_name == "fbm-bug-tracker" then Panel.toggle(game.get_player(e.player_index)) end
end)

script.on_event(
  { ev.on_gui_checked_state_changed, ev.on_gui_selection_state_changed, ev.on_gui_text_changed },
  function(e)
    if not Panel.event(e) then RuleEditor.field_event(e) end
  end
)
script.on_nth_tick(5, function(event)
  local tick = event.tick % 60
  if storage.recall_queue or next(storage.guard_jobs) then Guard.tick(tick) end
  if next(storage.order_jobs) then Orders.check(tick / 5) end
  if next(storage.watching) then
    for id in pairs(storage.watching) do
      local p = game.get_player(id)
      if p then
        Orders.watch(p)
      else
        storage.watching[id] = nil
      end
    end
  end
  if tick == 0 then
    Markers.changed()
    Panel.refresh_open()
  end
end)
script.on_event({
  ev.on_player_created,
  ev.on_player_joined_game,
  ev.on_player_changed_force,
  ev.on_player_changed_surface,
  ev.on_player_controller_changed,
  ev.on_player_promoted,
  ev.on_player_display_resolution_changed,
  ev.on_player_display_scale_changed,
}, function(e)
  local p = game.get_player(e.player_index)
  if e.name == ev.on_player_changed_surface or e.name == ev.on_player_controller_changed then
    storage.order_map_dirty[p.force.index] = true
    Markers.clear_focus(p.index)
  end
  if
    e.name == ev.on_player_changed_force
    or e.name == ev.on_player_changed_surface
    or e.name == ev.on_player_controller_changed
  then
    Traitor.cancel(p)
    Controls.cancel(p)
    if e.name == ev.on_player_changed_force then Orders.check() end
  end
  if
    e.name == ev.on_player_created
    or e.name == ev.on_player_changed_force
    or e.name == ev.on_player_joined_game
    or e.name == ev.on_player_promoted
  then
    if e.force and e.force.valid then Markers.refresh_audience(e.force) end
    Markers.refresh_audience(p.force)
  end
  Panel.sync(p, e.name == ev.on_player_joined_game or e.name == ev.on_player_controller_changed)
  RuleEditor.fit(p)
end)
script.on_event(ev.on_gui_closed, function(e)
  if Controls.closed(e) then return end
  if Traitor.closed(e) then return end
  Panel.closed(e)
  RuleEditor.closed(e)
end)

script.on_event("fbm-open-config", function(e)
  local p = game.get_player(e.player_index)
  if p.admin then
    RuleEditor.list(p)
  else
    Panel.toggle(p)
  end
end)

script.on_event({ ev.on_player_demoted, ev.on_player_left_game }, function(e)
  local p = game.get_player(e.player_index)
  Traitor.cancel(p)
  Controls.cancel(p)
  if e.name == ev.on_player_demoted then
    Orders.check()
    Markers.refresh_audience(p.force)
  end
  RuleEditor.close(p)
  if e.name == ev.on_player_demoted then Panel.sync(p) end
  if e.name == ev.on_player_left_game then
    Pins.clear(p.index)
    Markers.clear_focus(p.index)
    Markers.refresh_audience(p.force)
  end
end)

script.on_event(ev.on_player_removed, function(e)
  Markers.clear_focus(e.player_index)
  local req = storage.order_requests[e.player_index]
  if req then Preview.clear(req) end
  storage.order_requests[e.player_index] = nil
  Orders.check()
  Traitor.remove(e.player_index)
  storage.editors[e.player_index] = nil
  storage.quick_help[e.player_index] = nil
  storage.player_pages[e.player_index] = nil
  storage.swarm_names[e.player_index] = nil
  storage.order_previous[e.player_index] = nil
  storage.objective_preferences[e.player_index] = nil
  storage.order_history[e.player_index] = nil
  storage.watching[e.player_index] = nil
  storage.personal_ready[e.player_index] = nil
  Pins.clear(e.player_index)
  storage.expanded_team_settings[e.player_index] = nil
  storage.hidden_details[e.player_index] = nil
  storage.personal_maps[e.player_index] = nil
  for _, f in pairs(game.forces) do
    Markers.refresh_audience(f)
  end
end)
