local Rules = require("rules")
local L = require("ui-text").get
local Orders = {}

local Bridge = require("api-bridge")
local owner = script.mod_name

function Orders.init()
  storage.order_requests = {}
  storage.order_ready = storage.order_ready or {}
  storage.order_jobs = storage.order_jobs or {}
  storage.order_previous = storage.order_previous or {}
  Bridge.connect()
end

function Orders.merged(event)
  local ready = storage.order_ready
  local target = event.destination.index
  ready[target] = math.max(ready[target] or 0, ready[event.source_index] or 0)
  ready[event.source_index] = nil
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
        if grant.admins and not p.admin then return end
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

local function blocked(source, route)
  local index = game.forces[source].index
  if storage.order_jobs[index] then return L("orders-busy", source) end
  local ticks = (storage.order_ready[index] or 0) - game.tick
  if ticks > 0 then return L("orders-wait", source, math.ceil(ticks / 60)) end
  local names = route.filter.recruits
  if #names == 0 or #names > 64 then return L("orders-types") end
end

function Orders.options(p, source)
  local route = source and usable(p, source)
  if route then return route.rule.orders, blocked(source, route) end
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
  if not route or route.rule.orders ~= req.grant or not req.grant[req.action] then
    return L("orders-expired")
  end
  return blocked(req.source, route), route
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

local function plan(req)
  local attack = req.action == "attack"
  return {
    steps = {
      {
        action = attack and "attack_area" or "hold",
        destination = req.target,
        radius = 10,
        attack_radius = attack and 12 or nil,
        fallback_radius = 6,
        arrival_percent = 75,
        duration = req.grant.duration * 60,
        travel_timeout = 7200,
      },
    },
    return_home = true,
    home_radius = 16,
    on_failure = "return",
    timeout = (240 + req.grant.duration) * 60,
  }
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
  local outcome = Bridge.call("issue_orders", owner, op.id, plan(req))
  if not outcome.ok then return L("orders-failure", outcome.error) end
end

function Orders.send(p, req)
  local reason, route = Orders.validate(p, req)
  if reason then return reason end
  reason = Orders.location_error(p, req.origin, req.target, req.grant)
  if reason then return reason end
  local g = req.grant
  local result = Bridge.call("reserve_swarm", {
    owner = owner,
    force = req.source,
    surface = p.surface.name,
    position = req.origin,
    radius = 16,
    names = route.filter.recruits,
    max_units = g.limit,
    ttl = (241 + g.duration) * 60,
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
  storage.order_jobs[index] = {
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
    job.until_tick = plan.until_tick
    if Bridge.point(plan.destination) then job.target = plan.destination end
  end
end

function Orders.check()
  for index, job in pairs(storage.order_jobs) do
    if not storage.order_api then return end
    local p = game.get_player(job.player)
    local message = poll(index, job, p)
    if message then
      storage.order_jobs[index] = nil
      if p and p.force.index == job.force then
        storage.order_previous[p.index] = { force = job.force, message = message, tick = game.tick }
        if p.connected then p.print(message) end
      end
    end
  end
end

return Orders
