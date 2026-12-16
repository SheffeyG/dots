local terminals = {["com.mitchellh.ghostty"] = true, ghostty = true, alacritty = true}
local modes = {native = true, ascii = true, restore = true, preserve = true}
local enabled, fallback, apps, titles, panes
local current, lastWindow, tmuxWindow
local generation, querying = 0, false
local writing, reading, pending
local memory = {}
local dir = noctalia.pluginDataDir()
local path = dir and (dir .. "/modes.json")
if path and noctalia.fileExists(path) then
    local data = noctalia.json.decode(noctalia.readFile(path) or "")
    if type(data) == "table" then memory = data end
end

local function bus(method, value, callback)
    local args = {"busctl", "--user", "call", "org.fcitx.Fcitx5", "/rime",
                  "org.fcitx.Fcitx.Rime1", method}
    if value ~= nil then
        table.insert(args, "b")
        table.insert(args, tostring(value))
    end
    return noctalia.runAsync(args, callback, 1000)
end

-- Serialize writes and coalesce rapid focus changes. false selects the active Rime schema’s native mode.
local function flush()
    if writing or pending == nil then return end
    local ascii = pending
    pending, writing = nil, true
    if not bus("SetAsciiMode", ascii, function(result)
        writing = false
        if result.exitCode ~= 0 then noctalia.log("Rime SetAsciiMode failed") end
        flush()
    end) then
        writing = false
        noctalia.log("Cannot start busctl")
    end
end

-- Sample while still focused: after a desktop focus change Rime may already
-- expose the next application's input context. Ignore late replies.
local function remember()
    local target = current
    if not target or target.mode ~= "restore" or reading or writing then return end
    reading = true
    if not bus("IsAsciiMode", nil, function(result)
        reading = false
        if target ~= current or result.exitCode ~= 0 then return end
        local value = result.stdout:match("^b (%a+)%s*$")
        if value ~= "true" and value ~= "false" then return end
        local ascii = value == "true"
        if memory[target.key] == ascii then return end
        memory[target.key] = ascii
        if path then
            local json = noctalia.json.encode(memory)
            if not json or not noctalia.writeFile(path, json) then
                noctalia.log("Could not save input method memory")
            end
        end
    end) then reading = false end
end

-- Accept mode names from previously saved rules.
local aliases = {chinese = "native", english = "ascii"}

local function rules(entries)
    local result = {}
    for key, value in pairs(entries or {}) do
        local mode, blur = value:lower():match("^%s*(%a+)%s*,%s*(%a+)%s*$")
        mode = mode or value:lower():match("^%s*(%a+)%s*$")
        mode, blur = aliases[mode] or mode, aliases[blur] or blur
        if key ~= "" and modes[mode] and (not blur or (modes[blur] and blur ~= "restore")) then
            result[key] = {mode = mode, blur = blur}
        else
            noctalia.notifyError(noctalia.tr("invalid"), key)
        end
    end
    return result
end

local function loadRules()
    enabled = noctalia.getConfig("active") ~= false
    fallback = noctalia.getConfig("fallback") or "preserve"
    fallback = aliases[fallback] or fallback
    apps = rules(noctalia.getConfig("apps"))
    panes = rules(noctalia.getConfig("panes"))
    titles = {}
    for key, rule in pairs(rules(noctalia.getConfig("titles"))) do
        local scope, text = key:match("^([^|]+)|(.+)$")
        text = text or key
        local op = text:sub(1, 1)
        if op == "=" or op == "^" then text = text:sub(2) else op = "" end
        if #text > 0 then
            table.insert(titles, {key = key, rule = rule, scope = scope, op = op, text = text,
                rank = (scope and 4 or 0) + (op == "=" and 2 or op == "^" and 1 or 0)})
        end
    end
    table.sort(titles, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        if #a.text ~= #b.text then return #a.text > #b.text end
        return a.key < b.key
    end)
end

local function resolve(window, command)
    local app, title = window.app_id or "", window.title or ""
    if command and panes[command] then return panes[command], "pane:" .. command end
    for _, t in ipairs(titles) do
        if not t.scope or t.scope == app or (t.scope == "terminal" and terminals[app:lower()]) then
            local pos = title:find(t.text, 1, true)
            if (t.op == "=" and title == t.text) or (t.op == "^" and pos == 1)
                or (t.op == "" and pos) then
                return t.rule, "title:" .. app .. "|" .. t.key
            end
        end
    end
    return apps[app], "app:" .. app
end

local function focus(window, pane, command)
    local previous = current
    if window then
        local rule, key = resolve(window, command)
        local id = tostring(window.id) .. ":" .. (pane or "")
        if previous and previous.id == id and previous.key == key then return end
        current = {id = id, key = key, mode = rule and rule.mode or fallback,
                   blur = rule and rule.blur, explicit = rule ~= nil}
    else
        if not previous then return end
        current = nil
    end

    local mode = current and current.mode or "preserve"
    if mode == "preserve" and not (current and current.explicit) and previous then
        mode = previous.blur or mode
    end
    pending = nil
    if mode == "restore" then
        local saved = memory[current.key]
        if type(saved) == "boolean" then pending = saved end
    elseif mode == "native" or mode == "ascii" then
        pending = mode == "ascii"
    end
    flush()
    remember()
end

local function queryTmux()
    if not tmuxWindow or querying then return end
    local epoch = generation
    querying = true
    local accepted = noctalia.runAsync({
        "tmux", "list-clients", "-F", "#{client_flags} #{pane_id} #{pane_current_command}",
    }, function(result)
        querying = false
        if epoch ~= generation or result.timedOut then return end
        for line in result.stdout:gmatch("[^\r\n]+") do
            local flags, pane, command = line:match("^(%S+) (%%%d+) (.+)$")
            if flags and ("," .. flags .. ","):find(",focused,", 1, true) then
                focus(lastWindow, pane, command)
                return
            end
        end
        focus(lastWindow)
    end, 500)
    if not accepted then querying = false end
end

local function windowChanged(window)
    lastWindow = window
    if not enabled then return end
    local command = window and (window.title or ""):match("^(%S+)")
    local nextTmux
    if (command == "tt" or command == "tmux") and terminals[(window.app_id or ""):lower()] then
        nextTmux = window.id
    end
    if tmuxWindow ~= nextTmux then
        generation = generation + 1
        tmuxWindow = nextTmux
        queryTmux()
    end
    if not tmuxWindow then focus(window) end
end

function onConfigChanged()
    generation = generation + 1
    current, tmuxWindow, pending = nil, nil, nil
    loadRules()
    windowChanged(lastWindow)
end

function onIpc(event)
    if event == "status" then
        noctalia.log("Input Method: " .. (current and (current.key .. " -> " .. current.mode) or "idle"))
    elseif event == "clear-memory" then
        memory = {}
        if path then noctalia.removeFile(path) end
    end
end

loadRules()
noctalia.setUpdateInterval(150)
function update()
    queryTmux()
    remember()
end

local windows, focusedId = {}, nil
local function onEvent(event, data)
    if event == "reset" then
        windows, focusedId = {}, nil
        windowChanged(nil)
    elseif event == "windows" then
        for _, window in ipairs(data) do
            if window.focused then
                windowChanged(window)
                return
            end
        end
        windowChanged(nil)
    elseif event == "WindowsChanged" then
        windows, focusedId = {}, nil
        for _, window in ipairs(data.windows) do
            windows[window.id] = window
            if window.is_focused then focusedId = window.id end
        end
        windowChanged(windows[focusedId])
    elseif event == "WindowOpenedOrChanged" then
        local window = data.window
        windows[window.id] = window
        if window.is_focused then focusedId = window.id end
        if window.id == focusedId then windowChanged(window) end
    elseif event == "WindowFocusChanged" then
        focusedId = data.id
        windowChanged(windows[focusedId])
    elseif event == "WindowClosed" then
        windows[data.id] = nil
        if focusedId == data.id then
            focusedId = nil
            windowChanged(nil)
        end
    end
end

local wm = noctalia.compositor.name()
if wm == "umbriel" or wm == "niri" then
    noctalia.compositor.subscribe(wm == "umbriel" and {events = {"windows"}} or {}, onEvent)
end
