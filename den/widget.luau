--!nonstrict
local shared = require("./shared.luau")

local raw = noctalia.state.get("den.data")

local function render()
  local data = nil
  if raw ~= nil then
    local value, err = noctalia.json.decode(raw)
    if value ~= nil and type(value) == "table" then
      data = value
    end
  end
  local rows = {}
  for _, rec in ipairs((data and data.locals) or {}) do
    table.insert(rows, { key = rec.display, value = shared.stateText(rec) })
  end
  local remotes = (data and data.remotes) or {}
  local hosts = {}
  for host in pairs(remotes) do
    table.insert(hosts, host)
  end
  table.sort(hosts)
  for _, host in ipairs(hosts) do
    for _, rec in ipairs(remotes[host].sessions or {}) do
      table.insert(rows, { key = host .. "/" .. rec.display, value = shared.stateText(rec) })
    end
  end
  barWidget.setGlyph("terminal")
  barWidget.setText(tostring(#rows))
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
