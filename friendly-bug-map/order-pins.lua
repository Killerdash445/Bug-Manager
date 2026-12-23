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

local function remove(pin, name)
  local item = pin[name]
  if item and item.valid then item.destroy() end
  pin[name] = nil
end

local function draw(p, create, args)
  args.surface = p.surface
  args.players = { p.index }
  args.forces = { p.force }
  args.render_mode = "chart"
  return create(args)
end

local function ring(p, pin, key, pos, radius, color)
  if not pos or not charted(p, pos) then return remove(pin, key) end
  local obj = pin[key]
  if obj and obj.valid then
    obj.target = pos
  else
    pin[key] = draw(p, rendering.draw_circle, {
      target = pos,
      radius = radius,
      color = color,
      width = 2,
      filled = false,
    })
  end
end

local function overlays(p, pin, job, enabled)
  local pos = enabled and (job.action == "defend" or job.action == "escort") and job.target
  ring(p, pin, "ring", pos, job.follow or Plan.attack_radius(job.grant, job.action), pin.blue)
  local area = enabled and job.area
  if area and charted(p, area.left_top) and charted(p, area.right_bottom) then
    if not pin.box or not pin.box.valid then
      pin.box = draw(p, rendering.draw_rectangle, {
        left_top = area.left_top,
        right_bottom = area.right_bottom,
        filled = false,
        width = 2,
        color = pin.gold,
      })
    end
  else
    remove(pin, "box")
  end
  local gathering = job.phase == "assembling" or job.phase == "scheduled"
  local stage = enabled and gathering and job.staging
  ring(p, pin, "formation", stage, 3, pin.gold)
  ring(
    p,
    pin,
    "recruitment",
    enabled and gathering and job.origin,
    Plan.radius(job.grant),
    pin.blue
  )
  if not enabled then return trim(pin, 0) end
  local groups = starts(p, job)
  local points = {}
  if stage and charted(p, stage) then points[#points + 1] = stage end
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
          color = pin.gold,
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
  if not groups[1] and gathering and job.origin and charted(p, job.origin) then
    segment(job.origin, points[1])
  end
  for i = 2, #points do
    segment(points[i - 1], points[i])
  end
  trim(pin, n)
end

local function release(pin)
  if not pin then return end
  trim(pin, 0)
  for _, key in ipairs({ "ring", "box", "formation", "recruitment", "object" }) do
    remove(pin, key)
  end
end

function Pins.clear(index)
  release(storage.order_pins[index])
  storage.order_pins[index] = nil
  for _, layer in pairs(storage.order_layers[index] or {}) do
    release(layer)
  end
  storage.order_layers[index] = nil
end

local function symbol(p, pin, job, viewer, detailed, focus)
  local pos = job.target
  local phase = detailed and job.phase or ""
  local id = focus and job.id
  local obj = pin.object
  if not obj or not obj.valid then
    obj = draw(p, rendering.draw_text, {
      target = pos,
      use_rich_text = true,
      text = icons[job.action],
      alignment = "center",
      vertical_alignment = "top",
      color = pin.gold,
      font = "default-bold",
      scale = 1.2,
      scale_with_zoom = true,
    })
    pin.object, pin.phase = obj, nil
  end
  if pin.x ~= pos.x or pin.y ~= pos.y then
    obj.target = pos
    pin.x, pin.y = pos.x, pos.y
  end
  if pin.phase ~= phase or pin.focus ~= id or pin.scale ~= viewer.scale then
    local icon = icons[job.action]
    if id then icon = L("pin-detail", icon, L("orders-" .. job.action), id) end
    obj.text = phase ~= "" and { "", icon, "  ", L("stage-" .. phase) } or icon
    obj.scale = (focus and 1.35 or 1.15)
      * (viewer.scale == 2 and 0.75 or viewer.scale == 3 and 1.25 or 1)
    pin.phase, pin.focus, pin.scale = phase, id, viewer.scale
  end
end

local function allowed(p, viewer, job)
  if job.force ~= p.force.index or job.surface ~= p.surface or not job.target then return false end
  if job.phase == "returning" or viewer.view.excluded[job.source] then return false end
  local visible, badge = Personal.activity(viewer.view.jobs, job.action, "bug")
  if not visible or not badge or not charted(p, job.target) then return false end
  local current, rule = Orders.current(p, job.source)
  return current == job and rule.marker
end

local function update(p, layers, job, pref, viewer, focus)
  local pin = layers[job.id]
  if not pin or pin.alpha ~= viewer.alpha then
    release(pin)
    local a = viewer.alpha == 2 and 0.75 or viewer.alpha == 3 and 0.5 or 1
    pin = {
      alpha = viewer.alpha,
      gold = { a, 0.82 * a, 0.32 * a, a },
      blue = { 0.2 * a, 0.75 * a, a, a },
    }
    layers[job.id] = pin
  end
  local tactical = pref.preset == "Tactical"
  local detailed = (tactical or pref.preset == "Detailed")
    and (not viewer.level or viewer.level == "team")
  symbol(p, pin, job, viewer, detailed, focus)
  overlays(p, pin, job, (focus or tactical) and Personal.routes(p, pref.policy))
end

function Pins.sync(p)
  local index = p.index
  local focus = storage.order_pins[index]
  local layers = storage.order_layers[index]
  if not next(storage.order_jobs) or not p.connected then
    if focus or layers then Pins.clear(index) end
    return
  end
  if focus then
    if focus.object or focus.lines or focus.ring then release(focus) end
    local job = Orders.current(p, focus.source)
    if not job or job.id ~= focus.id or job.phase == "returning" then
      storage.order_pins[index], focus = nil, nil
    end
  end
  local pref = Display.preferences(p.force)
  local show = not storage.hidden_details[index] and Rules.option("show") and pref.show
  local used = {}
  if show then
    local viewer = Personal.viewer(p, pref.policy, true, pref.preset)
    for _, job in pairs(storage.order_jobs) do
      if not pref.excluded[job.source] and allowed(p, viewer, job) then
        layers = layers or {}
        used[job.id] = true
        update(p, layers, job, pref, viewer, focus and focus.id == job.id)
      end
    end
  end
  if not layers then return end
  for id, layer in pairs(layers) do
    if not used[id] then
      release(layer)
      layers[id] = nil
    end
  end
  storage.order_layers[index] = next(layers) and layers or nil
end

function Pins.toggle(p, job)
  local old = storage.order_pins[p.index]
  storage.order_pins[p.index] = nil
  if not old or old.id ~= job.id then
    storage.order_pins[p.index] = { source = job.source, id = job.id }
  end
  Pins.sync(p)
end

return Pins
