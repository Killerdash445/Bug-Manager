local Text = require("ui-text")
-- An empty player filter means everyone, so hide an empty audience.
local Markers = {}

function Markers.destroy(rec)
  if rec.marker and rec.marker.valid then rec.marker.destroy() end
  if rec.detail and rec.detail.valid then rec.detail.destroy() end
end

function Markers.audience(force)
  local allowed, restricted = {}, false
  for _, p in pairs(force.players) do
    if storage.hidden_details[p.index] then
      restricted = true
    else
      allowed[#allowed + 1] = p.index
    end
  end
  return { players = restricted and allowed or {}, visible = not restricted or #allowed > 0 }
end

local function set_audience(object, audience)
  object.visible = audience.visible
  object.players = audience.players
end

local function update_audience(rec, audience)
  set_audience(rec.marker, audience)
  if rec.detail and rec.detail.valid then set_audience(rec.detail, audience) end
end

function Markers.refresh_audience(force)
  local audience = Markers.audience(force)
  storage.marker_audiences[force.index] = audience
  for _, rec in pairs(storage.tags or {}) do
    if rec.force == force and rec.marker.valid then
      update_audience(rec, audience)
    end
  end
end

function Markers.init(upgrading)
  storage.hidden_details = storage.hidden_details or {}
  storage.marker_audiences = {}
  for _, force in pairs(game.forces) do
    storage.marker_audiences[force.index] = Markers.audience(force)
  end
  local retained = upgrading and {}
  for key, rec in pairs(storage.tags or {}) do
    if rec.tag and rec.tag.valid then rec.tag.destroy() end
    if rec.tag or not rec.marker or not rec.marker.valid or not rec.force or not rec.force.valid then
      Markers.destroy(rec)
      storage.tags[key] = nil
    else
      update_audience(rec, storage.marker_audiences[rec.force.index])
      if retained then
        retained[rec.marker.id] = true
        if rec.detail and rec.detail.valid then retained[rec.detail.id] = true end
      end
    end
  end
  if retained then
    for _, obj in pairs(rendering.get_all_objects(script.mod_name)) do
      if obj.type == "text" and obj.render_mode == "chart" and not retained[obj.id] then
        obj.destroy()
      end
    end
  end
end

local function draw(force, surface, position, second_line)
  local audience = storage.marker_audiences[force.index] or Markers.audience(force)
  storage.marker_audiences[force.index] = audience
  return rendering.draw_text {
    surface = surface,
    target = position,
    text = "",
    render_mode = "chart",
    use_rich_text = true,
    scale_with_zoom = true,
    font = "default-bold",
    scale = second_line and 1 or 1.2,
    alignment = "center",
    vertical_alignment = second_line and "top" or "bottom",
    color = second_line and { 1, 0.87, 0.55 } or { 1, 1, 1 },
    forces = { force },
    players = audience.players,
    visible = audience.visible,
  }
end

function Markers.set_label(rec, icon, label, identity, breakdown)
  local prefix = rec.preset ~= "Minimal" and identity and identity.prefix or nil
  local colour = identity and identity.colour
  if breakdown then
    if not rec.detail or not rec.detail.valid then
      rec.detail = draw(rec.force, rec.marker.surface, rec.position, true)
      rec.breakdown = nil
    end
    if not Text.same(rec.breakdown, breakdown) then rec.detail.text = breakdown end
    rec.breakdown = breakdown
  elseif rec.detail then
    if rec.detail.valid then rec.detail.destroy() end
    rec.detail, rec.breakdown = nil, nil
  end
  if rec.icon == icon and rec.prefix == prefix and rec.colour == colour and Text.same(rec.label, label) then return end
  local text = "[img=entity/" .. icon .. "]"
  if label ~= "" then
    local detail = prefix and { "", prefix, " · ", label } or label
    if colour then detail = { "", "[color=" .. colour .. "]", detail, "[/color]" } end
    text = { "", text, " ", detail }
  end
  rec.marker.text = text
  rec.icon, rec.label, rec.prefix, rec.colour = icon, label, prefix, colour
end

-- The chart and minimap share a rendering. Stagger nearby labels without
-- moving the group anchor or measuring a particular player's zoom.
local function below_anchor(pass, m, was_below)
  pass.label_rows = pass.label_rows or {}
  local rows = pass.label_rows[m.bucket] or {}
  pass.label_rows[m.bucket] = rows
  local pos = m.pos
  local x, y = math.floor(pos.x / 144), math.floor(pos.y / 16)
  local width, height = was_below and 144 or 120, was_below and 16 or 12
  for j = y - 1, y + 1 do
    local row = rows[j]
    if row then
      for i = x - 1, x + 1 do
        local other = row[i]
        if other and math.abs(other.x - pos.x) < width and math.abs(other.y - pos.y) < height then
          return true
        end
      end
    end
  end
  rows[y] = rows[y] or {}
  rows[y][x] = pos
  return false
end

function Markers.update(pass, key, m, force, entity, label, identity, breakdown)
  local rec = storage.tags[key]
  local pos = m.pos
  if rec and rec.marker.valid then
    rec.count = m.count
    if pos.x ~= rec.position.x or pos.y ~= rec.position.y then
      rec.marker.target = pos
      if rec.detail and rec.detail.valid then rec.detail.target = pos end
      rec.position = pos
    end
  else
    if rec then Markers.destroy(rec) end
    rec = {
      readable = true,
      marker = draw(force, entity.surface, pos, false),
      position = pos,
      force = force,
      source = m.source,
      kind = m.kind,
      group = m.group,
      count = m.count,
    }
    storage.tags[key] = rec
  end
  if not rec.readable then
    rec.marker.scale_with_zoom = true
    rec.marker.font = "default-bold"
    rec.marker.scale = 1.2
    rec.marker.alignment = "center"
    rec.marker.vertical_alignment = "bottom"
    rec.readable = true
  end
  rec.species, rec.representative = m.species, m.representative
  rec.preset, rec.families, rec.types = m.style.preset, m.families, m.types
  local below = m.group and label ~= "" and not breakdown and below_anchor(pass, m, rec.below)
  if (rec.below or false) ~= below then
    rec.marker.vertical_alignment = below and "top" or "bottom"
    rec.below = below
  end
  Markers.set_label(rec, entity.name, label, identity, breakdown)
end

return Markers
