data:extend {
  {
    type = "custom-input",
    name = "fbm-open-config",
    key_sequence = "",
  },
}

for i, action in ipairs(require("map-icons").actions) do
  data:extend {
    {
      type = "sprite",
      name = "fbm-map-" .. action,
      filename = "__friendly-bug-map__/graphics/map-orders.png",
      size = 64,
      x = (i - 1) * 64,
      flags = { "gui-icon" },
    },
  }
end

for i, key in ipairs({ "priority", "area" }) do
  data:extend {
    {
      type = "sprite",
      name = "fbm-map-" .. key,
      filename = "__friendly-bug-map__/graphics/objectives.png",
      size = 64,
      x = (i - 1) * 64,
      flags = { "gui-icon" },
    },
  }
end

local biter_icon = "__base__/graphics/icons/small-biter.png"
local target_selection = {
  border_color = { 1, 0.4, 0.15 },
  mode = { "any-entity" },
  cursor_box_type = "entity",
}
local order_selection = {
  border_color = { 0.3, 0.9, 1 },
  mode = { "any-tile" },
  cursor_box_type = "entity",
}
local traitor_selection = {
  border_color = { 1, 0.35, 0.1 },
  mode = { "any-entity" },
  entity_type_filters = { "unit" },
  cursor_box_type = "entity",
}
data:extend {
  {
    type = "selection-tool",
    name = "fbm-target-picker",
    icon = biter_icon,
    flags = { "only-in-cursor", "not-stackable", "spawnable" },
    hidden = true,
    stack_size = 1,
    skip_fog_of_war = true,
    select = target_selection,
    alt_select = target_selection,
  },
  {
    type = "selection-tool",
    name = "fbm-order-picker",
    icon = biter_icon,
    flags = { "only-in-cursor", "not-stackable", "spawnable" },
    hidden = true,
    stack_size = 1,
    skip_fog_of_war = true,
    select = order_selection,
    alt_select = order_selection,
  },
  {
    type = "selection-tool",
    name = "fbm-traitor-picker",
    icon = biter_icon,
    flags = { "only-in-cursor", "not-stackable", "spawnable" },
    hidden = true,
    stack_size = 1,
    skip_fog_of_war = true,
    select = traitor_selection,
    alt_select = traitor_selection,
  },
  {
    type = "sprite",
    name = "fbm-map-details-hidden",
    layers = {
      { filename = biter_icon, size = 64, flags = { "gui-icon" } },
      {
        filename = "__friendly-bug-map__/graphics/hidden-slash.png",
        size = 64,
        flags = { "gui-icon" },
      },
    },
  },
  {
    type = "shortcut",
    name = "fbm-bug-tracker",
    action = "lua",
    localised_description = { "bug-manager.shortcut-help" },
    icon = biter_icon,
    icon_size = 64,
    small_icon = biter_icon,
    small_icon_size = 64,
  },
}
