local root = arg[1] or "."
local failures = 0
local total = 0

local function loadSource(path)
  local file = assert(io.open(path, "r"))
  local source = file:read("*a")
  file:close()
  return assert(load(source, "@" .. path, "t", _G))()
end

local function eq(actual, expected, label)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
  end
end

local function ok(value, label)
  if not value then
    error(label or "expected a truthy value", 2)
  end
end

local function contains(text, needle, label)
  if string.find(text, needle, 1, true) == nil then
    error(string.format("%s: missing %q in %q", label or "text", needle, text), 2)
  end
end

local function test(name, fn)
  total = total + 1
  local good, err = xpcall(fn, debug.traceback)
  if good then
    io.write("ok ", tostring(total), " - ", name, "\n")
  else
    failures = failures + 1
    io.write("not ok ", tostring(total), " - ", name, "\n", tostring(err), "\n")
  end
end

local function trim(value)
  return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function fuzzyScore(pattern, text)
  local at = string.find(string.lower(text), string.lower(pattern), 1, true)
  if at ~= nil then
    return at
  end
  return nil
end

local function baseNoctalia()
  return {
    getenv = function(name)
      if name == "HOME" then
        return "/home/panda"
      end
      return nil
    end,
    expandPath = function(path)
      return path
    end,
    string = { trim = trim },
    fuzzyScore = fuzzyScore,
  }
end

_G.noctalia = baseNoctalia()
local shared = loadSource(root .. "/shared.luau")

local function readFile(path)
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  return data
end

local function writeFile(path, data)
  local file = assert(io.open(path, "wb"))
  file:write(data)
  file:close()
end

local function fileExists(path)
  local file = io.open(path, "rb")
  if file == nil then
    return false
  end
  file:close()
  return true
end

local function testShq(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function executeStatus(command)
  local good, _, code = os.execute(command)
  if type(good) == "number" then
    return good
  end
  if good then
    return 0
  end
  return tonumber(code) or 1
end

local function makeDir(path)
  eq(executeStatus("mkdir -p -- " .. testShq(path)), 0, "mkdir " .. path)
end

local function withTempDir(label, fn)
  local template = (os.getenv("TMPDIR") or "/tmp") .. "/den-noctalia-" .. label .. ".XXXXXXXX"
  local pipe = assert(io.popen("mktemp -d " .. testShq(template)))
  local path = pipe:read("*l")
  local good, _, code = pipe:close()
  if type(good) == "number" then
    eq(good, 0, "mktemp")
  else
    eq(code, 0, "mktemp")
  end
  ok(path ~= nil and path ~= "", "mktemp path")
  local passed, err = xpcall(function()
    fn(path)
  end, debug.traceback)
  executeStatus("rm -rf -- " .. testShq(path))
  if not passed then
    error(err, 0)
  end
end

local function runShell(command, env)
  local stdout = os.tmpname()
  local stderr = os.tmpname()
  local status = os.tmpname()
  local exports = {}
  for key, value in pairs(env or {}) do
    table.insert(exports, key .. "=" .. testShq(value))
  end
  table.sort(exports)
  local prefix = ""
  if #exports > 0 then
    prefix = "export " .. table.concat(exports, " ") .. "; "
  end
  local wrapped = "( " .. prefix .. command .. "\n) > " .. testShq(stdout) .. " 2> " .. testShq(stderr)
    .. "; printf '%s' \"$?\" > " .. testShq(status)
  eq(executeStatus(wrapped), 0, "shell wrapper")
  local result = {
    code = tonumber(readFile(status)),
    stdout = readFile(stdout),
    stderr = readFile(stderr),
  }
  os.remove(stdout)
  os.remove(stderr)
  os.remove(status)
  ok(result.code ~= nil, "shell exit status")
  return result
end

local function fakeDen(dir)
  local bin = dir .. "/bin"
  makeDir(bin)
  local fixture = dir .. "/fixture.txt"
  local log = dir .. "/den.log"
  writeFile(bin .. "/den", [[#!/bin/sh
set -eu
printf '%s\n' "$1" >> "$DEN_TEST_LOG"
if [ "$1" != "dirs" ]; then
  exit 64
fi
cat "$DEN_TEST_FIXTURE"
exit "${DEN_TEST_EXIT:-0}"
]])
  eq(executeStatus("chmod +x " .. testShq(bin .. "/den")), 0, "chmod fake den")
  return {
    fixture = fixture,
    log = log,
    environment = function(exitCode, home)
      return {
        PATH = bin .. ":" .. (os.getenv("PATH") or "/usr/bin:/bin"),
        DEN_TEST_FIXTURE = fixture,
        DEN_TEST_LOG = log,
        DEN_TEST_EXIT = tostring(exitCode or 0),
        HOME = home or dir,
      }
    end,
  }
end

local function infos()
  return {
    {
      name = "aaaa1111-alpha:editor",
      kind = "tab",
      attached = true,
      created = 100,
      cwd = "file://pndpc/home/panda/alpha",
      display = "editor",
      workspace = "aaaa1111-alpha",
      labels = { kind = "tab", workspace = "aaaa1111-alpha", tab = "editor" },
    },
    {
      name = "aaaa1111-alpha",
      kind = "workspace",
      attached = true,
      created = 90,
      display = "alpha",
    },
    {
      name = "ssh-box",
      kind = "ssh",
      attached = false,
      created = 80,
      display = "box",
      host = "box",
    },
    {
      name = "bbbb2222-beta:remote-editor",
      kind = "tab",
      attached = false,
      created = 70,
      display = "remote-editor",
      host = "box",
      remote = true,
      workspace = "bbbb2222-beta",
      labels = { kind = "tab", workspace = "bbbb2222-beta", tab = "remote-editor" },
    },
    {
      name = "bbbb2222-beta",
      kind = "workspace",
      attached = false,
      created = 60,
      display = "beta",
      host = "box",
      remote = true,
    },
    {
      name = "scratch",
      kind = "other",
      attached = true,
      created = 50,
      display = "scratch",
      host = "box",
      remote = true,
    },
  }
end

test("uses the den plugin identity", function()
  eq(shared.PANEL_ID, "pandale/den:main", "panel id")
  local file = assert(io.open(root .. "/plugin.toml", "r"))
  local manifest = file:read("*a")
  file:close()
  contains(manifest, 'id = "pandale/den"', "plugin id")
  contains(manifest, 'name = "den"', "display name")
  contains(manifest, 'id = "den"', "widget id")
end)

test("normalizes a v2 workspace as a restorable group head", function()
  local rec = shared.normalize(infos()[2])
  eq(rec.kind, "project", "kind")
  eq(rec.key, "aaaa1111-alpha", "key")
  eq(rec.project, "alpha", "project")
  eq(rec.tool, nil, "tool")
  eq(shared.activateCmd(rec), "den restore 'aaaa1111-alpha'", "activation")
end)

test("normalizes a v2 tab with its display and explicit workspace", function()
  local rec = shared.normalize(infos()[1])
  eq(rec.kind, "project", "kind")
  eq(rec.tool, "editor", "tool")
  eq(rec.key, "aaaa1111-alpha", "key")
  eq(rec.project, "alpha", "project")
  eq(rec.display, "editor", "display")
  eq(rec.cwd, "~/alpha", "cwd")
  eq(shared.activateCmd(rec), "den focus 'aaaa1111-alpha:editor'", "activation")
end)

test("uses v2 labels when a tab name has no workspace prefix", function()
  local rec = shared.normalize({
    name = "renamed-tab",
    kind = "tab",
    attached = false,
    created = 1,
    display = "custom title",
    labels = { kind = "tab", workspace = "aaaa1111-alpha", tab = "editor" },
  })
  eq(rec.kind, "project", "kind")
  eq(rec.key, "aaaa1111-alpha", "key")
  eq(rec.tool, "custom title", "tool")
end)

test("prefers the tab name prefix over a slugged workspace label", function()
  local rec = shared.normalize({
    name = "my workspace:editor",
    kind = "tab",
    attached = true,
    created = 1,
    display = "editor",
    workspace = "my_workspace",
    labels = { kind = "tab", workspace = "my_workspace", tab = "editor" },
  })
  eq(rec.key, "my workspace", "group key")
end)

test("uses the remote discriminator instead of a host identity", function()
  local localSsh = shared.normalize(infos()[3])
  eq(localSsh.remote, false, "local host identity")
  local remoteWorkspace = shared.normalize(infos()[5])
  eq(remoteWorkspace.remote, true, "remote table row")
end)

test("restores remote workspace heads and focuses tabs", function()
  local workspace = { name = "aaaa1111-alpha", kind = "project" }
  local tab = { name = "aaaa1111-alpha:editor", kind = "project", tool = "editor" }
  eq(shared.remoteActivateCmd("box", workspace), "den restore 'box/aaaa1111-alpha'", "workspace")
  eq(shared.remoteActivateCmd("box", tab), "den focus 'box/aaaa1111-alpha:editor'", "tab")
end)

test("renders local, remote-viewed, and detached states", function()
  eq(shared.stateText({ attached = true }), "attached", "attached")
  eq(shared.stateText({ attached = false }), "detached", "detached")
  eq(shared.stateText({ attached = true, viewer = "notebook" }), "on notebook", "viewer")
end)

test("preserves shell quoting for session names", function()
  local rec = { name = "a'b", kind = "other" }
  eq(shared.activateCmd(rec), "den focus 'a'\\''b'", "quoting")
end)

local function serviceEnv(listInfos, options)
  options = options or {}
  local env = {
    lists = 0,
    streams = {},
    sleeps = {},
    published = {},
    logs = {},
    events = {},
    pendingLists = {},
    values = {},
    watchers = {},
  }
  local mock = baseNoctalia()
  mock.state = {
    set = function(key, value)
      env.values[key] = value
    end,
    get = function(key)
      return env.values[key]
    end,
    watch = function(key, callback)
      env.watchers[key] = callback
    end,
  }
  mock.json = {
    decode = function(raw)
      if raw == "list" then
        return listInfos
      end
      return env.events[raw]
    end,
    encode = function(payload)
      table.insert(env.published, payload)
      return "encoded"
    end,
  }
  mock.runAsync = function(cmd, callback)
    if cmd == "den list -j" then
      env.lists = env.lists + 1
      local result = { exitCode = 0, stdout = "list", stderr = "" }
      if options.deferLists then
        table.insert(env.pendingLists, { callback = callback, result = result })
      elseif callback ~= nil then
        callback(result)
      end
      return true
    end
    if string.sub(cmd, 1, 6) == "sleep " then
      table.insert(env.sleeps, { cmd = cmd, callback = callback })
      return true
    end
    error("unexpected command: " .. cmd)
  end
  mock.runStream = function(cmd, callback)
    table.insert(env.streams, { cmd = cmd, callback = callback })
    return true
  end
  mock.log = function(message)
    table.insert(env.logs, message)
  end
  package.loaded["./shared.luau"] = {
    normalize = shared.normalize,
    compare = shared.compare,
    shq = shared.shq,
    dirsFile = function()
      return nil
    end,
  }
  _G.noctalia = mock
  loadSource(root .. "/service.luau")
  env.emit = function(raw, event)
    env.events[raw] = event
    env.streams[#env.streams].callback(raw)
  end
  env.finishNextList = function()
    local pending = table.remove(env.pendingLists, 1)
    ok(pending ~= nil, "no pending list")
    pending.callback(pending.result)
  end
  return env
end

local function servicePublished()
  local env = serviceEnv(infos())
  eq(env.lists, 1, "initial snapshots")
  eq(#env.published, 1, "published snapshots")
  eq(env.values["den.data"], "encoded", "state key")
  return env.published[1]
end

test("service normalizes, buckets, sorts and publishes v2 records", function()
  local data = servicePublished()
  eq(#data.locals, 3, "local count")
  eq(data.locals[1].name, "aaaa1111-alpha", "local head")
  eq(data.locals[1].tool, nil, "local head kind")
  eq(data.locals[2].name, "aaaa1111-alpha:editor", "local tab")
  eq(data.locals[3].name, "ssh-box", "local ssh")
  eq(#data.remotes.box.sessions, 3, "remote count")
  eq(data.remotes.box.sessions[1].name, "bbbb2222-beta", "remote head")
  eq(data.remotes.box.sessions[2].name, "bbbb2222-beta:remote-editor", "remote tab")
  eq(data.remotes.box.sessions[3].name, "scratch", "remote other")
end)

test("coalesces events while a snapshot is running", function()
  local env = serviceEnv(infos(), { deferLists = true })
  eq(env.lists, 1, "initial list")
  env.emit("one", { type = "session-updated", seq = 1, session = "aaaa1111-alpha" })
  env.emit("two", { type = "screen-opened", seq = 2, session = "aaaa1111-alpha" })
  eq(env.lists, 1, "lists while busy")
  env.finishNextList()
  eq(env.lists, 2, "coalesced follow-up")
  eq(#env.published, 1, "publications before follow-up")
  env.finishNextList()
  eq(#env.published, 2, "publications after follow-up")
  eq(#env.pendingLists, 0, "pending lists")
end)

test("starts the event stream with an explicit resume point", function()
  local env = serviceEnv({})
  eq(env.lists, 1, "initial snapshots")
  eq(#env.streams, 1, "streams")
  contains(env.streams[1].cmd, "den events --json --since 0", "stream command")
end)

test("resumes after the last seen event sequence", function()
  local env = serviceEnv({})
  env.emit("update", { type = "session-updated", seq = 7, session = "aaaa1111-alpha" })
  eq(env.lists, 2, "snapshots after update")
  env.streams[1].callback("__den_events_exited__")
  env.streams[1].callback("__den_events_exited__")
  eq(#env.sleeps, 1, "reconnect delays")
  env.sleeps[1].callback()
  eq(#env.streams, 2, "streams after reconnect")
  contains(env.streams[2].cmd, "--since 7", "resume sequence")
end)

test("resyncs on screen changes and event gaps", function()
  local env = serviceEnv({})
  env.emit("status", { type = "status-changed", seq = 4, session = "aaaa1111-alpha", status = "working" })
  eq(env.lists, 1, "status must not force a snapshot")
  env.emit("screen", { type = "screen-opened", seq = 5, session = "aaaa1111-alpha" })
  eq(env.lists, 2, "screen snapshot")
  env.emit("gap", { type = "gap", seq = 6, last_contiguous = 5 })
  eq(env.lists, 3, "gap snapshot")
end)

test("rewinds the resume sequence after a daemon epoch gap", function()
  local env = serviceEnv({})
  env.emit("old", { type = "session-updated", seq = 40, session = "aaaa1111-alpha" })
  env.streams[1].callback("__den_events_exited__")
  env.sleeps[1].callback()
  contains(env.streams[2].cmd, "--since 40", "old epoch resume")
  env.emit("gap", { type = "gap", seq = 3, last_contiguous = 2 })
  env.emit("started", { type = "daemon-started", seq = 1 })
  env.emit("new", { type = "session-updated", seq = 2, session = "aaaa1111-alpha" })
  env.streams[2].callback("__den_events_exited__")
  eq(#env.sleeps, 2, "reconnect delays")
  env.sleeps[2].callback()
  eq(#env.streams, 3, "streams after epoch reconnect")
  contains(env.streams[3].cmd, "--since 2", "new epoch resume")
end)

local function uiNode(kind)
  return function(props, children)
    return { kind = kind, props = props or {}, children = children or {} }
  end
end

local function panelEnv(data)
  local env = { commands = {}, renders = {}, closes = 0, values = { ["den.data"] = "data" } }
  local mock = baseNoctalia()
  mock.state = {
    get = function(key)
      return env.values[key]
    end,
    set = function(key, value)
      env.values[key] = value
    end,
    watch = function() end,
  }
  mock.json = {
    decode = function(raw)
      if raw == "data" then
        return data
      end
      return nil
    end,
  }
  mock.runAsync = function(cmd)
    table.insert(env.commands, cmd)
    return true
  end
  mock.pluginDataDir = function()
    return nil
  end
  mock.fileExists = function()
    return false
  end
  mock.fileInfo = function()
    return nil
  end
  mock.commandExists = function()
    return false
  end
  _G.noctalia = mock
  _G.ui = {
    column = uiNode("column"),
    row = uiNode("row"),
    box = uiNode("box"),
    label = uiNode("label"),
    glyph = uiNode("glyph"),
    image = uiNode("image"),
    separator = uiNode("separator"),
    spacer = uiNode("spacer"),
    progress = uiNode("progress"),
    button = uiNode("button"),
    graph = uiNode("graph"),
    input = uiNode("input"),
    select = uiNode("select"),
    slider = uiNode("slider"),
    toggle = uiNode("toggle"),
    scroll = uiNode("scroll"),
  }
  _G.panel = {
    render = function(tree)
      table.insert(env.renders, tree)
    end,
    close = function()
      env.closes = env.closes + 1
    end,
  }
  package.loaded["./shared.luau"] = shared
  loadSource(root .. "/panel.luau")
  return env
end

local function panelText(env)
  local rows = {}
  local function walk(node)
    if node.kind == "label" then
      table.insert(rows, tostring(node.props.text or ""))
    end
    for _, child in ipairs(node.children or {}) do
      walk(child)
    end
  end
  walk(env.renders[#env.renders])
  return table.concat(rows, "\n")
end

local function panelTreeRows(env)
  local rows = {}
  local function walk(node)
    if node.kind == "row" then
      for _, child in ipairs(node.children or {}) do
        if child.kind == "image" then
          table.insert(rows, { row = node, image = child })
          break
        end
      end
    end
    for _, child in ipairs(node.children or {}) do
      walk(child)
    end
  end
  walk(env.renders[#env.renders])
  return rows
end

local function eqTreeRow(rows, index, name, width)
  local entry = rows[index]
  ok(entry ~= nil, "missing tree row " .. tostring(index))
  local label = "tree row " .. tostring(index)
  eq(entry.image.props.path, "assets/tree/" .. name .. ".png", label .. " path")
  eq(entry.image.props.width, width, label .. " image width")
  eq(entry.image.props.height, 28, label .. " image height")
  eq(entry.image.props.fit, "stretch", label .. " fit")
  eq(entry.row.props.height, 28, label .. " row height")
  eq(entry.row.props.padding, 0, label .. " row padding")
  eq(entry.row.props.gap, 6, label .. " row gap")
end

test("panel renders current local and remote v2 records", function()
  local env = panelEnv(servicePublished())
  onOpen("")
  local text = panelText(env)
  contains(text, "alpha", "local workspace")
  contains(text, "editor", "local tab")
  contains(text, "beta", "remote workspace")
  contains(text, "remote-editor", "remote tab")
end)

test("panel uses one workspaces header", function()
  local env = panelEnv(servicePublished())
  onOpen("")
  local text = panelText(env)
  contains(text, "Workspaces", "panel header")
  eq(string.find(text, "WORKSPACES", 1, true) == nil, true, "duplicate subheader")
  eq(string.find(text, "Sessions", 1, true) == nil, true, "old header")
end)

test("panel filters remote groups and other remote sessions", function()
  local env = panelEnv(servicePublished())
  onOpen("")
  onFilterQuery("remote-editor")
  local text = panelText(env)
  contains(text, "remote-editor", "matching remote tab")
  eq(string.find(text, "scratch", 1, true) == nil, true, "nonmatching remote other")
  eq(string.find(text, "alpha", 1, true) == nil, true, "nonmatching local workspace")
end)

test("panel draws connected image trees with fixed row geometry", function()
  local env = panelEnv(servicePublished())
  onOpen("")
  local rows = panelTreeRows(env)
  eq(#rows, 6, "tree image count")
  eqTreeRow(rows, 1, "top-start", 24)
  eqTreeRow(rows, 2, "child-end", 40)
  eqTreeRow(rows, 3, "top-only", 24)
  eqTreeRow(rows, 4, "top-start", 24)
  eqTreeRow(rows, 5, "child-middle", 40)
  eqTreeRow(rows, 6, "top-end", 24)

  local alignedRows, stretchColumns = 0, 0
  local function walk(node)
    if node.kind == "row" and node.props.height == 28 then
      alignedRows = alignedRows + 1
    end
    if node.kind == "column" and node.props.align == "stretch" then
      stretchColumns = stretchColumns + 1
      eq(node.props.gap, 0, "tree column gap")
    end
    for _, child in ipairs(node.children or {}) do
      walk(child)
    end
  end
  walk(env.renders[#env.renders])
  eq(alignedRows, 14, "aligned name, cwd, and metadata rows")
  eq(stretchColumns, 7, "tree columns")
end)

test("panel recomputes tree segments after filtering", function()
  local env = panelEnv(servicePublished())
  onOpen("")
  onFilterQuery("remote-editor")
  local rows = panelTreeRows(env)
  eq(#rows, 2, "filtered tree image count")
  eqTreeRow(rows, 1, "top-start", 24)
  eqTreeRow(rows, 2, "child-end", 40)
end)

test("panel connects consecutive workspace groups", function()
  local data = servicePublished()
  local secondHead = shared.normalize({
    name = "cccc3333-gamma",
    kind = "workspace",
    attached = true,
    created = 40,
    display = "gamma",
  })
  local secondTab = shared.normalize({
    name = "cccc3333-gamma:shell",
    kind = "tab",
    attached = true,
    created = 30,
    display = "shell",
    workspace = "cccc3333-gamma",
    labels = { kind = "tab", workspace = "cccc3333-gamma", tab = "shell" },
  })
  data.locals = { data.locals[1], data.locals[2], secondHead, secondTab }
  data.remotes = {}
  local env = panelEnv(data)
  onOpen("")
  local rows = panelTreeRows(env)
  eq(#rows, 4, "consecutive group image count")
  eqTreeRow(rows, 1, "top-start", 24)
  eqTreeRow(rows, 2, "child-middle", 40)
  eqTreeRow(rows, 3, "top-middle", 24)
  eqTreeRow(rows, 4, "child-end", 40)
end)

test("tree PNG assets have sharp dimensions", function()
  local expected = {
    { "top-start.png", 96 },
    { "top-middle.png", 96 },
    { "top-end.png", 96 },
    { "top-only.png", 96 },
    { "child-middle.png", 160 },
    { "child-end.png", 160 },
  }
  for _, entry in ipairs(expected) do
    local file = assert(io.open(root .. "/assets/tree/" .. entry[1], "rb"))
    local header = file:read(24)
    file:close()
    eq(header:sub(1, 8), string.char(137, 80, 78, 71, 13, 10, 26, 10), entry[1] .. " signature")
    eq(header:sub(13, 16), "IHDR", entry[1] .. " header")
    local function uint32(offset)
      local a, b, c, d = header:byte(offset, offset + 3)
      return ((a * 256 + b) * 256 + c) * 256 + d
    end
    eq(uint32(17), entry[2], entry[1] .. " width")
    eq(uint32(21), 112, entry[1] .. " height")
  end
end)

test("panel enter restores a remote workspace", function()
  local data = servicePublished()
  local env = panelEnv({ locals = {}, remotes = data.remotes })
  onOpen("")
  onFilterSubmit("")
  eq(env.commands[1], "den restore 'box/bbbb2222-beta'", "remote activation")
end)

test("panel enter activates a local workspace with restore", function()
  local data = servicePublished()
  local locals = {}
  for _, rec in ipairs(data.locals) do
    if rec.kind ~= "ssh" then
      table.insert(locals, rec)
    end
  end
  local env = panelEnv({ locals = locals, remotes = {} })
  onOpen("")
  onFilterSubmit("")
  eq(env.commands[1], "den restore 'aaaa1111-alpha'", "local activation")
end)

local function launcherEnv(data)
  local env = { commands = {}, results = nil }
  local mock = baseNoctalia()
  mock.state = {
    get = function()
      return "data"
    end,
  }
  mock.json = {
    decode = function()
      return data
    end,
  }
  mock.pluginDataDir = function()
    return nil
  end
  mock.runAsync = function(cmd)
    table.insert(env.commands, cmd)
    return true
  end
  _G.noctalia = mock
  _G.launcher = {
    setResults = function(_, rows)
      env.results = rows
    end,
  }
  package.loaded["./shared.luau"] = shared
  loadSource(root .. "/launcher.luau")
  return env
end

local function launcherRow(env, id)
  for _, row in ipairs(env.results or {}) do
    if row.id == id then
      return row
    end
  end
  return nil
end

test("launcher lists workspace heads but not their tabs", function()
  local env = launcherEnv(servicePublished())
  onQuery("")
  ok(launcherRow(env, "session:aaaa1111-alpha") ~= nil, "workspace row")
  eq(launcherRow(env, "session:aaaa1111-alpha:editor"), nil, "tab row")
  ok(launcherRow(env, "session:ssh-box") ~= nil, "ssh row")
end)

test("launcher restores a workspace head", function()
  local env = launcherEnv(servicePublished())
  onQuery("")
  onActivate("session:aaaa1111-alpha")
  eq(env.commands[1], "den restore 'aaaa1111-alpha'", "launcher activation")
end)

local function widgetEnv(data)
  local env = {}
  local mock = baseNoctalia()
  mock.state = {
    get = function(key)
      eq(key, "den.data", "widget state key")
      return "data"
    end,
    watch = function(key, callback)
      env.watchKey = key
      env.watchCallback = callback
    end,
  }
  mock.json = {
    decode = function()
      return data
    end,
  }
  mock.setUpdateInterval = function(ms)
    env.interval = ms
  end
  mock.togglePanel = function(id)
    env.panel = id
  end
  _G.noctalia = mock
  _G.barWidget = {
    setGlyph = function(value)
      env.glyph = value
    end,
    setText = function(value)
      env.text = value
    end,
    setTooltip = function(value)
      env.tooltip = value
    end,
  }
  package.loaded["./shared.luau"] = shared
  loadSource(root .. "/widget.luau")
  return env
end

test("widget renders service data and opens the renamed panel", function()
  local env = widgetEnv(servicePublished())
  eq(env.watchKey, "den.data", "widget watch key")
  update()
  eq(env.interval, 30000, "update interval")
  eq(env.glyph, "terminal", "glyph")
  eq(env.text, "6", "session count")
  eq(#env.tooltip, 6, "tooltip rows")
  eq(env.tooltip[1].key, "alpha", "tooltip title")
  eq(env.tooltip[1].value, "attached", "tooltip state")
  eq(env.tooltip[4].key, "box/beta", "remote tooltip row")
  onClick()
  eq(env.panel, "pandale/den:main", "panel toggle")
end)

test("catalog and plugin versions are synchronized", function()
  local plugin = readFile(root .. "/plugin.toml")
  local catalog = readFile(root .. "/../catalog.toml")
  local pluginVersion = plugin:match('version%s*=%s*"([^"]+)"')
  local catalogVersion = catalog:match('version%s*=%s*"([^"]+)"')
  ok(pluginVersion ~= nil, "plugin version")
  ok(catalogVersion ~= nil, "catalog version")
  eq(pluginVersion, catalogVersion, "version metadata")
end)

test("folder scan handles hostile real temporary paths", function()
  withTempDir("scan-hostile", function(dir)
    local fake = fakeDen(dir)
    local home = dir .. "/home with spaces 'single' \"double\" $dollar `backtick` [glob] * ?"
    local homeChild = home .. "/alpha space"
    local project = dir .. "/project with spaces 'single' \"double\" $dollar `backtick` [glob] * ? -leading"
    local leading = dir .. "/-leading"
    local output = dir .. "/output with spaces 'single' \"double\" $dollar `backtick` [glob] * ? -leading"
    makeDir(homeChild)
    makeDir(project)
    makeDir(leading)
    makeDir(output)
    local file = output .. "/dirs.txt"
    writeFile(fake.fixture, table.concat({ home, homeChild, project, leading }, "\n") .. "\n")
    local result = runShell(shared.scanFoldersCmd(file), fake.environment(0, home))
    eq(result.code, 0, result.stderr)
    eq(readFile(file), table.concat({ "~/alpha space", project, leading }, "\n") .. "\n", "scanned folders")
    eq(fileExists(file .. ".raw"), false, "raw cleanup")
    eq(fileExists(file .. ".tmp"), false, "temporary cleanup")
    contains(readFile(fake.log), "dirs", "fake den invocation")
  end)
end)

test("folder scan accepts a leading-dash relative output path", function()
  withTempDir("scan-leading", function(dir)
    local fake = fakeDen(dir)
    local home = dir .. "/home"
    local listed = dir .. "/-leading-folder"
    makeDir(home)
    makeDir(listed)
    writeFile(fake.fixture, listed .. "\n")
    local result = runShell("cd " .. testShq(dir) .. "; " .. shared.scanFoldersCmd("-dirs.txt"), fake.environment(0, home))
    eq(result.code, 0, result.stderr)
    eq(readFile(dir .. "/-dirs.txt"), listed .. "\n", "leading-dash scan")
    eq(fileExists(dir .. "/-dirs.txt.raw"), false, "raw cleanup")
    eq(fileExists(dir .. "/-dirs.txt.tmp"), false, "temporary cleanup")
  end)
end)

test("folder search handles hostile real paths and queries", function()
  withTempDir("search-hostile", function(dir)
    local names = {
      "alpha space",
      "quote's \"double\"",
      "$dollar",
      "`backtick`",
      "[glob]*?",
      "-leading",
    }
    local entries = {}
    for index, name in ipairs(names) do
      entries[index] = dir .. "/" .. name
      makeDir(entries[index])
    end
    local file = dir .. "/dirs.txt"
    writeFile(file, table.concat(entries, "\n") .. "\n")
    local queries = {
      { "alpha space", entries[1] },
      { "quote's", entries[2] },
      { '"double"', entries[2] },
      { "$dollar", entries[3] },
      { "`backtick`", entries[4] },
      { "[glob]*?", entries[5] },
      { "-leading", entries[6] },
    }
    for _, entry in ipairs(queries) do
      local result = runShell(shared.searchFoldersCmd(file, entry[1], 30, 10), { LC_ALL = "C" })
      eq(result.code, 0, result.stderr)
      contains(result.stdout, entry[2], "query " .. entry[1])
    end
  end)
end)

test("folder search accepts a leading-dash relative input path", function()
  withTempDir("search-leading", function(dir)
    writeFile(dir .. "/-dirs.txt", "-leading-folder\n")
    local result = runShell(
      "cd " .. testShq(dir) .. "; " .. shared.searchFoldersCmd("-dirs.txt", "-leading", 30, 6),
      { LC_ALL = "C" }
    )
    eq(result.code, 0, result.stderr)
    eq(result.stdout, "-leading-folder\n", "leading-dash search")
  end)
end)

test("folder search does not evaluate hostile query shell syntax", function()
  withTempDir("search-injection", function(dir)
    local folder = dir .. "/alpha"
    makeDir(folder)
    local file = dir .. "/dirs.txt"
    writeFile(file, folder .. "\n")
    local markers = {
      dir .. "/dollar-was-executed",
      dir .. "/backtick-was-executed",
      dir .. "/quote-was-executed",
    }
    local queries = {
      "$(touch " .. markers[1] .. ")",
      "`touch " .. markers[2] .. "`",
      "'; touch " .. markers[3] .. "; #",
    }
    for index, query in ipairs(queries) do
      local result = runShell(shared.searchFoldersCmd(file, query, 30, 6), { LC_ALL = "C" })
      eq(result.code, 0, result.stderr)
      eq(fileExists(markers[index]), false, "shell injection marker " .. tostring(index))
    end
  end)
end)

test("folder scan failure removes stale raw and temporary files", function()
  withTempDir("scan-failure", function(dir)
    local fake = fakeDen(dir)
    local file = dir .. "/dirs.txt"
    writeFile(file .. ".raw", "stale raw\n")
    writeFile(file .. ".tmp", "stale temporary\n")
    writeFile(fake.fixture, "new-folder\n")
    local result = runShell(shared.scanFoldersCmd(file), fake.environment(42, dir))
    eq(result.code, 42, "scan failure status")
    eq(fileExists(file .. ".raw"), false, "stale raw cleanup")
    eq(fileExists(file .. ".tmp"), false, "stale temporary cleanup")
    eq(fileExists(file), false, "stale temporary output became a result")
    contains(readFile(fake.log), "dirs", "fake den invocation")
  end)
end)

test("widget tooltip has unified local-only rows", function()
  local env = widgetEnv({
    locals = { { name = "alpha", display = "alpha", attached = true } },
    remotes = {},
  })
  update()
  eq(env.text, "1", "local-only count")
  eq(type(env.tooltip), "table", "local-only tooltip")
  eq(#env.tooltip, 1, "local-only rows")
  eq(env.tooltip[1].key, "alpha", "local-only row")
end)

test("widget tooltip has unified remote-only rows grouped by host", function()
  local env = widgetEnv({
    locals = {},
    remotes = {
      box = {
        sessions = {
          { name = "beta", display = "beta", attached = false },
          { name = "beta:editor", display = "editor", attached = true },
        },
      },
    },
  })
  update()
  eq(env.text, "2", "remote-only count")
  eq(type(env.tooltip), "table", "remote-only tooltip must not be empty text")
  ok(env.tooltip ~= "No running sessions", "remote-only empty message")
  eq(#env.tooltip, 2, "remote-only rows")
  eq(env.tooltip[1].key, "box/beta", "remote workspace row")
  eq(env.tooltip[2].key, "box/editor", "remote tab row")
end)

test("widget tooltip has unified mixed rows sorted into host groups", function()
  local env = widgetEnv({
    locals = { { name = "alpha", display = "alpha", attached = true } },
    remotes = {
      zeta = { sessions = { { name = "gamma", display = "gamma", attached = true } } },
      box = {
        sessions = {
          { name = "beta", display = "beta", attached = false },
          { name = "beta:editor", display = "editor", attached = true },
        },
      },
    },
  })
  update()
  eq(env.text, "4", "mixed count")
  eq(type(env.tooltip), "table", "mixed tooltip")
  eq(#env.tooltip, 4, "mixed rows")
  eq(env.tooltip[1].key, "alpha", "mixed local row")
  eq(env.tooltip[2].key, "box/beta", "first host group")
  eq(env.tooltip[3].key, "box/editor", "first host second row")
  eq(env.tooltip[4].key, "zeta/gamma", "second host group")
end)

test("widget tooltip keeps the empty state", function()
  local env = widgetEnv({ locals = {}, remotes = {} })
  update()
  eq(env.text, "0", "empty count")
  eq(env.tooltip, "No running sessions", "empty tooltip")
end)

io.write(string.format("%d tests, %d failures\n", total, failures))
if failures > 0 then
  os.exit(1)
end
