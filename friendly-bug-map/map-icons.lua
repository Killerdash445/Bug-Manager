local Icons = {}
Icons.actions = { "idle", "attack", "defend", "patrol", "move", "gather", "escort" }

for _, action in ipairs(Icons.actions) do
  Icons[action] = "[img=fbm-map-" .. action .. "]"
end

Icons.priority = "[img=fbm-map-priority]"
Icons.area = "[img=fbm-map-area]"

function Icons.order(action)
  return { "", Icons[action], " ", { "bug-manager.orders-" .. action } }
end

return Icons
