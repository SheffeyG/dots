local terminals, commands, shared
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
    local epoch = generation
    reading = true
    if not bus("IsAsciiMode", nil, function(result)
        reading = false
        if epoch ~= generation or target ~= current or result.exitCode ~= 0 then return end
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
    terminals = {}
    for _, id in ipairs(noctalia.getConfig("terminals") or {}) do
        local key = id:match("^%s*(.-)%s*$"):lower()
        if key ~= "" then terminals[key] = true end
    end
    apps = rules(noctalia.getConfig("apps"))
    panes = rules(noctalia.getConfig("panes"))
    shared = {mode = noctalia.getConfig("terminal_entry"), blur = noctalia.getConfig("terminal_exit")}
    commands = {}
    local titleRules = rules(noctalia.getConfig("titles"))
    for _, prefix in ipairs(noctalia.getConfig("terminal_prefixes") or {}) do
        if prefix ~= "" then table.insert(commands, {op = "^", text = prefix, rule = shared}) end
        local key = "terminal|^" .. prefix
        titleRules[key] = titleRules[key] or shared
    end

    titles = {}
    for key, rule in pairs(titleRules) do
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

local function matches(pattern, text)
    if pattern.op == "=" then return text == pattern.text end
    if pattern.op == "^" then return text:sub(1, #pattern.text) == pattern.text end
    return text:find(pattern.text, 1, true) ~= nil
end

local function resolve(window, command)
    local app = window.app_id or ""
    local terminal = terminals[app:lower()]
    local text = command or window.title or ""
    if command and panes[command] then return panes[command], "pane:" .. command end
    for _, pattern in ipairs(command and commands or titles) do
        local scope = pattern.scope
        if (not scope or scope == app or (scope == "terminal" and terminal)) and matches(pattern, text) then
            if command then return pattern.rule, "pane:" .. command end
            return pattern.rule, "title:" .. app .. "|" .. pattern.key
        end
    end
    return apps[app], "app:" .. app
end

local function focus(window, pane, command)
    local previous = current
    if not window and not previous then return end
    local rule, key, id
    if window then
        rule, key = resolve(window, command)
        id = tostring(window.id) .. ":" .. (pane or "")
    end
    if previous and previous.id == id and previous.key == key then return end

    local mode = rule and rule.mode or (window and fallback or "preserve")
    current = window and {id = id, key = key, mode = mode, rule = rule}
    local priorRule = previous and previous.rule
    -- A move inside the shared group preserves manual input changes.
    if rule == shared and priorRule == shared and mode ~= "restore" then return end
    if not rule and mode == "preserve" and priorRule then mode = priorRule.blur or mode end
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

local function focusedPane(output)
    for line in output:gmatch("[^\r\n]+") do
        local flags, pane, command = line:match("^(%S+) (%%%d+) (.+)$")
        if flags and ("," .. flags .. ","):find(",focused,", 1, true) then
            return pane, command
        end
    end
end

local function queryTmux()
    if not tmuxWindow or querying then return end
    local epoch = generation
    querying = true
    local function complete(result)
        querying = false
        if epoch ~= generation then
            queryTmux()
            return
        end
        if result and result.timedOut then return end
        local pane, command = focusedPane(result and result.stdout or "")
        -- Sample only after confirming which pane owns the input context.
        local previous = current
        focus(lastWindow, pane, command)
        if previous == current then remember() end
    end
    local accepted = noctalia.runAsync({
        "tmux", "list-clients", "-F", "#{client_flags} #{pane_id} #{pane_current_command}",
    }, complete, 500)
    if not accepted then complete(nil) end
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
noctalia.setUpdateInterval(300)
function update()
    if tmuxWindow then queryTmux() else remember() end
end

local windows, focusedId = {}, nil
local function onEvent(event, data)
    if event == "reset" then
        windows, focusedId = {}, nil
        windowChanged(nil)
    elseif event == "windows" then
        for _, window in ipairs(data) do
            if window.active then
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
