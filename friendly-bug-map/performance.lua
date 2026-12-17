local Text = require("ui-text")
local L = Text.get
local definitions = require("options")
local Editor = require("gui")
local Performance = {}
local presets = definitions[1][3]

local function current()
  local result = {}
  for i = 1, 5 do
    result[i] = settings.global["fbm-" .. definitions[i][1]].value
  end
  result[6] = storage.max_deployments
  return result
end

function Performance.custom(box)
  box.fields.visible = presets[box.choice.selected_index] == "Custom"
end

function Performance.load(box, defaults)
  local values = current()
  box.tags = { snapshot = values }
  for i, name in ipairs(presets) do
    if name == (defaults and definitions[1][2] or values[1]) then box.choice.selected_index = i end
  end
  for i = 2, 5 do
    local key, default = table.unpack(definitions[i])
    box.fields[key].text = tostring(defaults and default or values[i])
  end
  box.capacity.deployments.text = tostring(defaults and 64 or values[6])
  Performance.custom(box)
end

function Performance.build(box, add)
  local labels = {}
  for i, name in ipairs(presets) do
    labels[i] = { "string-mod-setting.fbm-preset-" .. name }
  end
  add(
    box,
    "choice",
    { type = "drop-down", items = labels, tooltip = { "mod-setting-description.fbm-preset" } }
  )
  local grid = box.add { type = "table", name = "fields", column_count = 2 }
  grid.style.horizontal_spacing = 16
  for i = 2, 5 do
    local key, _, low, high = table.unpack(definitions[i])
    grid.add {
      type = "label",
      caption = { "mod-setting-name.fbm-" .. key },
      tooltip = { "mod-setting-description.fbm-" .. key },
    }
    grid.add {
      type = "textfield",
      name = key,
      numeric = true,
      tooltip = L("orders-bounds", low, high),
    }.style.width =
      108
  end
  local cap = box.add { type = "flow", name = "capacity" }
  cap.add { type = "label", caption = L("deployments"), tooltip = L("deploy-help") }
  local count =
    cap.add { type = "textfield", name = "deployments", numeric = true, tooltip = L("deploy-help") }
  count.style.width = 88
  local bar = box.add { type = "flow" }
  for _, key in ipairs({ "reload", "defaults", "save_perf" }) do
    add(bar, key, { type = "button", caption = L("nav-" .. key), tooltip = L("hint-" .. key) })
  end
  bar.save_perf.style = "confirm_button"
end

function Performance.save(p, box)
  if not p.admin then return end
  local saved = box.tags.snapshot
  if not Text.same(current(), saved) then return L("perf-stale") end
  local preset = presets[box.choice.selected_index]
  if not preset then return L("perf-stale") end
  local values = { preset }
  for i = 2, 5 do
    local key, _, low, high = table.unpack(definitions[i])
    local value = tonumber(box.fields[key].text)
    if not value or value % 1 ~= 0 or value < low or value > high then
      return L("orders-bad-value", { "mod-setting-name.fbm-" .. key }, low, high)
    end
    values[i] = value
  end
  local max = tonumber(box.capacity.deployments.text)
  if not max or max % 1 ~= 0 or max < 1 or max > 64 then
    return L("orders-bad-value", L("deployments"), 1, 64)
  end
  values[6] = max
  if not Text.same(saved, values) then
    storage.max_deployments = max
    for i = 1, 5 do
      local value = values[i]
      if value ~= saved[i] then
        local key = "fbm-" .. definitions[i][1]
        storage.approved_settings[key] = value
        settings.global[key] = { value = value }
      end
    end
    Editor.changed()
  end
  Performance.load(box)
  return L("perf-saved")
end

return Performance
