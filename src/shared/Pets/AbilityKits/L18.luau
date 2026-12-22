-- L18 Goldchirr (swamp cicada), pet ability overhaul Phase 4 batch 3. Its presence migrates L18.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L18 Goldchirr"):
--   Tier 3 · Rapid · bright gold and rich amber · Power: Golden touch · Hook: Golden touch.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs. Row ids keep the legacy move ids
-- (ExtendedRosterCombatMoves L18) so the hotbar, cooldown display and PetMoveNames still match.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: L18 batch 3" for the owner's batch review. Damage and cooldowns are the legacy rows'
-- values before the Rapid class multiplies both by 0.7 (damage per minute holds).
--
-- Hook "Golden touch" (server op `stage`, batch 3 registry, owner S16, reused; plus baseline `markBonus`): every damaging
-- hit gilds an enemy one stage (two stages, 4 s each, refreshed by every hit). At stage two the enemy is a gold statue:
-- Stun 1.2 s and a Mark. Statue garden (R) and Treasury's gilding (Q part 1) gild to a statue at once. The next hit on a
-- statue breaks it: 1.5x damage, the Mark is consumed and gilding restarts (markBonus factor 1.5, consume, shared).
-- Built differently from the roster line (proposal, step-1 kit read D:/Roblox/SuperheroPets/ability/L18/design-step1.md):
--   "breaking a gold statue drops bonus coins": a visual coin burst at every statue break, no currency (owner decision
--     pending; batch 3 lead, 1 Dec).
--   M1 beats differ in token and archetype (batch 2 G6): a buzz front across a short fan (WAVE F-S, the roster's shimmer
--     10 tall), a crown of gilded shards at the target (ERUPT D-S), a gold wing blade stamped down a short lane (STAMP
--     L-S) and a gilding wall 14 tall rolling across a wide fan (WALL F-M, finisher).
--   E's nuggets and ingots erupt 22 tall as the roster says; the 26-tall lode crest at the vein's front is the hero.
--   F's coins are 4 across in flight; the 13-tall spinning coin fountain they leave from is the hero.
--   R's statues are enemy-sized; the 17-tall ring of gold-leaf petals is the hero.
--   Q's gold sheet covers the D-L footprint (law 10), the amber grade and an amber Atmosphere cover the rest of the field
--     and the sky; the vault door hangs beside and beyond the mountain (caster's left), leaned back toward the follow
--     camera so it reads whole, and the pour arcs from it into the mountain's flank; the mountain bursts as a 50-tall coin
--     pillar (the 45+ hero) before the shower.
--
-- Rig (cloud): atlas body (AtlasPetRig.Build "L18", recipe cicada), groups Body, Head, FaceJaw, ForeL, MidL, HindL,
-- ForeR, MidR, HindR, WingL, WingR, Tail, Emitter, EmitterL, EmitterR; attachments GroundFX, Label, PortraitAim,
-- CastOrigin, CastOriginL, CastOriginR.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STAGE_NEED = 2 -- proposal: two gildings make a statue ("turns to gold for a moment", Rapid hits)
local STAGE_LIFE = 4 -- proposal: a gilding stage clears 4 s after the last hit that gilded it
local STATUE_STUN = 1.2 -- roster "Stun"; design range 1.2-2 s ("for a moment")
local STATUE_MARK = 2.5 -- proposal: a statue (its Mark and held stage) lasts 2.5 s unless broken first
local BREAK_FACTOR = 1.5 -- proposal: the breaking hit deals 1.5x

-- Golden touch: one gilding stage per hit (amount = STAGE_NEED gilds straight to a statue).
local function gild(amount, part, stun, markLife)
	return {
		op = "stage",
		key = "Gild",
		need = STAGE_NEED,
		amount = amount or 1,
		lifetime = STAGE_LIFE,
		verb = "Stun",
		duration = stun or STATUE_STUN,
		mark = true,
		markLifetime = markLife or STATUE_MARK,
		part = part,
	}
end

-- Breaking a statue: the next hit of any L18 move (avatar or pet) on a live statue deals BREAK_FACTOR and consumes it.
local BREAK = { op = "markBonus", factor = BREAK_FACTOR, consume = true, shared = true }

local kit = {
	id = "L18",
	name = "Goldchirr",
	power = "Golden touch",
	tempo = "Rapid", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue, world dim on E as well as Q, Q gains a second phase)
	residue = "sand", -- gold dust and leaf left on the floor (package 5 residue style: grains; tinted by the palette)
	-- core: warm white-gold; saturated: bright gold; dark: deep umber (alpha haze, outline shells, the vault iron);
	-- complement: rich amber (the Q sky, the Director's dim tint); accent (third hue, Tier 3): pale polished gold.
	palette = { core = c(255, 248, 226), saturated = c(255, 196, 46), dark = c(66, 40, 18), complement = c(232, 124, 30), accent = c(255, 228, 140) },
	hook = {
		name = "Golden touch",
		description = "Every hit gilds an enemy. Gilded twice, it becomes a gold statue: stunned for a moment and marked. Statue garden and Treasury turn enemies straight to statues. The next hit on a statue breaks it for 1.5x damage in a burst of coins.",
		counters = {},
		stageKey = "Gild",
		need = STAGE_NEED,
		stageLifetime = STAGE_LIFE,
		breakFactor = BREAK_FACTOR,
	},
	rows = {
		M1 = {
			id = "L18TymbalNote",
			name = "Gilding buzz",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four wing buzzes. Each sends a shimmer that leaves the floor and anything on it plated gold for a second.
			-- Every beat has its own token and archetype (Combos rule, batch 2 G6).
			beats = {
				-- 1: buzz front, a curved gold-leaf shimmer 10 tall flying across a short fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9, sweep = { duration = 0.16 } }, windup = 0.17, travel = 0.04, tail = 0.28, damage = 0.85, cooldown = 0.5, hookOps = { gild(1), BREAK } },
				-- 2: gilt crown, a ring of gilded shards 9 tall erupting at the target.
				{ archetype = "ERUPT", footprint = { token = "D-S", scale = 0.8, anchor = "target" }, windup = 0.15, travel = 0.05, tail = 0.3, damage = 0.85, cooldown = 0.5, hookOps = { gild(1), BREAK } },
				-- 3: wing stamp, a spectral gold wing blade 12 tall chops down the short lane.
				{ archetype = "STAMP", footprint = { token = "L-S", scale = 0.8 }, windup = 0.15, travel = 0.05, tail = 0.3, damage = 0.85, cooldown = 0.5, hookOps = { gild(1), BREAK } },
				-- 4 (finisher): gilding wall, overlapping gold-leaf panes 14 tall rolling across a wide fan.
				{
					archetype = "WALL",
					footprint = { token = "F-M", scale = 0.9, sweep = { duration = 0.22 } },
					windup = 0.25,
					travel = 0.04,
					tail = 0.42,
					damage = 1.3,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { gild(1), BREAK },
				},
			},
		},
		E = {
			id = "L18FoilChorus",
			name = "Gold rush",
			archetype = "FISSURE",
			-- A vein of molten gold races down the lane; nuggets and ingots erupt 22 tall behind its front, under a 26-tall
			-- lode crest at the front, and the vein bursts at the lane's end.
			footprint = { token = "L-L", sweep = { duration = 0.12 } }, -- the vein races the lane (lead review r5: peak within 0.1 s)
			reach = 95,
			windup = 0.65,
			travel = 0.04,
			tail = 1.2,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 9, duration = 0.8 } },
			hookOps = { gild(1), BREAK },
		},
		F = {
			id = "L18SoundTrellis",
			name = "Coin toss",
			archetype = "BARRAGE",
			-- A spinning fountain of coins 13 tall springs up in front of it and flings a fan of thirty gold coins 4 across;
			-- each rings as it hits.
			footprint = { token = "F-M", sweep = { duration = 0.3 } },
			windup = 0.36,
			travel = 0.06,
			tail = 0.62,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { gild(1), BREAK },
		},
		R = {
			id = "L18ResonantRoof",
			name = "Statue garden",
			archetype = "NOVA",
			-- A gold ripple spreads from it: a ring of upright gold-leaf petals 17 tall opens outward and lays down as a gold
			-- floor. Every enemy in the disc becomes a gold statue (Stun).
			footprint = { token = "D-M", sweep = { duration = 0.45 } },
			windup = 0.5,
			travel = 0.04,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { BREAK, gild(STAGE_NEED) },
		},
		Q = {
			id = "L18ChoirVault",
			name = "Treasury",
			archetype = "PILLAR",
			-- Phase 1: the floor of the field turns to a sheet of gold under an amber sky (part 1, a sweep that gilds every
			-- enemy to a statue); a vault door 40 across opens in the air beyond the field and a column of coins, crowns
			-- and gold bars pours from it for 2 s, piling into a mountain 35 tall over the statues. Phase 2: the mountain
			-- bursts into a shower of coins (part 2: every statue breaks).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", scale = 1.15, forward = 40, at = 0, damage = 0.3, sweep = { duration = 0.5 } },
					{ token = "D-L", scale = 1.15, forward = 40, at = 2.05, damage = 0.7, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } },
				},
			},
			-- The field is a disc of radius 34.5 centred 40 ahead of the caster (5.5 to 74.5 studs out), not on the target:
			-- the mountain then always stands where the follow camera frames it with the vault door beside it.
			windup = 1.3,
			travel = 0.1,
			tail = 1.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = { BREAK, gild(STAGE_NEED, 1, 2.0, 3.0) },
		},
	},
	variants = {},
}

kit.qPour = { from = -0.05, to = 2.0 } -- client: the pour, seconds after the first damaging frame
kit.qBurst = 2.05 -- client: the mountain bursts (part 2), after the first damaging frame
kit.qMountain = { height = 35, radius = 18 } -- client: the coin mountain over the target
kit.qPillar = 50 -- client: the mountain bursts upward as a coin column 50 tall (the Q's 45+ hero, PILLAR)
kit.qVault = { across = 40, beyond = 22, left = 36, height = 22, lean = 30 } -- client: the vault door beside and beyond the mountain

return kit
