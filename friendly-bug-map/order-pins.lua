local Orders = require("swarm-orders")
local Rules = require("rules")
local Plan = require("order-plan")
local Display = require("display")
local L = require("ui-text").get
local Pins = {}
local icons = require("map-icons")
local Markers = require("markers")
local Personal = require("personal")

local function trim(pin, keep)
  if not pin.lines then return end
  for i = #pin.lines, keep + 1, -1 do
    local line = pin.lines[i]
    if line.valid then line.destroy() end
    pin.lines[i] = nil
  end
end

local function charted(p, pos)
  return p.force.is_chunk_charted(p.surface, { math.floor(pos.x / 32), math.floor(pos.y / 32) })
end

local function starts(p, job)
  local limit = job.squads or 1
  local visible = {}
  for key in pairs(job.groups or {}) do
    local rec = storage.tags[key]
    if
      rec
      and rec.source == job.source
      and rec.kind == "bug"
      and Markers.visible(p, rec)
      and charted(p, rec.position)
    then
      local i = 1
      while
        visible[i]
        and (rec.count < visible[i].count or rec.count == visible[i].count and key > visible[i].key)
      do
        i = i + 1
      end
      if i <= limit then
        table.insert(visible, i, rec)
        visible[limit + 1] = nil
      end
    end
  end
  return visible
end

local function guard(p, pin, job, enabled)
  local active = enabled and (job.action == "defend" or job.action == "escort")
  if not active then
    if pin.ring and pin.ring.valid then pin.ring.destroy() end
    pin.ring = nil
    return
  end
  if pin.ring and pin.ring.valid then
    pin.ring.target = job.target
    return
  end
  pin.ring = rendering.draw_circle {
    target = job.target,
    surface = job.surface,
    players = { p.index },
    forces = { p.force },
    color = { 0.2, 0.75, 1, 0.85 },
    radius = Plan.attack_radius(job.grant, job.action),
    width = 2,
    filled = false,
    render_mode = "chart",
  }
end

local function route(p, pin, job, enabled)
  guard(p, pin, job, enabled)
  if not enabled then return trim(pin, 0) end
  local groups = starts(p, job)
  if not groups[1] then return trim(pin, 0) end
  local points = {}
  if job.rally and charted(p, job.rally) then
    points[#points + 1] = job.rally
    if job.next_rally and charted(p, job.next_rally) then points[#points + 1] = job.next_rally end
  end
  points[#points + 1] = job.target
  pin.lines = pin.lines or {}
  local n = 0
  local function segment(a, b)
    if (b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 >= 4 then
      n = n + 1
      local line = pin.lines[n]
      if line and line.valid then
        line.from, line.to = a, b
      else
        pin.lines[n] = rendering.draw_line {
          surface = p.surface,
          players = { p.index },
          forces = { p.force },
          render_mode = "chart",
          from = a,
          to = b,
          color = { 1, 0.82, 0.32 },
          width = 2,
          dash_length = 2,
          gap_length = 1,
        }
      end
    end
  end
  for _, group in ipairs(groups) do
    segment(group.position, points[1])
  end
  for i = 2, #points do
    segment(points[i - 1], points[i])
  end
  trim(pin, n)
end

function Pins.clear(index)
  local pin = storage.order_pins[index]
  if pin then
    trim(pin, 0)
    if pin.ring and pin.ring.valid then pin.ring.destroy() end
  end
  if pin and pin.object and pin.object.valid then pin.object.destroy() end
  storage.order_pins[index] = nil
end

function Pins.sync(p)
  local pin = storage.order_pins[p.index]
  if not pin then return end
  local job = Orders.current(p, pin.source)
  if not job or job.id ~= pin.id or not job.target or job.phase == "returning" then
    Pins.clear(p.index)
    return
  end
  local pos = job.target
  local pref = Display.preferences(p.force)
  local show = not storage.hidden_details[p.index]
    and Rules.option("show")
    and pref.show
    and not pref.excluded[pin.source]
    and charted(p, pos)
  route(p, pin, job, show and Personal.routes(p, pref.policy))
  if pin.object and pin.object.valid then
    pin.object.visible = show
    if pin.x == pos.x and pin.y == pos.y then return end
    pin.object.destroy()
  end
  if not show then return end
  pin.x, pin.y = pos.x, pos.y
  pin.object = rendering.draw_text {
    surface = job.surface,
    target = pos,
    render_mode = "chart",
    players = { p.index },
    forces = { p.force },
    use_rich_text = true,
    text = L("pin-detail", icons[job.action], L("orders-" .. job.action), job.id),
    alignment = "center",
    vertical_alignment = "middle",
    color = { 1, 0.88, 0.36 },
    font = "default-bold",
    scale = 1.2,
    scale_with_zoom = true,
  }
end

function Pins.toggle(p, job)
  local old = storage.order_pins[p.index]
  Pins.clear(p.index)
  if old and old.id == job.id then return end
  storage.order_pins[p.index] = { source = job.source, id = job.id }
  Pins.sync(p)
end

return Pins
