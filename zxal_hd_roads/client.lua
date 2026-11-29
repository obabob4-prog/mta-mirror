-- ZXAL roads use their own TXD names (zxal_asphalt / zxal_pavement /
-- zxal_concrete), so lc_hd_roads' world-texture whitelist never sees them.
-- This resource reuses the already-downloaded 4K LC asphalt textures and
-- shader, and applies them to those ZXAL names only. Nothing is moved.

local TEXTURE_CANDIDATES = {
    ":lc_hd_roads/road_main_hd_4k.jpg",
    ":lc_hd_roads/road_main_hd_2k.jpg",
    ":lc_hd_roads/road_main_hd_1k.jpg",
    ":lc_hd_roads/road_main_4k.jpg",
    ":lc_hd_roads/road_main_2k.jpg",
    ":lc_hd_roads/road_main_1k.jpg",
}
local MACRO_CANDIDATES = {
    ":lc_hd_roads/road_industrial_hd_2k.jpg",
    ":lc_hd_roads/road_industrial_hd_1k.jpg",
    ":lc_hd_roads/road_industrial_2k.jpg",
    ":lc_hd_roads/road_industrial_1k.jpg",
}
local TARGETS = { "zxal_asphalt", "zxal_pavement", "zxal_concrete" }

local shader = nil
local hdTexture = nil
local macroTexture = nil
local applied = 0

local function pickTexture(candidates)
    for _, path in ipairs(candidates) do
        local tex = dxCreateTexture(path, "argb", true, "wrap")
        if tex then return tex, path end
    end
    return nil, "none"
end

local function apply()
    if isElement(shader) then destroyElement(shader) end
    shader = nil
    applied = 0

    if not isElement(hdTexture) then
        hdTexture, hdPath = pickTexture(TEXTURE_CANDIDATES)
    end
    if not isElement(macroTexture) then
        macroTexture, macroPath = pickTexture(MACRO_CANDIDATES)
    end
    if not isElement(hdTexture) then
        outputDebugString("[ZXALROADS] failed to create asphalt texture", 1)
        return
    end

    shader = dxCreateShader("hd_roads_world.fx", 0, 0, false, "world")
    if not shader then
        outputDebugString("[ZXALROADS] failed to create shader", 1)
        return
    end

    dxSetShaderValue(shader, "hdTexture", hdTexture)
    dxSetShaderValue(shader, "macroTexture", macroTexture)
    dxSetShaderValue(shader, "detailStrength", 0.12)
    dxSetShaderValue(shader, "preserveMarkings", 0)

    for _, name in ipairs(TARGETS) do
        if engineApplyShaderToWorldTexture(shader, name) then
            applied = applied + 1
        end
    end

    triggerServerEvent("zxalhd:ready", resourceRoot, applied, hdPath or "none", macroPath or "none")
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    apply()
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    if isElement(shader) then destroyElement(shader) end
    if isElement(hdTexture) then destroyElement(hdTexture) end
    if isElement(macroTexture) then destroyElement(macroTexture) end
end)
