-- L05 Duskfang (was Duskbell) (grey-headed flying fox), pet ability overhaul Phase 4 batch 5. Its presence migrates L05.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L05 Duskfang"):
-- Tier 2 · Standard · dusk purple and blood-orange · Power: Vampiric drain · Hook: Drain.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs (Standard tempo: today's values).
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: L05 batch 5" for the owner's review. M1 beats 2-3 use WAVE L-S and LEAP D-S because
-- the kit loader needs a different token or archetype per beat (ruling G6); the roster's RUSH F-S is beat 1.
-- Decisions: D:\Roblox\SuperheroPets\ability\L05\PROGRESS.md ("Decisions").
--
-- Hook "Drain" (server op `drain`, AbilityMechanics/Ops/drain.luau, lead-approved 2 Dec 17:45): every enemy each part
-- hits gives one orange life mote that heals the L05 pet and its owner by perMote x max health; overfill becomes one
-- shield pool on the owner (max 0.5 of max health, lost 8 s after the last fill) that refunds damage to either body.
-- Clients read abilityKit.hook.drain and the owner attributes AbilityDrainL05 / AbilityDrainShieldL05.
--
-- Rig (cloud v299): DuskbellRig, skinned body-plan kind `avian`, 17 bones; sockets are bones (CastOrigin, GroundFX,
-- Label). Fangs and eyes are species parts on the Head bone.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: motes per enemy hit, as a fraction of max health.
local DRAIN_M1 = { op = "drain", perMote = 0.01 }
local DRAIN = { op = "drain", perMote = 0.02 }
local DRAIN_Q = { op = "drain", perMote = 0.03 }

local kit = {
	id = "L05",
	name = "Duskfang",
	power = "Vampiric drain",
	tempo = "Standard", -- roster-4
	residue = "energy", -- dusk light and motes: glowing residue, no rubble
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E, ground residue 4 s)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated and dark read as dusk shade on the floor, not a bright disc. The species art (white-hot
	-- core, dusk purple, deep plum haze, blood-orange motes and moon) is AbilitySpecies/L05.luau ART.
	palette = { core = c(236, 150, 96), saturated = c(62, 30, 86), dark = c(34, 20, 48), complement = c(200, 74, 34) },
	hook = {
		name = "Drain",
		description = "Every hit pulls an orange life mote back to Duskfang. Each mote heals Duskfang and its owner; healing past full becomes a shield that soaks the next hits and fades 8 s after the last mote.",
		drain = { shieldMax = 0.5, lifetime = 8 },
	},
	rows = {
		M1 = {
			name = "Night bite",
			archetype = "RUSH",
			reach = 24, -- design: M1 reach 22-30
			-- Three swooping bites, each leaving a purple wing arc 10 tall and drawing a stream of motes back: a swoop
			-- bite across the fan (wing arc 10), a backhand swoop whose wing arc flies down the short lane, and the
			-- finisher, a rising pounce that crashes down with crossed wing arcs 13 tall and a white-hot jaw snap.
			beats = {
				{
					archetype = "RUSH",
					footprint = { token = "F-S", scale = 0.9 },
					movement = { kind = "Dash", distance = 6, duration = 0.12 },
					windup = 0.18,
					travel = 0.04,
					tail = 0.4,
					damage = 1.0,
					cooldown = 0.5,
					hookOps = { DRAIN_M1 },
				},
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.8, sweep = { duration = 0.16 } }, windup = 0.2, travel = 0.05, tail = 0.42, damage = 1.0, cooldown = 0.5, hookOps = { DRAIN_M1 } },
				{
					archetype = "LEAP",
					footprint = { token = "D-S", scale = 0.85, forward = 8 },
					movement = { kind = "Leap", distance = 8, height = 5, duration = 0.26 },
					windup = 0.3, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.7,
					hookOps = { DRAIN_M1 },
				},
			},
		},
		E = {
			name = "Colony",
			archetype = "ROAMER",
			-- It bursts into a hundred small bats that pour down the lane as a dark cloud 22 tall (its crest 26) and
			-- re-form at the far end (the Tier 2 second set piece: the re-forming whirl and a wing-flare burst). Push
			-- (proposal: the colony shoves, law 7).
			movement = { kind = "Dash", distance = 80, duration = 1.0, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = -1.0, damage = 0.7, sweep = { duration = 1.0 },
						verbs = { { verb = "Push", distance = 8 } } },
					{ token = "D-S", anchor = "caster", forward = 78, at = 0.15, damage = 0.3 },
				},
			},
			reach = 95,
			windup = 0.7,
			travel = 0.05,
			tail = 1.4,
			damage = 3.6,
			cooldown = 18, -- legacy L05DuskToll
			hookOps = { DRAIN },
		},
		F = {
			name = "Mist form",
			archetype = "BLINK",
			-- It turns to purple mist, flows through the pack (a fast immune dash) and re-forms behind it with a wing
			-- slash: a wing crescent 14 tall cutting back across the disc.
			movement = { kind = "Dash", distance = 34, duration = 0.3, start = 0, immune = true, immuneFor = 0.2 },
			footprint = { token = "D-S", forward = 18 },
			windup = 0.45, -- anticipation share 0.45 / 1.7 = 0.26 (stage law)
			travel = 0.35,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8, -- legacy L05BelfryReturn
			hookOps = { DRAIN },
		},
		R = {
			name = "Thrall gaze",
			archetype = "NOVA",
			-- Its eyes glow orange. A spectral bat face 18 tall rises behind it and its eyes throw a cone of dusk light
			-- that sweeps out over the fan; enemies freeze where they stand. Stun.
			footprint = { token = "F-M" },
			windup = 0.6,
			travel = 0.1,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8, -- legacy L05MutedBronze
			verbs = { { verb = "Stun", duration = 1.6 } }, -- roster: Stun
			hookOps = { DRAIN },
		},
		Q = {
			name = "Night feast",
			archetype = "VORTEX",
			-- Dusk falls and a full blood-orange moon rises low behind it. A black bat 40 across spreads its wings over the
			-- field and casts its shadow (the D-L). Orange motes lift from every enemy in the shadow and spiral into it
			-- like a whirlpool in the air (three drain pulls, Pull toward the centre); it glows brighter, folds its wings,
			-- and the stolen light bursts back out as a ring (Push). The disc sits forward 30 so the bat and the moon read
			-- ahead of the camera.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "caster", forward = 30, at = 0, damage = 0.2,
						verbs = { { verb = "Pull", distance = 10 } } },
					{ token = "D-L", anchor = "caster", forward = 30, at = 0.55, damage = 0.2,
						verbs = { { verb = "Pull", distance = 8 } } },
					{ token = "D-L", anchor = "caster", forward = 30, at = 1.1, damage = 0.2 },
					{ token = "D-L", anchor = "caster", forward = 30, at = 1.9, damage = 0.4,
						verbs = { { verb = "Push", distance = 14 } } },
				},
			},
			reach = 60,
			windup = 1.5,
			travel = 0.1,
			tail = 1.6,
			damage = 5.0,
			cooldown = 30, -- legacy L05NightCarillon
			hookOps = { DRAIN_Q },
		},
	},
	variants = {},
}

return kit
