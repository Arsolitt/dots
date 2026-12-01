--!nonstrict
-- Right-click picker: one row per profile from local-models/models.toml (through
-- `local-models list --json`), current one checked. Selecting persists the id
-- and restarts the unit when it is running, so the active model always matches
-- the persisted choice.

local UNIT = "local-models.service"
local MODEL = "~/.local/bin/local-models"

local data = nil
local errorText = nil
local state = "unknown"

local function statusLine()
  if errorText then
    return errorText
  end
  if not data then
    return "loading profiles…"
  end
  return data.host .. ":" .. tostring(data.port) .. " · " .. data.alias .. " · " .. state
end

local function render()
  local rows = {}
  if data then
    for _, profile in ipairs(data.profiles) do
      local current = profile.id == data.active
      local text = profile.label
      if not profile.available then
        text = text .. "  (unavailable)"
      end
      table.insert(rows, ui.button({
        key = profile.id,
        text = text,
        glyph = current and "check" or nil,
        contentAlign = "start",
        variant = "ghost",
        selected = current,
        enabled = profile.available,
        tooltip = profile.available
          and (profile.model .. " · " .. profile.slots .. " slots × " .. math.floor(profile.ctx_per_slot / 1024) .. "k")
          or profile.reason,
        onClick = function()
          pick(profile)
        end,
      }))
    end
  elseif not errorText then
    table.insert(rows, ui.label({ text = "Loading…", color = "on_surface_variant" }))
  end

  panel.render(ui.column({ gap = 8, flexGrow = 1 }, {
    ui.row({ align = "center", gap = 8 }, {
      ui.label({ text = "local models", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
      ui.button({ glyph = "close", variant = "ghost", onClick = function() panel.close() end }),
    }),
    ui.separator({}),
    ui.scroll({ flexGrow = 1, gap = 6 }, rows),
    ui.separator({}),
    ui.label({ text = statusLine(), fontSize = 12, color = "on_surface_variant" }),
  }))
end

local function load()
  noctalia.runAsync({ noctalia.expandPath(MODEL), "list", "--json" }, function(result)
    if result.exitCode ~= 0 then
      data = nil
      errorText = noctalia.string.trim(result.stderr or "")
      if errorText == "" then
        errorText = "local-models failed (exit " .. tostring(result.exitCode) .. ")"
      end
      render()
      return
    end
    local parsed = noctalia.json.decode(result.stdout)
    if type(parsed) ~= "table" then
      data = nil
      errorText = "invalid local-models output"
      render()
      return
    end
    data = parsed
    errorText = nil
    render()
  end)
  noctalia.runAsync({ "systemctl", "--user", "is-active", UNIT }, function(result)
    state = noctalia.string.trim(result.stdout or "")
    if state == "" then
      state = "inactive"
    end
    render()
  end)
end

function pick(profile)
  noctalia.runAsync({ noctalia.expandPath(MODEL), "set", profile.id }, function(result)
    if result.exitCode ~= 0 then
      local reason = noctalia.string.trim(result.stderr or "")
      if reason == "" then
        reason = "could not select profile"
      end
      noctalia.notify("local models", reason)
      return
    end
    noctalia.state.set("selected", profile.id)
    noctalia.runAsync({ "systemctl", "--user", "is-active", "--quiet", UNIT }, function(active)
      local running = active.exitCode == 0
      if running then
        noctalia.runAsync({ "systemctl", "--user", "restart", UNIT })
      end
      noctalia.notify("local models", profile.label .. (running and " · restarting" or " · selected"))
      panel.close()
    end)
  end)
end

function onOpen(context)
  data = nil
  errorText = nil
  render()
  load()
end

function onClose()
  data = nil
end
