local Text = require("ui-text")
local L = Text.get
local Plan = {}
local base_travel, max_travel = 120, 300

Plan.actions = { "move", "attack", "defend", "patrol", "gather", "escort" }
local actions = {}
Plan.flags = {}
for _, name in ipairs(Plan.actions) do
  actions[name] = true
  Plan.flags[#Plan.flags + 1] = name
end
for _, name in ipairs({ "admins", "remote", "wander", "cancel" }) do
  Plan.flags[#Plan.flags + 1] = name
end
Plan.limits = {
  { "minimum", 1, 1, 100 },
  { "limit", 10, 1, 100 },
  { "leave", 0, 0, 155 },
  { "duration", 30, 1, 300 },
  { "range", 256, 16, 1024 },
  { "cooldown", 120, 1, 3600 },
  { "personal_delay", 0, 0, 3600 },
  { "retreat", 0, 0, 100 },
  { "laps", 2, 1, 5 },
  { "retries", 1, 0, 3 },
}

function Plan.names(grant)
  local names = {}
  for _, action in ipairs(Plan.actions) do
    if grant[action] then names[#names + 1] = L("orders-" .. action) end
  end
  return Text.join(names, " / ")
end

function Plan.granted(g, action)
  return actions[action] == true and g[action] == true
end

function Plan.available(g, action)
  return Plan.granted(g, action) and (action ~= "escort" or storage.order_escort)
end

function Plan.settings(g, action)
  local spec = g.overrides and g.overrides[action]
  return spec and spec.limit or g.limit, spec and spec.cooldown or g.cooldown
end

function Plan.limit(g, action, stops)
  if action == "patrol" then return g.duration * (stops or 2) * g.laps end
  return g.duration
end

function Plan.radius(action)
  return action == "gather" and 32 or 16
end

local function travel_limit(req)
  if storage.adaptive_travel and req.action ~= "escort" then return max_travel end
  return base_travel
end

function Plan.timeout(req)
  local stops = req.points and #req.points or 2
  local legs = req.action == "patrol" and stops * req.grant.laps or 1
  local travel = travel_limit(req) * (legs + 1)
  return math.min(3599, travel + Plan.limit(req.grant, req.action, stops))
end

function Plan.attack_radius(g, action)
  if action ~= "attack" and g.guard_radius then return g.guard_radius end
  local base = action == "attack" and 12 or 8
  return math.min(24, math.max(3, base + (g.aggression or 0)))
end

function Plan.guard_hint(g, action)
  local radius = Plan.attack_radius(g, action)
  if action == "escort" then return L("escort-coverage", radius, g.escort_distance or 8) end
  if action == "defend" then return L("defend-coverage", radius) end
end

function Plan.arrival_radius(action, count)
  if action == "move" or action == "patrol" then return math.max(4, math.ceil(math.sqrt(count))) end
  if action == "attack" then return 10 end
  local spacing = action == "gather" and 1.2 or 1
  return math.max(6, math.ceil(math.sqrt(count) * spacing))
end

function Plan.combat(action)
  return action == "attack" or action == "escort" or action == "defend"
end

function Plan.profile(source)
  local force = game.forces[source]
  local profile = force and storage.combat_profiles[force.index]
  if profile and profile.force == force then return profile end
end

local priorities = {
  defences = { turret = 100, spawner = 75, unit = 50, production = 0 },
  intercept = { unit = 100, turret = 55, spawner = 0, production = 0 },
  nests = { spawner = 100, unit = 50, turret = 55, production = 0 },
}
local withdrawal = { early = 1, steady = 3, never = 0 }

local function tactics(profile, action)
  if not profile then return end
  local attack = action == "attack"
  local priority = attack and profile.assault or profile.guard
  return {
    mission = action,
    personality = profile.personality,
    priorities = priorities[priority],
    breach = attack and profile.breach or false,
    risk = withdrawal[profile.risk],
  }
end

function Plan.tactic_hint(profile, action)
  local priority = action == "attack" and profile.assault or profile.guard
  local breach = action == "attack" and profile.breach
  return L(
    "combat-preview",
    L("combat-" .. profile.personality),
    L("combat-" .. priority),
    L(breach and "combat-walls" or "combat-safe")
  )
end

function Plan.navigation(source, action)
  if storage.native_only or action == "escort" or not storage.order_api then return end
  local force = game.forces[source]
  local profile = force and storage.navigation_profiles[force.index]
  if profile and profile.force == force and storage.navigation_modes[profile.mode] then
    return profile.mode
  end
end

local function step(req, point, count)
  local a, g = req.action, req.grant
  local attack = Plan.combat(a)
  local limit = travel_limit(req)
  local timeout = base_travel * 60
  if limit > base_travel then timeout = { minimum = timeout, maximum = limit * 60 } end
  return {
    action = attack and "attack_area" or "hold",
    tactics = attack and tactics(req.combat_profile, a) or nil,
    destination = point,
    radius = Plan.arrival_radius(a, count),
    attack_radius = attack and Plan.attack_radius(g, a) or nil,
    fallback_radius = 6,
    retries = g.retries or 1,
    arrival_percent = a == "gather" and 90 or 75,
    duration = g.duration * 60,
    travel_timeout = timeout,
  }
end

function Plan.build(req, count)
  local g = req.grant
  local steps = { step(req, req.target, count) }
  if req.action == "patrol" then
    steps = {}
    for i, point in ipairs(req.points) do
      steps[i] = step(req, point, count)
    end
  end
  local mode = Plan.navigation(req.source, req.action)
  local intelligence
  if mode == "memory" then
    mode = "regional"
    intelligence = { scope = "team", visible_to = game.forces[req.force].name }
  end
  if mode == "column" or mode == "front" then
    if count > 25 then steps[1].squad = { formation = mode, preferred_size = 25, spacing = 30 } end
  else
    for _, entry in ipairs(steps) do
      entry.navigation = mode
    end
  end
  local threshold = math.ceil(count * (g.retreat or 0) / 100)
  return {
    steps = steps,
    intelligence = intelligence,
    cycles = req.action == "patrol" and g.laps or 1,
    recall_below = threshold > 1 and threshold or nil,
    recall_after = req.action == "escort" and g.duration * 60 or nil,
    return_home = true,
    home_radius = 16,
    on_failure = "return",
    timeout = Plan.timeout(req) * 60,
  }
end

return Plan
