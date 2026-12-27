--!nonstrict
local shared = require("./shared.luau")

local raw = noctalia.state.get("den.data")

local function count(data)
  local n = 0
  for _ in ipairs((data and data.locals) or {}) do
    n = n + 1
  end
  local remotes = (data and data.remotes) or {}
  for _, info in pairs(remotes) do
    for _ in ipairs(info.sessions or {}) do
      n = n + 1
    end
  end
  return n
end

local function render()
  local data = nil
  if raw ~= nil then
    local value, err = noctalia.json.decode(raw)
    if value ~= nil and type(value) == "table" then
      data = value
    end
  end
  local n = count(data)
  barWidget.setGlyph("terminal")
  barWidget.setText(tostring(n))
  local rows = {}
  for _, rec in ipairs((data and data.locals) or {}) do
    table.insert(rows, { key = rec.display, value = shared.stateText(rec) })
  end
  barWidget.setTooltip(#rows > 0 and rows or "No running sessions")
end

noctalia.state.watch("den.data", function(value)
  raw = value
  render()
end)

function update()
  noctalia.setUpdateInterval(30000)
  render()
end

function onClick()
  noctalia.togglePanel(shared.PANEL_ID)
end
