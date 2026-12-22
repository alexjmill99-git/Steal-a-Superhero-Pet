-- S53 Clearbell (was Glassrain) (common moon jelly), pet ability overhaul Phase 4 batch 6. Its presence migrates S53.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S53 Clearbell"):
-- Tier 3 · Rapid · clear glass and faint violet · Power: Invisibility · Hook: Invisible.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S53 batch 6" for the owner's review. M1 beats 2-4 use L-S, D-S and F-M (all BLINK: the
-- stings from nowhere) because the kit loader needs a different token or archetype per beat (ruling G6); the roster's
-- BLINK F-S is beat 1. E is a MULTI (the six inward stings, then the sixth's own sting: Tier 2-3's second set piece on
-- E). Q is a MULTI: the D-XL invisibility front (a two-pass sweep: out, then the field snapping back in) and the drop.
-- Decisions: D:\Roblox\SuperheroPets\ability\S53\PROGRESS.md ("Decisions").
--
-- Hook "Invisible" (server op `ambush`, AbilityMechanics/Ops/ambush.luau, lead-approved 3 Dec): each caster (the avatar
-- and each pet) fades from view `after` s after its last damaging instant; a cast made from invisibility is an ambush and
-- its first damaging part crits (init's crit path). Clients read abilityKit.hook.ambush and fade the pet's own parts
-- between moves (its owner sees a faint violet outline).
--
-- Rig (cloud v238): ClearbellRig, skinned body-plan kind `medusa`, 25 bones; sockets are bones (CastOrigin, RimFX,
-- GroundFX, Label). The pet performs every move itself through the channel map; it is hidden only inside F's pop, E's
-- clone beat and the Q's invisible field (the giant jelly is the pet).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: 2.5 s of stillness after a move's last damaging instant and the jelly is gone (a Rapid kit recasts fast, so
-- an ambush needs a real pause).
local AMBUSH = { op = "ambush", after = 2.5 }

local kit = {
	id = "S53",
	name = "Clearbell",
	power = "Invisibility",
	tempo = "Rapid", -- roster-2
	residue = "energy", -- a faint violet shimmer where the stings land (no puddle, no scorch: nothing was there)
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue: sting magenta; world dim on E; the Q's second phase = the drop)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated and dark read dark on the floor. The species art (clear glass bell, strong violet rim,
	-- opaque violet gonads, violet sting flashes with lilac highlights, deep violet-black haze; no magenta: rework r1) is AbilitySpecies/S53.luau ART.
	palette = { core = c(238, 226, 255), saturated = c(62, 26, 108), dark = c(44, 22, 74), complement = c(150, 116, 226) },
	hook = {
		name = "Invisible",
		description = "Clearbell fades from view 2.5 s after it stops attacking; its owner still sees a faint outline. A move made while invisible is an ambush: its first hit is a guaranteed critical on everything it touches.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Unseen sting",
			archetype = "BLINK",
			reach = 26, -- design: M1 reach 22-30
			-- Four stings from nowhere: only a tentacle tip flashes into view, 10 long, each from a different side: the
			-- left of the fan, the right across the short lane, straight down from above onto the disc, and the finisher,
			-- four tips at once from four sides (14 tall) closing on the fan.
			beats = {
				{ archetype = "BLINK", footprint = { token = "F-S", scale = 0.9 }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { AMBUSH } },
				{ archetype = "BLINK", footprint = { token = "L-S", scale = 0.85 }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { AMBUSH } },
				{ archetype = "BLINK", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.22, travel = 0.04, tail = 0.42, damage = 1.1, cooldown = 0.45, hookOps = { AMBUSH } },
				{
					archetype = "BLINK",
					footprint = { token = "F-M", scale = 0.9 },
					windup = 0.32, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.62,
					hookOps = { AMBUSH },
				},
			},
		},
		E = {
			name = "Now you see me",
			archetype = "CLONES",
			-- Six shimmering jelly outlines (bells 9 across hanging 17 up, tentacles to the floor: 24+ tall) appear round
			-- the pack; all six lash their tentacles inward (part 1, Pull 6). Five fade into glitter. It was the sixth:
			-- the one on the caster's side turns solid and stings the centre (part 2, Tier 2-3 second set piece).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.7,
						verbs = { { verb = "Pull", distance = 6, duration = 0.4 } } },
					{ token = "D-S", anchor = "target", at = 0.45, damage = 0.3,
						verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 60,
			windup = 0.8,
			travel = 0.05,
			tail = 1.1,
			damage = 3.65, -- legacy S53GlassrainBank
			cooldown = 18, -- legacy S53GlassrainBank
			hookOps = { AMBUSH },
		},
		F = {
			name = "Vanish",
			archetype = "NOVA",
			-- It pops like a bubble in a ring of glitter 14 tall (the D-S at the pop spot, Stun) and reappears 20 studs on.
			movement = { kind = "Blink", distance = 20, behind = 0, duration = 0.05, start = 0.4, immune = true, immuneFor = 0.5 }, -- Studio 3 Dec: blink after the pop (camera stays outside the ring)
			footprint = { token = "D-S", anchor = "caster" },
			verbs = { { verb = "Stun", duration = 1.5 } },
			reach = 30,
			windup = 0.35,
			travel = 0.05,
			tail = 0.6,
			damage = 1.9, -- legacy S53Anneal
			cooldown = 7.8, -- legacy S53Anneal
			hookOps = { AMBUSH },
		},
		R = {
			name = "Invisible wall",
			archetype = "WALL",
			-- Something unseen crosses the lane: an 18-tall wall of violet-framed glass panes, nearly invisible, sweeps
			-- the L-M; only the dust bank it pushes, its lit frame edges and the enemies it hits show its shape (Push).
			footprint = { token = "L-M", sweep = { duration = 0.7 } },
			verbs = { { verb = "Push", distance = 14 } },
			reach = 70,
			windup = 0.6,
			travel = 0.05,
			tail = 0.8,
			damage = 2.3, -- legacy S53ViscosityFall
			cooldown = 11.8, -- legacy S53ViscosityFall
			hookOps = { AMBUSH },
		},
		Q = {
			name = "Nothing there",
			archetype = "BLINK",
			-- It fades, and a ripple of invisibility spreads over the D-XL (part 1, a two-pass sweep: the front runs out
			-- greying the field and back in as the field snaps into view; a hundred violet sting flashes land behind it,
			-- Slow). Second phase: the jelly hangs 40 up, 30 across, tentacles trailing to the floor, and drops on the
			-- D-S 30 ahead (part 2, Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", at = 0, damage = 0.6, sweep = { duration = 0.9, passes = 2 },
						verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-S", anchor = "caster", forward = 30, at = 2.4, damage = 0.4,
						verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 60,
			windup = 1.4,
			travel = 0.1,
			tail = 1.2,
			damage = 5.0, -- proposal (legacy S53RainKiln 1.55 was a single small hit)
			cooldown = 30, -- legacy S53RainKiln
			hookOps = { AMBUSH },
		},
	},
	variants = {},
}

return kit
