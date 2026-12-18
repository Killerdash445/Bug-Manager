local Text = require("ui-text")
local Personal = require("personal")
local Markers = {}
local Orders = require("swarm-orders")
local Icons = require("map-icons")

function Markers.clear_focus(index)
  local focus = storage.swarm_focus[index]
  if focus and focus.ring.valid then focus.ring.destroy() end
  storage.swarm_focus[index] = nil
end

local function shown(obj, p)
  if not obj or not obj.valid or not obj.visible then return false end
  local players = obj.players
  if not players or #players == 0 then return true end
  for _, player in pairs(players) do
    if player.index == p.index then return true end
  end
  return false
end

function Markers.visible(p, rec)
  if not p or not rec or storage.hidden_details[p.index] or rec.force ~= p.force then
    return false
  end
  if not rec.marker.valid or rec.marker.surface ~= p.surface or not Orders.remote_allowed(p) then
    return false
  end
  if shown(rec.marker, p) or shown(rec.compact, p) or shown(rec.symbol, p) then return true end
  for _, obj in pairs(rec.styles or {}) do
    if shown(obj, p) then return true end
  end
  return false
end

function Markers.highlight(p, key)
  Markers.clear_focus(p.index)
  local rec = storage.tags[key]
  if not Markers.visible(p, rec) then return end
  local pos = rec.position
  local chunk = { math.floor(pos.x / 32), math.floor(pos.y / 32) }
  if not p.force.is_chunk_charted(p.surface, chunk) then return end
  local ring = rendering.draw_circle {
    target = pos,
    surface = p.surface,
    players = { p.index },
    forces = { p.force },
    color = { 1, 0.85, 0.2 },
    radius = 8,
    width = 3,
    filled = false,
    time_to_live = 180,
    render_mode = "chart",
  }
  storage.swarm_focus[p.index] = { key = key, ring = ring }
end

local function check_focus()
  for index, focus in pairs(storage.swarm_focus) do
    if
      not focus.ring.valid or not Markers.visible(game.get_player(index), storage.tags[focus.key])
    then
      Markers.clear_focus(index)
    end
  end
end

local function clear_styles(rec)
  for _, obj in pairs(rec.styles or {}) do
    if obj.valid then obj.destroy() end
  end
  rec.styles = nil
end

local function remove(rec, key)
  local object = rec[key]
  if object and object.valid then object.destroy() end
  rec[key] = nil
end

function Markers.destroy(rec)
  clear_styles(rec)
  remove(rec, "marker")
  remove(rec, "detail")
  remove(rec, "compact")
  remove(rec, "symbol")
end

local function has_orders(index, player)
  for _, job in pairs(storage.order_jobs or {}) do
    if job.force == index and (not player or Orders.current(player, job.source) == job) then
      return true
    end
  end
  return false
end

local function audience(force)
  local pref = storage.displays and storage.displays[force.index]
  local defaults, custom, restricted = {}, {}, false
  local directions = false
  local active = has_orders(force.index)
  local players = force.connected_players
  if #players == 0 then players = force.players end
  for _, p in pairs(players) do
    if storage.hidden_details[p.index] then
      restricted = true
    else
      local authorised = active and has_orders(force.index, p)
      local viewer = Personal.viewer(p, pref and pref.policy, authorised, pref and pref.preset)
      if viewer then
        custom[#custom + 1] = viewer
        directions = directions or viewer.direction == true
        restricted = true
      else
        defaults[#defaults + 1] = p.index
      end
    end
  end
  local result =
    { active = active, defaults = defaults, custom = custom, unrestricted = not restricted }
  result.directions = directions
  storage.marker_audiences[force.index] = result
  return result
end

local function draw(force, surface, position, second_line)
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
    visible = false,
  }
end

local function show(object, players, unrestricted)
  object.players = players
  object.visible = unrestricted or #players > 0
end

local function variant(rec, key, players)
  if not players then
    if rec[key] then remove(rec, key) end
    return
  end
  if not rec[key] or not rec[key].valid then
    rec[key] = draw(rec.force, rec.marker.surface, rec.position, false)
  end
  local sprite = "[img=entity/" .. rec.icon .. "]"
  local obj = rec[key]
  obj.text = key == "compact" and { "", sprite, " ", Text.get("map-tally", rec.count) } or sprite
  obj.vertical_alignment = rec.below and "top" or "bottom"
  show(obj, players, false)
end

local function paint(rec, groups)
  if not groups or not next(groups) then
    if rec.styles then clear_styles(rec) end
    return
  end
  rec.styles = rec.styles or {}
  for key, obj in pairs(rec.styles) do
    if not groups[key] then
      if obj.valid then obj.destroy() end
      rec.styles[key] = nil
    end
  end
  for key, g in pairs(groups) do
    local obj = rec.styles[key]
    if not obj or not obj.valid then
      obj = draw(rec.force, rec.marker.surface, rec.position, g.second)
      rec.styles[key] = obj
    end
    local alpha = g.alpha == 2 and 0.75 or g.alpha == 3 and 0.5 or 1
    obj.color = { alpha, alpha * (g.second and 0.87 or 1), alpha * (g.second and 0.55 or 1), alpha }
    obj.scale = (g.second and 1 or 1.2) * (g.scale == 2 and 0.75 or g.scale == 3 and 1.25 or 1)
    obj.vertical_alignment = (g.second or rec.below) and "top" or "bottom"
    obj.text = g.text
    show(obj, g.players, false)
  end
end

local function style(groups, rec, viewer, mode, action)
  local visible, state = Personal.activity(viewer.view.jobs, action, rec.kind)
  if not visible then return end
  local icon = Icons[state]
  local direction = viewer.direction and mode ~= "icon" and rec.direction
  local name = mode
    .. "/"
    .. (viewer.scale or 1)
    .. "/"
    .. (viewer.alpha or 1)
    .. "/"
    .. (state or "")
    .. (direction or "")
  local function share(key, text, second)
    local group = groups[key]
    if not group then
      group =
        { players = {}, text = text, second = second, alpha = viewer.alpha, scale = viewer.scale }
      groups[key] = group
    end
    group.players[#group.players + 1] = viewer.index
  end
  local text = rec.marker.text
  if mode == "icon" or mode == "count" then
    text = "[img=entity/" .. rec.icon .. "]"
    if mode == "count" then text = { "", text, " ", Text.get("map-tally", rec.count) } end
  end
  if icon then text = mode == "icon" and icon or { "", icon, " ", text } end
  if direction then text = { "", text, " ", direction } end
  share(name, text)
  if mode == "team" and rec.detail and rec.detail.valid then
    share(name .. "/2", rec.detail.text, true)
  end
end

local function update_audience(rec, viewers)
  local main, detail = viewers.defaults, viewers.defaults
  local counts, icons, groups
  if #viewers.custom > 0 then
    main, detail = {}, {}
    for _, id in ipairs(viewers.defaults) do
      main[#main + 1], detail[#detail + 1] = id, id
    end
    local source = viewers.active and rec.kind == "bug" and game.forces[rec.source]
    local job = source and storage.order_jobs[source.index]
    local assigned = job and job.groups and job.groups[rec.key]
    for _, viewer in ipairs(viewers.custom) do
      local mode = Personal.mode(viewer, rec)
      if mode and (rec.condensed or viewer.automatic and rec.crowded) then mode = "icon" end
      local action
      if mode and assigned and Orders.current(viewer.player, rec.source) == job then
        action = job.action
      end
      local arrow = viewer.direction and rec.direction and mode ~= "icon"
      if mode and (viewer.scale or viewer.alpha or viewer.badges or action or arrow) then
        groups = groups or {}
        style(groups, rec, viewer, mode, action)
      elseif mode == "icon" and rec.label ~= "" and not rec.condensed then
        icons = icons or {}
        icons[#icons + 1] = viewer.index
      elseif mode == "count" then
        counts = counts or {}
        counts[#counts + 1] = viewer.index
      elseif mode then
        main[#main + 1] = viewer.index
        if mode == "team" then detail[#detail + 1] = viewer.index end
      end
    end
  end
  paint(rec, groups)
  show(rec.marker, main, viewers.unrestricted)
  if rec.detail and rec.detail.valid then show(rec.detail, detail, viewers.unrestricted) end
  variant(rec, "compact", counts)
  variant(rec, "symbol", icons)
end

function Markers.refresh_audience(force)
  local viewers = audience(force)
  for _, rec in pairs(storage.tags or {}) do
    if rec.force == force and rec.marker.valid then update_audience(rec, viewers) end
  end
  check_focus()
end

function Markers.changed()
  check_focus()
  for index, viewers in pairs(storage.marker_audiences) do
    local refresh = storage.order_map_dirty[index] and (viewers.active or has_orders(index))
    if not refresh then
      for _, viewer in ipairs(viewers.custom) do
        local p = viewer.player
        if viewer.automatic and p and p.valid and Personal.zoom(p) ~= viewer.level then
          refresh = true
          break
        end
      end
    end
    local force = refresh and game.forces[index]
    if force then Markers.refresh_audience(force) end
  end
  if next(storage.order_map_dirty) then storage.order_map_dirty = {} end
end

function Markers.init(upgrading)
  storage.swarm_focus = storage.swarm_focus or {}
  for index in pairs(storage.swarm_focus) do
    Markers.clear_focus(index)
  end
  storage.hidden_details = storage.hidden_details or {}
  storage.personal_maps = storage.personal_maps or {}
  storage.marker_audiences = {}
  for _, force in pairs(game.forces) do
    audience(force)
  end
  local retained = upgrading and {}
  for key, rec in pairs(storage.tags or {}) do
    if rec.tag and rec.tag.valid then rec.tag.destroy() end
    if
      rec.tag
      or not rec.marker
      or not rec.marker.valid
      or not rec.force
      or not rec.force.valid
    then
      Markers.destroy(rec)
      storage.tags[key] = nil
    else
      rec.key = key
      update_audience(rec, storage.marker_audiences[rec.force.index])
      if retained then
        for _, obj in pairs(rec.styles or {}) do
          retained[obj.id] = true
        end
        retained[rec.marker.id] = true
        if rec.detail and rec.detail.valid then retained[rec.detail.id] = true end
        if rec.compact then retained[rec.compact.id] = true end
        if rec.symbol then retained[rec.symbol.id] = true end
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

function Markers.set_label(rec, icon, label, identity, breakdown)
  local refresh = rec.dirty or rec.icon ~= icon or (rec.label == "") ~= (label == "")
  local prefix = rec.preset ~= "Minimal" and identity and identity.prefix or nil
  local colour = identity and identity.colour
  if breakdown and not rec.crowded then
    if not rec.detail or not rec.detail.valid then
      rec.detail = draw(rec.force, rec.marker.surface, rec.position, true)
      rec.breakdown = nil
      refresh = true
    end
    if not Text.same(rec.breakdown, breakdown) then
      rec.detail.text = breakdown
      refresh = true
    end
  elseif rec.detail then
    if rec.detail.valid then rec.detail.destroy() end
    rec.detail = nil
    refresh = true
  end
  rec.breakdown = breakdown
  if
    not refresh
    and rec.prefix == prefix
    and rec.colour == colour
    and Text.same(rec.label, label)
  then
    return
  end
  local text = "[img=entity/" .. icon .. "]"
  if label ~= "" and not rec.condensed then
    local detail = prefix and { "", prefix, " · ", label } or label
    if colour then detail = { "", "[color=" .. colour .. "]", detail, "[/color]" } end
    text = { "", text, " ", detail }
  end
  rec.marker.text = text
  rec.icon, rec.label, rec.prefix, rec.colour = icon, label, prefix, colour
  if refresh or rec.styles then
    rec.dirty = nil
    update_audience(rec, storage.marker_audiences[rec.force.index] or audience(rec.force))
  end
end

local function place_label(pass, m, rec, identity, detailed)
  pass.label_slots = pass.label_slots or {}
  local rows = pass.label_slots[m.bucket] or {}
  pass.label_slots[m.bucket] = rows
  local pos = m.pos
  local x, y = math.floor(pos.x / 96), math.floor(pos.y / 14)
  local pref = storage.displays[m.force]
  local name = pref and pref.aliases and pref.aliases[m.source] or m.source
  local length = m.style.team and #name or 0
  if identity and identity.prefix then length = length + #identity.prefix + 3 end
  local width = 16 + length
  if detailed then
    local type_width = m.species and m.species ~= "Mixed" and 10 + #m.species or 46
    width = math.min(46, math.max(24, width, type_width))
  else
    width = math.min(44, width + (m.style.kind and 10 or 0))
  end
  local padding, height = rec.crowded and 4 or 0, rec.crowded and 13 or 10
  local top, bottom = false, false
  for j = y - 1, y + 1 do
    local row = rows[j]
    if row then
      for i = x - 1, x + 1 do
        local slots = row[i]
        if slots then
          for _, other in ipairs(slots) do
            if
              math.abs(other.pos.x - pos.x) < width + other.width + padding
              and math.abs(other.pos.y - pos.y) < height
            then
              top, bottom = top or other.top, bottom or other.bottom
              if top and bottom then return true, false, true end
            end
          end
        end
      end
    end
  end
  rows[y] = rows[y] or {}
  local slots = rows[y][x] or {}
  rows[y][x] = slots
  slots[#slots + 1] = {
    pos = pos,
    width = width,
    top = not top,
    bottom = top or (detailed and not bottom) or false,
  }
  return top or bottom, top, false
end

local function heading(rec, m)
  if m.kind ~= "bug" or not rec.observed or not m.group or rec.count ~= m.count then return end
  local dx, dy = m.pos.x - rec.position.x, m.pos.y - rec.position.y
  local distance = dx * dx + dy * dy
  local elapsed = game.tick - rec.observed
  if distance < 4 or elapsed <= 0 or distance > elapsed * elapsed then return end
  local x, y = math.abs(dx), math.abs(dy)
  if x > 2.414 * y then return dx > 0 and "→" or "←" end
  if y > 2.414 * x then return dy > 0 and "↓" or "↑" end
  if dx > 0 then return dy > 0 and "↘" or "↗" end
  return dy > 0 and "↙" or "↖"
end

function Markers.update(pass, key, m, force, entity, label, identity, breakdown)
  local rec = storage.tags[key]
  local pos = m.pos
  local audience_info = storage.marker_audiences[force.index]
  local directions = audience_info and audience_info.directions
  if rec and rec.marker.valid then
    local direction = directions and heading(rec, m) or nil
    if rec.direction ~= direction then
      rec.direction = direction
      rec.dirty = true
    end
    if pos.x ~= rec.position.x or pos.y ~= rec.position.y then
      rec.marker.target = pos
      if rec.detail and rec.detail.valid then rec.detail.target = pos end
      if rec.compact and rec.compact.valid then rec.compact.target = pos end
      if rec.symbol and rec.symbol.valid then rec.symbol.target = pos end
      if rec.styles then
        for _, obj in pairs(rec.styles) do
          if obj.valid then obj.target = pos end
        end
      end
      rec.position = pos
    end
  else
    if rec then Markers.destroy(rec) end
    rec = {
      key = key,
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
  rec.observed = directions and game.tick or nil
  if not rec.readable then
    rec.marker.scale_with_zoom = true
    rec.marker.font = "default-bold"
    rec.marker.scale = 1.2
    rec.marker.alignment = "center"
    rec.marker.vertical_alignment = "bottom"
    rec.readable = true
  end
  if
    rec.count ~= m.count
    or rec.biters ~= m.biters
    or rec.spitters ~= m.spitters
    or rec.other ~= m.other
    or rec.show_count ~= m.style.count
    or rec.preset ~= m.style.preset
  then
    local viewers = storage.marker_audiences[force.index]
    rec.dirty = viewers and #viewers.custom > 0
  end
  rec.count, rec.show_count = m.count, m.style.count
  rec.biters, rec.spitters, rec.other = m.biters, m.spitters, m.other
  rec.species, rec.representative = m.species, m.representative
  rec.preset, rec.families, rec.types = m.style.preset, m.families, m.types
  local crowded, below, condensed = false, false, false
  if label ~= "" then
    crowded, below, condensed = place_label(pass, m, rec, identity, breakdown)
  end
  if rec.crowded ~= crowded or rec.condensed ~= condensed then rec.dirty = true end
  rec.crowded, rec.condensed = crowded, condensed
  if (rec.below or false) ~= below then
    rec.marker.vertical_alignment = below and "top" or "bottom"
    rec.below = below
    rec.dirty = true
  end
  Markers.set_label(rec, entity.name, label, identity, breakdown)
end

return Markers
