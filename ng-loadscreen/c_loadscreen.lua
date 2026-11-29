--[[
    ng-loadscreen - lightweight DX loading overlay (zero CEF)
    Two phases:
      1. "city preparing"  - shown while the GTA V map syncs and the spawn
                             area is pre-loaded (triggered by the server)
      2. "area streaming"  - shown right after the character spawns, with
                             a REAL progress bar (stream-in counter), until
                             the surroundings are built (or a hard cap)
    Never sticks: both phases have hard time caps.
]]

local overlayActive = false
local overlayEnd = 0
local streamedCount = 0
-- 2026-11-25 root fix: a repeated ngc:charSpawned event must NEVER restart
-- the opaque full-screen overlay after the character is already in the world.
local spawnSeen = false
local TARGET = 100            -- stream-ins counted as "area ready" (LC)
local MAX_MS = 12000          -- hard cap, spawn phase (LC)
local PREPARE_MS = 15000      -- hard cap, city-preparing phase (LC)
                              -- was 95s for the old GTA V map sync; LC is a
                              -- fraction of that and the long cap made every
                              -- spawn LOOK frozen behind a black overlay)

local sw, sh = guiGetScreenSize()

-- 2026-11-25: the login UI owns the screen. Once the server has opened it,
-- no loading phase may cover it again (that dark full-screen image looked
-- exactly like a frozen black screen on this machine).
local function loginOwnsScreen()
    local ok, value = pcall(function()
        if getElementData(localPlayer, "zx:protected") == true then return true end
        return getElementData(localPlayer, "ngl:open") == true
    end)
    return ok and value == true
end

-- Custom loading artwork supplied by the player, drawn aspect-cover behind
-- the title / progress bar. The source image is 16:9 (1672x941), so it fills
-- a normal gameplay screen without the old portrait crop.
local bgTex = nil
-- cached background geometry (recomputed only on texture/size change) to avoid
-- per-frame dxGetMaterialSize + math work (lag source during spawn overlay)
local bgCache = nil
addEventHandler("onClientResourceStart", resourceRoot, function()
	bgTex = dxCreateTexture("bg_dark.png", "argb", false, "clamp")
	if not bgTex then bgTex = nil; bgCache = nil; return end
	local tw, th = dxGetMaterialSize(bgTex)
	local scale = math.max(sw / tw, sh / th)
	local dw, dh = tw * scale, th * scale
	local dy = 0
	if dh < sh then dy = (sh - dh) / 2 end
	bgCache = { dx = (sw - dw) / 2, dy = dy, dw = dw, dh = dh }
end)

local function drawBackground()
	if not bgTex then
		dxDrawRectangle(0, 0, sw, sh, tocolor(6, 6, 10, 255))
		return
	end
	if not bgCache then
		local tw, th = dxGetMaterialSize(bgTex)
		local scale = math.max(sw / tw, sh / th)
		local dw, dh = tw * scale, th * scale
		local dy = 0
		if dh < sh then dy = (sh - dh) / 2 end
		bgCache = { dx = (sw - dw) / 2, dy = dy, dw = dw, dh = dh }
	end
	dxDrawImage(bgCache.dx, bgCache.dy, bgCache.dw, bgCache.dh, bgTex)
end

local function endOverlay()
	overlayActive = false
end

addEventHandler("onClientElementStreamIn", root, function()
	if overlayActive then
		streamedCount = streamedCount + 1
		if streamedCount >= TARGET then endOverlay() end
	end
end)

addEventHandler("onClientRender", root, function()
	if loginOwnsScreen() then overlayActive = false; return end
	if not overlayActive then return end
	if getTickCount() >= overlayEnd then
		endOverlay()
		return
	end
	-- dark backdrop
	drawBackground()
	local progress = math.min(1, streamedCount / TARGET)
	dxDrawText("LIBERTY CITY", 0, sh * 0.40, sw, sh * 0.47,
		tocolor(235, 235, 240, 255), 2.4, "default-bold", "center", "top")
	if streamedCount > 0 then
		dxDrawText("جارٍ بناء محيطك... / Building your surroundings...",
			0, sh * 0.475, sw, sh * 0.51,
			tocolor(180, 185, 195, 255), 1.2, "default", "center", "top")
	else
		dxDrawText("جارٍ تجهيز مدينة ليبرتي... / Preparing Liberty City...",
			0, sh * 0.475, sw, sh * 0.51,
			tocolor(180, 185, 195, 255), 1.2, "default", "center", "top")
	end
	local bw = sw * 0.4
	local bx = (sw - bw) / 2
	dxDrawRectangle(bx, sh * 0.56, bw, 22, tocolor(40, 44, 52, 255))
	dxDrawRectangle(bx, sh * 0.56, bw * progress, 22, tocolor(74, 163, 255, 255))
end)

-- phase 1: the city is syncing / the spawn area is being pre-loaded
addEvent("ngc:cityPreparing", true)
addEventHandler("ngc:cityPreparing", root, function()
	if spawnSeen or loginOwnsScreen() then overlayActive = false; return end
	streamedCount = 0
	overlayEnd = getTickCount() + PREPARE_MS
	overlayActive = true
end)

-- phase 2: the character spawned - switch to the streaming progress bar once.
addEventHandler("ngc:charSpawned", root, function()
	local firstSpawn = not spawnSeen
	spawnSeen = true
	if loginOwnsScreen() then overlayActive = false; return end
	if not firstSpawn then
		-- Duplicate events used to restart a black full-screen overlay forever.
		overlayActive = false
		return
	end
	if overlayActive then
		-- keep the preparing overlay but refresh its window for streaming
		streamedCount = 0
		overlayEnd = math.max(overlayEnd, getTickCount() + MAX_MS)
	else
		streamedCount = 0
		overlayEnd = getTickCount() + MAX_MS
		overlayActive = true
	end
end, false)

-- Hide the loading overlay while the character selection screen is open so
-- it can never paint over the character list / empty-state message.
addEvent("ngc:showCharList", true)
addEventHandler("ngc:showCharList", root, function()
	overlayActive = false
end)

-- 2026-11-24 black-screen fix: the login UI owns the screen from the moment
-- the server opens it. A stale city-preparing overlay must never sit on top
-- of it (its dark full-screen image looked like a frozen black screen).
addEvent("ngl:open", true)
addEventHandler("ngl:open", root, function()
	spawnSeen = false
	overlayActive = false
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
	overlayActive = false
end)
