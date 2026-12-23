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

local function valid(op)
  if
    type(op) ~= "table"
    or op.owner ~= script.mod_name
    or not number(op.id)
    or type(op.unit_ids) ~= "table"
    or op.count ~= #op.unit_ids
    or op.count > 100
    or type(op.state) ~= "string"
    or (op.finished ~= nil and type(op.finished) ~= "number")
  then
    return false
  end
  for i = 1, op.count do
    if not number(op.unit_ids[i]) then return false end
  end
  local plan = op.orders
  return not plan
    or (
      type(plan) == "table"
      and type(plan.phase) == "string"
      and type(plan.completed) == "number"
      and type(plan.deadline) == "number"
      and (plan.until_tick == nil or type(plan.until_tick) == "number")
      and (plan.recall_tick == nil or type(plan.recall_tick) == "number")
      and (plan.step == nil or type(plan.step) == "number")
      and (plan.cycle == nil or type(plan.cycle) == "number")
    )
end

local function objective(o)
  return type(o) == "table"
    and Bridge.point(o.destination)
    and (o.kind == "priority" or o.kind == "area" or o.kind == "escort")
    and (o.staging == nil or Bridge.point(o.staging))
    and type(o.events) == "table"
    and #o.events <= 6
    and type(o.recruitment) == "table"
end

local function preview(result, spec)
  if type(result.unit_ids) ~= "table" or #result.unit_ids > spec.max_units then return false end
  local seen = {}
  for _, id in ipairs(result.unit_ids) do
    if not number(id) or seen[id] then return false end
    seen[id] = true
  end
  return true
end

function Bridge.call(method, ...)
  local ok, result = pcall(remote.call, interface, method, ...)
  if not ok or type(result) ~= "table" then return Bridge.pause(method) end
  if result.ok == false and type(result.error) == "string" then return result end
  if result.ok ~= true then return Bridge.pause(method) end
  if method == "get_capabilities" then
    if result.api_version ~= contract then return Bridge.pause("api_version") end
    if result.features ~= nil and type(result.features) ~= "table" then
      return Bridge.pause(method)
    end
  elseif method == "get_unit" then
    local unit = result.unit
    if type(unit) ~= "table" or unit.id ~= (...) or not Bridge.point(unit.position) then
      return Bridge.pause(method)
    end
  elseif method == "preview_swarm" or method == "preview_objective" then
    local spec, options = ...
    if not preview(result, spec) then return Bridge.pause(method) end
    if
      options
      and (
        not objective(result.objective)
        or result.objective.kind ~= options.kind
        or result.count ~= #result.unit_ids
      )
    then
      return Bridge.pause(method)
    end
  elseif not valid(result.operation) then
    return Bridge.pause(method)
  elseif method == "reserve_swarm" or method == "start_objective" then
    local op, spec, options = result.operation, ...
    if options and (not objective(op.objective) or op.objective.kind ~= options.kind) then
      return Bridge.pause(method)
    end
    if
      op.force ~= spec.force
      or op.surface ~= spec.surface
      or op.count < 1
      or op.count > spec.max_units
      or op.finished
    then
      return Bridge.pause(method)
    end
  elseif
    result.operation.id ~= select(2, ...)
    or result.operation.objective and not objective(result.operation.objective)
  then
    return Bridge.pause(method)
  end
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
  storage.tactical_combat = result.tactical_combat == true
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
