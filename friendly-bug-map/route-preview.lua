local Plan = require("order-plan")
local Orders = require("swarm-orders")
local Preview = {}
local Icons = require("map-icons")
local recruit = { 0.3, 0.95, 1 }
local destination = { 1, 0.82, 0.28 }

function Preview.clear(req)
  for _, obj in ipairs(req.drawings or {}) do
    if obj.valid then obj.destroy() end
  end
  req.drawings, req.highlights, req.rings = {}, {}, {}
end

function Preview.draw(p, req)
  Preview.clear(req)
  local units, problem = Orders.assess(p, req)
  if problem then return problem end
  req.estimate = #units
  if storage.hidden_details[p.index] then return end
  local function show(draw, params)
    params.surface = p.surface
    params.players = { p.index }
    params.forces = { p.force }
    req.drawings[#req.drawings + 1] = draw(params)
    params.render_mode = "chart"
    req.drawings[#req.drawings + 1] = draw(params)
  end
  local function circle(point, radius, colour)
    show(rendering.draw_circle, {
      target = point,
      radius = radius,
      color = colour,
      filled = false,
      width = 2,
    })
  end
  circle(req.origin, Plan.radius(req.grant), recruit)
  for i = 1, math.min(32, #units) do
    circle(units[i].position, 0.65, recruit)
  end
  local previous = req.origin
  local function segment(to)
    show(rendering.draw_line, {
      from = previous,
      to = to,
      color = destination,
      width = 2,
      dash_length = 1,
      gap_length = 0.6,
    })
    previous = to
  end
  if req.assessment.staging then
    segment(req.assessment.staging)
    circle(previous, 3, destination)
  end
  segment(req.target)
  if req.area then
    show(rendering.draw_rectangle, {
      left_top = req.area.left_top,
      right_bottom = req.area.right_bottom,
      width = 3,
      filled = false,
      color = destination,
    })
  else
    circle(req.target, req.action == "escort" and req.assessment.follow or 2, destination)
  end
  show(rendering.draw_text, {
    target = req.target,
    text = Icons[req.action],
    use_rich_text = true,
    color = destination,
    alignment = "center",
    vertical_alignment = "middle",
    font = "default-bold",
    scale = 1.4,
    scale_with_zoom = true,
  })
end

return Preview
