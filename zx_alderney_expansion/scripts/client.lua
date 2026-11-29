--[[
    zx_alderney_expansion - isolated test HUD, route markers and admin debug.

    Cosmetic/diagnostic only. The world geometry still comes from Eagle Loader.
    Nothing here edits the Liberty City resource or the production server config.
]]

local RESOURCE = "zx_alderney_expansion"

local BLIPS = {}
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

local SECTORS = {
    { id = "S1", xMin = -2050, xMax = -1050, yMin = -1200, yMax = -403.16 },
    { id = "S2", xMin = -1050, xMax = -450,  yMin = -1200, yMax = -403.16 },
    { id = "S3", xMin = -2050, xMax = -1050, yMin = -2000, yMax = -1200 },
    { id = "S4", xMin = -1050, xMax = -450,  yMin = -2000, yMax = -1200 },
    { id = "S5", xMin = -2050, xMax = -1050, yMin = -3000, yMax = -2000 },
    { id = "S6", xMin = -1050, xMax = -450,  yMin = -3000, yMax = -2000 }
}

local ROUTE_MARKERS = {
    { x = -1082.5, y = 180.00,  z = 28, label = "North approach" },
    { x = -1082.5, y = -3.16,   z = 28, label = "LC south edge" },
    { x = -1082.5, y = -200.00, z = 30, label = "Bridge mid-span" },
    { x = -1082.5, y = -403.16, z = 28, label = "Alderney edge" },
    { x = -1250.0, y = -1350.0, z = 26, label = "Alderney City" },
    { x = -1900.0, y = -820.0,  z = 26, label = "Westdyke" },
    { x = -900.0,  y = -2700.0, z = 26, label = "Port Tudor" }
}

local READY_SENT = false
local DEBUG_ALLOWED = false
local DEBUG_VISIBLE = false
local DEBUG_STATE = nil
local DEBUG_NEXT_REFRESH = 0
local LAST_RENDER_TICK = getTickCount()
local FPS = 0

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
    for _, s in ipairs(SECTORS) do
        if x >= s.xMin and x <= s.xMax and y >= s.yMin and y <= s.yMax then return s.id end
    end
    return "-"
end

local function createMarkers()
    for _, b in ipairs(BLIPS) do
        if isElement(b) then destroyElement(b) end
    end
    BLIPS = {}
    for i, m in ipairs(ROUTE_MARKERS) do
        local icon = (i <= 4) and 41 or 36
        local b = createBlip(m.x, m.y, m.z, icon, 1.6, 90, 220, 255, 210, 0, 999)
        if isElement(b) then table.insert(BLIPS, b) end
    end
end

--[[
    The earlier build called setCameraTarget(localPlayer) on every start/spawn
    and from three timers. That can override a cinematic camera or a vehicle
    camera chosen by another resource. Repair only known broken states:
    no camera target, or a local-player target with a void matrix far away.
]]
local function cameraIsStuck()
    if not localPlayer or not isElement(localPlayer) then return false end
    local target = getCameraTarget()
    -- A nil target is the original known-broken state. A target that is the
    -- local player can also be stuck when the matrix remains in the void far
    -- away; vehicle and scripted/cinematic targets must never be touched.
    if isElement(target) and target ~= localPlayer then return false end

    local cx, cy, cz = getCameraMatrix()
    local px, py, pz = getElementPosition(localPlayer)
    if not (cx and cy and cz and px and py and pz) then return false end

    local distance = math.sqrt((cx - px) ^ 2 + (cy - py) ^ 2 + (cz - pz) ^ 2)
    local knownVoidMatrix = (cx < -2000 and cy < -1000 and cz > 500)
    return knownVoidMatrix or distance > 1200
end

local function maybeRepairCamera(reason)
    if not cameraIsStuck() then return false end
    local cx, cy, cz = getCameraMatrix()
    local px, py, pz = getElementPosition(localPlayer)
    local ok = setCameraTarget(localPlayer)
    if ok then
        triggerServerEvent("zxal:cameraRepair", resourceRoot, tostring(reason), {
            reason = tostring(reason),
            cameraX = cx or 0, cameraY = cy or 0, cameraZ = cz or 0,
            playerX = px or 0, playerY = py or 0, playerZ = pz or 0
        })
    end
    return ok == true
end

local function fetchMapState()
    local px, py, pz = 0, 0, 0
    if localPlayer and isElement(localPlayer) then px, py, pz = getElementPosition(localPlayer) end
    local ok, state = pcall(function()
        return exports.eagleLoader:zxalGetMapState(RESOURCE, px, py, pz)
    end)
    if ok and type(state) == "table" then
        DEBUG_STATE = state
        return state
    end
    return nil, tostring(state)
end

local function stateSummary(state)
    if type(state) ~= "table" then return "unavailable" end
    local sectors = state.sectors or {}
    return string.format("loaded=%s defs=%s elements=%s models=%s sectors=%s/%s/%s/%s/%s/%s",
        tostring(state.loaded), tostring(state.defs), tostring(state.elements), tostring(state.models),
        tostring(sectors.S1 or 0), tostring(sectors.S2 or 0), tostring(sectors.S3 or 0),
        tostring(sectors.S4 or 0), tostring(sectors.S5 or 0), tostring(sectors.S6 or 0))
end

local function sendClientDiag(phase)
    local allFiles = true
    local function exists(rel)
        local present = fileExists(":" .. RESOURCE .. "/" .. rel) and true or false
        if not present then allFiles = false end
        return present and "Y" or "N"
    end

    local zoneFile = exists("eagleZones.txt")
    local imgs = {}
    for _, name in ipairs({ "dff", "col", "txd" }) do
        imgs[#imgs + 1] = name .. "=" .. exists("imgs/" .. name .. ".img")
    end
    local zones = {}
    for _, id in ipairs({ "s1", "s2", "s3", "s4", "s5", "s6" }) do
        zones[#zones + 1] = id .. ":" .. exists("zones/" .. id .. "/" .. id .. ".map") .. exists("zones/" .. id .. "/" .. id .. ".definition")
    end

    if allFiles and not READY_SENT then
        READY_SENT = true
        triggerServerEvent("zxal:filesReady", resourceRoot)
    end

    local x, y, z = 0, 0, 0
    if localPlayer and isElement(localPlayer) then x, y, z = getElementPosition(localPlayer) end
    local vehicle = localPlayer and isElement(localPlayer) and getPedOccupiedVehicle(localPlayer)
    local vehicleText = isElement(vehicle) and tostring(getElementModel(vehicle)) or "none"

    local state, stateErr = fetchMapState()
    local lcState = nil
    local lcOk, lcResult = pcall(function()
        return exports.eagleLoader:zxalGetMapState("LC", x, y, z)
    end)
    if lcOk and type(lcResult) == "table" then lcState = lcResult end
    local lcNearby = {}
    for i = 1, math.min(5, #(lcState and lcState.nearby or {})) do
        local e = lcState.nearby[i]
        lcNearby[#lcNearby + 1] = string.format("%s[m%s/%s d%.0fm a%s st%s]",
            tostring(e.id), tostring(e.model), tostring(e.type), tonumber(e.distance) or -1,
            tostring(e.alpha), tostring(e.streamed))
    end
    local asset = type(state) == "table" and state.asset or {}
    local camera = type(state) == "table" and state.camera or {}
    local kinds = type(state) == "table" and state.kinds or {}
    local nearby = type(state) == "table" and state.nearby or {}

    local streamedNearby = 0
    for _, e in ipairs(nearby) do
        if e.streamed == 1 then streamedNearby = streamedNearby + 1 end
    end

    -- Extra read-only render diagnostics. These only report state; they never
    -- change the camera, world or streaming settings.
    local cx, cy, cz, lx, ly, lz = getCameraMatrix()
    local camTarget = getCameraTarget()
    local camTargetText = isElement(camTarget)
        and (tostring(getElementType(camTarget)) .. ":" .. tostring(getElementModel(camTarget))) or "nil"
    local nearbyBrief = {}
    for i = 1, math.min(6, #nearby) do
        local e = nearby[i]
        nearbyBrief[#nearbyBrief + 1] = string.format("%s[m%s/%s a%s d%s i%s st%s lod%s %.0fm]",
            tostring(e.id), tostring(e.model), tostring(e.type), tostring(e.alpha),
            tostring(e.dimension), tostring(e.interior), tostring(e.streamed),
            tostring(e.lod), tonumber(e.distance) or -1)
    end

    local function apiNum(fn) return fn and tonumber(fn()) or -1 end
    local streamInfo = string.format("mem=%d buf=%d used=%d free=%d",
        apiNum(engineStreamingGetMemorySize), apiNum(engineStreamingGetBufferSize),
        apiNum(engineStreamingGetUsedMemory), apiNum(engineStreamingGetFreeMemory))
    local playerBrief = "none"
    if localPlayer and isElement(localPlayer) then
        playerBrief = string.format("alpha=%s streamed=%s interior=%s dimension=%s",
            tostring(getElementAlpha(localPlayer)), tostring(isElementStreamedIn(localPlayer)),
            tostring(getElementInterior(localPlayer)), tostring(getElementDimension(localPlayer)))
    end
    local vehicleBrief = "none"
    if isElement(vehicle) then
        local vx, vy, vz = getElementPosition(vehicle)
        vehicleBrief = string.format("m%s@(%.1f,%.1f,%.1f) alpha=%s streamed=%s interior=%s dimension=%s",
            tostring(getElementModel(vehicle)), vx, vy, vz,
            tostring(getElementAlpha(vehicle)), tostring(isElementStreamedIn(vehicle)),
            tostring(getElementInterior(vehicle)), tostring(getElementDimension(vehicle)))
    end

    triggerServerEvent("zxal:clientDiag", resourceRoot, {
        phase = phase,
        zoneFile = zoneFile,
        imgs = table.concat(imgs, ","),
        zones = table.concat(zones, ","),
        loaded = state and tostring(state.loaded) or "unavailable",
        defs = state and state.defs or "unavailable",
        elements = state and state.elements or "unavailable",
        models = state and state.models or "unavailable",
        stateSummary = stateSummary(state),
        stateError = stateErr or "",
        asset = asset,
        assetErrorCount = type(state) == "table" and #(state.assetErrors or {}) or -1,
        streamErrorCount = type(state) == "table" and #(state.streamErrors or {}) or -1,
        kinds = kinds,
        nearbyCount = #nearby,
        streamedNearby = streamedNearby,
        cameraTarget = camera.target or "nil",
        cameraDistance = camera.distanceToPlayer or -1,
        x = string.format("%.2f", x), y = string.format("%.2f", y), z = string.format("%.2f", z),
        dimension = localPlayer and isElement(localPlayer) and getElementDimension(localPlayer) or -1,
        interior = localPlayer and isElement(localPlayer) and getElementInterior(localPlayer) or -1,
        vehicle = vehicleText,
        cameraMatrix = string.format("(%.1f,%.1f,%.1f)->(%.1f,%.1f,%.1f)",
            cx or 0, cy or 0, cz or 0, lx or 0, ly or 0, lz or 0),
        cameraTargetText = camTargetText,
        nearbyBrief = nearbyBrief,
        streamInfo = streamInfo,
        playerBrief = playerBrief,
        vehicleBrief = vehicleBrief,
        lcBrief = string.format("loaded=%s defs=%s elements=%s models=%s nearby=%d",
            lcState and tostring(lcState.loaded) or "unavailable",
            lcState and tostring(lcState.defs) or "-",
            lcState and tostring(lcState.elements) or "-",
            lcState and tostring(lcState.models) or "-",
            lcState and #(lcState.nearby or {}) or -1),
        lcNearby = lcNearby,
        worldBrief = (function()
            local hour, minute = getTime()
            return string.format("time=%02d:%02d weather=%d occlusions=%s",
                tonumber(hour) or -1, tonumber(minute) or -1,
                tonumber(getWeather()) or -1, tostring(getOcclusionsEnabled()))
        end)(),
        fps = FPS
    })
end

addEvent("zxal:requestDiag", true)
addEventHandler("zxal:requestDiag", resourceRoot, function()
    sendClientDiag("cmd")
end)

addEvent("zxal:setDebugAllowed", true)
addEventHandler("zxal:setDebugAllowed", resourceRoot, function(allowed)
    DEBUG_ALLOWED = allowed == true
    if not DEBUG_ALLOWED then DEBUG_VISIBLE = false end
    if DEBUG_VISIBLE then fetchMapState() end
end)

addEvent("zxal:toggleDebug", true)
addEventHandler("zxal:toggleDebug", resourceRoot, function(force)
    if not DEBUG_ALLOWED then return end
    if type(force) == "boolean" then
        DEBUG_VISIBLE = force
    else
        DEBUG_VISIBLE = not DEBUG_VISIBLE
    end
    if DEBUG_VISIBLE then
        DEBUG_NEXT_REFRESH = 0
        fetchMapState()
    end
end)

addEvent("zxal:setControl", true)
addEventHandler("zxal:setControl", resourceRoot, function(control, state)
    if localPlayer and isElement(localPlayer) and type(control) == "string" then
        setPedControlState(localPlayer, control, state == true)
    end
end)

-- Temporary render probe: a stock MTA vehicle placed beside the player. It
-- isolates global rendering/screenshot behaviour from ZXAL asset rendering.
RENDER_PROBES = {}
addEvent("zxal:spawnRenderProbe", true)
addEventHandler("zxal:spawnRenderProbe", resourceRoot, function()
    if not localPlayer or not isElement(localPlayer) then return end
    -- Diagnostic only: normalise the in-game clock, which reported invalid
    -- hours (33:30) while the world rendered completely black.
    local h, m = getTime()
    setTime(12, 0)
    outputDebugString(string.format("ZXAL probe time=%d:%d -> 12:00", tonumber(h) or -1, tonumber(m) or -1), 0)
    for _, probe in ipairs(RENDER_PROBES) do
        if isElement(probe) then destroyElement(probe) end
    end
    RENDER_PROBES = {}
    local px, py, pz = getElementPosition(localPlayer)
    local rz = getPedRotation(localPlayer)
    local probe = createVehicle(400, px + 7 * math.cos(math.rad(rz)), py + 7 * math.sin(math.rad(rz)), pz + 1, 0, 0, rz)
    if isElement(probe) then
        setVehicleColor(probe, 255, 30, 30, 255, 30, 30)
        setElementDimension(probe, getElementDimension(localPlayer))
        setElementInterior(probe, getElementInterior(localPlayer))
        RENDER_PROBES[1] = probe
    end
    local vx, vy, vz = px, py, pz
    if isElement(probe) then vx, vy, vz = getElementPosition(probe) end
    triggerServerEvent("zxal:renderProbeResult", resourceRoot, {
        created = isElement(probe) and "yes" or "no",
        model = isElement(probe) and tostring(getElementModel(probe)) or "-",
        pos = string.format("%.1f,%.1f,%.1f", vx, vy, vz),
        streamed = isElement(probe) and tostring(isElementStreamedIn(probe)) or "-"
    })
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    for _, probe in ipairs(RENDER_PROBES or {}) do
        if isElement(probe) then destroyElement(probe) end
    end
    RENDER_PROBES = {}
end)

local DIAG_POLLS = nil
local function pollDiagUntilLoaded()
    local state = fetchMapState()
    if type(state) == "table" and state.loaded then
        DIAG_POLLS = nil
        sendClientDiag("loaded-poll")
        return
    end

    DIAG_POLLS = (DIAG_POLLS or 0) + 1
    if DIAG_POLLS >= 60 then
        DIAG_POLLS = nil
        sendClientDiag("poll-timeout")
        return
    end
    setTimer(pollDiagUntilLoaded, 500, 1)
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    createMarkers()
    maybeRepairCamera("resource-start")
    -- One settling check only; no repeating camera timers.
    setTimer(function() maybeRepairCamera("settling") end, 1250, 1)
    outputDebugString("ZXAL: isolated test HUD loaded; camera repair is conditional.", 0)

    -- Send one startup sample: it also reports filesReady so Eagle Loader can
    -- begin loading. The later poll reports the real post-load state.
    sendClientDiag("startup")

    -- Permission must be requested from the client after our handlers exist.
    triggerServerEvent("zxal:requestDebugPermission", resourceRoot)

    -- Eagle map loading can finish after the 10s mark. Poll for the real state
    -- once, then stop; on-demand /zxforcediag remains available afterwards.
    if not DIAG_POLLS then
        DIAG_POLLS = 0
        setTimer(pollDiagUntilLoaded, 500, 1)
    end
end)

addEventHandler("onClientPlayerSpawn", root, function()
    if source == localPlayer then
        setTimer(function() maybeRepairCamera("spawn") end, 100, 1)
    end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    for _, b in ipairs(BLIPS) do
        if isElement(b) then destroyElement(b) end
    end
    BLIPS = {}
end)

local function memoryText()
    if type(engineStreamingGetUsedMemory) ~= "function" then return "n/a" end
    local ok, bytes = pcall(engineStreamingGetUsedMemory)
    if not ok or not bytes then return "n/a" end
    return string.format("%.1f MB", tonumber(bytes) / 1048576)
end

local function drawDebugPanel()
    if not (DEBUG_VISIBLE and DEBUG_ALLOWED) then return end

    local now = getTickCount()
    if now >= DEBUG_NEXT_REFRESH then
        DEBUG_NEXT_REFRESH = now + 1000
        fetchMapState()
    end

    local sx, sy = guiGetScreenSize()
    local w, lineH = 620, 18
    local h = 16 + lineH * 22
    local x, y = sx - w - 14, 14
    dxDrawRectangle(x, y, w, h, tocolor(3, 8, 16, 225))
    dxDrawRectangle(x, y, w, 3, tocolor(255, 170, 70, 235))

    local px, py, pz = 0, 0, 0
    if localPlayer and isElement(localPlayer) then px, py, pz = getElementPosition(localPlayer) end
    local vehicle = localPlayer and isElement(localPlayer) and getPedOccupiedVehicle(localPlayer)
    local speed = 0
    if isElement(vehicle) then
        local vx, vy, vz = getElementVelocity(vehicle)
        speed = math.floor(math.sqrt(vx * vx + vy * vy + vz * vz) * 180)
    end

    local state = DEBUG_STATE or {}
    local sectors = state.sectors or {}
    local kinds = state.kinds or {}
    local asset = state.asset or {}
    local camera = state.camera or {}
    local nearby = state.nearby or {}
    local assetErrors = state.assetErrors or {}
    local streamErrors = state.streamErrors or {}

    local lines = {
        "ZXAL DEBUG (ADMIN ONLY)  /zxdebug hides",
        string.format("Sector %s  District %s  Pos %.1f %.1f %.1f  Speed %d", sectorAt(px, py), districtAt(px, py), px, py, pz, speed),
        string.format("Player dim=%s int=%s vehicle=%s  FPS=%d  stream mem=%s",
            tostring(localPlayer and getElementDimension(localPlayer) or -1),
            tostring(localPlayer and getElementInterior(localPlayer) or -1),
            isElement(vehicle) and tostring(getElementModel(vehicle)) or "none", FPS, memoryText()),
        string.format("Eagle loaded=%s defs=%s elements=%s models=%s",
            tostring(state.loaded), tostring(state.defs), tostring(state.elements), tostring(state.models)),
        string.format("Sectors S1=%s S2=%s S3=%s S4=%s S5=%s S6=%s",
            tostring(sectors.S1 or 0), tostring(sectors.S2 or 0), tostring(sectors.S3 or 0),
            tostring(sectors.S4 or 0), tostring(sectors.S5 or 0), tostring(sectors.S6 or 0)),
        string.format("Kinds ground=%s road=%s building=%s lodBox=%s other=%s",
            tostring(kinds.ground or 0), tostring(kinds.road or 0), tostring(kinds.building or 0),
            tostring(kinds.lodBox or 0), tostring(kinds.other or 0)),
        string.format("DFF ok/fail=%s/%s (link=%s replace=%s)  COL ok/fail=%s/%s",
            tostring(asset.dffOK or 0), tostring(asset.dffFail or 0),
            tostring(asset.linkedDFF or 0), tostring(asset.replacedDFF or 0),
            tostring(asset.colOK or 0), tostring(asset.colFail or 0)),
        string.format("TXD ok/fail=%s/%s (assign=%s import=%s)  asset errors=%d stream errors=%d",
            tostring(asset.txdOK or 0), tostring(asset.txdFail or 0),
            tostring(asset.assignedTXD or 0), tostring(asset.importedTXD or 0),
            #assetErrors, #streamErrors),
        string.format("Camera target=%s distance=%.1f matrix=(%.1f,%.1f,%.1f)",
            tostring(camera.target or "nil"), tonumber(camera.distanceToPlayer) or -1,
            tonumber(camera.x) or 0, tonumber(camera.y) or 0, tonumber(camera.z) or 0)
    }

    local streamed = 0
    local visibleAlpha = 0
    local collisions = 0
    local lodChildren = 0
    for _, e in ipairs(nearby) do
        if e.streamed == 1 then streamed = streamed + 1 end
        if tonumber(e.alpha) == 255 then visibleAlpha = visibleAlpha + 1 end
        if e.collision == 1 then collisions = collisions + 1 end
        if e.lod == 1 then lodChildren = lodChildren + 1 end
    end
    lines[#lines + 1] = string.format("Nearby<=450: %d  streamed=%d alpha255=%d collision=%d lod=%d",
        #nearby, streamed, visibleAlpha, collisions, lodChildren)

    local shown = 0
    for _, e in ipairs(nearby) do
        if shown >= 6 then break end
        if e.id:find("ground", 1, true) or e.id:find("road", 1, true) or e.id:find("bridge", 1, true)
            or e.id:find("lod", 1, true) or e.id:find("tower", 1, true) or e.id:find("midrise", 1, true) then
            lines[#lines + 1] = string.format("  %-20s m=%-5s d=%5.1f a=%s col=%s str=%s z=%.1f",
                e.id, tostring(e.model), e.distance, tostring(e.alpha),
                tostring(e.collision), tostring(e.streamed), e.z)
            shown = shown + 1
        end
    end
    if shown == 0 then
        lines[#lines + 1] = "  no ZXAL geometry within 450 units"
    end

    local err = assetErrors[1] or streamErrors[1]
    lines[#lines + 1] = err and ("ERR: " .. tostring(err):sub(1, 90)) or "ERR: none"

    for i, text in ipairs(lines) do
        dxDrawText(text, x + 12, y + 8 + (i - 1) * lineH, x + w - 12, y + 8 + i * lineH,
            i == 1 and tocolor(255, 200, 120, 255) or tocolor(225, 235, 245, 255),
            i == 1 and 1.05 or 0.9, "default", "left", "top", false, false, false, true)
    end
end

addEventHandler("onClientRender", root, function()
    local now = getTickCount()
    local delta = now - LAST_RENDER_TICK
    LAST_RENDER_TICK = now
    if delta > 0 and delta < 1000 then
        local current = 1000 / delta
        FPS = FPS == 0 and current or (FPS * 0.92 + current * 0.08)
    end

    if not localPlayer or not isElement(localPlayer) then return end

    local x, y, z = getElementPosition(localPlayer)
    local district = districtAt(x, y)
    local sector = sectorAt(x, y)
    local vehicle = getPedOccupiedVehicle(localPlayer)
    local speed = 0
    if isElement(vehicle) then
        local vx, vy, vz = getElementVelocity(vehicle)
        speed = math.floor(math.sqrt(vx * vx + vy * vy + vz * vz) * 180)
    end

    local sx, sy = guiGetScreenSize()
    local w, h = 360, 116
    local boxX, boxY = 14, sy - h - 18
    dxDrawRectangle(boxX, boxY, w, h, tocolor(4, 10, 18, 185))
    dxDrawRectangle(boxX, boxY, w, 3, tocolor(80, 210, 255, 230))
    dxDrawText("ZX ALDERNEY EXPANSION - ISOLATED TEST", boxX + 12, boxY + 10,
        boxX + w - 12, boxY + 30, tocolor(120, 225, 255, 255), 1.15, "default-bold")
    dxDrawText(string.format("District: %s    Sector: %s", district, sector),
        boxX + 12, boxY + 34, boxX + w - 12, boxY + 54, tocolor(235, 240, 245, 255), 1.0, "default")
    dxDrawText(string.format("X %.1f   Y %.1f   Z %.1f   Speed %d km/h", x, y, z, speed),
        boxX + 12, boxY + 56, boxX + w - 12, boxY + 76, tocolor(200, 215, 225, 255), 1.0, "default")
    dxDrawText(DEBUG_ALLOWED and "/zxdebug admin panel | /zxdiag diagnostics" or "/zxdiag diagnostics",
        boxX + 12, boxY + 84, boxX + w - 12, boxY + 106, tocolor(255, 190, 110, 255), 0.95, "default")

    if x > -1250 and x < -900 and y > -470 and y < 230 and dxDrawLine3D then
        dxDrawLine3D(-1082.5, 180, 29, -1082.5, -3.16, 29, tocolor(80, 220, 255, 150), 3)
        dxDrawLine3D(-1082.5, -3.16, 29, -1082.5, -403.16, 29, tocolor(80, 220, 255, 170), 4)
        dxDrawLine3D(-1082.5, -403.16, 29, -1082.5, -820, 27, tocolor(80, 220, 255, 120), 3)
    end

    drawDebugPanel()
end)
