--[[
    zx_alderney_live_test - independent client-side live test.

    This resource does not replace or edit Liberty City. It only:
      * clears a stuck client fade (the confirmed black-frame cause),
      * checks ground before a spawn,
      * requests the server to place the player on valid ground,
      * shows a read-only diagnostic panel.
]]

local RESOURCE = "zx_alderney_live_test"

local POINTS = {
    north    = { x = -1082.5, y = 180.00,  z = 28, rz = 180, label = "North approach / LC side" },
    liberty  = { x = -1082.5, y = 180.00,  z = 28, rz = 180, label = "Liberty City return" },
    lcedge   = { x = -1082.5, y = -3.16,   z = 28, rz = 180, label = "LC south edge" },
    mid      = { x = -1082.5, y = -200.00, z = 30, rz = 180, label = "Connector mid-span" },
    south    = { x = -1082.5, y = -403.16, z = 28, rz = 180, label = "Alderney north edge" },
    alderney = { x = -1250.0, y = -1350.0, z = 26, rz = 90,  label = "Alderney City / Koreatown" },
    city     = { x = -1250.0, y = -1350.0, z = 26, rz = 90,  label = "Alderney City / Koreatown" },
    west     = { x = -1900.0, y = -820.0,  z = 26, rz = 0,   label = "Westdyke coastal road" },
    port     = { x = -900.0,  y = -2700.0, z = 26, rz = 90,  label = "Port Tudor" }
}

local DISTRICTS = {
    { name = "Westdyke",               poly = { {-1750,-403.16}, {-780,-403.16}, {-700,-700}, {-850,-820}, {-1900,-820}, {-1900,-520} } },
    { name = "Leftwood",               poly = { {-1900,-520}, {-850,-820}, {-700,-820}, {-700,-900}, {-900,-1180}, {-2000,-1180}, {-2000,-1000} } },
    { name = "Alderney City",          poly = { {-2000,-1180}, {-900,-1180}, {-900,-1700}, {-2050,-1700}, {-2050,-1400} } },
    { name = "Korea Town",             poly = { {-1520,-1350}, {-1210,-1350}, {-1210,-1550}, {-1520,-1550} } },
    { name = "Berchem",                poly = { {-2050,-1700}, {-1250,-1700}, {-1250,-1980}, {-2000,-1980} } },
    { name = "Acter",                  poly = { {-2000,-1980}, {-1250,-1980}, {-1250,-2280}, {-1900,-2280} } },
    { name = "Normandy",               poly = { {-1250,-1700}, {-900,-1700}, {-650,-1980}, {-1250,-1980}, {-1250,-2280}, {-550,-2280}, {-550,-1980} } },
    { name = "Tudor",                  poly = { {-1250,-2280}, {-550,-2280}, {-500,-2570}, {-1250,-2570} } },
    { name = "Acter Industrial Park",  poly = { {-1900,-2280}, {-1250,-2280}, {-1250,-2950}, {-1500,-2950}, {-1800,-2570} } },
    { name = "Port Tudor",             poly = { {-1250,-2570}, {-500,-2570}, {-650,-2950}, {-1250,-2950} } },
    { name = "State Correctional",     poly = { {-1370,-2460}, {-1130,-2460}, {-1130,-2760}, {-1370,-2760} } }
}

local DEBUG_VISIBLE = false
local LAST_ERROR = "none"
local ERROR_LOG = {}
local LAST_FADE_CLEAR = "never"
local FPS = 0
local LAST_RENDER_TICK = getTickCount()
local LAST_STATE = nil
local NEXT_REFRESH = 0

local function inPolygon(x, y, poly)
    local inside = false
    local j = #poly
    for i = 1, #poly do
        local xi, yi = poly[i][1], poly[i][2]
        local xj, yj = poly[j][1], poly[j][2]
        if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

local function districtAt(x, y)
    if x < -2050 or x > -450 or y < -3000 or y > -403.16 then
        return "Liberty City / corridor"
    end
    for _, d in ipairs(DISTRICTS) do
        if inPolygon(x, y, d.poly) then return d.name end
    end
    return "Alderney (unsectorised)"
end

local function sectorAt(x, y)
    if x >= -2050 and x <= -1050 and y >= -1200 and y <= -403.16 then return "S1" end
    if x >= -1050 and x <= -450  and y >= -1200 and y <= -403.16 then return "S2" end
    if x >= -2050 and x <= -1050 and y >= -2000 and y <= -1200 then return "S3" end
    if x >= -1050 and x <= -450  and y >= -2000 and y <= -1200 then return "S4" end
    if x >= -2050 and x <= -1050 and y >= -3000 and y <= -2000 then return "S5" end
    if x >= -1050 and x <= -450  and y >= -3000 and y <= -2000 then return "S6" end
    return "-"
end

local function reportError(message)
    LAST_ERROR = tostring(message or "unknown error")
    ERROR_LOG[#ERROR_LOG + 1] = os.date("%H:%M:%S") .. " " .. LAST_ERROR
    if #ERROR_LOG > 30 then table.remove(ERROR_LOG, 1) end
    triggerServerEvent("zxLive:logError", resourceRoot, LAST_ERROR)
    outputDebugString("[ZX-LIVE] ERROR: " .. LAST_ERROR, 2)
end

-- The confirmed black-frame cause: a client fade left active by a previous
-- resource/test. These are one-shot clears, never repeating timers.
local function clearFade(reason)
    fadeCamera(true, 0.1)
    setTimer(function() fadeCamera(true, 0.1) end, 180, 1)
    setTimer(function() fadeCamera(true, 0.1) end, 700, 1)
    LAST_FADE_CLEAR = tostring(reason or "manual") .. " @ " .. os.date("%H:%M:%S")
    triggerServerEvent("zxLive:fadeCleared", resourceRoot, LAST_FADE_CLEAR)
end

addEvent("zxLive:clearFade", true)
addEventHandler("zxLive:clearFade", resourceRoot, function(reason)
    clearFade(reason)
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
    clearFade("resource-start")
end)

-- Ground-first spawn. The server performs the actual placement after this
-- client-side collision/ground check, so the player never spawns into a void.
addEvent("zxLive:prepareSpawn", true)
addEventHandler("zxLive:prepareSpawn", resourceRoot, function(key)
    local point = POINTS[tostring(key or "alderney")]
    if not point then
        reportError("Unknown spawn point: " .. tostring(key))
        return
    end

    -- Search only the declared road/bridge band. An unbounded downward ray
    -- accepted an unrelated high surface at the connector mid-span (Z=212.5)
    -- and placed the vehicle above a void instead of on the deck (Z~30).
    local rayStartZ = point.z + 30
    local minValidZ = point.z - 20
    local maxValidZ = point.z + 30
    local ok, result = pcall(getGroundPosition, point.x, point.y, rayStartZ)
    local candidate = ok and tonumber(result) or nil
    if candidate and candidate >= minValidZ and candidate <= maxValidZ then
        groundZ = candidate
    else
        reportError(string.format("Ground at %s (%.1f,%.1f) rejected: got %s, expected %.1f..%.1f; using declared Z %.1f",
            tostring(key), point.x, point.y, tostring(candidate), minValidZ, maxValidZ, point.z))
        groundZ = point.z
    end

    triggerServerEvent("zxLive:spawnReady", resourceRoot, tostring(key), groundZ)
end)

addEvent("zxLive:toggleDebug", true)
addEventHandler("zxLive:toggleDebug", resourceRoot, function(force)
    if type(force) == "boolean" then
        DEBUG_VISIBLE = force
    else
        DEBUG_VISIBLE = not DEBUG_VISIBLE
    end
    NEXT_REFRESH = 0
end)

local function fetchState()
    local px, py, pz = 0, 0, 0
    if localPlayer and isElement(localPlayer) then px, py, pz = getElementPosition(localPlayer) end
    local ok, state = pcall(function()
        return exports.eagleLoader:zxalGetMapState(RESOURCE, px, py, pz)
    end)
    if ok and type(state) == "table" then
        LAST_STATE = state
        local errs = state.assetErrors or {}
        local streamErrs = state.streamErrors or {}
        local err = errs[1] or streamErrs[1]
        if err then reportError("EagleLoader: " .. tostring(err)) end
        return state
    end
    if not ok then reportError("EagleLoader state unavailable: " .. tostring(state)) end
    return nil
end

addEventHandler("onClientRender", root, function()
    local now = getTickCount()
    local delta = now - LAST_RENDER_TICK
    LAST_RENDER_TICK = now
    if delta > 0 and delta < 1000 then
        local current = 1000 / delta
        FPS = FPS == 0 and current or (FPS * 0.92 + current * 0.08)
    end

    if not DEBUG_VISIBLE or not localPlayer or not isElement(localPlayer) then return end

    if now >= NEXT_REFRESH then
        NEXT_REFRESH = now + 1000
        fetchState()
    end

    local x, y, z = getElementPosition(localPlayer)
    local sx, sy = guiGetScreenSize()
    local w, lineH = 660, 18
    local h = 16 + lineH * 17
    local bx, by = sx - w - 14, 14

    dxDrawRectangle(bx, by, w, h, tocolor(3, 8, 16, 230))
    dxDrawRectangle(bx, by, w, 3, tocolor(255, 170, 70, 235))

    local state = LAST_STATE or {}
    local sectors = state.sectors or {}
    local kinds = state.kinds or {}
    local asset = state.asset or {}
    local assetErrors = state.assetErrors or {}
    local streamErrors = state.streamErrors or {}
    local nearby = state.nearby or {}
    local streamed = 0
    for _, e in ipairs(nearby) do
        if e.streamed == 1 then streamed = streamed + 1 end
    end

    local groundZ = "n/a"
    local okG, gz = pcall(getGroundPosition, x, y, z + 100)
    if okG and tonumber(gz) then groundZ = string.format("%.1f", gz) end

    local lines = {
        "ZX ALDERNEY LIVE TEST  /alderneydebug hides",
        string.format("Pos %.1f %.1f %.1f | groundZ=%s | sector=%s | %s",
            x, y, z, groundZ, sectorAt(x, y), districtAt(x, y)),
        string.format("Camera target=%s | FPS=%d | fade cleared=%s",
            tostring(state.camera and state.camera.target or getCameraTarget() and "element" or "nil"),
            math.floor(FPS), LAST_FADE_CLEAR),
        string.format("ZXAL loaded=%s defs=%s elements=%s models=%s",
            tostring(state.loaded), tostring(state.defs or "-"), tostring(state.elements or "-"),
            tostring(state.models or "-")),
        string.format("Sectors S1=%s S2=%s S3=%s S4=%s S5=%s S6=%s",
            tostring(sectors.S1 or 0), tostring(sectors.S2 or 0), tostring(sectors.S3 or 0),
            tostring(sectors.S4 or 0), tostring(sectors.S5 or 0), tostring(sectors.S6 or 0)),
        string.format("Kinds ground=%s road=%s building=%s lod=%s | nearby=%d streamed=%d",
            tostring(kinds.ground or 0), tostring(kinds.road or 0), tostring(kinds.building or 0),
            tostring(kinds.lodBox or 0), #nearby, streamed),
        string.format("DFF %s/%s COL %s/%s TXD %s/%s | assetErrors=%d streamErrors=%d",
            tostring(asset.dffOK or 0), tostring(asset.dffFail or 0),
            tostring(asset.colOK or 0), tostring(asset.colFail or 0),
            tostring(asset.txdOK or 0), tostring(asset.txdFail or 0),
            #assetErrors, #streamErrors),
        "Last error: " .. LAST_ERROR:sub(1, 90),
        "Commands: /alderney /liberty /alderneydebug /alderneyfade"
    }

    for i, text in ipairs(lines) do
        dxDrawText(text, bx + 12, by + 8 + (i - 1) * lineH, bx + w - 12, by + 8 + i * lineH,
            i == 1 and tocolor(255, 200, 120, 255) or tocolor(225, 235, 245, 255),
            i == 1 and 1.05 or 0.9, "default", "left", "top", false, false, false, true)
    end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    -- Nothing persistent is changed; no world/camera state is restored here.
end)
