local Text = require("ui-text")
local L = Text.get
local Plan = {}

Plan.actions = { "move", "attack", "defend", "patrol", "gather", "escort" }
Plan.flags = {
  "move",
  "attack",
  "defend",
  "patrol",
  "gather",
  "escort",
  "admins",
  "remote",
  "wander",
  "cancel",
}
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

function Plan.allowed(g, p)
  return (not g.admins or p.admin) and (not g.players or g.players[p.name] == true)
end

function Plan.available(g, action)
  return g[action] == true and (action ~= "escort" or storage.order_escort)
end

function Plan.limit(g, action)
  if action == "patrol" then return g.duration * 2 * g.laps end
  return g.duration
end

function Plan.radius(action)
  return action == "gather" and 32 or 16
end

function Plan.timeout(req)
  local legs = req.action == "patrol" and 2 * req.grant.laps or 1
  return math.min(3599, 120 * (legs + 1) + Plan.limit(req.grant, req.action))
end

local function step(req, point, count)
  local a, g = req.action, req.grant
  local guard = a == "escort" or a == "defend"
  local attack = a == "attack" or guard
  local radius = 10
  if a == "gather" or guard then
    local spacing = a == "gather" and 1.2 or 1
    radius = math.max(6, math.ceil(math.sqrt(count) * spacing))
  end
  return {
    action = attack and "attack_area" or "hold",
    destination = point,
    radius = radius,
    attack_radius = guard and 8 or (attack and 12 or nil),
    fallback_radius = 6,
    retries = g.retries or 1,
    arrival_percent = a == "gather" and 90 or 75,
    duration = g.duration * 60,
    travel_timeout = 7200,
  }
end

function Plan.build(req, count)
  local g = req.grant
  local steps = { step(req, req.target, count) }
  if req.waypoint then steps = { step(req, req.waypoint, count), steps[1] } end
  local threshold = math.ceil(count * (g.retreat or 0) / 100)
  return {
    steps = steps,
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
