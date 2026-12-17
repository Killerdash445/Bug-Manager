local Bridge = {}
local interface = "bug-api"
local required = {
  "get_capabilities",
  "reserve_swarm",
  "get_unit",
  "configure_swarm",
  "issue_orders",
  "get_operation",
  "cancel_operation",
}

function Bridge.pause(method)
  storage.order_api = false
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

function Bridge.call(method, ...)
  local ok, result = pcall(remote.call, interface, method, ...)
  if not ok or type(result) ~= "table" then return Bridge.pause(method) end
  if result.ok == false and type(result.error) == "string" then return result end
  if result.ok ~= true then return Bridge.pause(method) end
  if method == "get_capabilities" then
    if result.api_version ~= 1 then return Bridge.pause("api_version") end
  elseif method == "get_unit" then
    local unit = result.unit
    if type(unit) ~= "table" or unit.id ~= (...) or not Bridge.point(unit.position) then
      return Bridge.pause(method)
    end
  elseif not valid(result.operation) then
    return Bridge.pause(method)
  elseif method == "reserve_swarm" then
    local op, spec = result.operation, ...
    if
      op.force ~= spec.force
      or op.surface ~= spec.surface
      or op.count < 1
      or op.count > spec.max_units
      or op.finished
    then
      return Bridge.pause(method)
    end
  elseif result.operation.id ~= select(2, ...) then
    return Bridge.pause(method)
  end
  return result
end

function Bridge.connect()
  storage.order_error = nil
  storage.order_api = false
  storage.order_recall, storage.order_escort, storage.reinforcements = false, false, false
  local api = remote.interfaces[interface]
  for _, method in ipairs(required) do
    if not api or not api[method] then return Bridge.pause(method) end
  end
  local result = Bridge.call("get_capabilities")
  if not result.ok then return Bridge.pause(storage.order_error or "get_capabilities") end
  storage.release_stragglers = result.release_stragglers == true
  storage.reinforcements = api.request_reinforcements == true
  storage.order_api = true
  storage.order_recall = api.return_swarm == true
  storage.order_escort = storage.order_recall and api.redirect_guard == true
end

return Bridge
