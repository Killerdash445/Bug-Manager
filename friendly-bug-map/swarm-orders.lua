local Rules = require("rules")
local L = require("ui-text").get
local Orders = {}
local Plan = require("order-plan")
local Text = require("ui-text")

local Bridge = require("api-bridge")
local owner = script.mod_name

function Orders.init()
  storage.order_requests = {}
  storage.order_ready = storage.order_ready or {}
  storage.order_jobs = storage.order_jobs or {}
  storage.order_previous = storage.order_previous or {}
  storage.personal_ready = storage.personal_ready or {}
  storage.order_history = storage.order_history or {}
  storage.order_pins = storage.order_pins or {}
  storage.max_deployments = storage.max_deployments or 64
  Bridge.connect()
end

function Orders.merged(event)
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
        if not Plan.allowed(grant, p) then return end
        return route
      end
    end
  end
end

local function usable(p, source)
  if not p.connected then return end
  local route = route_for(p, source, p.surface)
  if not route then return end
  if p.controller_type == defines.controllers.character and p.character then return route end
  if p.controller_type ~= defines.controllers.remote or not route.rule.orders.remote then return end
  local permissions = p.permission_group or game.permissions.get_group(0)
  if
    p.physical_controller_type == defines.controllers.character
    and permissions.allows_action(defines.input_action.remote_view_surface)
  then
    return route
  end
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
  if storage.order_jobs[index] then return L("orders-busy", source) end
  local ticks = (storage.order_ready[index] or 0) - game.tick
  if ticks > 0 then return L("orders-wait", source, math.ceil(ticks / 60)) end
  local personal = storage.personal_ready[p.index]
  local wait = personal and personal[index]
  if wait and wait > game.tick then
    return L("personal-wait", math.ceil((wait - game.tick) / 60))
  end
  local active = 0
  for _ in pairs(storage.order_jobs) do
    active = active + 1
  end
  if active >= storage.max_deployments then return L("deploy-limit", storage.max_deployments) end
  local names = route.filter.recruits
  if #names == 0 or #names > 64 then return L("orders-types") end
end

function Orders.options(p, source)
  local route = source and usable(p, source)
  if route then return route.rule.orders, blocked(p, source, route) end
end

function Orders.validate(p, req)
  if
    not req
    or req.revision ~= storage.revision
    or req.force ~= p.force.index
    or req.surface ~= p.surface
    or req.controller ~= p.controller_type
  then
    return L("orders-expired")
  end
  local route = usable(p, req.source)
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

local function launch(p, req, op)
  for _, id in ipairs(op.unit_ids) do
    local result = Bridge.call("get_unit", id)
    if
      not result.ok
      or result.unit.force ~= req.source
      or result.unit.surface ~= p.surface.name
      or not visible(p, result.unit.position)
    then
      return L("orders-visibility")
    end
  end
  local survival = Bridge.call("configure_swarm", owner, op.id, { min_survivors = 1 })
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
    if not req.waypoint then return L("orders-expired") end
    reason = Orders.location_error(p, req.origin, req.waypoint, req.grant)
      or Orders.location_error(p, req.waypoint, req.target, req.grant)
    if reason then return reason end
  end
  reason = Orders.location_error(p, req.origin, req.target, req.grant)
  if reason then return reason end
  local g = req.grant
  local result = Bridge.call("reserve_swarm", {
    owner = owner,
    force = req.source,
    surface = p.surface.name,
    position = req.origin,
    radius = Plan.radius(req.action),
    min_units = g.minimum or 1,
    leave = g.leave or 0,
    names = route.filter.recruits,
    max_units = g.limit,
    ttl = (Plan.timeout(req) + 1) * 60,
    allow_wander = g.wander,
    single_wander = g.wander,
  })
  if not result.ok then
    if result.error == "insufficient_units" then return L("orders-none") end
    if result.error == "policy_owner" then return L("orders-other-mod") end
    return L("orders-failure", result.error)
  end
  local op = result.operation
  reason = launch(p, req, op)
  if reason then
    Bridge.call("cancel_operation", owner, op.id)
    return reason
  end
  local index = game.forces[req.source].index
  storage.order_ready[index] = game.tick + g.cooldown * 60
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
    initial = op.count,
    count = op.count,
    player = p.index,
    force = p.force.index,
    source = req.source,
    surface = p.surface,
    grant = g,
    action = req.action,
  }
  return L("orders-queued", req.source, op.count, g.cooldown)
end

function Orders.current(p, source)
  local team = source and game.forces[source]
  local job = team and storage.order_jobs[team.index]
  if not job or job.force ~= p.force.index or job.surface ~= p.surface then return end
  local route = usable(p, source)
  if route and route.rule.orders == job.grant and job.grant[job.action] then return job end
end

function Orders.can_recall(p, job)
  return storage.order_recall
    and (job.player == p.index or p.admin)
    and (job.phase == "travelling" or job.phase == "holding" or job.phase == "attacking")
end

function Orders.recall(p, source, id)
  local job = Orders.current(p, source)
  if not job or job.id ~= id or not Orders.can_recall(p, job) then return L("orders-expired") end
  local result = Bridge.call("return_swarm", owner, id)
  if not result.ok then return L("orders-failure", result.error) end
  job.phase = "returning"
  job.until_tick = nil
  return L("recall-requested", source)
end

function Orders.stop(p, source, id)
  local job = Orders.current(p, source)
  if not job or job.id ~= id or not job.grant.cancel or (p.index ~= job.player and not p.admin) then
    return L("orders-expired")
  end
  local result = Bridge.call("cancel_operation", owner, id)
  if not result.ok then return L("orders-failure", result.error) end
  job.cancelled = true
  Orders.check()
  return L("order-cancelled", source)
end

local function follow(job, p)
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
    (job.redirect or 0) > game.tick or (pos.x - job.target.x) ^ 2 + (pos.y - job.target.y) ^ 2 < 64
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
  if op.finished then
    if job.cancelled then return L("order-cancelled", job.source) end
    if plan and plan.recall_reason == "losses" then return L("loss-return", job.source) end
    if plan and plan.recall_reason == "manual" then return L("manual-return", job.source) end
    if op.state == "completed" and plan and plan.recall_reason == "timer" then
      return L("orders-finished", job.source)
    end
    if op.state == "completed" and plan and plan.completed > 0 then
      return L("orders-finished", job.source)
    end
    return L("orders-ended", job.source)
  end
  local route = p and p.force.index == job.force and route_for(p, job.source, job.surface)
  if not route or route.rule.orders ~= job.grant or not job.grant[job.action] then
    local cancelled = Bridge.call("cancel_operation", owner, job.id)
    if cancelled.ok or cancelled.error == "operation_ended" then
      return L("orders-revoked", job.source)
    end
    if cancelled.error ~= "operation_busy" then Bridge.pause("cancel_operation") end
    return
  end
  job.groups = nil
  if storage.membership then
    local part = job.force .. "/" .. job.surface.index .. "/" .. index .. "/bug/"
    job.groups = {}
    for _, id in ipairs(op.unit_ids) do
      local key = storage.membership[part .. id]
      if key then job.groups[key] = true end
    end
  end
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

function Orders.check(slot)
  for index, job in pairs(storage.order_jobs) do
    if not storage.order_api then return end
    if not slot or job.id % 12 == slot then check(index, job) end
  end
end

function Orders.history(p)
  local list = storage.order_history[p.index]
  if list and list.force == p.force.index then return Text.join(list, "\n") end
  local last = storage.order_previous[p.index]
  if last and last.force == p.force.index then return last.message end
end

return Orders
