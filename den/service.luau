--!nonstrict
local shared = require("./shared.luau")

local STREAM_MARK = "__den_events_exited__"

local localRecs = {}
local remotes = {}
local bump = 0
local snapshotBusy = false
local snapshotDirty = false
local lastSeq = 0
local reconnectPending = false

local function publish()
  bump = bump + 1
  local payload, err = noctalia.json.encode({ n = bump, locals = localRecs, remotes = remotes })
  if payload ~= nil then
    noctalia.state.set("den.data", payload)
  else
    noctalia.log("den: could not encode session state: " .. tostring(err or "unknown error"))
  end
end

local function snapshot()
  if snapshotBusy then
    snapshotDirty = true
    return
  end
  snapshotBusy = true
  local started = noctalia.runAsync("den list -j", function(res)
    snapshotBusy = false
    if res ~= nil and res.exitCode == 0 then
      local infos, err = noctalia.json.decode(res.stdout)
      if type(infos) == "table" then
        local nextLocals = {}
        local nextRemotes = {}
        for _, info in ipairs(infos) do
          if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            local rec = shared.normalize(info)
            if rec.remote then
              local host = info.host
              local bucket = nextRemotes[host]
              if bucket == nil then
                bucket = { sessions = {} }
                nextRemotes[host] = bucket
              end
              table.insert(bucket.sessions, rec)
            else
              table.insert(nextLocals, rec)
            end
          end
        end
        localRecs = nextLocals
        remotes = nextRemotes
        table.sort(localRecs, shared.compare)
        for _, bucket in pairs(remotes) do
          table.sort(bucket.sessions, shared.compare)
        end
        publish()
      else
        noctalia.log("den: invalid den list JSON: " .. tostring(err or "not an array"))
      end
    else
      noctalia.log("den: den list failed (exit " .. tostring(res and res.exitCode or "no result") .. "): "
        .. tostring(res and res.stderr or ""))
    end
    if snapshotDirty then
      snapshotDirty = false
      snapshot()
    end
  end, 30000)
  if not started then
    snapshotBusy = false
    noctalia.log("den: could not start den list")
    if snapshotDirty then
      snapshotDirty = false
      snapshot()
    end
  end
end

local function handleEvent(raw)
  local event = noctalia.json.decode(raw)
  if type(event) ~= "table" then
    return
  end
  local seq = tonumber(event.seq)
  if event.type == "gap" then
    local contiguous = tonumber(event.last_contiguous)
    if contiguous ~= nil then
      lastSeq = contiguous
    elseif seq ~= nil then
      lastSeq = math.max(0, seq - 1)
    end
    snapshot()
    return
  end
  if seq ~= nil then
    lastSeq = seq
  end
  local t = event.type
  if t == "daemon-started" or t == "session-updated" or t == "session-ended"
    or t == "screen-opened" or t == "screen-closed" then
    snapshot()
  end
end

local startStream

local function scheduleReconnect(seconds)
  if reconnectPending then
    return
  end
  reconnectPending = true
  local started = noctalia.runAsync("sleep " .. tostring(seconds), function()
    reconnectPending = false
    startStream()
    snapshot()
  end)
  if not started then
    reconnectPending = false
    noctalia.log("den: could not schedule event stream reconnect")
  end
end

startStream = function()
  local command = "den events --json --since " .. tostring(lastSeq) .. "; echo " .. shared.shq(STREAM_MARK)
  local ok = noctalia.runStream(command, function(line)
    if line == STREAM_MARK or line == STREAM_MARK .. "\r" then
      scheduleReconnect(2)
      return
    end
    handleEvent(line)
  end)
  if not ok then
    scheduleReconnect(5)
  end
end

local scanRev = 0
local scanBusy = false
local scanDirty = false

local function scanFolders()
  local file = shared.dirsFile()
  if file == nil then
    noctalia.log("den: no plugin data dir, folder picker disabled")
    return
  end
  if scanBusy then
    scanDirty = true
    return
  end
  scanBusy = true
  local started = noctalia.runAsync(shared.scanFoldersCmd(file), function(res)
    scanBusy = false
    scanRev = scanRev + 1
    if res == nil or res.exitCode ~= 0 then
      noctalia.log("den: den dirs failed (exit " .. tostring(res and res.exitCode) .. "): "
        .. tostring(res and res.stderr or ""))
      noctalia.state.set("den.dirs", "failed " .. scanRev)
    else
      noctalia.state.set("den.dirs", "ok " .. scanRev)
    end
    if scanDirty then
      scanDirty = false
      scanFolders()
    end
  end, 30000)
  if not started then
    scanBusy = false
    noctalia.log("den: could not start den dirs")
    if scanDirty then
      scanDirty = false
      scanFolders()
    end
  end
end

noctalia.state.watch("den.want", function()
  snapshot()
  scanFolders()
end)

snapshot()
startStream()
scanFolders()
