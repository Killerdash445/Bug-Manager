local Plan = require("order-plan")
local Orders = require("swarm-orders")
local Preview = {}
local Icons = require("map-icons")
local recruit = { 0.3, 0.95, 1 }
local destination = { 1, 0.82, 0.28 }
local warning = { 1, 0.32, 0.2 }

function Preview.clear(req)
  for _, obj in ipairs(req.drawings or {}) do
    if obj.valid then obj.destroy() end
  end
  req.drawings, req.highlights, req.rings = {}, {}, {}
end

function Preview.size(req, limit)
  local count = math.min(limit, req.estimate or limit)
  for i, pair in ipairs(req.highlights or {}) do
    for _, obj in ipairs(pair) do
      if obj.valid then obj.visible = i <= count end
    end
  end
  if req.rings and #req.rings > 0 then
    local radius = Plan.arrival_radius(req.action, count)
    for _, obj in ipairs(req.rings) do
      if obj.valid then obj.radius = radius end
    end
  end
  return req.estimate and count
end

local function largest(units)
  local seen, largest_unit, size = {}, nil, 0
  for _, unit in ipairs(units) do
    local name = unit.name
    if not seen[name] then
      seen[name] = true
      local box = unit.prototype.collision_box
      local a, b = box.left_top, box.right_bottom
      local area = (b.x - a.x) * (b.y - a.y)
      if not largest_unit or area > size then
        largest_unit, size = unit, area
      end
    end
  end
  return largest_unit
end

local function obstructed(p, req, unit, pos)
  if not unit or Orders.location_error(p, req.origin, pos, req.grant) then return false end
  return not p.surface.can_place_entity { name = unit.name, position = pos, force = unit.force }
end

function Preview.draw(p, req)
  Preview.clear(req)
  local units, problem = Orders.preview(p, req)
  req.estimate = units and #units or nil
  req.blocked = nil
  local function show(draw, params)
    params.surface = p.surface
    params.players = { p.index }
    params.forces = { p.force }
    local world = draw(params)
    params.render_mode = "chart"
    local chart = draw(params)
    req.drawings[#req.drawings + 1] = world
    req.drawings[#req.drawings + 1] = chart
    return { world, chart }
  end
  local function circle(point, size, colour)
    return show(rendering.draw_circle, {
      target = point,
      radius = size,
      color = colour,
      filled = false,
      width = 2,
    })
  end

  local previous = req.origin
  circle(previous, Plan.radius(req.action), problem and warning or recruit)
  if problem then return problem end
  for i, unit in ipairs(units or {}) do
    if i > 32 then break end
    req.highlights[i] = circle(unit.position, 0.65, recruit)
  end
  local function connect(pos)
    show(rendering.draw_line, {
      from = previous,
      to = pos,
      color = destination,
      width = 2,
      dash_length = 1,
      gap_length = 0.6,
    })
    previous = pos
  end
  local points = req.points or (req.target and { req.target } or {})
  local radius = Plan.combat(req.action) and Plan.attack_radius(req.grant, req.action)
    or Plan.arrival_radius(req.action, req.estimate or req.limit)
  local representative = #points > 0 and largest(units)
  for i, pos in ipairs(points) do
    connect(pos)
    local blocked = obstructed(p, req, representative, pos)
    if blocked then req.blocked = req.blocked or i end
    local colour = blocked and warning or destination
    local rings = circle(pos, radius, colour)
    if not Plan.combat(req.action) then
      for _, obj in ipairs(rings) do
        req.rings[#req.rings + 1] = obj
      end
    end
    show(rendering.draw_text, {
      target = pos,
      text = (blocked and "! " or "") .. (req.points and tostring(i) or Icons[req.action]),
      use_rich_text = true,
      color = colour,
      alignment = "center",
      vertical_alignment = "middle",
      font = "default-bold",
      scale = 1.4,
      scale_with_zoom = true,
    })
  end
  if req.target and req.points and #points > 2 and req.grant.laps > 1 then connect(points[1]) end
end

return Preview
