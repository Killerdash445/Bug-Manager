local Text = require("ui-text")
local L = Text.get
local Editor = {}

local limits = { "icon_min", "label_min", "nest_slots", "team_cap" }
local identity = { "prefix", "colour" }

local function form(parent, name, fields, numeric)
  local box = parent.add { type = "flow", name = name, direction = "vertical" }
  box.style.horizontally_stretchable = true
  box.style.vertical_spacing = 6
  local grid = box.add { type = "table", name = "fields", column_count = 2 }
  grid.style.horizontally_stretchable = true
  grid.style.vertical_spacing = 5
  for _, key in ipairs(fields) do
    local hint = L(key .. "-hint")
    local label = grid.add { type = "label", caption = L(key), tooltip = hint }
    label.style.horizontally_stretchable = true
    local input = grid.add { type = "textfield", name = key, numeric = numeric, tooltip = hint }
    input.style.width = 144
  end
  box.add {
    type = "button",
    caption = L("apply-" .. name),
    name = "apply_" .. name,
    tooltip = L("apply-" .. name .. "-help"),
    tags = { fbm_quick = "apply_" .. name },
  }.style.horizontally_stretchable =
    true
end

function Editor.add_limits(options)
  form(options, "limits", limits, true)
end
function Editor.add_identity(options)
  form(options, "identity", identity, false)
end

local function values(pref, source)
  if source == nil then
    return {
      tostring(pref.icon_min or 1),
      tostring(pref.label_min or 1),
      tostring(pref.nest_slots or 0),
      tostring(pref.team_cap or 0),
    }
  end
  local id = pref.identities and pref.identities[source] or {}
  return { id.prefix or "", id.colour or "" }
end

local function inputs(box, fields)
  local result = {}
  for i, key in ipairs(fields) do
    result[i] = box.fields[key].text
  end
  return result
end

local function restore(box, fields, force, source, saved)
  for i, key in ipairs(fields) do
    box.fields[key].text = saved[i]
  end
  box.tags = { force = force.index, source = source, saved = saved }
end

local function sync(box, fields, force, source, pref)
  local draft, saved = box.tags, values(pref, source)
  if
    draft.force ~= force.index
    or draft.source ~= source
    or (not Text.same(draft.saved, saved) and Text.same(inputs(box, fields), draft.saved))
  then
    restore(box, fields, force, source, saved)
  end
end

local function restore_name(field, force, source, saved)
  field.text = saved
  field.tags = { force = force.index, source = source, saved = saved }
end

function Editor.refresh(options, force, source, pref)
  sync(options.limits, limits, force, nil, pref)
  sync(options.identity, identity, force, source or "", pref)
  local field = options.alias_row.alias_field
  local draft, saved = field.tags, pref.aliases[source] or ""
  if
    draft.force ~= force.index
    or draft.source ~= source
    or (draft.saved ~= saved and field.text == draft.saved)
  then
    restore_name(field, force, source, saved)
  end
  field.enabled = source ~= nil and source ~= ""
  options.alias_row.apply_alias.enabled = field.enabled
  options.identity.enabled = field.enabled
end

function Editor.pending(options)
  local field = options.alias_row.alias_field
  local draft = options.identity
  return field.tags.saved ~= nil
    and (field.tags.saved ~= field.text or not Text.same(inputs(draft, identity), draft.tags.saved))
end

local function valid_label(value, limit)
  local _, length = value:gsub("[^\128-\191]", "")
  return length <= limit and not value:find("[%c%[%]]")
end

local function apply_name(p, field, source, pref)
  local draft, saved = field.tags, pref.aliases[source] or ""
  if draft.force ~= p.force.index or draft.source ~= source or draft.saved ~= saved then
    restore_name(field, p.force, source, saved)
    p.print(L("alias-changed"))
    return
  end
  local name = field.text:match("^%s*(.-)%s*$")
  if not valid_label(name, 64) then
    p.print(L("alias-error"))
    return
  end
  restore_name(field, p.force, source, name)
  if name == saved then return end
  pref.aliases[source] = name ~= "" and name or nil
  return "labels"
end

function Editor.apply(p, options, source, pref, action)
  local editing_limits = action == "apply_limits"
  if not editing_limits and (not source or source == "") then return end
  if action == "apply_alias" then
    return apply_name(p, options.alias_row.alias_field, source, pref)
  end
  local box, fields = options.identity, identity
  if editing_limits then
    box, fields, source = options.limits, limits, nil
  end
  local saved, draft = values(pref, source), box.tags
  if
    draft.force ~= p.force.index
    or draft.source ~= source
    or not Text.same(draft.saved, saved)
  then
    restore(box, fields, p.force, source, saved)
    p.print(L("style-stale"))
    return
  end
  local entered = inputs(box, fields)
  local change
  if editing_limits then
    local icon, label, slots = tonumber(entered[1]), tonumber(entered[2]), tonumber(entered[3])
    if
      not icon
      or not label
      or not slots
      or icon % 1 ~= 0
      or label % 1 ~= 0
      or slots % 1 ~= 0
      or icon < 1
      or icon > 1000000
      or label < 1
      or label > 1000000
      or slots < 0
      or slots > 2048
    then
      p.print(L("limits-error"))
      return
    end
    local cap = tonumber(entered[4])
    if not cap or cap % 1 ~= 0 or cap < 0 or cap > 2048 then
      p.print(L("cap-error"))
      return
    end
    if
      icon ~= (pref.icon_min or 1)
      or slots ~= (pref.nest_slots or 0)
      or cap ~= (pref.team_cap or 0)
    then
      change = "markers"
    elseif label ~= (pref.label_min or 1) then
      change = "labels"
    end
    pref.icon_min, pref.label_min, pref.nest_slots = icon, label, slots
    pref.team_cap = cap > 0 and cap or nil
  else
    local prefix = entered[1]:match("^%s*(.-)%s*$")
    local colour = entered[2]:match("^%s*(.-)%s*$"):upper()
    if not valid_label(prefix, 12) or (colour ~= "" and not colour:match("^#%x%x%x%x%x%x$")) then
      p.print(L("identity-error"))
      return
    end
    if prefix ~= saved[1] or colour ~= saved[2] then
      pref.identities = pref.identities or {}
      pref.identities[source] = (prefix ~= "" or colour ~= "")
          and {
            prefix = prefix ~= "" and prefix or nil,
            colour = colour ~= "" and colour or nil,
          }
        or nil
      change = "labels"
    end
  end
  restore(box, fields, p.force, source, values(pref, source))
  return change
end

return Editor
