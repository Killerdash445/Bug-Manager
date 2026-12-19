local UI = require("ui-controls")
local L = require("ui-text").get
local Routing = require("navigation-settings")
local Activity = require("activity")
local Plan = require("order-plan")
local Combat = {}

local personalities = {
  "native",
  "balanced",
  "aggressive",
  "cautious",
  "territorial",
  "coordinated",
  "guerrilla",
  "defensive",
  "overwhelming",
  "protective",
}
local fields = {
  { "personality", personalities },
  { "assault", { "default", "defences", "intercept", "nests" } },
  { "guard", { "default", "intercept", "defences" } },
  { "risk", { "preset", "early", "steady", "never" } },
  { "refill", { "rule", "manual", "off" } },
}

local function label(box, name)
  local el = box.add { type = "label", name = name }
  el.style.single_line = false
  el.style.horizontally_squashable = true
  el.style.maximal_width = 420
  return el
end

function Combat.build(admin)
  local box = admin.add { type = "frame", name = "combat", direction = "vertical" }
  box.style.horizontally_stretchable = true
  label(box, "scope").caption = L("hint-combat")
  local team = UI.add(box, "team", { type = "drop-down", items = {}, tooltip = L("routing-team") })
  team.style.horizontally_stretchable = true
  label(box, "status")
  local grid = box.add { type = "table", name = "fields", column_count = 2 }
  grid.style.horizontally_stretchable = true
  grid.style.horizontal_spacing = 14
  for _, field in ipairs(fields) do
    local key, names = field[1], field[2]
    local items = {}
    for i, name in ipairs(names) do
      items[i] = L("combat-" .. name)
    end
    local tip = L("combat-" .. key .. "-hint")
    grid.add { type = "label", name = key .. "_label", caption = L("combat-" .. key), tooltip = tip }
    local el = UI.add(grid, key, { type = "drop-down", items = items, tooltip = tip })
    el.style.minimal_width = 195
    el.style.horizontally_stretchable = true
  end
  UI.add(box, "breach", {
    type = "checkbox",
    caption = L("combat-breach"),
    state = false,
    tooltip = L("combat-breach-hint"),
  })
  label(box, "description")
  local actions = box.add { type = "flow", name = "actions" }
  UI.add(actions, "apply_combat", { type = "button", style = "confirm_button" })
  UI.add(actions, "reset_combat", { type = "button", caption = L("combat-reset") })
end

local function load(box, force)
  local profile = Plan.profile(force.name)
  for _, field in ipairs(fields) do
    local key, names = field[1], field[2]
    local index = 1
    for i, name in ipairs(names) do
      if profile and profile[key] == name then index = i end
    end
    box.fields[key].selected_index = index
  end
  box.breach.state = profile and profile.breach or false
  box.tags = { index = force.index, rules = storage.revision, version = storage.combat_revision }
end

local function choices(box)
  local draft = { breach = box.breach.state }
  for _, field in ipairs(fields) do
    local key = field[1]
    draft[key] = field[2][box.fields[key].selected_index]
    if not draft[key] then return end
  end
  if draft.personality == "native" then draft.breach = false end
  return draft
end

function Combat.refresh(box)
  if box.team.tags.rules ~= storage.revision then
    Routing.teams(box.team)
    local tags = box.team.tags
    tags.rules = storage.revision
    box.team.tags = tags
  end
  local name = UI.selected(box.team)
  local force = name and Routing.source(name)
  for _, el in pairs(box.children) do
    el.visible = force ~= nil or el == box.status or el == box.scope
  end
  if not force then
    box.status.caption = L("routing-empty")
    return
  end
  if box.tags.index ~= force.index then load(box, force) end
  local draft = choices(box)
  if not draft then return end
  local active = draft.personality ~= "native"
  local stale = box.tags.rules ~= storage.revision or box.tags.version ~= storage.combat_revision
  local saved = Plan.profile(name)
  box.status.caption =
    L("combat-current", L("combat-" .. (saved and saved.personality or "native")))
  local missing = not storage.tactical_combat
  for _, field in ipairs(fields) do
    local key = field[1]
    box.fields[key].enabled = key == "personality" or active and not missing
  end
  box.breach.enabled = active and not missing
  local button = box.actions.apply_combat
  button.enabled = not stale and (not missing or not active and saved ~= nil)
  button.caption = L(box.tags.review and "combat-confirm" or "combat-review")
  if stale then
    box.description.caption = L("combat-stale")
  elseif missing then
    box.description.caption = L("combat-missing")
  elseif box.tags.review then
    box.description.caption = L(
      "combat-verify",
      name,
      L("combat-" .. draft.personality),
      L(draft.breach and "combat-walls" or "combat-safe")
    )
  else
    box.description.caption = L("combat-tip-" .. draft.personality)
  end
end

function Combat.event(p, box, el, event)
  if not p.admin or not box.visible then return end
  local ev = defines.events
  if el == box.team or el == box.actions.reset_combat then
    box.tags = {}
    return true
  end
  local tags = box.tags
  if el.parent == box.fields or el == box.breach then
    tags.review = nil
    box.tags = tags
    return true
  end
  if el ~= box.actions.apply_combat or event.name ~= ev.on_gui_click then return end
  local name = UI.selected(box.team)
  local force = name and Routing.source(name)
  if
    not force
    or force.index ~= tags.index
    or tags.rules ~= storage.revision
    or tags.version ~= storage.combat_revision
  then
    return true
  end
  local draft = choices(box)
  if not draft or draft.personality ~= "native" and not storage.tactical_combat then return true end
  if tags.review then
    for key, value in pairs(draft) do
      if tags.review[key] ~= value then tags.review = nil end
      if not tags.review then break end
    end
  end
  if not tags.review then
    tags.review = draft
    box.tags = tags
    return true
  end
  draft.force = force
  storage.combat_profiles[force.index] = draft.personality ~= "native" and draft or nil
  storage.combat_revision = storage.combat_revision + 1
  Activity.log(p, "combat", L("routing-saved", name, L("combat-" .. draft.personality)))
  load(box, force)
  return true
end

return Combat
