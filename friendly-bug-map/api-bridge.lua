local Bridge = {}
local interface = "bug-api"
local contract = 1
local required = {
  "get_capabilities",
  "preview_swarm",
  "reserve_swarm",
  "get_unit",
  "configure_swarm",
  "issue_orders",
  "get_operation",
  "cancel_operation",
}

function Bridge.pause(method)
  storage.order_api = false
  storage.objective_api = false
  storage.visible_previews = false
  storage.hold_escort = false
  storage.order_recall_all = false
  storage.order_recall, storage.order_escort, storage.reinforcements = false, false, false
  storage.release_stragglers = false
  storage.adaptive_travel = false
  storage.tactical_combat = false
  storage.navigation_modes = {}
  storage.api_diagnostics = false
  storage.integration_diagnostics = false
  storage.api_snapshot = nil
  storage.order_error = method
  return { ok = false, error = "api_unavailable" }
end

local function number(value)
  return type(value) == "number" and value > 0 and value % 1 == 0
end

function Bridge.point(point)
  return type(point) == "table"
    and type(point.x) == "number"
    and type(point.y) == "number"
    and math.abs(point.x) <= 2000000
    and math.abs(point.y) <= 2000000
end

function Bridge.squads(report, count)
  if type(report) ~= "table" or report.reunited ~= false then return end
  local groups = report.groups
  if type(groups) ~= "table" or #groups < 2 or #groups > 4 then return end
  local sizes, sent, total = {}, 0, 0
  for i = 1, #groups do
    local group = groups[i]
    if type(group) ~= "table" or not number(group.count) then return end
    if group.started then
      if not number(group.started) then return end
      sent = sent + 1
    end
    sizes[i] = group.count
    total = total + group.count
  end
  if total == count then return #sizes, sent, table.concat(sizes, " + ") end
end

local function integer(n, maximum)
  return type(n) == "number" and n >= 0 and n <= (maximum or 9007199254740991) and n % 1 == 0
end

local function counts(record, fields, maximum)
  if type(record) ~= "table" then return false end
  for _, field in ipairs(fields) do
    local v = record[field]
    if v ~= nil and not integer(v, maximum) then return false end
  end
  return true
end

local function roster(r)
  if
    not counts(r, {
      "assigned",
      "protected",
      "inactive",
      "unknown",
      "grouped",
      "distracted",
      "commanded",
      "wandering",
      "incompatible",
      "defenders",
      "available",
      "eligible",
      "nearby",
    }, 256)
  then
    return false
  end
  return r.nearby
    and r.eligible
    and r.defenders
    and r.available
    and r.available + r.defenders == r.eligible
    and r.eligible <= r.nearby
end

local function identifiers(ids, maximum)
  if type(ids) ~= "table" or #ids > maximum or table_size(ids) ~= #ids then return false end
  local seen = {}
  for i = 1, #ids do
    local id = ids[i]
    if not number(id) or seen[id] then return false end
    seen[id] = true
  end
  return true
end

local function objective(o)
  if
    type(o) ~= "table"
    or not Bridge.point(o.destination)
    or (o.kind ~= "priority" and o.kind ~= "area" and o.kind ~= "escort")
    or o.staging ~= nil and not Bridge.point(o.staging)
    or o.target ~= nil and type(o.target) ~= "string"
    or not integer(o.distance)
    or not number(o.recommended)
    or o.recommended > 100
    or not roster(o.recruitment)
    or type(o.events) ~= "table"
    or #o.events > 6
    or table_size(o.events) ~= #o.events
  then
    return false
  end
  if
    o.kind == "area"
    and (not number(o.sectors) or not number(o.sector) or o.sector > o.sectors or o.sectors > 121)
  then
    return false
  end
  for i = 1, #o.events do
    local e = o.events[i]
    if
      type(e) ~= "table"
      or not integer(e.tick)
      or type(e.phase) ~= "string"
      or e.reason ~= nil and type(e.reason) ~= "string"
    then
      return false
    end
  end
  return true
end

local function valid(op)
  if
    type(op) ~= "table"
    or op.owner ~= script.mod_name
    or not number(op.id)
    or type(op.force) ~= "string"
    or type(op.surface) ~= "string"
    or not identifiers(op.unit_ids, 100)
    or op.count ~= #op.unit_ids
    or type(op.state) ~= "string"
    or op.finished ~= nil and not integer(op.finished)
    or op.reason ~= nil and type(op.reason) ~= "string"
    or op.resilience ~= nil and not counts(op.resilience, {
      "losses",
      "added",
      "detached",
      "next_search",
      "remaining",
    })
    or op.movement ~= nil
      and not counts(op.movement, {
        "leg_started",
        "sampled_tick",
        "last_motion_tick",
        "retries",
        "arrived",
      })
  then
    return false
  end
  local plan = op.orders
  if op.objective ~= nil and (not plan or not objective(op.objective)) then return false end
  return plan == nil
    or (
      counts(plan, { "until_tick", "recall_tick", "step", "cycle" })
      and type(plan.phase) == "string"
      and integer(plan.completed)
      and integer(plan.deadline)
      and (plan.recall_reason == nil or type(plan.recall_reason) == "string")
    )
end

local function rollback(op, spec, options)
  if
    type(op) ~= "table"
    or not number(op.id)
    or op.owner ~= script.mod_name
    or op.force ~= spec.force
    or op.surface ~= spec.surface
    or op.created ~= game.tick
  then
    return
  end
  local team = game.forces[spec.force]
  if not team or storage.order_jobs[team.index] or storage.guard_jobs[team.index] then return end
  local ok, check = pcall(remote.call, interface, "get_operation", script.mod_name, op.id)
  local current = ok and type(check) == "table" and check.ok == true and check.operation
  if
    valid(current)
    and current.id == op.id
    and current.created == game.tick
    and not current.finished
    and current.force == spec.force
    and current.surface == spec.surface
    and (
      not options and current.state == "reserved"
      or options and current.objective and current.objective.kind == options.kind
    )
  then
    pcall(remote.call, interface, "cancel_operation", script.mod_name, op.id)
  end
end

local function matches(method, result, spec, options)
  if result.ok == false then
    return type(result.error) == "string" and (result.breakdown == nil or roster(result.breakdown))
  end
  if result.ok ~= true then return false end
  if method == "get_capabilities" then
    return result.features == nil or type(result.features) == "table"
  elseif method == "get_unit" then
    local unit = result.unit
    return type(unit) == "table"
      and unit.id == spec
      and Bridge.point(unit.position)
      and type(unit.reserved) == "boolean"
  elseif method == "preview_swarm" then
    return identifiers(result.unit_ids, spec.max_units)
      and (result.breakdown == nil or roster(result.breakdown))
  elseif method == "preview_objective" then
    return identifiers(result.unit_ids, spec.max_units)
      and result.count == #result.unit_ids
      and result.count >= spec.min_units
      and objective(result.objective)
      and result.objective.kind == options.kind
  end
  local op = result.operation
  if method ~= "reserve_swarm" and method ~= "start_objective" then
    return valid(op) and op.id == options
  end
  if
    valid(op)
    and op.force == spec.force
    and op.surface == spec.surface
    and op.count >= spec.min_units
    and op.count <= spec.max_units
    and not op.finished
    and (not options or op.objective and op.objective.kind == options.kind)
  then
    return true
  end
  rollback(op, spec, options)
  return false
end

function Bridge.call(method, ...)
  local ok, result = pcall(remote.call, interface, method, ...)
  if not ok or type(result) ~= "table" then return Bridge.pause(method) end
  if method == "get_capabilities" and result.ok and result.api_version ~= contract then
    return Bridge.pause("api_version")
  end
  if not matches(method, result, ...) then return Bridge.pause(method) end
  return result
end

function Bridge.connect()
  storage.order_error = nil
  local api = remote.interfaces[interface]
  if not api or not api.get_capabilities then return Bridge.pause("get_capabilities") end
  local result = Bridge.call("get_capabilities", contract)
  if not result.ok then
    if storage.order_error then return result end
    if result.error == "unsupported_api_version" then return Bridge.pause("api_version") end
    return Bridge.pause("get_capabilities")
  end
  local function supports(method)
    return api[method] == true and (not result.features or result.features[method] == true)
  end
  for _, method in ipairs(required) do
    if not supports(method) then return Bridge.pause(method) end
  end
  storage.order_error = nil
  storage.release_stragglers = result.release_stragglers == true
  storage.adaptive_travel = result.adaptive_travel == true
  storage.tactical_combat = result.objective_combat == true
  local modes = result.navigation_modes
  local squads = result.squad_departure == true
  storage.navigation_modes = { column = squads, front = squads }
  storage.api_diagnostics = supports("get_status")
  storage.integration_diagnostics = supports("get_diagnostics")
  storage.api_snapshot = nil
  if type(modes) == "table" then
    for _, mode in ipairs({ "adaptive", "wide", "regional" }) do
      storage.navigation_modes[mode] = modes[mode] == true
    end
  end
  storage.reinforcements = supports("request_reinforcements")
  storage.navigation_modes.memory = storage.navigation_modes.regional == true
    and result.regional_memory == true
  storage.order_api = true
  storage.visible_previews = result.visible_previews == true
  storage.objective_api = supports("preview_objective")
      and supports("start_objective")
      and type(result.objectives) == "table"
      and result.objectives
    or false
  storage.hold_escort = supports("hold_escort")
  storage.order_recall = supports("return_swarm")
  storage.order_recall_all = storage.order_recall and supports("list_operations")
  storage.order_escort = storage.order_recall and supports("redirect_guard")
end

function Bridge.diagnostics()
  if not storage.api_diagnostics then return end
  local snapshot = storage.api_snapshot
  if snapshot and game.tick < snapshot.expires then return snapshot.data end
  local ok, report = pcall(remote.call, interface, "get_status")
  local data
  if ok and type(report) == "table" and report.ok == true then
    local function count(field, source)
      local n = (source or report)[field]
      return type(n) == "number" and n >= 0 and n % 1 == 0 and n or "—"
    end
    data = {
      units = count("reserved_units"),
      routes = count("cached_corridors"),
      regions = count("memory_regions"),
      pending = count("pending_notifications"),
      missed = count("missed_notifications"),
    }
    if storage.integration_diagnostics then
      local success, own = pcall(remote.call, interface, "get_diagnostics", script.mod_name)
      if success and type(own) == "table" and own.ok == true then
        data.waiting = count("waiting", own)
        data.detached = count("detached", own)
        data.repairs = count("repairs", own)
      end
    end
  end
  storage.api_snapshot = { expires = game.tick + 120, data = data }
  return data
end

return Bridge
