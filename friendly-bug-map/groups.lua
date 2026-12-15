local Text = require("ui-text")
local L = Text.get
-- Each pass samples a finite population in registry order. The grid indexes
-- anchors, not members. Anchors in a partition are at least D tiles apart.
local Rules = require("rules")
local Display = require("display")

local Groups = {}

local function distance(a, b)
  local x, y = a.x - b.x, a.y - b.y
  return x * x + y * y
end

local function bin(part, x, y)
  return part .. "/" .. x .. "/" .. y
end

function Groups.begin(p)
  p.groups, p.grid, p.members, p.membership, p.heaps = {}, {}, {}, {}, {}
  p.centres = {}
  p.candidates, p.grouped_bugs = 0, 0
  p.radius = Rules.option("cell")
  p.styles = {}
  p.hidden_groups, p.hidden_individuals = 0, 0
  p.hidden_by_bucket = {}
end

local function nearest(p, part, e, pos, old)
  local r = p.radius
  -- A small release margin retains membership through jitter at the edge.
  if old and p.groups[old] and distance(pos, p.groups[old].anchor) <= (r * 1.125) ^ 2 then
    return old
  end
  local bx, by = math.floor(pos.x / r), math.floor(pos.y / r)
  local best, score
  for x = bx - 1, bx + 1 do
    for y = by - 1, by + 1 do
      local anchors = p.grid[bin(part, x, y)]
      if anchors then
        for _, key in ipairs(anchors) do
          local d = distance(pos, p.groups[key].anchor)
          if d <= r * r and (not best or d < score or (d == score and key < best)) then
            best, score = key, d
          end
        end
      end
    end
  end
  if best then return best end
  local key = old
  local previous = key and storage.group_centres and storage.group_centres[key]
  local reuse = previous and not p.groups[key] and distance(pos, previous) <= (r * 1.125) ^ 2
  if previous and not reuse and not p.groups[key] then
    local record = storage.tags[key]
    local node = record and storage.nodes[record.representative]
    local representative = node and node.entity
    reuse = representative
      and representative.valid
      and representative.surface == e.surface
      and representative.force == e.force
      and distance(pos, representative.position) <= r * r
  end
  if not reuse then
    storage.group_serial = (storage.group_serial or 0) + 1
    key = part .. "/g" .. storage.group_serial
  end
  local cell = bin(part, bx, by)
  p.grid[cell] = p.grid[cell] or {}
  table.insert(p.grid[cell], key)
  return key
end

function Groups.sample(p, e, f, recent, pos, surface, index)
  local style = p.styles[index]
  if not style then
    style = Display.style(f)
    p.styles[index] = style
  end
  if not style.group and style.icon_min > 1 and e.type == "unit" then return end
  local x, y = math.floor(pos.x / 32), math.floor(pos.y / 32)
  local last = recent[index]
  if not last then
    last = {}
    recent[index] = last
  end
  if last.surface ~= recent.surface or last.x ~= x or last.y ~= y then
    last.surface, last.x, last.y = recent.surface, x, y
    last.charted = f.is_chunk_charted(surface, { x, y })
  end
  if not last.charted then return end
  if last.routes ~= recent.routes or last.prototype ~= recent.prototype or last.partition_surface ~= recent.surface then
    local entity_type = e.type
    last.kind = entity_type == "unit" and "bug" or entity_type == "unit-spawner" and "nest" or "turret"
    last.bucket = index .. "/" .. recent.surface
    last.part = last.bucket .. "/" .. e.force.index .. "/" .. last.kind
    last.routes, last.prototype, last.partition_surface = recent.routes, recent.prototype, recent.surface
  end
  local bucket, kind, part = last.bucket, last.kind, last.part
  local id = e.unit_number
  local member = part .. "/" .. id
  local key = member
  if style.group then
    key = nearest(p, part, e, pos, storage.membership and storage.membership[member])
    p.membership[member] = key
    if kind == "bug" then p.grouped_bugs = p.grouped_bugs + 1 end
  end
  local m = p.groups[key]
  if not m then
    m = {
      key = key,
      bucket = bucket,
      anchor = pos,
      sum_x = 0,
      sum_y = 0,
      count = 0,
      priority = id,
      force = f.index,
      surface = e.surface.index,
      source = e.force.name,
      kind = kind,
      species = e.name,
      group = style.group,
      style = style,
    }
    p.groups[key] = m
    p.candidates = p.candidates + 1
    if kind == "nest" and style.reserve > 0 then
      p.nests = p.nests or {}
      p.nests[#p.nests + 1] = m
    end
  end
  m.sum_x, m.sum_y = m.sum_x + pos.x, m.sum_y + pos.y
  m.count = m.count + 1
  if style.preset == "Balanced" and kind == "bug" then
    local family = last.family
    if last.family_name ~= recent.prototype then
      local name = recent.prototype
      family = Rules.family(name)
      if family == "other" then
        if name:find("%f[%a]biter%f[%A]") then family = "biters"
        elseif name:find("%f[%a]spitter%f[%A]") then family = "spitters" end
      end
      last.family, last.family_name = family, name
    end
    m.families = m.families or {}
    m.families[family] = (m.families[family] or 0) + 1
  elseif style.preset == "Detailed" then
    local name = recent.prototype
    m.types = m.types or {}
    m.types[name] = (m.types[name] or 0) + 1
  end
  m.priority = math.min(m.priority, id)
  if m.species ~= e.name then m.species = "Mixed" end
  if style.group then
    p.members[#p.members + 1] = { group = m, entity = e, pos = pos, id = id }
  else
    m.entity, m.pos, m.representative = e, pos, id
    p.members[#p.members + 1] = m
  end
end

-- Worst selected group at the heap root. Maintain the top cap incrementally.
local function worse(a, b)
  if a.reserved ~= b.reserved then return b.reserved == true end
  return a.count < b.count or (a.count == b.count and a.priority > b.priority)
end

local function keep_best(heap, limit, m)
  if #heap < limit then
    local i = #heap + 1
    while i > 1 do
      local parent = math.floor(i / 2)
      if not worse(m, heap[parent]) then break end
      heap[i] = heap[parent]
      i = parent
    end
    heap[i] = m
    return nil
  else
    local removed = heap[1]
    if not worse(removed, m) then return m end
    local i = 1
    while 2 * i <= #heap do
      local child = 2 * i
      if child < #heap and worse(heap[child + 1], heap[child]) then child = child + 1 end
      if not worse(heap[child], m) then break end
      heap[i] = heap[child]
      i = child
    end
    heap[i] = m
    return removed
  end
end

function Groups.reserve(p, m)
  p.nest_heaps = p.nest_heaps or {}
  local heap = p.nest_heaps[m.bucket] or {}
  p.nest_heaps[m.bucket] = heap
  -- Every entry in this heap is a nest. Compare candidates on equal terms.
  m.reserved = true
  local removed = keep_best(heap, m.style.reserve, m)
  if removed then removed.reserved = nil end
end

function Groups.rank(p, m)
  if m.group then p.centres[m.key] = { x = m.sum_x / m.count, y = m.sum_y / m.count } end
  if m.kind == "bug" and m.count < m.style.icon_min then return end
  local heap = p.heaps[m.bucket] or {}
  p.heaps[m.bucket] = heap
  local removed = keep_best(heap, m.style.cap, m)
  if removed then
    if m.group then p.hidden_groups = p.hidden_groups + 1 else p.hidden_individuals = p.hidden_individuals + 1 end
    p.hidden_by_bucket[m.bucket] = (p.hidden_by_bucket[m.bucket] or 0) + 1
    if removed == m then return end
    p.wanted[removed.key] = nil
  end
  p.wanted[m.key] = m
end

function Groups.represent(p, v)
  if v.group == false then
    if p.wanted[v.key] then
      if v.entity.valid then p.order[#p.order + 1] = v.key else v.entity = nil end
    end
    return
  end
  local m = v.group
  if not p.wanted[m.key] or not v.entity.valid then return end
  local delta_x = v.pos.x - m.sum_x / m.count
  local delta_y = v.pos.y - m.sum_y / m.count
  local score = delta_x ^ 2 + delta_y ^ 2
  local old = storage.tags[m.key]
  if old and old.representative == v.id then score = math.max(0, math.sqrt(score) - 2) ^ 2 end
  if not m.entity or score < m.score or (score == m.score and v.id < m.representative) then
    if not m.entity then table.insert(p.order, m.key) end
    m.entity, m.pos, m.score, m.representative = v.entity, v.pos, score, v.id
  end
end

local function breakdown(m)
  local best = {}
  for name, count in pairs(m.types) do
    local i = 1
    while best[i] and (count < m.types[best[i]] or (count == m.types[best[i]] and name > best[i])) do
      i = i + 1
    end
    if i <= 3 then
      table.insert(best, i, name)
      best[4] = nil
    end
  end
  local lines, remaining = {}, m.count
  for _, name in ipairs(best) do
    local prototype = prototypes.entity[name]
    lines[#lines + 1] = L("map-type", m.types[name], prototype and prototype.localised_name or name)
    remaining = remaining - m.types[name]
  end
  if remaining > 0 then lines[#lines + 1] = L("map-more", remaining) end
  return Text.join(lines, " · ")
end

function Groups.label(m, source_name, style)
  if m.kind == "bug" and m.count < style.label_min then return "" end
  if style.preset == "Minimal" then return L("map-tally", m.count) end
  if style.preset == "Balanced" and m.families then
    local parts = {}
    for _, key in ipairs({ "biters", "spitters", "other" }) do
      if m.families[key] then parts[#parts + 1] = L("map-" .. key, m.families[key]) end
    end
    return L("map-label", source_name, Text.join(parts, " · "))
  end
  if style.preset == "Detailed" and m.types then
    return L("map-label", source_name, L("count-" .. m.kind, m.count)), breakdown(m)
  end
  if style.preset == "Individual" then
    local prototype = prototypes.entity[m.species]
    return L("map-label", source_name, prototype and prototype.localised_name or m.species)
  end
  local parts = {}
  if style.count then
    parts[#parts + 1] = L("count-" .. m.kind, m.count)
  elseif m.kind ~= "bug" then
    parts[#parts + 1] = L("kind-" .. m.kind)
  end
  if style.kind then
    local prototype = prototypes.entity[m.species]
    parts[#parts + 1] = m.species == "Mixed" and L("mixed") or (prototype and prototype.localised_name or m.species)
  end
  local detail = Text.join(parts, " · ")
  if style.team then
    return detail ~= "" and L("map-label", source_name, detail) or source_name
  end
  return detail
end

return Groups
