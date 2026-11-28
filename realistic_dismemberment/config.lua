-- ============================================================================
-- REALISTIC DISMEMBERMENT - shared configuration
-- ============================================================================
-- Edit values here only.  Both server.lua and client.lua read this table.
-- The resource never patches other resources or stock GTA files.
-- ============================================================================

DISMEMBER_CONFIG = {
    enabled = true,

    -- Weapon ID 4 = knife in GTA:SA.
    weapon = 4,

    -- onPlayerDamage / onPedDamage bodypart IDs -> internal part names.
    bodypartMap = {
        [9] = "head",     -- head
        [5] = "arm_l",    -- left arm
        [6] = "arm_r",    -- right arm
        [7] = "leg_l",    -- left leg
        [8] = "leg_r",    -- right leg
    },

    -- Bit values used in the "dismember:bits" element data (0..15).
    partBits = {
        arm_l = 1,
        arm_r = 2,
        leg_l = 4,
        leg_r = 8,
    },

    -- Chance to actually sever when a knife hits that bodypart.
    -- Head uses the NATIVE setPedHeadless() (real geometry removal).
    -- Arms/legs use genuine pre-generated DFF variants for supported skins.
    -- One knife hit always severs the hit limb.  ARMS are the exception:
    -- hitsPerArm (below) stabs are required before an arm comes off.
    chance = {
        head  = 1.0,
        arm_l = 1.0,
        arm_r = 1.0,
        leg_l = 1.0,
        leg_r = 1.0,
    },

    -- Blood / gore effects.
    blood = {
        enabled      = true,
        droplets     = 26,     -- fxAddBlood count on sever
        burstCount   = 3,      -- number of staggered bursts
        burstDelay   = 90,     -- ms between bursts
        bleedingTime = 0,      -- 0 = bleeding persists until respawn / reset
        decals       = true,   -- createEffect("blood_heli") pool on the ground
        decalCount   = 4,      -- several splats around the impact point
        decalSpread  = 0.35,   -- metres of random spread
        decalLifetime = 300000, -- 5 minutes; blood stays on the ground
    },

    -- Apply blood / bleeding / detached limb / headless to EVERY ped or player
    -- on the server, whatever model they use.  Only the real DFF geometry
    -- removal is limited to skins with generated variants (Art Clown).
    applyToAllModels = true,


    -- A single severed arm/leg must NOT kill the player.  If the knife hit
    -- would have been lethal, the damage is cancelled and health is kept.
    preventDeathOnSever = true,
    minHealthAfterSever = 60,   -- stays alive after the FIRST cut

    -- Die only after the SECOND severed part.
    deathAfterSeverCount = 2,

    -- Arms need TWO knife stabs before they are cut off.  Chest/torso hits
    -- (bodypart 3) count as arm stabs too, so a hit "in the chest" still
    -- progressively cuts an arm.  Head/legs keep the one-hit behaviour.
    hitsPerArm = 2,
    torsoCountsAsArm = true,

    -- Detached limb objects.  Gentle throw + long lifetime so the cut part
    -- visibly drops to the ground and stays there.
    limbs = {
        enabled        = true,
        lifetime       = 180000, -- 3 minutes on the ground
        impulse        = 0.7,    -- small sideways push
        upwardImpulse  = 0.6,    -- small upward push, then it falls
        spin           = 25.0,   -- tumble while falling
        maxPerPed      = 6,
    },

    -- Death behaviour.  MTA has NO native physics ragdoll for peds, so this
    -- is an animation-based "ragdoll style" fall plus real detached limbs.
    death = {
        animation         = true,
        animLib           = "ped",
        animName          = "KO_shot_front",
        forceHitLimb      = true,  -- knife kill always severs the hit bodypart
        spawnExtraLimbs   = false, -- limb already dropped when it was severed
    },

    -- Dramatic kill sequence: instead of dropping dead on the final cut, the
    -- victim performs a short dance, then the head is cut off and falls, and
    -- only then does the death animation / wasted event happen.
    deathSequence = {
        enabled    = true,
        animLib    = "dancing",
        animName   = "dance_f",
        animSpeed  = 0.6,    -- slow motion for the dramatic feel
        duration   = 1200,   -- ms of dance before the head comes off
        headCut    = true,   -- self-decapitation at the end of the sequence
        deathAnim  = "KO_shot_front",
    },

    -- Only skins listed here have real geometry variant DFFs.
    -- Detection is via element data set by the character resource:
    --   "artclown.character" / "artclown.preview"  -> prefix "artclown"
    -- Other custom skins can be added by generating variants with the same
    -- Blender generator and adding a detection rule below.
    supportedSkins = {
        { prefix = "artclown", dataFlags = { "artclown.character", "artclown.preview" } },
    },

    -- Automatic test setup: knife + a clown NPC spawned in front of the player
    -- as soon as they spawn.  Disable this before going live.
    testSetup = {
        enabled       = false,   -- TEST MODE OFF: no more clown NPC / knife
        giveKnife     = false,
        knifeAmmo     = 1,
        spawnNPC      = false,
        npcDistance   = 3.0,
        npcHealth     = 200,   -- survives several severed limbs
        npcModel      = 7,     -- neutral template; clown skin applied by data flag
        cleanupOnQuit = true,
    },

    -- One-shot cleanup when this resource starts (test artefacts only).
    cleanup = {
        removeTestNPCs      = true,
        clearNearbyVehicles = true,
        vehicleRadius       = 8,   -- metres around each player
    },

    -- Diagnostic logging of incoming knife hits (weapon / bodypart / target).
    -- Safe to leave on; only writes when a knife damage event actually fires.
    debug = true,
}
