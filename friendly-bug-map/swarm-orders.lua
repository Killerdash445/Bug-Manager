local Rules = require("rules")
local L = require("ui-text").get
local Orders = {}
local Guard = require("colony-guard")
local Activity = require("activity")
local Plan = require("order-plan")
local Permissions = require("permissions")
local Text = require("ui-text")

local Bridge = require("api-bridge")
local owner = script.mod_name

function Orders.init()
  for _, req in pairs(storage.order_requests or {}) do
    for _, obj in ipairs(req.drawings or {}) do
      if obj.valid then obj.destroy() end
    end
  end
  storage.order_requests = {}
  storage.order_ready = storage.order_ready or {}
  storage.order_jobs = storage.order_jobs or {}
  storage.navigation_profiles = storage.navigation_profiles or {}
  storage.navigation_revision = storage.navigation_revision or 0
  storage.combat_profiles = storage.combat_profiles or {}
  storage.combat_revision = storage.combat_revision or 0
  storage.order_previous = storage.order_previous or {}
  storage.personal_ready = storage.personal_ready or {}
  storage.order_history = storage.order_history or {}
  storage.watching = storage.watching or {}
  storage.order_map_dirty = {}
  storage.order_pins = storage.order_pins or {}
  storage.max_deployments = storage.max_deployments or 64
  Bridge.connect()
end

function Orders.merged(event)
  storage.navigation_profiles[event.source_index] = nil
  storage.combat_profiles[event.source_index] = nil
  storage.combat_revision = storage.combat_revision + 1
  storage.navigation_revision = storage.navigation_revision + 1
  local ready = storage.order_ready
  local target = event.destination.index
  ready[target] = math.max(ready[target] or 0, ready[event.source_index] or 0)
  ready[event.source_index] = nil
  for _, values in pairs(storage.personal_ready) do
    values[target] = math.max(values[target] or 0, values[event.source_index] or 0)
    values[event.source_index] = nil
  end
end

local function allied(a, b)
  return a.get_friend(b) or a.get_cease_fire(b)
end

local function route_for(p, source, surface)
  if not storage.enabled or not storage.order_api or not surface.valid then return end
  if p.force.get_surface_hidden(surface) then return end
  local team = game.forces[source]
  if not team or team == p.force or not allied(team, p.force) or not allied(p.force, team) then
    return
  end
  for _, route in ipairs(storage.routes[source] or {}) do
    local rule = route.rule
    local grant = rule.orders
    if grant and route.target == p.force.name and Rules.surface(route.filter, surface) then
      local forward = source == rule.source and grant.forward
      local reverse = rule.two and source == rule.receiver and grant.reverse
      if forward or reverse then
        if not Permissions.allowed(grant, p) then return end
        return route
      end
    end
  end
end

function Orders.remote_allowed(p)
  local permissions = p.permission_group or game.permissions.get_group(0)
  return permissions.allows_action(defines.input_action.remote_view_surface)
    and not p.force.get_surface_hidden(p.surface)
end

local function usable(p, source)
  if not p.connected then return end
  local route = route_for(p, source, p.surface)
  if not route then return end
  if p.controller_type == defines.controllers.character and p.character then return route end
  if p.controller_type ~= defines.controllers.remote or not route.rule.orders.remote then return end
  if p.physical_controller_type == defines.controllers.character and Orders.remote_allowed(p) then
    return route
  end
end

function Orders.has_access(p)
  if storage.enabled and storage.order_api then
    for source in pairs(storage.routes) do
      if usable(p, source) then return true end
    end
  end
  return false
end

function Orders.sources(p)
  local names = {}
  if storage.order_api and storage.enabled then
    for source in pairs(storage.routes) do
      if usable(p, source) then names[#names + 1] = source end
    end
    table.sort(names)
  end
  return names
end

local function blocked(p, source, route)
  local index = game.forces[source].index
  if Guard.busy(index) or storage.recall_queue then return L("orders-busy", source) end
  local ticks = (storage.order_ready[index] or 0) - game.tick
  if ticks > 0 then return L("orders-wait", source, math.ceil(ticks / 60)) end
  local personal = storage.personal_ready[p.index]
  local wait = personal and personal[index]
  if wait and wait > game.tick then
    return L("personal-wait", math.ceil((wait - game.tick) / 60))
  end
  if Guard.full() then return L("deploy-limit", storage.max_deployments) end
  local names = route.filter.recruits
  if #names == 0 or #names > 64 then return L("orders-types") end
end

function Orders.options(p, source)
  local route = source and usable(p, source)
  if route then return route.rule.orders, blocked(p, source, route) end
end

function Orders.preview_access(p, rule)
  local source = rule.receiver == p.force.name and rule.source or rule.receiver
  local route = usable(p, source)
  if not route or rule ~= route.rule then return end
  local names = {}
  for _, action in ipairs(Plan.actions) do
    if Plan.available(rule.orders, action) then names[#names + 1] = L("orders-" .. action) end
  end
  if #names == 0 then return end
  return Text.join(names, " / "), blocked(p, source, route)
end

function Orders.validate(p, req)
  if
    not req
    or req.revision ~= storage.revision
    or req.force ~= p.force.index
    or req.surface ~= p.surface
    or req.controller ~= p.controller_type
    or req.travel_profile
      and req.travel_profile ~= (Plan.navigation(req.source, req.action) or "native")
  then
    return L("orders-expired")
  end
  local route = usable(p, req.source)
  if Plan.combat(req.action) then
    local profile = Plan.profile(req.source)
    if profile and not storage.tactical_combat then return L("combat-missing") end
    if req.combat_profile ~= profile then return L("orders-expired") end
  end
  if not route or route.rule.orders ~= req.grant or not Plan.available(req.grant, req.action) then
    return L("orders-expired")
  end
  return blocked(p, req.source, route), route
end

local function visible(p, point)
  local chunk = { math.floor(point.x / 32), math.floor(point.y / 32) }
  return p.surface.is_chunk_generated(chunk) and p.force.is_chunk_visible(p.surface, chunk)
end

function Orders.location_error(p, origin, point, grant)
  if not visible(p, point) or (origin and not visible(p, origin)) then
    return L("orders-visibility")
  end
  if origin and (origin.x - point.x) ^ 2 + (origin.y - point.y) ^ 2 > grant.range ^ 2 then
    return L("orders-range-error", grant.range)
  end
end

local function specification(p, req, route)
  local g = req.grant
  return {
    owner = owner,
    force = req.source,
    surface = p.surface.name,
    position = req.origin,
    radius = Plan.radius(req.action),
    min_units = g.minimum or 1,
    leave = g.leave or 0,
    names = route.filter.recruits,
    max_units = req.limit,
    ttl = (Plan.timeout(req) + 1) * 60,
    allow_wander = g.wander,
    single_wander = g.wander,
  }
end

local function preview(spec)
  local ok, result = pcall(remote.call, "bug-api", "preview_swarm", spec)
  if not ok or type(result) ~= "table" then return nil, L("preview-unavailable") end
  if result.ok ~= true then
    if result.error == "policy_owner" then return nil, L("orders-other-mod") end
    if type(result.error) == "string" then return nil, L("orders-failure", result.error) end
    return nil, L("preview-unavailable")
  end
  if type(result.unit_ids) ~= "table" or #result.unit_ids > spec.max_units then
    return nil, L("preview-unavailable")
  end
  return result
end

local function nearby_units(p, spec)
  return p.surface.find_entities_filtered {
    type = "unit",
    position = spec.position,
    radius = spec.radius,
    force = spec.force,
    name = spec.names,
    limit = 256,
  }
end

local function recruits(p, ids, matches)
  local by_id, units = {}, {}
  for _, unit in ipairs(matches) do
    by_id[unit.unit_number] = unit
  end
  for _, id in ipairs(ids) do
    local unit = by_id[id]
    if not unit or not visible(p, unit.position) then return end
    by_id[id] = nil
    units[#units + 1] = unit
  end
  return units
end

local function unavailable(p, spec, result, matches)
  if #matches == 0 then
    local nearby = p.surface.find_entities_filtered {
      type = "unit",
      force = spec.force,
      position = spec.position,
      radius = spec.radius,
      limit = 32,
    }
    for _, unit in ipairs(nearby) do
      if visible(p, unit.position) then return L("recruit-type", unit.name) end
    end
    return L("recruit-empty", spec.force, spec.radius)
  end
  for _, unit in ipairs(matches) do
    if not visible(p, unit.position) then return L("orders-visibility") end
  end
  if not spec.allow_wander then
    spec.allow_wander, spec.single_wander = true, true
    local alternative = preview(spec)
    if alternative and #alternative.unit_ids > 0 then return L("recruit-wander") end
  end
  if result.truncated then return L("recruit-crowded") end
  if type(result.eligible) == "number" and result.eligible > 0 then
    return L("recruit-short", result.eligible, spec.min_units, spec.leave)
  end
  return L("recruit-busy")
end

function Orders.preview(p, req)
  local reason, route = Orders.validate(p, req)
  if reason or not req.origin or not visible(p, req.origin) then
    return {}, reason or L("orders-visibility")
  end
  local spec = specification(p, req, route)
  local result, problem = preview(spec)
  if not result then return {}, problem end
  local matches = nearby_units(p, spec)
  if #result.unit_ids == 0 then return {}, unavailable(p, spec, result, matches) end
  local units = recruits(p, result.unit_ids, matches)
  if not units then return {}, L("orders-visibility") end
  return units
end

function Orders.follow(p, job)
  if not job.grant.remote or not job.lead or not Orders.remote_allowed(p) then return end
  if Orders.current(p, job.source) ~= job then return end
  local unit = storage.nodes[job.lead] and storage.nodes[job.lead].entity
  if not unit or not unit.valid then
    local result = Bridge.call("get_unit", job.lead)
    if
      not result.ok
      or result.unit.surface ~= p.surface.name
      or not visible(p, result.unit.position)
    then
      return
    end
    local nearby = p.surface.find_entities_filtered {
      force = job.source,
      type = "unit",
      position = result.unit.position,
      radius = 1,
      limit = 32,
    }
    for _, candidate in ipairs(nearby) do
      if candidate.unit_number == job.lead then
        unit = candidate
        break
      end
    end
  end
  if
    unit
    and unit.valid
    and unit.surface == p.surface
    and unit.force.name == job.source
    and visible(p, unit.position)
  then
    p.centered_on = unit
    storage.watching[p.index] = { entity = unit, id = job.id, source = job.source }
    return true
  end
end

function Orders.watch(p)
  local watch = storage.watching[p.index]
  if not watch then return end
  local job = Orders.current(p, watch.source)
  local unit = watch.entity
  if not unit.valid or p.centered_on ~= unit then
    storage.watching[p.index] = nil
  elseif
    not job
    or not job.grant.remote
    or not Orders.remote_allowed(p)
    or job.id ~= watch.id
    or job.lead ~= unit.unit_number
    or unit.surface ~= p.surface
    or unit.force.name ~= watch.source
    or not visible(p, unit.position)
  then
    p.centered_on = nil
    storage.watching[p.index] = nil
  end
end

local function launch(p, req, op, spec)
  if not recruits(p, op.unit_ids, nearby_units(p, spec)) then return L("orders-visibility") end
  local options = { min_survivors = 1 }
  if storage.release_stragglers then options.release_stragglers = true end
  local g = req.grant
  local profile = req.combat_profile
  if (g.replacements or 0) > 0 and not (profile and profile.refill == "off") then
    if not storage.reinforcements then return L("new-api") end
    options.replacements = math.min(g.replacements, op.count)
    options.manual = not g.automatic or (profile and profile.refill == "manual") or false
    options.radius = 16
    options.visible_to = p.force.name
  end
  local survival = Bridge.call("configure_swarm", owner, op.id, options)
  if not survival.ok then return L("orders-failure", survival.error) end
  local outcome = Bridge.call("issue_orders", owner, op.id, Plan.build(req, op.count))
  if not outcome.ok then return L("orders-failure", outcome.error) end
end

function Orders.send(p, req)
  local reason, route = Orders.validate(p, req)
  if reason then return reason end
  if req.action == "escort" then
    if not p.character or p.physical_surface ~= p.surface then return L("escort-position") end
    req.target = p.physical_position
  elseif req.action == "patrol" then
    if not req.points or #req.points < 2 or #req.points > (req.grant.stops or 2) then
      return L("orders-expired")
    end
    local previous = req.origin
    for _, point in ipairs(req.points) do
      reason = Orders.location_error(p, req.origin, point, req.grant)
        or Orders.location_error(p, previous, point, req.grant)
      if reason then return reason end
      previous = point
    end
    if req.grant.laps > 1 then
      reason = Orders.location_error(p, previous, req.points[1], req.grant)
      if reason then return reason end
    end
    req.target = previous
  end
  reason = Orders.location_error(p, req.origin, req.target, req.grant)
  if reason then return reason end
  local g = req.grant
  local limit, cooldown = Plan.settings(g, req.action)
  if not req.limit or req.limit % 1 ~= 0 or req.limit < (g.minimum or 1) or req.limit > limit then
    return L("orders-bad-value", L("orders-limit"), g.minimum or 1, limit)
  end
  local spec = specification(p, req, route)
  local result = Bridge.call("reserve_swarm", spec)
  if not result.ok then
    if result.error == "insufficient_units" then return L("orders-none"), true end
    if result.error == "policy_owner" then return L("orders-other-mod") end
    return L("orders-failure", result.error)
  end
  local op = result.operation
  reason = launch(p, req, op, spec)
  if reason then
    Bridge.call("cancel_operation", owner, op.id)
    return reason
  end
  local index = game.forces[req.source].index
  storage.order_ready[index] = game.tick + cooldown * 60
  if (g.personal_delay or 0) > 0 then
    local list = storage.personal_ready[p.index] or {}
    list[index] = game.tick + g.personal_delay * 60
    storage.personal_ready[p.index] = list
  end
  storage.order_jobs[index] = {
    origin = req.origin,
    sender = p.name,
    id = op.id,
    target = req.target,
    stops = req.points and #req.points,
    initial = op.count,
    refill = req.combat_profile and req.combat_profile.refill,
    count = op.count,
    player = p.index,
    force = p.force.index,
    source = req.source,
    surface = p.surface,
    grant = g,
    action = req.action,
  }
  Activity.log(p, "dispatch", L("job-title", req.source, op.id, L("orders-" .. req.action)))
  return L("orders-queued", req.source, op.count, cooldown)
end

function Orders.current(p, source)
  local team = source and game.forces[source]
  local job = team and storage.order_jobs[team.index]
  if not job or job.force ~= p.force.index or job.surface ~= p.surface then return end
  local route = usable(p, source)
  if route and route.rule.orders == job.grant and Plan.granted(job.grant, job.action) then
    return job
  end
end

local function controls(p, job)
  return storage.order_api and (job.player == p.index or p.admin)
end

function Orders.can_stop(p, job)
  return storage.order_api
    and job.grant.cancel == true
    and (controls(p, job) or job.grant.team_cancel == true)
    and Orders.current(p, job.source) == job
end

function Orders.reinforcement_limit(job)
  if job.refill == "off" then return 0 end
  return math.min(job.grant.replacements or 0, job.initial or 0)
end

function Orders.reinforcement_access(p, job)
  if
    not controls(p, job)
    or not storage.reinforcements
    or (job.grant.automatic and job.refill ~= "manual")
    or Orders.reinforcement_limit(job) <= 0
  then
    return false, false
  end
  return true,
    job.phase ~= "returning"
      and (job.count or 0) < (job.initial or 0)
      and (job.added or 0) < Orders.reinforcement_limit(job)
end

function Orders.can_recall(p, job)
  return controls(p, job)
    and storage.order_recall
    and (job.phase == "travelling" or job.phase == "holding" or job.phase == "attacking")
end

function Orders.recall(p, source, id)
  local job = Orders.current(p, source)
  if not job or job.id ~= id or not Orders.can_recall(p, job) then return L("orders-expired") end
  local result = Bridge.call("return_swarm", owner, id)
  if not result.ok then return L("orders-failure", result.error) end
  job.phase = "returning"
  Activity.log(p, "recall", source)
  job.until_tick = nil
  return L("recall-requested", source)
end

function Orders.stop(p, source, id)
  local job = Orders.current(p, source)
  if not job or job.id ~= id or not Orders.can_stop(p, job) then return L("orders-expired") end
  local result = Bridge.call("cancel_operation", owner, id)
  if not result.ok then return L("orders-failure", result.error) end
  job.cancelled = true
  Activity.log(p, "cancel", source)
  Orders.check(nil, game.forces[source].index)
  return L("order-cancelled", source)
end

function Orders.reinforce(p, source, id)
  local job = Orders.current(p, source)
  if not job or job.id ~= id then return L("orders-expired") end
  local allowed, ready = Orders.reinforcement_access(p, job)
  if not allowed then return L("orders-expired") end
  if not ready then return L("refill-none") end
  local result = Bridge.call("request_reinforcements", owner, id)
  if not result.ok then return L("refill-none") end
  Activity.log(p, "refill", source)
  return L("refill-queued")
end

local function follow(job, p)
  if not storage.order_recall then return end
  if job.phase == "returning" or job.phase == "scheduled" then return end
  local pos = p.physical_position
  if
    not storage.order_escort
    or not p.connected
    or not p.character
    or p.physical_surface ~= job.surface
    or (job.origin.x - pos.x) ^ 2 + (job.origin.y - pos.y) ^ 2 > job.grant.range ^ 2
  then
    local result = Bridge.call("return_swarm", owner, job.id)
    if result.ok then job.phase = "returning" end
    return
  end
  if
    (job.redirect or 0) > game.tick
    or (pos.x - job.target.x) ^ 2 + (pos.y - job.target.y) ^ 2 < (job.grant.escort_distance or 8) ^ 2
  then
    return
  end
  local chunk = { math.floor(pos.x / 32), math.floor(pos.y / 32) }
  if not p.force.is_chunk_visible(job.surface, chunk) then return end
  local result = Bridge.call("redirect_guard", owner, job.id, pos)
  job.redirect = game.tick + 120
  if result.ok then
    job.target = pos
    job.phase = "travelling"
  end
end

local failures = {
  blocked_destination = "order-blocked",
  ungenerated_destination = "order-blocked",
  stalled = "order-stalled",
  travel_timeout = "order-timeout",
  timeout = "order-timeout",
  unit_busy = "order-busy",
  member_detached = "order-detached",
  group_lost = "order-detached",
  below_minimum = "order-losses",
  below_recall = "order-losses",
  unit_removed = "order-losses",
  prototype_removed = "order-missing-type",
  control_changed = "order-control",
  scope_changed = "order-control",
}

local function motion_status(sample)
  local start, tick, moved = sample.leg_started, sample.sampled_tick, sample.last_motion_tick
  if type(start) ~= "number" or type(tick) ~= "number" or tick > game.tick then return end
  if moved == nil then
    if tick - start >= 60 then return "waiting" end
  elseif type(moved) == "number" and moved >= start and tick - moved >= 180 then
    return "paused"
  end
end

local function route_failure(job, failure, reason)
  local message = L(failures[reason], job.source)
  if type(failure) ~= "table" or failure.reason ~= reason then return message end
  if reason == "stalled" then
    local arrived, count = failure.arrived, failure.count
    if
      type(arrived) == "number"
      and type(count) == "number"
      and arrived > 0
      and arrived < count
      and count <= 100
    then
      message = L("order-partial", job.source, arrived, count)
    elseif arrived == 0 and motion_status(failure) == "waiting" then
      message = L("order-no-start", job.source)
    end
  end
  if
    job.action == "patrol"
    and type(failure.step) == "number"
    and type(failure.cycle) == "number"
  then
    return L("order-stop-failed", failure.step, failure.cycle, message)
  end
  return message
end

local function outcome(job, op)
  if job.cancelled then return L("order-cancelled", job.source) end
  local plan = op.orders
  local recall = plan and plan.recall_reason
  local reason = op.reason or recall
  if failures[reason] then
    if op.reason and plan and plan.phase == "returning" then
      return L("order-return-failed", job.source, reason)
    end
    return route_failure(job, plan and plan.failure, reason)
  end
  if op.reason then return L("order-interrupted", job.source, op.reason) end
  if recall == "losses" then return L("loss-return", job.source) end
  if recall == "risk" then return L("combat-return", job.source) end
  if recall == "manual" then return L("manual-return", job.source) end
  if op.state == "completed" and plan and (recall == "timer" or plan.completed > 0) then
    local detached = type(op.resilience) == "table" and op.resilience.detached
    if type(detached) == "number" and detached > 0 then
      return L("order-finished-detached", job.source, detached)
    end
    return L("orders-finished", job.source)
  end
  return L("order-interrupted", job.source, reason or op.state)
end

local decisions = {
  engage = "engage",
  watch = "watch",
  breach = "breaching",
  position = "position",
  covered = "covered",
  flank = "flank",
  regroup = "regroup",
  withdraw = "withdraw",
}

local function poll(index, job, p)
  local result = Bridge.call("get_operation", owner, job.id)
  if result.error == "operation_not_found" then return L("orders-ended", job.source) end
  if not result.ok then
    if result.error ~= "operation_busy" then Bridge.pause("get_operation") end
    return
  end
  local op = result.operation
  if
    op.force ~= job.source
    or (not op.finished and job.surface.valid and op.surface ~= job.surface.name)
  then
    Bridge.pause("operation_scope")
    return
  end
  local plan = op.orders
  if op.finished then return outcome(job, op) end
  local combat = plan and plan.phase == "attacking" and plan.combat
  job.decision = type(combat) == "table" and decisions[combat.decision] or nil
  local route = p and p.force.index == job.force and route_for(p, job.source, job.surface)
  if not route or route.rule.orders ~= job.grant or not Plan.granted(job.grant, job.action) then
    local cancelled = Bridge.call("cancel_operation", owner, job.id)
    if cancelled.ok or cancelled.error == "operation_ended" then
      return L("orders-revoked", job.source)
    end
    if cancelled.error ~= "operation_busy" then Bridge.pause("cancel_operation") end
    return
  end
  local part = job.force .. "/" .. job.surface.index .. "/" .. index .. "/bug/"
  local groups = {}
  local previous = job.groups or {}
  for _, id in ipairs(op.unit_ids) do
    local member = part .. id
    local key = storage.membership and storage.membership[member] or member
    if not previous[key] then storage.order_map_dirty[job.force] = true end
    groups[key] = true
  end
  if table_size(previous) ~= table_size(groups) then storage.order_map_dirty[job.force] = true end
  job.groups = groups
  job.lead = op.unit_ids[1]
  local m = type(op.movement) == "table" and op.movement or {}
  job.squads, job.departed, job.sizes = Bridge.squads(m.squads, op.count)
  job.rally = Bridge.point(m.rally) and m.rally or nil
  job.next_rally = Bridge.point(m.next_rally) and m.next_rally or nil
  local retries = tonumber(m.retries) or 0
  job.arrived = type(m.arrived) == "number" and m.arrived or nil
  job.navigation = (m.regional == "searching" or m.local_path == "searching") and "checking"
    or m.detouring and "detour"
    or m.forming and "forming"
    or m.checking and "checking"
    or motion_status(m)
    or m.gathering and "regroup"
    or retries > 0 and "reroute"
    or nil
  local resilience = type(op.resilience) == "table" and op.resilience or {}
  job.added = tonumber(resilience.added) or 0
  job.detached = tonumber(resilience.detached) or 0
  job.count = op.count
  job.initial = job.initial or op.count
  if plan then
    job.phase = plan.phase
    job.deadline = plan.deadline
    job.until_tick = (job.action == "escort" and plan.recall_tick) or plan.until_tick
    job.cycle, job.step = plan.cycle, plan.step
    if Bridge.point(plan.destination) then job.target = plan.destination end
    if job.action == "escort" then follow(job, p) end
  end
end

local function check(index, job)
  local p = game.get_player(job.player)
  local message = poll(index, job, p)
  if message then
    storage.order_jobs[index] = nil
    storage.order_map_dirty[job.force] = true
    Activity.log(p, "outcome", message)
    if p and p.force.index == job.force then
      storage.order_previous[p.index] = { force = job.force, message = message, tick = game.tick }
      local list = storage.order_history[p.index] or {}
      if list.force ~= p.force.index then list = { force = p.force.index } end
      table.insert(list, 1, L("order-log", job.id, L("orders-" .. job.action), message))
      if #list > 5 then table.remove(list) end
      storage.order_history[p.index] = list
      if p.connected then p.print(message) end
    end
  end
end

function Orders.check(slot, source_index)
  if source_index then
    if storage.order_api then check(source_index, storage.order_jobs[source_index]) end
    return
  end
  for index, job in pairs(storage.order_jobs) do
    if not storage.order_api then return end
    if not slot or job.id % 12 == slot then check(index, job) end
  end
end

function Orders.history(p, latest)
  local list = storage.order_history[p.index]
  if list and list.force == p.force.index and list[1] then
    return latest and list[1] or Text.join(list, "\n")
  end
  local last = storage.order_previous[p.index]
  if last and last.force == p.force.index then return last.message end
end

return Orders
