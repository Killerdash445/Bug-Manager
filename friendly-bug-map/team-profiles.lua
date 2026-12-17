local L = require("ui-text").get
local Profiles = {}
local Guard = require("colony-guard")

local function call(method, force, surface, options)
  if not storage.order_api then return nil, L("profile-api") end
  local ok, result =
    pcall(remote.call, "bug-api", method, script.mod_name, force.name, surface.name, options)
  if not ok or type(result) ~= "table" then return nil, L("profile-api") end
  if result.ok == false and type(result.error) == "string" then
    return nil, L("profile-error", result.error)
  end
  if
    result.ok ~= true
    or result.force ~= force.name
    or result.surface ~= surface.name
    or type(result.current) ~= "number"
    or (result.evolution and type(result.evolution) ~= "table")
    or (result.expansion and type(result.expansion) ~= "table")
  then
    return nil, L("profile-api")
  end
  return result
end

function Profiles.prune()
  storage.profile_revision = (storage.profile_revision or 0) + 1
  for key, record in pairs(storage.team_profiles) do
    if not record.force.valid or not record.surface.valid then storage.team_profiles[key] = nil end
  end
  Guard.bind()
end

function Profiles.init()
  storage.guard_jobs = storage.guard_jobs or {}
  storage.team_profiles = storage.team_profiles or {}
  Profiles.prune()
end

function Profiles.key(force, surface)
  return force.index .. "/" .. surface.index
end

function Profiles.read(force, surface)
  return call("get_profile", force, surface)
end

function Profiles.change(force, surface, kind, options)
  local current, err = Profiles.read(force, surface)
  if not current then return nil, err end
  if kind == "expansion" and current.expansion and current.expansion.pending then
    if options then return nil, L("profile-busy") end
    local id = current.expansion.pending
    if type(id) ~= "number" then return nil, L("profile-api") end
    local ok, result = pcall(remote.call, "bug-api", "cancel_operation", script.mod_name, id)
    if not ok or type(result) ~= "table" or result.ok ~= true then return nil, L("profile-busy") end
  end
  local result = current
  local key = Profiles.key(force, surface)
  local record = storage.team_profiles[key] or { force = force, surface = surface }
  if kind == "defence" then
    if options and not storage.team_profiles[key] and table_size(storage.team_profiles) >= 30 then
      return nil, L("profile-error", "profile_limit")
    end
    if not Guard.stop(record) then return nil, L("profile-busy") end
    record.reason = nil
  else
    local problem
    result, problem = call("set_" .. kind, force, surface, options)
    if not result then return nil, problem end
  end
  record[kind] = options or nil
  if record.evolution or record.expansion or record.defence then
    storage.team_profiles[key] = record
  else
    storage.team_profiles[key] = nil
  end
  Guard.bind()
  storage.profile_revision = storage.profile_revision + 1
  return result
end

function Profiles.clear()
  Profiles.prune()
  local failed = false
  for _, item in pairs(storage.team_profiles) do
    for _, kind in ipairs({ "expansion", "evolution", "defence" }) do
      if item[kind] and not Profiles.change(item.force, item.surface, kind, false) then
        failed = true
      end
    end
  end
  return not failed
end

return Profiles
