--!nonstrict
-- Bar button: left click toggles local-models.service, right click opens the
-- profile picker, hover reports the active profile and endpoint.
--
-- State is polled instead of pushed: systemd owns the unit and the picker runs
-- in a separate plugin VM, so both changes arrive through the filesystem and
-- the service manager, not through callbacks.

local UNIT = "local-models.service"
local TOGGLE = "~/.local/bin/local-models-toggle"
local MODEL = "~/.local/bin/local-models"

local state = "unknown"
local label = "no profile"
local endpoint = "127.0.0.1:7543"
local lastTooltip = ""
local busy = false

local function showTooltip()
  local text = label .. "\n" .. endpoint .. " · " .. state
  if text == lastTooltip then
    return
  end
  lastTooltip = text
  barWidget.setTooltip({
    { "Model", label },
    { "Endpoint", endpoint },
    { "State", state },
  })
end

local function refreshState()
  noctalia.runAsync({ "systemctl", "--user", "is-active", UNIT }, function(result)
    local value = noctalia.string.trim(result.stdout or "")
    state = value ~= "" and value or "inactive"
    showTooltip()
  end)
end

local function refreshProfile()
  noctalia.runAsync({ noctalia.expandPath(MODEL), "list", "--json" }, function(result)
    if result.exitCode ~= 0 then
      return
    end
    local data = noctalia.json.decode(result.stdout)
    if type(data) ~= "table" then
      return
    end
    endpoint = data.host .. ":" .. tostring(data.port)
    for _, profile in ipairs(data.profiles) do
      if profile.id == data.active then
        label = profile.label
      end
    end
    showTooltip()
  end)
end

-- The picker publishes the new id after `local-models set`, so the tooltip
-- reflects the selection immediately even while the unit is stopped.
noctalia.state.watch("selected", function()
  refreshProfile()
end)

function update()
  noctalia.setUpdateInterval(2000)
  barWidget.setGlyph("brain")
  refreshState()
end

refreshProfile()

function onClick()
  if busy then
    return
  end
  busy = true
  noctalia.runAsync({ noctalia.expandPath(TOGGLE) }, function()
    busy = false
    refreshState()
  end)
end

function onRightClick()
  noctalia.togglePanel("arsolitt/local-models:models")
end

-- Scriptable entry points: the same callbacks the pointer gestures run.
--   noctalia msg plugin arsolitt/local-models:toggle focused toggle
--   noctalia msg plugin arsolitt/local-models:toggle focused models
function onIpc(event)
  if event == "toggle" then
    onClick()
  elseif event == "models" then
    onRightClick()
  end
end
