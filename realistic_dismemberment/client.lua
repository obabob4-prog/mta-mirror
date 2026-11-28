-- ============================================================================
-- REALISTIC DISMEMBERMENT - client side
-- ============================================================================
-- All model IDs are requested locally with engineRequestModel(), exactly like
-- the existing custom skin resource.  Stock ped/object models are NEVER
-- replaced globally, so no other system on the server is affected.
--
-- What is REAL here:
--   * head  -> native setPedHeadless() removes head geometry
--   * arms/legs -> genuine skinned DFF variants with those vertices deleted
--   * severed limbs -> separate DFF+COL mesh objects that fall with velocity
-- What is NOT real physics:
--   * the torso death "ragdoll" is a GTA death animation (MTA has no native
--     physics ragdoll).  See README.md.
-- ============================================================================

local CFG = DISMEMBER_CONFIG
local BASE_PED = 7       -- template only, never replaced
local BASE_OBJ = 1337    -- template only, never replaced

local sharedTXD   = nil
local variants    = {}   -- [bits] = { model, dff }
local limbItems   = {}   -- [type] = { model, dff, col }
local applied     = {}   -- [element] = model id we set
local liveLimbs   = {}   -- [id] = object element
local failedAt    = {}   -- retry throttle

local function dbg(msg)
    if CFG.debug then outputDebugString("[DISMEMBER-C] " .. tostring(msg)) end
end

local function note(msg)
    outputDebugString("[DISMEMBER] " .. tostring(msg))
end

local function throttled(key, delay)
    local now = getTickCount()
    if failedAt[key] and now - failedAt[key] < (delay or 5000) then return true end
    failedAt[key] = now
    return false
end

local function getTXD()
    if isElement(sharedTXD) then return sharedTXD end
    sharedTXD = engineLoadTXD("textures/artclown.txd", true)
    if not sharedTXD then dbg("TXD load failed") end
    return sharedTXD
end

-- --------------------------------------------------------- ped variants ----
local function loadVariant(bits)
    if variants[bits] then return variants[bits] end
    if throttled("v" .. bits, 5000) then return nil end

    local model = engineRequestModel("ped", BASE_PED)
    if not model then dbg("request ped model failed bits=" .. bits) return nil end
    local txd = getTXD()
    local dff = engineLoadDFF("models/artclown_v" .. bits .. ".dff")
    if not txd or not dff then
        dbg("variant load failed bits=" .. bits)
        if isElement(dff) then destroyElement(dff) end
        engineFreeModel(model)
        return nil
    end
    engineImportTXD(txd, model)
    if not engineReplaceModel(dff, model) then
        dbg("variant replace failed bits=" .. bits)
        destroyElement(dff)
        engineFreeModel(model)
        return nil
    end
    variants[bits] = { model = model, dff = dff }
    dbg("variant ready bits=" .. bits .. " model=" .. model)
    return variants[bits]
end

-- ----------------------------------------------------------- limb mesh -----
local function loadLimb(kind)
    if limbItems[kind] then return limbItems[kind] end
    if throttled("l" .. kind, 5000) then return nil end

    local model = engineRequestModel("object", BASE_OBJ)
    if not model then dbg("request object model failed " .. kind) return nil end
    -- Wiki load order: COL -> TXD -> DFF.
    local col = engineLoadCOL("models/limb_" .. kind .. ".col")
    local txd = getTXD()
    local dff = engineLoadDFF("models/limb_" .. kind .. ".dff")
    if not dff then
        dbg("limb dff failed " .. kind)
        if isElement(col) then destroyElement(col) end
        engineFreeModel(model)
        return nil
    end
    -- Correct MTA order: TXD -> DFF -> COL.  Replacing COL before the model
    -- can leave the object without working collision, so it never falls.
    if isElement(txd) then engineImportTXD(txd, model) end
    if not engineReplaceModel(dff, model) then
        dbg("limb replace failed " .. kind)
        destroyElement(dff)
        if isElement(col) then destroyElement(col) end
        engineFreeModel(model)
        return nil
    end
    if isElement(col) then engineReplaceCOL(col, model) end
    limbItems[kind] = { model = model, dff = dff, col = col }
    dbg("limb ready " .. kind .. " model=" .. model)
    return limbItems[kind]
end

-- --------------------------------------------------------------- blood -----
local function bloodAt(x, y, z, part)
    if not CFG.blood.enabled then return end
    local dx, dy, dz = 0, 0, 0.25
    if part == "head" then        dx, dy, dz = -0.2, 0.1, 0.9
    elseif part == "arm_l" then   dx, dy, dz = -0.9, 0.1, 0.4
    elseif part == "arm_r" then   dx, dy, dz =  0.9, 0.1, 0.4
    elseif part == "leg_l" then   dx, dy, dz = -0.4,-0.6, 0.5
    elseif part == "leg_r" then   dx, dy, dz =  0.4,-0.6, 0.5 end

    if fxAddBlood then
        pcall(fxAddBlood, x, y, z, dx, dy, dz, CFG.blood.droplets, 1.0)
        for i = 1, CFG.blood.burstCount do
            setTimer(function()
                if fxAddBlood then
                    pcall(fxAddBlood,
                        x + math.random(-12, 12) / 100,
                        y + math.random(-12, 12) / 100,
                        z, dx, dy, dz - 0.15, 8, 0.9)
                end
            end, CFG.blood.burstDelay * i, 1)
        end
    end
    if CFG.blood.decals then
        local spread = CFG.blood.decalSpread or 0.35
        for i = 1, (CFG.blood.decalCount or 1) do
            local ox = (math.random(-100, 100) / 100) * spread
            local oy = (math.random(-100, 100) / 100) * spread
            local ok, fx = pcall(createEffect, "blood_heli",
                                 x + ox, y + oy, z + 0.04 + (i * 0.002))
            if ok and isElement(fx) then
                setTimer(function()
                    if isElement(fx) then destroyElement(fx) end
                end, CFG.blood.decalLifetime or 120000, 1)
            end
        end
    end
end

-- ------------------------------------------------------------- limb drop ---
local function spawnLimb(d)
    if not CFG.limbs.enabled or not d then return end
    local it = loadLimb(d.type)
    if not it then return end
    local obj = createObject(it.model, d.x, d.y, d.z, d.rx or 0, d.ry or 0, d.rz or 0)
    if not isElement(obj) then return end
    -- Force a dynamic, unfrozen object so gravity drops it to the ground.
    if setElementFrozen then pcall(setElementFrozen, obj, false) end
    if setElementCollisionsEnabled then pcall(setElementCollisionsEnabled, obj, true) end
    setElementVelocity(obj, 0, 0, 0)
    setElementVelocity(obj, d.vx or 0, d.vy or 0, d.vz or 0)
    liveLimbs[d.id] = obj
    -- MTA can ignore the replaced COL on a private object model, leaving the
    -- part floating.  Let physics run briefly, then guarantee it is resting on
    -- the ground surface (including the severed head).
    setTimer(function()
        if not isElement(obj) then return end
        local x, y, z = getElementPosition(obj)
        local gz = getGroundPosition(x, y, z + 1.5) or (z - 1)
        if z - gz > 0.3 then
            setElementPosition(obj, x, y, gz + 0.12)
            setElementVelocity(obj, 0, 0, 0)
            dbg("limb grounded id=" .. d.id .. " type=" .. d.type)
        end
    end, 1200, 1)
    dbg("limb object created id=" .. d.id .. " type=" .. d.type)
end

-- ---------------------------------------------------------- state apply ----
local function syncElement(e)
    if not isElement(e) then return end
    local etype = getElementType(e)
    if etype ~= "player" and etype ~= "ped" then return end

    -- Native head removal (real geometry flag, works for every skin).
    local headless = getElementData(e, "dismember:headless") and true or false
    if setPedHeadless then pcall(setPedHeadless, e, headless) end

    local bits   = tonumber(getElementData(e, "dismember:bits")) or 0
    local prefix = getElementData(e, "dismember:skinPrefix") or ""
    -- The test NPC must ALWAYS look like Art Clown, even if the other skin
    -- resource has not applied (or another resource overwrote) its model.
    -- We own its skin: v0 = full clown, vN = clown minus severed limbs.
    local isTest = getElementData(e, "dismember.testNPC") and true or false

    local wantBits = nil
    if bits > 0 and prefix == "artclown" then
        wantBits = bits
    elseif isTest then
        wantBits = 0
    end

    if wantBits then
        local want = loadVariant(wantBits)
        if want and getElementModel(e) ~= want.model then
            setElementModel(e, want.model)
            applied[e] = want.model
            dbg("variant applied to " .. etype .. " bits=" .. wantBits)
        end
    elseif bits == 0 and applied[e] and not isTest then
        -- Returning to the neutral template lets custom_playable_character
        -- safely re-apply its own artclown model on its next timer tick.
        setElementModel(e, BASE_PED)
        applied[e] = nil
    end
end

local function syncAll()
    for _, e in ipairs(getElementsByType("player")) do syncElement(e) end
    for _, e in ipairs(getElementsByType("ped")) do syncElement(e) end
end

-- --------------------------------------------------------------- events ----
addEvent("dismember:blood", true)
addEventHandler("dismember:blood", root, function(x, y, z, part) bloodAt(x, y, z, part) end)

addEvent("dismember:spawnLimb", true)
addEventHandler("dismember:spawnLimb", root, spawnLimb)

addEvent("dismember:removeLimb", true)
addEventHandler("dismember:removeLimb", root, function(id)
    local o = liveLimbs[id]
    if isElement(o) then destroyElement(o) end
    liveLimbs[id] = nil
end)

addEvent("dismember:death", true)
addEventHandler("dismember:death", root, function(e)
    if not CFG.death.animation or not isElement(e) then return end
    -- Honest limitation: this is a death ANIMATION, not a physics ragdoll.
    setPedAnimation(e, CFG.death.animLib, CFG.death.animName, -1,
                    false, false, false, false)
end)

addEvent("dismember:reset", true)
addEventHandler("dismember:reset", root, function(e)
    if isElement(e) then
        if setPedHeadless then pcall(setPedHeadless, e, false) end
        if applied[e] then setElementModel(e, BASE_PED); applied[e] = nil end
    end
end)

addEvent("dismember:clearAll", true)
addEventHandler("dismember:clearAll", root, function()
    for id, o in pairs(liveLimbs) do
        if isElement(o) then destroyElement(o) end
    end
    liveLimbs = {}
    for e, m in pairs(applied) do
        if isElement(e) then setElementModel(e, BASE_PED) end
    end
    applied = {}
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
    setTimer(syncAll, 400, 1)
    setTimer(syncAll, 500, 0)
    note("ready - variants + limb meshes loaded on demand")
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    for id, o in pairs(liveLimbs) do
        if isElement(o) then destroyElement(o) end
    end
    liveLimbs = {}
    for _, v in pairs(variants) do
        if isElement(v.dff) then destroyElement(v.dff) end
        engineFreeModel(v.model)
    end
    variants = {}
    for _, v in pairs(limbItems) do
        if isElement(v.dff) then destroyElement(v.dff) end
        if isElement(v.col) then destroyElement(v.col) end
        engineFreeModel(v.model)
    end
    limbItems = {}
    if isElement(sharedTXD) then destroyElement(sharedTXD) end
    sharedTXD = nil
end)

-- Small client helper for testing without touching the server state.
addCommandHandler("dstestlimb", function(_, kind)
    local x, y, z = getElementPosition(localPlayer)
    spawnLimb({ id = -math.random(1000), type = kind or "arm_l",
                x = x + 1, y = y, z = z + 1.5,
                rx = 0, ry = 0, rz = 0, vx = 1, vy = 0, vz = 1.5 })
end)
