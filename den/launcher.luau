--!nonstrict
local shared = require("./shared.luau")

local function decode(raw)
  local value, err = noctalia.json.decode(raw)
  if value ~= nil and type(value) == "table" then
    return value
  end
  return nil
end

local function sessionRows(data, text)
  local rows = {}
  local recs = (data and data.locals) or {}
  for _, rec in ipairs(recs) do
    if rec.tool == nil then
      if text == "" or noctalia.fuzzyScore(text, rec.display) ~= nil then
        local subtitle = shared.stateText(rec) .. " - " .. shared.age(rec.created)
        if rec.cwd ~= nil and rec.cwd ~= "" then
          subtitle = subtitle .. "  " .. rec.cwd
        end
        table.insert(rows, {
          id = "session:" .. rec.name,
          title = rec.display,
          subtitle = subtitle,
          glyph = "terminal",
        })
        if #rows >= 6 then
          break
        end
      end
    end
  end
  return rows
end

local FOLDER_ROWS = 6
local FOLDER_FETCH = 30

local function folderRows(dirs)
  local rows = {}
  for i, dir in ipairs(dirs) do
    if i > FOLDER_ROWS then
      break
    end
    table.insert(rows, {
      id = "folder:" .. dir,
      title = dir,
      subtitle = "open workspace",
      glyph = "folder",
    })
  end
  return rows
end

local busy = false
local latest = nil

local function runFolders()
  local job = latest
  if job == nil or busy then
    return
  end
  busy = true
  local started = noctalia.runAsync(shared.searchFoldersCmd(job.file, job.text, FOLDER_FETCH, FOLDER_ROWS), function(res)
    busy = false
    if latest ~= job then
      runFolders()
      return
    end
    latest = nil
    local rows = job.rows
    for _, r in ipairs(folderRows(shared.lines(res and res.stdout))) do
      table.insert(rows, r)
    end
    launcher.setResults(job.query, rows)
  end, 3000)
  if not started then
    busy = false
  end
end

function onQuery(query)
  local text = noctalia.string.trim(query)
  local data = decode(noctalia.state.get("den.data") or "")
  local rows = sessionRows(data, text)
  local file = shared.dirsFile()
  if text == "" or file == nil or not noctalia.fileExists(file) then
    latest = nil
    launcher.setResults(query, rows)
    return
  end
  latest = { query = query, text = text, file = file, rows = rows }
  runFolders()
end

local function recordByName(name)
  local data = decode(noctalia.state.get("den.data") or "")
  for _, rec in ipairs((data and data.locals) or {}) do
    if rec.name == name then
      return rec
    end
  end
  return nil
end

function onActivate(id)
  local session = id:match("^session:(.+)$")
  if session then
    local rec = recordByName(session)
    if rec ~= nil then
      noctalia.runAsync(shared.activateCmd(rec))
      return
    end
    noctalia.runAsync("den focus " .. shared.shq(session))
    return
  end
  local dir = id:match("^folder:(.+)$")
  if dir then
    noctalia.runAsync(shared.launchSessionCmd(dir))
  end
end
