local Icons = {}
Icons.actions = { "idle", "attack", "defend", "patrol", "move", "gather", "escort" }

for _, action in ipairs(Icons.actions) do
  Icons[action] = "[img=fbm-map-" .. action .. "]"
end

return Icons
