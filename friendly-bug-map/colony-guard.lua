local Bridge = require("api-bridge")
local Activity = require("activity")
local Guard = {}
local owner = script.mod_name

function Guard.busy(index)
  return storage.guard_jobs[index] or storage.order_jobs[index]
end

function Guard.full()
  return table_size(storage.guard_jobs) + table_size(storage.order_jobs) >= storage.max_deployments
end

local function hostile(force, other)
  return other
    and other.valid
    and force ~= other
    and not force.get_friend(other)
    and not force.get_cease_fire(other)
end

local function respond(event)
  local e = event.entity
  if not storage.enabled or not storage.order_api or not e.valid or storage.recall_queue then
    return
  end
  local team, s = e.force, e.surface
  local i = team.index
  local profile = storage.team_profiles[i .. "/" .. s.index]
  local g = profile and profile.defence
  if
    not g
    or not hostile(team, event.force)
    or event.final_damage_amount <= 0
    or Guard.busy(i)
    or Guard.full()
    or (storage.order_ready[i] or 0) > game.tick
    or (profile.attempt or 0) > game.tick
    or storage.guard_tick == game.tick
  then
    return
  end
  storage.guard_tick = game.tick
  profile.attempt = game.tick + 300
  local origin = e.position
  local result = Bridge.call("reserve_swarm", {
    owner = owner,
    force = team.name,
    surface = s.name,
    position = origin,
    radius = g.radius,
    names = g.names,
    min_units = 1,
    max_units = g.limit,
    leave = g.leave,
    allow_wander = g.allow_wander,
    single_wander = g.allow_wander,
    ttl = (g.duration + 241) * 60,
  })
  if not result.ok then
    profile.reason = result.error
    return
  end
  local id = result.operation.id
  local outcome = Bridge.call("configure_swarm", owner, id, { min_survivors = 1 })
  if outcome.ok then
    outcome = Bridge.call("issue_orders", owner, id, {
      steps = {
        {
          action = "attack_area",
          destination = origin,
          radius = 12,
          attack_radius = g.aggression,
          duration = g.duration * 60,
          arrival_percent = 75,
          travel_timeout = 7200,
          fallback_radius = 8,
        },
      },
      home_radius = 16,
      return_home = true,
      on_failure = "return",
      recall_below = math.max(1, math.ceil(result.operation.count * g.retreat / 100)),
    })
  end
  if not outcome.ok then
    Bridge.call("cancel_operation", owner, id)
    profile.reason = outcome.error
    return
  end
  storage.order_ready[i] = game.tick + g.cooldown * 60
  storage.guard_jobs[i] = { id = id, profile = profile }
  profile.defences = (profile.defences or 0) + 1
  profile.reason = nil
  Activity.log(nil, "defence", team.name)
end

function Guard.bind()
  local event = defines.events.on_entity_damaged
  for _, profile in pairs(storage.team_profiles or {}) do
    if profile.defence then
      script.on_event(event, respond, { { filter = "type", type = "unit-spawner" } })
      return
    end
  end
  script.on_event(event, nil)
end

function Guard.stop(profile)
  local i = profile.force.index
  local job = storage.guard_jobs[i]
  if not job or job.profile ~= profile then return true end
  local result = Bridge.call("cancel_operation", owner, job.id)
  if result.ok or result.error == "operation_ended" or result.error == "operation_not_found" then
    storage.guard_jobs[i] = nil
    return true
  end
end

function Guard.can_recall_all(p)
  return p.admin and storage.order_api and storage.order_recall_all == true
end

function Guard.recall_all(p)
  if not Guard.can_recall_all(p) or storage.recall_queue then return 0 end
  local ok, result = pcall(remote.call, "bug-api", "list_operations", owner)
  if
    not ok
    or type(result) ~= "table"
    or result.ok ~= true
    or type(result.operations) ~= "table"
  then
    return 0
  end
  local queue = {}
  for _, op in ipairs(result.operations) do
    if
      type(op) == "table"
      and op.owner == owner
      and type(op.id) == "number"
      and op.id > 0
      and op.id % 1 == 0
      and (op.movement or op.state == "scheduled")
    then
      queue[#queue + 1] = op.id
    end
  end
  if #queue > 0 then
    storage.recall_queue = queue
    Activity.log(p, "all", #queue)
  end
  return #queue
end

function Guard.tick(tick)
  if not storage.order_api then return end
  local queue = storage.recall_queue
  if queue then
    local id = queue[#queue]
    local result = storage.order_recall and Bridge.call("return_swarm", owner, id)
      or { ok = false, error = "api_unavailable" }
    if result.error == "not_moving" then result = Bridge.call("cancel_operation", owner, id) end
    if result.error ~= "movement_limit" and result.error ~= "operation_busy" then
      if
        not result.ok
        and result.error ~= "already_returning"
        and result.error ~= "operation_ended"
      then
        Activity.log(nil, "failed", id)
      end
      table.remove(queue)
    end
    if #queue == 0 then storage.recall_queue = nil end
  end
  for i, job in pairs(storage.guard_jobs) do
    if job.id % 12 == tick / 5 then
      local p = job.profile
      local stop = not storage.enabled or not p.force.valid or not p.surface.valid or not p.defence
      local r = Bridge.call(stop and "cancel_operation" or "get_operation", owner, job.id)
      if
        r.ok and (stop or r.operation.finished)
        or r.error == "operation_not_found"
        or r.error == "operation_ended"
      then
        storage.guard_jobs[i] = nil
      end
    end
  end
end
return Guard
