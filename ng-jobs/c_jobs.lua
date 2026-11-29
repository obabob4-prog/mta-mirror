--[[
    ng-jobs c_jobs.lua - Job Center UI (client)
]]

local RP = exports["ng-rp"]

local JOBS_INFO = {
    { job = "taxi",     title = "TAXI DRIVER",   desc = "Drive fares around Liberty City. $90 per stop." },
    { job = "trucker",  title = "TRUCK DRIVER",  desc = "Haul cargo across the city. $170 per stop." },
    { job = "delivery", title = "COURIER",       desc = "Fast deliveries by bike. $60 per stop." },
    { job = "mechanic", title = "MECHANIC",      desc = "Roadside repairs and tow duty. $120 per stop." },
    { job = "fisher",   title = "FISHER",        desc = "Work the Liberty Docks. $45 per catch." },
    { job = "trader",   title = "TRADER",        desc = "Move goods between markets. $130 per stop." },
    { job = "unemployed", title = "UNEMPLOYED",  desc = "Collect basic unemployment pay ($250)." },
}

-- 2026-11-23: the job panel could be dismissed and then instantly pop back up
-- (or ignore the HIDE button) when a marker kept re-requesting it.  Every
-- close path now sets a short suppression window, and an independent
-- high-priority click handler + F7 give two extra ways out.
local suppressUntil = 0
local lastDebug = 0

local function uidbg(msg)
    if getTickCount() - lastDebug < 150 then return end
    lastDebug = getTickCount()
    triggerServerEvent("ngj:uidbg", localPlayer, tostring(msg))
end

local function closeJobs(reason)
    suppressUntil = getTickCount() + 6000
    uidbg("CLOSE " .. tostring(reason))
    RP:closeWindow("jobs")
end

local function hideRect()
    local sw, sh = guiGetScreenSize()
    local x = math.floor(700 * (sw / 1920))
    local y = math.floor(200 * (sh / 1080))
    local w = math.floor(540 * (sw / 1920))
    local h = math.floor(620 * (sh / 1080))
    return x + math.floor(0.66 * w), y + math.floor(0.90 * h),
           math.floor(0.28 * w), math.floor(0.07 * h)
end

local function inRect(cx, cy, x, y, w, h)
    return cx >= x and cx <= x + w and cy >= y and cy <= y + h
end

addEvent("ngj:showJobCenter", true)
addEventHandler("ngj:showJobCenter", root, function(currentJob)
    local now = getTickCount()
    if now < suppressUntil then
        uidbg(string.format("SHOW-SUPPRESSED left=%.1fs", (suppressUntil - now) / 1000))
        return
    end
    uidbg("SHOW job=" .. tostring(currentJob))

    RP:openWindow("jobs", "LIBERTY CITY JOB CENTER", 700, 200, 540, 620)
    RP:windowClear("jobs")
    RP:windowLabel("jobs", "cur", "Current job: " .. tostring(currentJob), 0.06, 0.09, 0.88, 0.05, 0.9, tocolor(74, 163, 255, 255), "center", "center")
    local y = 0.16
    for _, j in ipairs(JOBS_INFO) do
        RP:windowButton("jobs", "j_" .. j.job, j.title, 0.06, y, 0.30, 0.075, function()
            triggerServerEvent("ngj:pickJob", localPlayer, j.job)
        end, j.job == currentJob and tocolor(40, 96, 160, 200) or nil)
        RP:windowLabel("jobs", "d_" .. j.job, j.desc, 0.38, y, 0.58, 0.075, 0.8, tocolor(150, 160, 172, 255), "left", "center")
        y = y + 0.09
    end
    RP:windowLabel("jobs", "note", "Police & medic roles are assigned by server administration.", 0.06, y + 0.01, 0.88, 0.05, 0.8, tocolor(150, 160, 172, 255), "center", "center")
    RP:windowButton("jobs", "work", "START /work ROUTE NOW", 0.06, 0.90, 0.58, 0.07, function()
        closeJobs("work-button")
        triggerServerEvent("ngj:work", localPlayer)
    end, tocolor(40, 96, 160, 220))
    RP:windowButton("jobs", "hide", "HIDE  [X]", 0.66, 0.90, 0.28, 0.07, function()
        closeJobs("hide-button")
    end, tocolor(170, 70, 70, 220))

    -- short watchdog: prove whether the panel is really gone after a close
    local serial = getTickCount()
    setTimer(function()
        if getTickCount() - serial > 24000 then return end
        if RP:isWindowOpen("jobs") then
            uidbg("STATE jobs=OPEN")
        else
            uidbg("STATE jobs=CLOSED")
        end
    end, 2000, 12)
end)

-- Independent click fallback.  Runs at HIGH priority so it beats any other
-- resource whose button may overlap the HIDE rectangle.
addEventHandler("onClientClick", root, function(button, state)
    if button ~= "left" or state ~= "down" then return end
    if not RP:isWindowOpen("jobs") then return end
    if getTickCount() < suppressUntil + 9000 then return end
    local sw, sh = guiGetScreenSize()
    local cx, cy = 0, 0
    if isCursorShowing() then
        local rx, ry = getCursorPosition()
        cx, cy = rx * sw, ry * sh
    end
    local hx, hy, hw, hh = hideRect()
    if inRect(cx, cy, hx, hy, hw, hh) then
        closeJobs("direct-click")
    end
end, true, "high")

-- Keyboard escape hatches
bindKey("f7", "down", function()
    if RP:isWindowOpen("jobs") then
        closeJobs("F7")
    else
        RP:closeAllWindows()
        uidbg("CLOSE all-windows F7")
    end
end)

addCommandHandler("hidejobs", function()
    closeJobs("command")
end)

addCommandHandler("hideallui", function()
    RP:closeAllWindows()
    suppressUntil = getTickCount() + 6000
    uidbg("CLOSE all-windows command")
end)

-- Server-side fallbacks (support can force-close a stuck panel).
addEvent("ngj:hide", true)
addEventHandler("ngj:hide", root, function()
    closeJobs("server-event")
    triggerServerEvent("ngj:hideAck", localPlayer)
end)

addEvent("ngj:closeAllUI", true)
addEventHandler("ngj:closeAllUI", root, function()
    RP:closeAllWindows()
    suppressUntil = getTickCount() + 6000
    uidbg("CLOSE all-windows server-event")
end)

addEvent("ngj:uidbg", true) -- declared so the server event is accepted

-- Never leave a ghost window behind when this resource stops.
addEventHandler("onClientResourceStop", resourceRoot, function()
    RP:closeWindow("jobs")
end)
