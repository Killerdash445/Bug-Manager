local Orders = require("swarm-orders")
local Rules = require("rules")
local Display = require("display")
local L = require("ui-text").get
local Pins = {}
local icons =
  { move = "↗", attack = "!", defend = "◇", patrol = "↔", gather = "+", escort = "◎" }

function Pins.clear(index)
  local pin = storage.order_pins[index]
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
  local chunk = { math.floor(pos.x / 32), math.floor(pos.y / 32) }
  local pref = Display.preferences(p.force)
  local show = not storage.hidden_details[p.index]
    and Rules.option("show")
    and pref.show
    and not pref.excluded[pin.source]
    and p.force.is_chunk_charted(job.surface, chunk)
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
