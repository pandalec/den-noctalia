--!nonstrict
local M = {}

M.PANEL_ID = "pandale/den:main"

local HOME = noctalia.getenv("HOME") or ""

function M.shq(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

function M.age(created, now)
  now = now or os.time()
  local secs = math.max(0, now - (tonumber(created) or now))
  if secs >= 86400 then
    return string.format("%dd", math.floor(secs / 86400))
  elseif secs >= 3600 then
    return string.format("%dh", math.floor(secs / 3600))
  end
  return string.format("%dm", math.floor(secs / 60))
end

local function tidyCwd(cwd)
  if cwd == nil or cwd == "" then
    return ""
  end
  local path = cwd:gsub("^file://[^/]*", "")
  if HOME ~= "" then
    path = path:gsub("^" .. HOME:gsub("%W", "%%%0"), "~")
  end
  return path
end

function M.normalize(info)
  local labels = info.labels or {}
  local kind = info.kind or "other"
  local r = {
    name = info.name,
    attached = info.attached == true,
    viewer = info.viewed_from,
    created = tonumber(info.created) or 0,
    cwd = tidyCwd(info.cwd),
    kind = kind,
    display = info.display or info.name,
    remote = info.remote == true,
  }
  if kind == "tab" then
    local disp = info.display
    if disp == nil or disp == "" then
      disp = info.name:match(":(.+)$") or info.name
    end
    r.kind = "project"
    r.tool = disp
    r.key = info.name:match("^(.+):") or info.workspace or labels.workspace or info.name
    r.project = r.key:gsub("^%x%x%x%x%x%x%x%x%-", "")
    r.display = disp
  elseif kind == "workspace" then
    r.kind = "project"
    r.key = info.name
    r.project = info.display or info.name
  elseif kind == "ssh" then
    r.host = info.host or r.display
  end
  return r
end

function M.activateCmd(rec)
  if rec.tool == nil and rec.kind == "project" then
    return "den restore " .. M.shq(rec.name)
  end
  return "den focus " .. M.shq(rec.name)
end

function M.remoteActivateCmd(host, rec)
  if rec.tool == nil and rec.kind == "project" then
    return "den restore " .. M.shq(host .. "/" .. rec.name)
  end
  return "den focus " .. M.shq(host .. "/" .. rec.name)
end

function M.stateText(rec)
  if rec.viewer ~= nil and rec.viewer ~= "" then
    return "on " .. rec.viewer
  end
  return rec.attached and "attached" or "detached"
end

local function rank(rec)
  if rec.kind == "project" then
    return rec.tool == nil and 0 or 1
  end
  if rec.kind == "ssh" then
    return 2
  end
  return 3
end

function M.compare(a, b)
  local ra, rb = rank(a), rank(b)
  if ra ~= rb then
    return ra < rb
  end
  local ag = a.project or a.display or a.key or a.name or ""
  local bg = b.project or b.display or b.key or b.name or ""
  if ag ~= bg then
    return ag < bg
  end
  local ak = a.key or a.name or ""
  local bk = b.key or b.name or ""
  if ak ~= bk then
    return ak < bk
  end
  local ad = a.display or a.name or ""
  local bd = b.display or b.name or ""
  if ad ~= bd then
    return ad < bd
  end
  return (a.name or "") < (b.name or "")
end

function M.dirsFile()
  local dir = noctalia.pluginDataDir()
  if dir == nil or dir == "" then
    return nil
  end
  return dir .. "/dirs.txt"
end

function M.scanFoldersCmd(file)
  local f = M.shq(file)
  local tilde = [[awk -v h="$HOME" 'h != "" && $0 == h { next } ]]
    .. [[h != "" && index($0, h "/") == 1 { $0 = "~" substr($0, length(h) + 1) } { print }']]
  return "den dirs > " .. f .. ".raw && " .. tilde .. " " .. f .. ".raw > " .. f .. ".tmp && mv -f -- "
    .. f .. ".tmp " .. f .. "; rc=$?; rm -f -- " .. f .. ".raw " .. f .. ".tmp; exit $rc"
end

local RANK_AWK = [[awk 'BEGIN { q = tolower(ENVIRON["DEN_Q"]) } ]]
  .. [[{ t = tolower($0); b = t; sub(/.*\//, "", b); r = b; sub(/^\./, "", r); ]]
  .. [[if (t == q) s = 100000; else if (b == q || r == q) s = 90000 - length(t); ]]
  .. [[else if (index(b, q) == 1 || index(r, q) == 1) s = 80000 - length(t); ]]
  .. [[else if ((at = index(t, q)) > 0) s = 70000 - at * 10 - length(t); else s = 0; ]]
  .. [[if (s < 0) s = 0; printf "%06d%04d%s\n", s, 9999 - NR, $0 }']]

function M.searchFoldersCmd(file, query, fetch, rows)
  return "DEN_Q=" .. M.shq(query) .. " FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE= fzf --scheme=path --filter="
    .. M.shq(query) .. " < " .. M.shq(file) .. " | head -n " .. tostring(math.floor(fetch)) .. " | DEN_Q="
    .. M.shq(query) .. " " .. RANK_AWK .. " | LC_ALL=C sort -r | head -n " .. tostring(math.floor(rows))
    .. " | cut -c11-"
end

function M.lines(text)
  local out = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    table.insert(out, line)
  end
  return out
end

function M.launchSessionCmd(dir)
  return "den open " .. M.shq(noctalia.expandPath(dir))
end

return M
