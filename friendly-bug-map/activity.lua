local Text = require("ui-text")
local L = Text.get
local Activity = {}

function Activity.log(p, action, subject)
  local entries = storage.activity or {}
  storage.activity = entries
  table.insert(
    entries,
    1,
    L(
      "activity-entry",
      math.floor(game.tick / 60),
      p and p.name or L("activity-system"),
      L("activity-" .. action),
      subject
    )
  )
  if #entries > 24 then table.remove(entries) end
end

function Activity.recent()
  local entries = storage.activity or {}
  if #entries == 0 then return L("activity-empty") end
  return Text.join(entries, "\n")
end

return Activity
