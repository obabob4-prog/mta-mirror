-- Temporary emergency login panel for the black-screen session.
-- Draws at the LOWEST priority so it is painted after every other DX resource,
-- and uses native GUI elements so it survives broken render targets.
local PANEL = nil
local userEdit, passEdit, statusLabel = nil, nil, nil

local function destroyPanel()
    if isElement(PANEL) then destroyElement(PANEL) end
    PANEL, userEdit, passEdit, statusLabel = nil, nil, nil
    guiSetInputMode("allow_binds")
    showChat(true)
end

local function buildPanel()
    destroyPanel()
    local sx, sy = guiGetScreenSize()
    local w, h = 460, 260
    local x, y = (sx - w) / 2, (sy - h) / 2

    PANEL = guiCreateWindow(x, y, w, h, "EMERGENCY LOGIN  |  Salim x zi", false)
    guiWindowSetSizable(PANEL, false)
    guiWindowSetMovable(PANEL, true)

    guiCreateLabel(20, 40, w - 40, 20, "User / اسم المستخدم", false, PANEL)
    userEdit = guiCreateEdit(20, 62, w - 40, 32, "", false, PANEL)
    guiEditSetMaxLength(userEdit, 40)

    guiCreateLabel(20, 102, w - 40, 20, "Password / كلمة المرور", false, PANEL)
    passEdit = guiCreateEdit(20, 124, w - 40, 32, "", false, PANEL)
    guiEditSetMasked(passEdit, true)
    guiEditSetMaxLength(passEdit, 64)

    local bw = (w - 50) / 2
    local loginBtn = guiCreateButton(20, 168, bw, 42, "LOGIN / دخول", false, PANEL)
    local regBtn = guiCreateButton(30 + bw, 168, bw, 42, "REGISTER / تسجيل", false, PANEL)
    statusLabel = guiCreateLabel(20, 218, w - 40, 26, "Type your account and press LOGIN.", false, PANEL)

    addEventHandler("onClientGUIClick", loginBtn, function(button)
        if button ~= "left" then return end
        local u, p = guiGetText(userEdit) or "", guiGetText(passEdit) or ""
        if u == "" or p == "" then
            guiSetText(statusLabel, "ENTER BOTH FIELDS / أدخل الاسم وكلمة المرور")
            return
        end
        guiSetText(statusLabel, "LOGIN SENT ...")
        triggerServerEvent("ngl:login", localPlayer, tostring(u), tostring(p))
    end, false)

    addEventHandler("onClientGUIClick", regBtn, function(button)
        if button ~= "left" then return end
        local u, p = guiGetText(userEdit) or "", guiGetText(passEdit) or ""
        if u == "" or p == "" then
            guiSetText(statusLabel, "ENTER BOTH FIELDS / أدخل الاسم وكلمة المرور")
            return
        end
        guiSetText(statusLabel, "REGISTER SENT ...")
        triggerServerEvent("ngl:register", localPlayer, tostring(u), tostring(p))
    end, false)

    guiSetVisible(PANEL, true)
    guiBringToFront(PANEL)
    -- Allow typing in the edit boxes while blocking game binds.
    guiSetInputMode("no_binds_writing")
    showChat(false)
    triggerServerEvent("screenprobe:report", localPlayer, "emergency panel built")
end

addEvent("screenprobe:emergency", true)
addEventHandler("screenprobe:emergency", root, function()
    buildPanel()
end)

addEvent("screenprobe:hide", true)
addEventHandler("screenprobe:hide", root, function()
    destroyPanel()
end)

-- Server-triggered hard reset for the stuck void camera. This resource is
-- temporary and does not touch the LC/ZXAL map resources.
addEvent("screenprobe:forceCamera", true)
addEventHandler("screenprobe:forceCamera", root, function(px, py, pz)
    destroyPanel()
    pcall(dxSetRenderTarget)
    if isElement(localPlayer) then
        local target = getPedOccupiedVehicle(localPlayer) or localPlayer
        if tonumber(px) and tonumber(py) and tonumber(pz) then
            -- Explicit matrix first: setCameraTarget alone left the old
            -- creator-studio matrix active on this client.
            local tx, ty, tz = getElementPosition(target)
            setCameraMatrix(px - 6, py - 6, pz + 4, tx, ty, (tz or 0) + 1)
            setTimer(function()
                if isElement(localPlayer) and isElement(target) then
                    setCameraTarget(localPlayer, target)
                end
            end, 120, 1)
        else
            setCameraTarget(localPlayer, localPlayer)
        end
        pcall(setCameraInterior, 0)
        fadeCamera(true, 0)
    end
    showChat(true)
    setTimer(function()
        if isElement(localPlayer) then
            local target = getPedOccupiedVehicle(localPlayer) or localPlayer
            setCameraTarget(localPlayer, target)
            fadeCamera(true, 0)
        end
    end, 250, 1)

    -- Short MTA-internal proof that this ran on the standalone server.
    setTimer(function()
        if not isElement(localPlayer) then return end
        local okName, serverName = pcall(getServerName)
        local cx, cy, cz, lx, ly, lz = getCameraMatrix()
        local x, y, z = getElementPosition(localPlayer)
        triggerServerEvent("screenprobe:report", localPlayer,
            ("WATCH pos=%.1f,%.1f,%.1f cam=%.1f,%.1f,%.1f->%.1f,%.1f,%.1f target=%s server=%s")
            :format(x, y, z, cx or 0, cy or 0, cz or 0, lx or 0, ly or 0, lz or 0,
                tostring(isElement(getCameraTarget()) and getElementType(getCameraTarget()) or "nil"),
                tostring(okName and serverName or "unknown")))
    end, 3000, 1)

    triggerServerEvent("screenprobe:report", localPlayer, "forceCamera applied")
end)

addEvent("ngl:loginOk", true)
addEventHandler("ngl:loginOk", root, function()
    destroyPanel()
end)

-- Runs LAST (low-10). Resets any leaked render target and forces the fade open.
addEventHandler("onClientRender", root, function()
    pcall(dxSetRenderTarget)
    fadeCamera(true, 0)
    if not isElement(PANEL) then return end
    local sx, sy = guiGetScreenSize()
    -- No full-screen dark draw here: repeated spawn/UI events already kept the
    -- ng-loadscreen overlay alive and produced the black screen.
    dxDrawText("EMERGENCY LOGIN PANEL - TYPE YOUR ACCOUNT ABOVE",
        0, 8, sx, 34, tocolor(255, 215, 110, 255), 1.2, "default-bold", "center", "center")
end, false, "low-10")

-- Highest-priority watchdog for the temporary protected session. It runs
-- AFTER every other onClientRender handler, so a leaked render target or a
-- stale cinematic camera cannot repaint black over the connector world.
addEventHandler("onClientRender", root, function()
    pcall(dxSetRenderTarget)
    if getElementData(localPlayer, "zx:protected") ~= true then return end
    fadeCamera(true, 0)

    local target = getPedOccupiedVehicle(localPlayer) or localPlayer
    local cx, cy, cz = getCameraMatrix()
    local tx, ty, tz = getElementPosition(target)
    local distance = math.sqrt((cx - tx) ^ 2 + (cy - ty) ^ 2 + (cz - tz) ^ 2)
    local camTarget = getCameraTarget()
    if distance > 80 or not isElement(camTarget)
        or (camTarget ~= target and camTarget ~= localPlayer) then
        setCameraTarget(localPlayer, target)
    end
end, false, "high")

-- One-time state report, including the server name read from inside MTA.
local reported = false
addEventHandler("onClientRender", root, function()
    if reported then return end
    reported = true
    local x, y, z = getElementPosition(localPlayer)
    local cx, cy, cz, lx, ly, lz = getCameraMatrix()
    local okName, serverName = pcall(getServerName)
    triggerServerEvent("screenprobe:report", localPlayer,
        ("pos=%.1f,%.1f,%.1f cam=%.1f,%.1f,%.1f->%.1f,%.1f,%.1f cursor=%s server=%s")
        :format(x, y, z, cx, cy, cz, lx, ly, lz, tostring(isCursorShowing()),
            tostring(okName and serverName or "unknown")))
end)
