--!nonstrict
local shared = require("./shared.luau")

local data = nil
local isOpen = false
local view = "list"
local newQuery = ""
local folderHits = {}
local folderHitsQuery = nil
local submitPending = false
local scanFailed = false
local inputRev = 0
local filterQuery = ""
local filterRev = 0
local activationTargets = {}
local activationHosts = {}


local function decode(raw)
  local value, err = noctalia.json.decode(raw)
  if value ~= nil and type(value) == "table" then
    return value
  end
  return nil
end

noctalia.state.watch("den.data", function(raw)
  local d = decode(raw)
  if d ~= nil then
    data = d
    if isOpen and view == "list" then
      render()
    end
  end
end)

local function activateLocal(rec)
  noctalia.runAsync(shared.activateCmd(rec))
  panel.close()
end

local function openRemote(host, rec)
  noctalia.runAsync(shared.remoteActivateCmd(host, rec))
  panel.close()
end

local function launchSession(dir)
  noctalia.runAsync(shared.launchSessionCmd(dir))
end

local FOLDER_ROWS = 15
local FOLDER_FETCH = 60

local searchBusy = false
local fzfOk = nil
local dirsInfo = nil

local function refreshDirsInfo()
  local file = shared.dirsFile()
  dirsInfo = file ~= nil and noctalia.fileInfo(file) or nil
  if fzfOk == nil then
    fzfOk = noctalia.commandExists("fzf")
  end
end

local function folderSearch()
  if not isOpen or view ~= "new" then
    return
  end
  local q = noctalia.string.trim(newQuery)
  local file = shared.dirsFile()
  if q == "" or file == nil or not noctalia.fileExists(file) then
    folderHits = {}
    folderHitsQuery = q
    submitPending = false
    render()
    return
  end
  if searchBusy then
    return
  end
  searchBusy = true
  local started = noctalia.runAsync(shared.searchFoldersCmd(file, q, FOLDER_FETCH, FOLDER_ROWS), function(res)
    searchBusy = false
    if not isOpen or view ~= "new" then
      return
    end
    if q ~= noctalia.string.trim(newQuery) then
      folderSearch()
      return
    end
    folderHits = shared.lines(res and res.stdout)
    folderHitsQuery = q
    if submitPending then
      submitPending = false
      local top = folderHits[1]
      if top ~= nil then
        launchSession(top)
        panel.close()
        return
      end
    end
    render()
  end, 3000)
  if not started then
    searchBusy = false
  end
end

noctalia.state.watch("den.dirs", function(raw)
  scanFailed = type(raw) == "string" and raw:sub(1, 6) == "failed"
  if isOpen and view == "new" then
    refreshDirsInfo()
    folderSearch()
  end
end)

local function newSessionView()
  local rows = {}
  for _, dir in ipairs(folderHits) do
    local target = dir
    table.insert(rows, ui.row({ padding = 3, gap = 6, align = "center", onClick = function()
      launchSession(target)
      panel.close()
    end }, {
      ui.label({ text = target, color = "on_surface", fontSize = 12 }),
    }))
  end
  if #rows == 0 then
    local q = noctalia.string.trim(newQuery)
    local hint
    if fzfOk == false then
      hint = "fzf not found - the folder search needs it."
    elseif dirsInfo == nil then
      hint = scanFailed and "Folder scan failed - see the noctalia log." or "Scanning folders..."
    elseif dirsInfo.size == 0 then
      hint = "No folders found - den dirs returned nothing."
    elseif q == "" then
      hint = "Type to search..."
    elseif folderHitsQuery ~= q then
      hint = "Searching..."
    else
      hint = "No folders match."
    end
    table.insert(rows, ui.label({ text = hint, color = "on_surface_variant" }))
  end
  return ui.column({ flexGrow = 1, gap = 12 }, {
    ui.row({ align = "center", justify = "space_between", gap = 8 }, {
      ui.button({ glyph = "arrow-left", variant = "ghost", onClick = onBackClicked }),
      ui.label({ text = "New workspace", fontSize = 16, fontWeight = "bold", color = "on_surface", flexGrow = 1 }),
      ui.button({ glyph = "close", variant = "ghost", onClick = onCloseClicked }),
    }),
    ui.input({
      key = "newsession-" .. inputRev,
      focus = true,
      placeholder = "Search folders...",
      onChange = "onNewQuery",
      onSubmit = "onNewSubmit",
    }),
    ui.scroll({ flexGrow = 1, gap = 3 }, rows),
  })
end

local function metaLabel(rec)
  return ui.label({
    text = shared.stateText(rec) .. " - " .. shared.age(rec.created),
    color = rec.attached and "primary" or "on_surface_variant",
    fontSize = 12,
  })
end

local TREE_ROW_HEIGHT = 28

local function cell(node)
  return ui.row({ height = TREE_ROW_HEIGHT, padding = 0, align = "center" }, { node })
end

local function emptyCell()
  return cell(ui.label({ text = " ", fontSize = 12 }))
end

local function metaCell(rec)
  return cell(metaLabel(rec))
end

local function cwdCell(rec)
  return cell(ui.label({ text = rec.cwd or " ", color = "on_surface_variant", fontSize = 12 }))
end

local function treePosition(index, count)
  if count == 1 then
    return "only"
  end
  if index == 1 then
    return "first"
  end
  if index == count then
    return "last"
  end
  return "middle"
end

local function treeCell(depth, position, continues, display, onClick, opts)
  opts = opts or {}
  local hasPrevious = position == "middle" or position == "last"
  local hasNext = position == "middle" or position == "first"
  local above = depth > 0 or hasPrevious
  local below = hasNext or continues
  local name, width
  if depth == 0 then
    width = 24
    if above then
      name = below and "top-middle" or "top-end"
    else
      name = below and "top-start" or "top-only"
    end
  else
    width = 40
    name = below and "child-middle" or "child-end"
  end
  return ui.row({ height = TREE_ROW_HEIGHT, padding = 0, gap = 6, align = "center", onClick = onClick }, {
    ui.image({
      path = "assets/tree/" .. name .. ".png",
      width = width,
      height = TREE_ROW_HEIGHT,
      fit = "stretch",
    }),
    ui.label({
      text = display,
      color = opts.dim and "on_surface_variant" or "on_surface",
      fontWeight = opts.bold and "bold" or nil,
      fontSize = 12,
    }),
  })
end

local function tableSection(title, nameRows, cwdCells, metaCells)
  local columns = {
    ui.column({ gap = 0, align = "stretch" }, nameRows),
  }
  if cwdCells ~= nil then
    table.insert(columns, ui.column({ gap = 0, align = "stretch", flexGrow = 1 }, cwdCells))
  else
    table.insert(columns, ui.box({ flexGrow = 1 }))
  end
  table.insert(columns, ui.column({ gap = 0, align = "stretch" }, metaCells))
  local rows = {}
  if title ~= nil then
    table.insert(rows, ui.label({ text = title, fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
  end
  table.insert(rows, ui.row({ align = "stretch", gap = 10 }, columns))
  return ui.column({ gap = 4 }, rows)
end

local function matchesQuery(rec, query)
  if query == "" then
    return true
  end
  if noctalia.fuzzyScore(query, rec.display) ~= nil then
    return true
  end
  return rec.cwd ~= nil and noctalia.fuzzyScore(query, rec.cwd) ~= nil
end

local function groupMatches(g, query)
  if query == "" then
    return true
  end
  if g.top ~= nil and matchesQuery(g.top, query) then
    return true
  end
  for _, tool in ipairs(g.tools) do
    if noctalia.fuzzyScore(query, tool.display) ~= nil then
      return true
    end
    if g.top ~= nil and noctalia.fuzzyScore(query, g.top.display .. " " .. tool.display) ~= nil then
      return true
    end
  end
  return false
end

local function projectSection(recs)
  local groups, index = {}, {}
  for _, rec in ipairs(recs) do
    if rec.kind == "project" then
      local key = rec.key or rec.name
      local g = index[key]
      if g == nil then
        g = { display = rec.project or rec.display, top = nil, tools = {} }
        index[key] = g
        table.insert(groups, g)
      end
      if rec.tool ~= nil then
        table.insert(g.tools, rec)
      else
        g.top = rec
      end
    end
  end
  if #groups == 0 then
    return nil
  end

  local shownGroups = {}
  for _, g in ipairs(groups) do
    if groupMatches(g, filterQuery) then
      table.insert(shownGroups, g)
    end
  end

  local nameRows, cwdCells, metaCells = {}, {}, {}
  for gi, g in ipairs(shownGroups) do
    local head = g.top
    local click = head ~= nil and function() activateLocal(head) end or nil
    local position = treePosition(gi, #shownGroups)
    table.insert(nameRows, treeCell(0, position, #g.tools > 0, g.display, click, { bold = true }))
    if head ~= nil then
      table.insert(activationTargets, head)
      table.insert(cwdCells, cwdCell(head))
      table.insert(metaCells, metaCell(head))
    else
      table.insert(cwdCells, emptyCell())
      table.insert(metaCells, emptyCell())
    end

    for ti, tool in ipairs(g.tools) do
      local rec = tool
      local childPosition = treePosition(ti, #g.tools)
      local continues = gi < #shownGroups
      table.insert(nameRows, treeCell(1, childPosition, continues, rec.display, function() activateLocal(rec) end, { dim = true }))
      table.insert(activationTargets, rec)
      table.insert(cwdCells, emptyCell())
      table.insert(metaCells, metaCell(rec))
    end
  end
  if #nameRows == 0 then
    return nil
  end
  return tableSection(nil, nameRows, cwdCells, metaCells)
end

local function flatSection(title, recs, kind, onActivate)
  local matched = {}
  for _, rec in ipairs(recs) do
    if rec.kind == kind then
      table.insert(matched, rec)
    end
  end
  local shown = {}
  for _, target in ipairs(matched) do
    if matchesQuery(target, filterQuery) then
      table.insert(shown, target)
    end
  end
  local nameRows, metaCells = {}, {}
  for i, target in ipairs(shown) do
    local position = treePosition(i, #shown)
    table.insert(nameRows, treeCell(0, position, false, target.display, function() onActivate(target) end, {}))
    table.insert(activationTargets, target)
    table.insert(metaCells, metaCell(target))
  end
  if #nameRows == 0 then
    return nil
  end
  return tableSection(title, nameRows, nil, metaCells)
end

local function remoteSection(host, info)
  local groups, index, others = {}, {}, {}
  for _, rec in ipairs(info.sessions or {}) do
    if rec.kind == "project" then
      local key = rec.key or rec.name
      local g = index[key]
      if g == nil then
        g = { display = rec.project or rec.display, top = nil, tools = {} }
        index[key] = g
        table.insert(groups, g)
      end
      if rec.tool ~= nil then
        table.insert(g.tools, rec)
      else
        g.top = rec
      end
    else
      table.insert(others, rec)
    end
  end

  local shownGroups, shownOthers = {}, {}
  for _, g in ipairs(groups) do
    if groupMatches(g, filterQuery) then
      table.insert(shownGroups, g)
    end
  end
  for _, rec in ipairs(others) do
    if matchesQuery(rec, filterQuery) then
      table.insert(shownOthers, rec)
    end
  end

  local nameRows, metaCells = {}, {}
  local total = #shownGroups + #shownOthers
  local n = 0
  for _, g in ipairs(shownGroups) do
    n = n + 1
    local head = g.top or g.tools[1]
    local position = treePosition(n, total)
    table.insert(nameRows, treeCell(0, position, #g.tools > 0, g.display, function() openRemote(host, head) end, { bold = true }))
    table.insert(activationTargets, head)
    activationHosts[head] = host
    table.insert(metaCells, g.top ~= nil and metaCell(g.top) or emptyCell())
    for ti, tool in ipairs(g.tools) do
      local rec = tool
      local childPosition = treePosition(ti, #g.tools)
      local continues = n < total
      table.insert(nameRows, treeCell(1, childPosition, continues, rec.display, function() openRemote(host, rec) end, { dim = true }))
      table.insert(activationTargets, rec)
      activationHosts[rec] = host
      table.insert(metaCells, metaCell(rec))
    end
  end
  for _, rec in ipairs(shownOthers) do
    n = n + 1
    local target = rec
    local position = treePosition(n, total)
    table.insert(nameRows, treeCell(0, position, false, target.display, function() openRemote(host, target) end, {}))
    table.insert(activationTargets, target)
    activationHosts[target] = host
    table.insert(metaCells, metaCell(target))
  end
  if #nameRows == 0 then
    return nil
  end
  return tableSection(host, nameRows, nil, metaCells)
end

function render()
  if view == "new" then
    panel.render(newSessionView())
    return
  end

  activationTargets = {}
  activationHosts = {}
  local recs = (data and data.locals) or {}
  local remotes = (data and data.remotes) or {}

  local body = {}

  local projects = projectSection(recs)
  if projects ~= nil then
    table.insert(body, projects)
  end

  local ssh = flatSection("SSH", recs, "ssh", activateLocal)
  if ssh ~= nil then
    table.insert(body, ssh)
  end

  local other = flatSection("OTHER", recs, "other", activateLocal)
  if other ~= nil then
    table.insert(body, other)
  end

  local names = {}
  for host in pairs(remotes) do
    table.insert(names, host)
  end
  table.sort(names)
  for _, host in ipairs(names) do
    local s = remoteSection(host, remotes[host])
    if s ~= nil then
      table.insert(body, s)
    end
  end

  if #body == 0 then
    if filterQuery ~= "" then
      table.insert(body, ui.label({ text = "No sessions match.", color = "on_surface_variant" }))
    else
      table.insert(body, ui.label({ text = "No running sessions.", color = "on_surface_variant" }))
    end
  end

  panel.render(ui.column({ flexGrow = 1, gap = 12 }, {
    ui.row({ align = "center", justify = "space_between", gap = 8 }, {
      ui.label({ text = "Workspaces", fontSize = 16, fontWeight = "bold", color = "on_surface", flexGrow = 1 }),
      ui.button({ glyph = "plus", variant = "ghost", onClick = onNewClicked }),
      ui.button({ glyph = "refresh", variant = "ghost", onClick = onRefreshClicked }),
      ui.button({ glyph = "close", variant = "ghost", onClick = onCloseClicked }),
    }),
    ui.input({
      key = "filter-" .. filterRev,
      focus = true,
      placeholder = "Filter - Enter activates the first row",
      onChange = "onFilterQuery",
      onSubmit = "onFilterSubmit",
    }),
    ui.scroll({ flexGrow = 1, gap = 14 }, body),
  }))
end

local function resetNewView()
  view = "new"
  newQuery = ""
  folderHits = {}
  folderHitsQuery = nil
  submitPending = false
  inputRev = inputRev + 1
  refreshDirsInfo()
end

function onNewClicked()
  resetNewView()
  render()
  onRefreshClicked()
end

function onBackClicked()
  view = "list"
  submitPending = false
  render()
end

function onNewQuery(value)
  newQuery = value or ""
  submitPending = false
  folderSearch()
end

function onNewSubmit(_value)
  if folderHitsQuery ~= noctalia.string.trim(newQuery) then
    submitPending = true
    return
  end
  local top = folderHits[1]
  if top ~= nil then
    launchSession(top)
    panel.close()
  end
end

function onRefreshClicked()
  noctalia.state.set("den.want", tostring(os.time()))
end

function onCloseClicked()
  panel.close()
end

function onFilterQuery(value)
  filterQuery = value or ""
  render()
end

function onFilterSubmit(_value)
  local best, bestScore = nil, nil
  for _, target in ipairs(activationTargets) do
    local s
    if filterQuery == "" then
      s = 1
    else
      s = noctalia.fuzzyScore(filterQuery, target.display)
      if target.project ~= nil and target.project ~= target.display then
        local s2 = noctalia.fuzzyScore(filterQuery, target.project .. " " .. target.display)
        if s2 ~= nil and (s == nil or s2 > s) then
          s = s2
        end
      end
      if target.cwd ~= nil and target.cwd ~= "" then
        local s3 = noctalia.fuzzyScore(filterQuery, target.cwd)
        if s3 ~= nil and (s == nil or s3 > s) then
          s = s3
        end
      end
    end
    if s ~= nil and (bestScore == nil or s > bestScore) then
      best, bestScore = target, s
    end
  end
  if best ~= nil then
    local host = activationHosts[best]
    if host ~= nil then
      openRemote(host, best)
    else
      activateLocal(best)
    end
  end
end

function onOpen(context)
  isOpen = true
  view = "list"
  if context == "new" then
    resetNewView()
  else
    filterQuery = ""
    filterRev = filterRev + 1
    data = decode(noctalia.state.get("den.data") or "") or data
  end
  render()
  onRefreshClicked()
end

function onClose()
  isOpen = false
  view = "list"
  submitPending = false
end
