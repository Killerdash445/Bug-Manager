local Text = require("ui-text")
local L = Text.get
local Plan = {}

Plan.actions = { "priority", "area", "escort" }
Plan.flags = { "priority", "area", "escort", "admins", "remote", "wander", "cancel" }
Plan.legacy = { move = true, attack = true, defend = true, patrol = true, gather = true }
Plan.profiles = { "basic", "coordinated", "tactical", "strategic", "custom" }
Plan.limits = {
  { "minimum", 1, 1, 100 },
  { "limit", 10, 1, 100 },
  { "leave", 0, 0, 155 },
  { "duration", 180, 1, 3600 },
  { "range", 256, 16, 1024 },
  { "cooldown", 120, 1, 3600 },
}
Plan.advanced = {
  { "personal_delay", 0, 0, 3600 },
  { "retreat", 0, 0, 100 },
  { "retries", 2, 0, 3 },
  { "recruit_radius", 24, 4, 128 },
  { "max_span", 64, 2, 256 },
  { "pursuit", 0, 0, 32 },
  { "clear_seconds", 2, 1, 60 },
  { "replacements", 0, 0, 100 },
  { "refill_delay", 3, 1, 60 },
  { "escort_distance", 8, 4, 24 },
  { "grace", 0, 0, 60 },
  { "squad_size", 25, 10, 50 },
}
Plan.budget = {
  { "interval", 60, 30, 180 },
  { "scans", 32, 8, 48 },
  { "attempts", 2, 0, 3 },
  { "arrival", 70, 30, 100 },
}
Plan.categories = {
  { "threat", 20, 0, 100 },
  { "turret", 95, 0, 100 },
  { "unit", 75, 0, 100 },
  { "spawner", 80, 0, 100 },
  { "structure", 30, 0, 100 },
}

function Plan.names(grant)
  local names = {}
  for _, action in ipairs(Plan.actions) do
    if grant[action] then names[#names + 1] = L("orders-" .. action) end
  end
  if #names == 0 then return L("legacy-grant") end
  return Text.join(names, " / ")
end

function Plan.granted(g, action)
  return g and g[action] == true and (Plan.legacy[action] or Plan.combat(action))
end

function Plan.available(g, action)
  local api = storage.objective_api
  return api and api[action] == true and Plan.combat(action) and g[action] == true
end

function Plan.settings(g, action)
  local spec = g.overrides and g.overrides[action]
  return spec and spec.limit or g.limit, spec and spec.cooldown or g.cooldown
end

function Plan.radius(grant)
  return grant.recruit_radius or 16
end

function Plan.attack_radius(g, action)
  if action == "escort" then return g.escort_distance or 8 end
  return g.guard_radius or 8
end

function Plan.guard_hint(g, action)
  if action == "escort" then return L("escort-summary", g.escort_distance or 8) end
  return L("defend-coverage", Plan.attack_radius(g, action))
end

function Plan.combat(action)
  return action == "priority" or action == "area" or action == "escort"
end

function Plan.profile(source)
  local force = game.forces[source]
  local profile = force and storage.combat_profiles[force.index]
  if profile and profile.force == force then return profile end
end

function Plan.navigation(source, action)
  if storage.native_only or not storage.order_api then return end
  local force = game.forces[source]
  local profile = force and storage.navigation_profiles[force.index]
  if profile and profile.force == force and storage.navigation_modes[profile.mode] then
    return profile.mode
  end
end

local withdrawal = { early = 1, steady = 3, never = 0 }

local function priority_weights(grant, combat, escort)
  local weights = {}
  local priority = combat and (escort and combat.guard or combat.assault)
  for _, item in ipairs(Plan.categories) do
    local key = item[1]
    local weight = grant[key] or item[2]
    if
      weight > 0
      and (
        priority == "intercept" and key == "unit"
        or priority == "nests" and key == "spawner"
        or priority == "defences" and key == "turret"
      )
    then
      weight = 100
    end
    weights[key] = weight
  end
  return weights
end

function Plan.build(p, req)
  local g, combat = req.grant, req.combat_profile
  local escort = req.action == "escort"
  local mode = Plan.navigation(req.source, req.action) or "native"
  local memory = mode == "memory" or g.memory == true
  local formation = (mode == "column" or mode == "front") and mode or nil
  if formation then mode = "native" end
  if mode == "memory" then mode = "regional" end
  local budget
  if g.intelligence == "custom" then
    budget = {}
    for _, item in ipairs(Plan.budget) do
      budget[item[1]] = g[item[1]] or item[2]
    end
  end
  local replacements = combat and combat.refill == "off" and 0 or g.replacements or 0
  local auto = g.automatic and not (combat and combat.refill == "manual")
  return {
    kind = req.action,
    observer = p.force.name,
    visibility = g.charted and "charted" or "live",
    player_index = escort and p.index or nil,
    target = req.entity,
    area = req.area,
    quantity = req.quantity,
    profile = g.intelligence or "coordinated",
    budget = budget,
    memory = memory,
    navigation = mode,
    formation = formation,
    squad_size = g.squad_size,
    priorities = priority_weights(g, combat, escort),
    personality = combat and combat.personality or nil,
    breach = req.action == "area" and combat and combat.breach == true or false,
    risk = combat and withdrawal[combat.risk],
    retreat = g.retreat,
    retries = g.retries,
    max_range = g.range,
    max_span = g.max_span or 64,
    pursuit = g.pursuit,
    clear_ticks = (g.clear_seconds or 2) * 60,
    timeout = g.duration * 60,
    replacements = math.min(replacements, req.quantity or req.limit),
    manual = replacements > 0 and not (auto and req.replace ~= false) or false,
    refill_interval = (g.refill_delay or 3) * 60,
    follow = escort and (req.follow or math.max(4, g.escort_distance or 8)) or nil,
    passive = escort and req.passive == true or false,
    grace_ticks = (g.grace or 0) * 60,
    return_home = g.return_home == true,
  }
end

return Plan
