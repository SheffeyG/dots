-- Only arm windows that were active during this subscription.
local armed, pending = {}, {}
local enabled, delay, excluded, skipDialogs, skipPinned, skipFullscreen, keepSameApp
local function app(w)
    return (w.app_id or ""):lower()
end

local function eligible(w)
    return w and w.floating and w.minimizable and not w.minimized
        and (not w.scratchpad or w.scratchpad == "") and not w.tab_hidden and not excluded[app(w)]
        and not (skipDialogs and w.parent and w.parent ~= "")
        and not (skipPinned and w.pinned)
        and not (skipFullscreen and w.fullscreen)
end

local function shouldHide(w, active, byId)
    if not active or active.floating ~= false or active.id == w.id then return false end
    if keepSameApp and ((app(w) ~= "" and app(w) == app(active))
        or (w.pid and w.pid > 0 and w.pid == active.pid)) then return false end
    if skipDialogs then
        local child = active
        for _ = 1, 16 do
            if not child or not child.parent or child.parent == "" then break end
            if child.parent == w.id then return false end
            child = byId[child.parent]
        end
    end
    return true
end

local function snapshot(windows)
    local byId, active = {}, nil
    for _, w in ipairs(windows) do
        byId[w.id] = w
        if w.active then active = w end
    end
    return byId, active
end

local function schedule(id)
    local token = {}
    pending[id] = token
    local function check()
        if pending[id] ~= token then return end
        -- Focus and eligibility changes invalidate this token in onEvent.
        pending[id], armed[id] = nil, nil
        local accepted = noctalia.umbriel.action({action = "window-minimize", window = id}, function(ok, err)
            if not ok then noctalia.log("Auto Minimize: " .. tostring(err)) end
        end)
        if not accepted then noctalia.log("Auto Minimize: action unavailable") end
    end
    -- One short-lived timer per loss of focus. Never poll the window list.
    if delay == 0 then
        check()
    elseif not noctalia.runAsync({"/usr/bin/sleep", tostring(delay / 1000)}, check, delay + 1000) then
        pending[id], armed[id] = nil, nil
    end
end

function onConfigChanged()
    armed, pending, excluded = {}, {}, {}
    enabled = noctalia.getConfig("active") ~= false
    delay = math.clamp(tonumber(noctalia.getConfig("delay_ms")) or 100, 0, 5000)
    skipDialogs = noctalia.getConfig("skip_dialogs") ~= false
    skipPinned = noctalia.getConfig("skip_pinned") ~= false
    skipFullscreen = noctalia.getConfig("skip_fullscreen") ~= false
    keepSameApp = noctalia.getConfig("keep_same_app") ~= false
    for _, name in ipairs(noctalia.getConfig("excluded_apps") or {}) do
        excluded[name:lower():match("^%s*(.-)%s*$")] = true
    end
end

local function onEvent(event, windows)
    if event == "reset" then
        armed, pending = {}, {}
    elseif enabled and event == "windows" then
        local byId, active = snapshot(windows)
        if eligible(active) then armed[active.id] = true end
        for id in pairs(armed) do
            local w = byId[id]
            if not eligible(w) then
                armed[id], pending[id] = nil, nil
            elseif not shouldHide(w, active, byId) then
                pending[id] = nil
            elseif not pending[id] then
                schedule(id)
            end
        end
    end
end

onConfigChanged()
if noctalia.compositor.name() == "umbriel" then
    noctalia.compositor.subscribe({events = {"windows"}}, onEvent)
end
