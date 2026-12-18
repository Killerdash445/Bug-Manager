local Text = require("ui-text")
local UI = {}

function UI.add(parent, action, spec)
  spec.name = action
  spec.tags = { fbm_quick = action }
  return parent.add(spec)
end

function UI.choices(menu, keys, labels, signatures)
  signatures = signatures or labels
  local saved = menu.tags
  local previous = saved.keys or {}
  if Text.same(keys, previous) and Text.same(signatures, saved.signatures) then return end
  local selected = previous[menu.selected_index]
  local index = 1
  for i, k in ipairs(keys) do
    if k == selected then index = i end
  end
  menu.items = labels
  menu.selected_index = #keys > 0 and index or 0
  menu.tags = { fbm_quick = saved.fbm_quick, keys = keys, signatures = signatures }
end

function UI.selected(menu)
  return (menu.tags.keys or {})[menu.selected_index]
end

return UI
