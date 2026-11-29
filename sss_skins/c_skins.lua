--[[
    sss_skins / client
    Loads the usable SSS ped skins as engineRequestModel custom IDs.
    Stock skin IDs (18/40/50/51/55) are used ONLY as skeleton bases.
    Nothing is replaced globally, so no other skin/job resource is affected.

    Commands:
      /ssslist          - list available skins
      /ssskin <key>     - apply one skin to yourself
      /sssoff           - restore your previous skin
]]

local SKINS = {
    { key = "mucilon", name = "ByMUCILON",            base = 55, dff = "models/mucilon.dff", txd = "models/mucilon.txd" },
    { key = "clown_f", name = "Clown F (PALHACA)",    base = 40, dff = "models/clown_f.dff", txd = "models/clown_f.txd" },
    { key = "clown_m", name = "Clown M (PALHACO)",    base = 51, dff = "models/clown_m.dff", txd = "models/clown_m.txd" },
    { key = "remista", name = "ByRemista PVP",        base = 50, dff = "models/remista.dff", txd = "models/remista.txd" },
    { key = "rupra",   name = "SPOILER ByRupra",      base = 18, dff = "models/rupra.dff",   txd = "models/rupra.txd" },
}

local loaded = {}
local originalModel = nil
local appliedKey = nil

local function findSkin(key)
    for _, entry in ipairs(SKINS) do
        if entry.key == key then return entry end
    end
    return nil
end

local function ensureLoaded(entry)
    if loaded[entry.key] then return loaded[entry.key] end

    local model = engineRequestModel("ped", entry.base)
    if not model then
        outputDebugString("[SSS] engineRequestModel failed: " .. entry.key)
        return nil
    end

    local txd = engineLoadTXD(entry.txd, true)
    local dff = engineLoadDFF(entry.dff, model)
    if not txd or not dff then
        outputDebugString("[SSS] load failed " .. entry.key ..
            " txd=" .. tostring(isElement(txd)) .. " dff=" .. tostring(isElement(dff)))
        if isElement(txd) then destroyElement(txd) end
        if isElement(dff) then destroyElement(dff) end
        engineFreeModel(model)
        return nil
    end

    engineImportTXD(txd, model)
    engineReplaceModel(dff, model)

    loaded[entry.key] = { model = model, txd = txd, dff = dff }
    outputDebugString("[SSS] loaded " .. entry.key .. " custom=" .. model .. " base=" .. entry.base)
    return loaded[entry.key]
end

local function applyToPreviewPeds()
    for _, ped in ipairs(getElementsByType("ped")) do
        local key = getElementData(ped, "sss.preview")
        if key then
            local entry = findSkin(key)
            local item = entry and ensureLoaded(entry)
            if item and getElementModel(ped) ~= item.model then
                setElementModel(ped, item.model)
            end
        end
    end
end

local function applySkin(key)
    local entry = findSkin(key)
    if not entry then
        outputChatBox("[SSS] Unknown skin. Use /ssslist", 255, 90, 90)
        return
    end

    local item = ensureLoaded(entry)
    if not item then
        outputChatBox("[SSS] Failed to load " .. entry.key .. " (check clientscript.log)", 255, 90, 90)
        return
    end

    if originalModel == nil then
        originalModel = getElementModel(localPlayer)
    end

    setElementModel(localPlayer, item.model)
    appliedKey = entry.key
    outputChatBox("[SSS] Applied " .. entry.name .. " (custom ID " .. item.model .. ")", 120, 255, 120)
end

local function restoreSkin()
    if originalModel ~= nil then
        setElementModel(localPlayer, originalModel)
        originalModel = nil
        appliedKey = nil
        outputChatBox("[SSS] Original skin restored", 200, 200, 200)
    else
        outputChatBox("[SSS] No SSS skin is active", 200, 200, 200)
    end
end

local function listSkins()
    outputChatBox("[SSS] Available skins:", 120, 200, 255)
    for _, entry in ipairs(SKINS) do
        local mark = (appliedKey == entry.key) and " *" or ""
        outputChatBox("  /ssskin " .. entry.key .. " -> " .. entry.name .. " (base " .. entry.base .. ")" .. mark, 220, 220, 220)
    end
    outputChatBox("[SSS] /sssoff restores your previous skin", 120, 200, 255)
end

addCommandHandler("ssskin", applySkin)
addCommandHandler("sssoff", restoreSkin)
addCommandHandler("ssslist", listSkins)

addEvent("sss:apply", true)
addEventHandler("sss:apply", root, function(key)
    if key == "off" then restoreSkin() else applySkin(key) end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
    setTimer(applyToPreviewPeds, 500, 1)
    setTimer(applyToPreviewPeds, 1000, 0)
    outputChatBox("[SSS] 5 skins ready (custom IDs, no stock replacement). /ssslist", 120, 255, 120)
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    if originalModel ~= nil then
        setElementModel(localPlayer, originalModel)
        originalModel = nil
    end
    for _, item in pairs(loaded) do
        if isElement(item.txd) then destroyElement(item.txd) end
        if isElement(item.dff) then destroyElement(item.dff) end
        if item.model then engineFreeModel(item.model) end
    end
    loaded = {}
    appliedKey = nil
end)
