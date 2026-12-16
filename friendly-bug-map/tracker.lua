local Rules = require("rules")
local Markers = require("markers")
local Groups = require("groups")
local Display = require("display")

local Tracker = {}

-- Active entities form an insertion-ordered linked list. Cursors and LuaObjects
-- are saved with the map, including a partly finished reconciliation sweep.
local function routes_for(entity, known_id)
  if entity and entity.valid and (known_id or entity.unit_number) then
    return storage.routes_by_index[entity.force_index]
  end
end

local function matches(route, entity)
  return Rules.surface(route.filter, entity.surface) and Rules.entity(route.filter, entity)
end

local function matches_any(routes, entity)
  for _, route in ipairs(routes) do
    if matches(route, entity) then return true end
  end
  return false
end

function Tracker.observe(e)
  if not storage.enabled or not storage.tracking then return end
  local routes = routes_for(e)
  if not routes then return end
  local id = e.unit_number
  if storage.nodes[id] or not matches_any(routes, e) then return end
  if storage.tail then
    storage.nodes[storage.tail].next = id
  else
    storage.head = id
  end
  storage.nodes[id] = { entity = e, prev = storage.tail }
  storage.tail = id
end

local function forget(id, n)
  if n.prev then
    storage.nodes[n.prev].next = n.next
  else
    storage.head = n.next
  end
  if n.next then
    storage.nodes[n.next].prev = n.prev
  else
    storage.tail = n.prev
  end
  storage.nodes[id] = nil
end

-- A displayed count can describe several species. Reuse it only when the
-- receiving team retains the old entity filter on this surface.
local function covers_filter(current, old)
  for _, category in ipairs(Rules.categories) do
    if old[category] and not current[category] then return false end
  end
  for name in pairs(old.include) do
    if not current.include[name] then return false end
  end
  for name in pairs(current.exclude) do
    if not old.exclude[name] then return false end
  end
  return true
end

local function permits_marker(routes, target, surface, filter)
  for _, route in ipairs(routes) do
    if
      route.target == target
      and route.rule.marker
      and Rules.surface(route.filter, surface)
      and (not filter or covers_filter(route.filter, filter))
    then
      return true
    end
  end
  return false
end

local function retain_marker(rec, previous, current, changed_surface)
  local tag = rec.marker
  if not tag.valid or not rec.force.valid or not rec.source then return false end
  local target, surface = rec.force.name, tag.surface
  if surface.index == changed_surface then return false end
  local pref = storage.displays and storage.displays[rec.force.index]
  if pref and not Display.allows(pref, rec.source, rec.kind) then return false end
  local routes = current[rec.source] or {}
  if not permits_marker(routes, target, surface) then return false end
  for _, route in ipairs(previous[rec.source] or {}) do
    if
      route.target == target
      and route.marker ~= false
      and Rules.surface(route.filter, surface)
      and not permits_marker(routes, target, surface, route.filter)
    then
      return false
    end
  end
  return true
end

function Tracker.reset(changed_surface)
  local previous = storage.routes or {}
  storage.routes, storage.chart_active, storage.markers_active = Rules.compile()
  storage.routes_by_index = {}
  for name, routes in pairs(storage.routes) do
    storage.routes_by_index[game.forces[name].index] = routes
  end
  storage.tracking = storage.chart_active or storage.markers_active
  storage.marker_stats = nil
  if not storage.enabled or not storage.tracking then
    storage.nodes, storage.head, storage.tail, storage.last_update = {}, nil, nil, nil
  end
  if not storage.markers_active then
    for _, rec in pairs(storage.tags) do
      Markers.destroy(rec)
    end
    storage.tags, storage.group_centres, storage.membership = {}, {}, {}
  end
  for key, rec in pairs(storage.tags) do
    if not retain_marker(rec, previous, storage.routes, changed_surface) then
      Markers.destroy(rec)
      storage.tags[key] = nil
    end
  end
  storage.scan = nil
  storage.pass = nil
  storage.next_scan, storage.next_chart, storage.next_marker = 0, 0, 0
  storage.profile = Rules.profile()
end

function Tracker.stop()
  storage.enabled = false
  storage.group_centres, storage.membership, storage.marker_stats = {}, {}, nil
  for _, v in pairs(storage.tags) do
    Markers.destroy(v)
  end
  storage.tags, storage.nodes = {}, {}
  storage.head, storage.tail = nil, nil
end

local function scan_tick(budget)
  if not storage.scan then
    if game.tick < storage.next_scan then return end
    local todo = {}
    for _, s in pairs(game.surfaces) do
      local forces = {}
      for name, routes in pairs(storage.routes) do
        for _, route in ipairs(routes) do
          if Rules.surface(route.filter, s) then
            forces[#forces + 1] = name
            break
          end
        end
      end
      if #forces > 0 then todo[#todo + 1] = { surface = s.index, forces = forces } end
    end
    storage.scan = { jobs = todo, index = 1 }
  end
  local scan = storage.scan
  for step = 1, budget do
    local job = scan.jobs[scan.index]
    if not job then
      storage.scan = nil
      storage.next_scan = game.tick + storage.profile[3]
      return
    end
    local s = game.surfaces[job.surface]
    if scan.results and scan.results[scan.cursor] then
      Tracker.observe(scan.results[scan.cursor])
      scan.cursor = scan.cursor + 1
    elseif s then
      scan.results = nil
      scan.iterator = scan.iterator or s.get_chunks()
      local chunk = scan.iterator()
      if chunk then
        scan.results =
          s.find_entities_filtered { area = chunk.area, force = job.forces, type = Rules.types }
        scan.cursor = 1
      else
        scan.index = scan.index + 1
        scan.iterator = nil
      end
    else
      scan.index = scan.index + 1
      scan.iterator = nil
      scan.results = nil
    end
  end
end

-- Jobs accumulate by union. Each receiver and action can skip its last rectangle.
local function queue_chunks(p, rectangles, force, surface, pos, radius, action)
  if radius < 0 then return end
  local left, right = math.floor((pos.x - radius) / 32), math.floor((pos.x + radius) / 32)
  local top, bottom = math.floor((pos.y - radius) / 32), math.floor((pos.y + radius) / 32)
  local receiver = rectangles[force]
  if not receiver then
    receiver = {}
    rectangles[force] = receiver
  end
  local rect = receiver[action]
  if not rect then
    rect = {}
    receiver[action] = rect
  elseif
    rect.surface == surface
    and rect.left == left
    and rect.right == right
    and rect.top == top
    and rect.bottom == bottom
  then
    return
  end
  rect.surface, rect.left, rect.right, rect.top, rect.bottom = surface, left, right, top, bottom
  for x = left, right do
    for y = top, bottom do
      local key = table.concat({ force, surface, x, y }, "/")
      local job = p.chunks[key]
      if not job then
        job = { force = force, surface = surface, x = x, y = y }
        p.chunks[key] = job
        p.jobs[#p.jobs + 1] = job
      end
      if action ~= "refresh" then job.discover = true end
      if action ~= "discover" then job.refresh = true end
    end
  end
end

local function outputs_for(routes, e, recent, surface)
  local prototype = e.name
  -- Reuse filters for mixed swarms within this tick and source/surface only.
  if recent.routes ~= routes or recent.surface ~= surface then
    recent.routes, recent.surface, recent.outputs = routes, surface, {}
  end
  recent.prototype = prototype
  if recent.outputs[prototype] then return recent.outputs[prototype] end
  local output = {}
  for _, route in ipairs(routes) do
    if matches(route, e) then
      local r = route.rule
      local o = output[route.target] or { discover = -1, refresh = -1 }
      if r.discover then o.discover = math.max(o.discover, r.radius) end
      if r.refresh then o.refresh = math.max(o.refresh, r.radius) end
      o.marker = o.marker or r.marker
      output[route.target] = o
    end
  end
  recent.outputs[prototype] = output
  return output
end

local function sample(p, e, recent, id)
  local routes = routes_for(e, id)
  if not routes then return false end
  local output = outputs_for(routes, e, recent, e.surface_index)
  if not next(output) then return false end
  local pos = e.position
  for name, o in pairs(output) do
    if not o.force then
      o.force = game.forces[name]
      o.index = o.force.index
    end
    if p.mark and o.marker then
      if o.show == nil then
        local kind = e.type == "unit-spawner" and "nest" or "other"
        o.show = Display.allows(Display.preferences(o.force), e.force.name, kind)
      end
      if o.show then Groups.sample(p, e, o.force, recent, pos, o, id) end
    end
    if p.chart then
      local fi, si = o.index, recent.surface
      if o.discover == o.refresh then
        queue_chunks(p, recent.rectangles, fi, si, pos, o.discover, "both")
      else
        queue_chunks(p, recent.rectangles, fi, si, pos, o.discover, "discover")
        queue_chunks(p, recent.rectangles, fi, si, pos, o.refresh, "refresh")
      end
    end
  end
  return true
end

local function chart(job)
  local s, f = game.surfaces[job.surface], game.forces[job.force]
  if not s or not f then return end
  local cp = { job.x, job.y }
  local known = f.is_chunk_charted(s, cp)
  if known and not job.refresh or not known and not job.discover then return end
  if not s.is_chunk_generated(cp) and not (job.discover and Rules.option("generate")) then
    return
  end
  if f.is_chunk_requested_for_charting(s, cp) then return end
  local x, y = job.x * 32, job.y * 32
  f.chart(s, { { x + 0.5, y + 0.5 }, { x + 31.5, y + 31.5 } })
end

local function apply_marker(pass, key, m)
  local e = m.entity
  local f = game.forces[m.force]
  local routes = routes_for(e)
  if
    not routes
    or e.force.name ~= m.source
    or e.surface.index ~= m.surface
    or not f
    or not matches_any(routes, e)
    or not f.is_chunk_charted(e.surface, { math.floor(m.pos.x / 32), math.floor(m.pos.y / 32) })
  then
    local old = storage.tags[key]
    if old then Markers.destroy(old) end
    storage.tags[key] = nil
    return
  end
  local pref = Display.preferences(f)
  m.style.label_min = pref.label_min or 1
  local label, breakdown = Groups.label(m, pref.aliases[m.source] or m.source, m.style)
  Markers.update(pass, key, m, f, e, label, pref.identities and pref.identities[m.source], breakdown)
end

function Tracker.relabel(force, source)
  local pref, style = Display.preferences(force), Display.style(force)
  for _, rec in pairs(storage.tags) do
    if rec.force == force and (not source or source == rec.source) and rec.marker.valid and rec.species then
      local label, breakdown = Groups.label(rec, pref.aliases[rec.source] or rec.source, style)
      Markers.set_label(rec, rec.icon, label, pref.identities and pref.identities[rec.source], breakdown)
    end
  end
end

-- Restart marker sampling only. A chart pass already in progress must finish.
function Tracker.display_changed(force)
  local hidden = storage.marker_stats and storage.marker_stats.hidden_by_bucket
  if hidden then
    -- Cap counts are keyed by receiving force/surface. Other teams' completed counts still apply.
    for _, surface in pairs(game.surfaces) do
      hidden[force.index .. "/" .. surface.index] = nil
    end
  end
  local pref = Display.preferences(force)
  for key, rec in pairs(storage.tags) do
    if not rec.marker.valid then
      Markers.destroy(rec)
      storage.tags[key] = nil
    elseif
      rec.force == force
      and (not rec.source or not Display.allows(pref, rec.source, rec.kind)
        or (rec.kind == "bug" and (rec.count or 1) < (pref.icon_min or 1)))
    then
      Markers.destroy(rec)
      storage.tags[key] = nil
    end
  end
  local pass = storage.pass
  if pass and pass.mark then
    if pass.chart and (pass.phase == "sample" or pass.phase == "chart") then
      pass.mark = false
    else
      storage.pass = nil
    end
  end
  storage.next_marker = 0
end

function Tracker.tick()
  if not storage.enabled or not storage.tracking then return end
  local budget = storage.profile[4]
  scan_tick(budget)
  local p = storage.pass
  if not p then
    local mark = storage.markers_active and game.tick >= storage.next_marker
    local vision = storage.chart_active and game.tick >= storage.next_chart
    if not mark and not vision then return end
    p = {
      mark = mark,
      chart = vision,
      cursor = storage.head,
      last = storage.tail,
      phase = "sample",
      chunks = {},
      jobs = {},
      wanted = {},
      order = {},
      sampled = 0,
      ranked = 0,
      pruned = 0,
      index = 1,
    }
    if mark then Groups.begin(p) end
    storage.pass = p
    if mark then storage.next_marker = game.tick + storage.profile[2] end
    if vision then storage.next_chart = game.tick + storage.profile[1] end
  end
  local recent = p.phase == "sample" and { rectangles = p.chart and {} }
  for step = 1, budget do
    if p.phase == "sample" and p.cursor then
      p.sampled = p.sampled + 1
      local id = p.cursor
      local n = storage.nodes[id]
      p.cursor = n.next
      if id == p.last then p.cursor = nil end
      if not sample(p, n.entity, recent, id) then forget(id, n) end
    elseif p.phase == "sample" then
      p.grid, p.styles, p.chunks = nil, nil, nil
      p.phase = "chart"
    elseif p.phase == "chart" and p.jobs[p.index] then
      chart(p.jobs[p.index])
      p.index = p.index + 1
    elseif p.phase == "chart" then
      p.job_count, p.jobs = #p.jobs, nil
      p.phase = p.mark and "rank" or "done"
      p.index = 1
      if p.mark then p.group_key = next(p.groups) end
      if p.mark and p.nests then p.phase = "reserve" end
    elseif p.phase == "reserve" then
      local nest = p.nests[p.index]
      if nest then
        Groups.reserve(p, nest)
        p.index = p.index + 1
      else
        p.phase, p.index, p.nests, p.nest_heaps = "rank", 1, nil, nil
      end
    elseif p.phase == "rank" and p.group_key then
      p.ranked = p.ranked + 1
      Groups.rank(p, p.groups[p.group_key])
      p.group_key = next(p.groups, p.group_key)
    elseif p.phase == "rank" then
      p.groups, p.heaps = nil, nil
      p.phase = "represent"
    elseif p.phase == "represent" and p.members[p.index] then
      Groups.represent(p, p.members[p.index])
      p.index = p.index + 1
    elseif p.phase == "represent" then
      p.members = nil
      p.phase, p.index, p.tag_key = "prune", 1, next(storage.tags)
    elseif p.phase == "prune" and p.tag_key then
      p.pruned = p.pruned + 1
      local k = p.tag_key
      p.tag_key = next(storage.tags, k)
      if not p.wanted[k] or not p.wanted[k].entity or not storage.tags[k].marker.valid then
        Markers.destroy(storage.tags[k])
        storage.tags[k] = nil
      end
    elseif p.phase == "prune" then
      p.phase = "markers"
    elseif p.phase == "markers" and p.order[p.index] then
      local key = p.order[p.index]
      apply_marker(p, key, p.wanted[key])
      p.index = p.index + 1
    else
      if p.mark then
        storage.group_centres, storage.membership = p.centres, p.membership
        storage.marker_stats = {
          bugs = p.grouped_bugs,
          hidden = p.hidden_groups + p.hidden_individuals,
          hidden_groups = p.hidden_groups,
          hidden_individuals = p.hidden_individuals,
          tick = game.tick,
          hidden_by_bucket = p.hidden_by_bucket,
        }
      end
      storage.last_update = game.tick
      storage.pass = nil
      if Rules.option("debug") then log("Bug Manager completed pass at " .. game.tick) end
      return
    end
  end
end

return Tracker
