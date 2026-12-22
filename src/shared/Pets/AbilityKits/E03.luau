-- E03 Fission Newt: newt, Tier open (built as 4), Rapid tempo, radiation yellow, orange and hazard black.
-- Power: atomic energy. Two small suns orbit its shoulders and it can split or fuse them.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E03 Fission Newt").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7 (damage per minute holds). Every number is
-- "proposal: E03 batch 7" unless the roster line states it (heights and sizes noted). Decisions:
-- D:\Roblox\SuperheroPets\ability\E03\PROGRESS.md ("Decisions").
--
-- Hook, Chain reaction (server op "fission", AbilityMechanics/Ops/fission.luau, batch 7 registry, lead-approved 10 Dec):
-- every hit leaves a glowing charge on the enemy for 6 s; a charged enemy hit again bursts (a disc of radius 10 at its
-- feet, share x the part's damage to every enemy of the caster's zone inside, no cap) and passes a charge to every enemy
-- the burst touches; an already charged enemy in a burst bursts in turn (chain), each enemy at most once per cast. The
-- Q's ring part detonates every charge on the field (detonate = "zone"). Clients read abilityKit.hook.fission and the
-- op's Mark CastVerbs (phase "fission", key "Fission").
-- Lead condition (10 Dec): bursts are extra damage, so `share` and the part shares are tuned so each row's DPM on a
-- typical pack stays in the batch-6 band for a Rapid kit (200-cast before/after in Decisions; Studio phase).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SHARE = 0.04 -- Studio 3 DPM (11 Dec): 0.4 ran +39% overall; held-damage ruling +5% overall, +10% per slot
local FISSION = { op = "fission", share = SHARE, radius = 10, lifetime = 6 }

return {
	id = "E03",
	name = "Fission",
	power = "Atomic energy",
	tempo = "Rapid", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "fire", -- scorched, glowing floor (F's orange floor glow is a Burn field that stays lit for its lifetime)
	palette = {
		core = c(255, 226, 110), -- hot radiation yellow: the Director's release light and cores (never pure white; the client keeps its own white-hot core)
		saturated = c(214, 150, 10), -- radiation yellow, deep enough that the Director's rings and skirts read on the floor (J8)
		dark = c(40, 32, 26), -- hazard black / scorch: stripes, soot, haze, floor art
		complement = c(236, 98, 18), -- reactor orange: heat, the fireball's cooling, the floor glow
	},
	hook = {
		name = "Chain reaction",
		description = "Each hit leaves a glowing charge on the enemy. A charged enemy that is hit again bursts and passes a charge to every enemy near it.",
		fission = { share = SHARE, radius = 10, lifetime = 6 },
	},
	rows = {
		M1 = {
			id = "E03SolarSpit",
			name = "Solar spit",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Four quick beads, alternating shoulders (roster); each bursts in a small yellow ring 9 tall with a hazard-striped
			-- edge. Beats differ by token or archetype (kit loader, ruling G6): left bead across the fan, right bead down the
			-- lane, left bead across the wide fan, and the finisher: the right sun spits a big bead that bursts in two
			-- crossed hazard rings 13 tall (an atom) ahead of the caster.
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.11, travel = 0.06, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { FISSION } },
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.12 } }, windup = 0.11, travel = 0.06, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { FISSION } },
				{ archetype = "BARRAGE", footprint = { token = "F-M", scale = 0.8 }, windup = 0.11, travel = 0.06, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { FISSION } },
				{
					archetype = "NOVA", -- the finisher (Q is NOVA D-XL: no archetype + token repeat, law 4)
					footprint = { token = "D-S", anchor = "caster", scale = 0.8, forward = 13 },
					windup = 0.18, -- stage law: anticipation >= 25% of the beat
					travel = 0.08,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.5,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { FISSION },
				},
			},
		},
		E = {
			id = "E03TwinSuns",
			name = "Twin Suns",
			archetype = "ORBIT",
			-- The two suns swell to 10 across and swing out on opposite tilted orbits round the disc (roster). They cross
			-- twice; each crossing is a flash and a ring (part 1 Stun, part 2 Push). Tier 2 second set piece: the second
			-- crossing throws an upright ring 26 tall. The orbits climb to 27 (the hero height).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 16, at = 0, damage = 0.5, verbs = { { verb = "Stun", duration = 1.0 } } },
					{ token = "D-M", anchor = "caster", forward = 16, at = 0.55, damage = 0.5, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 38, -- centre 16 + the D-M radius 22
			windup = 0.7,
			travel = 0.1,
			tail = 1.3,
			damage = 3.65,
			cooldown = 18,
			hookOps = { FISSION },
		},
		F = {
			id = "E03ThermalTail",
			name = "Thermal tail",
			archetype = "WAVE",
			-- The tail unwinds one long S (roster): a heat shimmer 14 tall rolls the lane and the floor glows orange behind it
			-- (Burn field along the lane, lit for exactly its lifetime).
			footprint = { token = "L-M", anchor = "caster", sweep = { duration = 0.6 } },
			reach = 70,
			windup = 0.32,
			travel = 0.05,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Burn", duration = 4, tick = 0.5, damage = 0.07, footprint = { token = "L-M" } } }, -- roster: Burn; Tier 2 residue 4 s
			hookOps = { FISSION },
		},
		R = {
			id = "E03Split",
			name = "Split",
			archetype = "CHAIN",
			-- One sun rises and splits in two, the halves split again, and the eight pieces each seek a target, bursting 10
			-- across where they land (roster). The split happens over the caster in the wind-up (the 23-tall hero); the
			-- pieces seek enemies inside the fan (client) and the server strikes the fan once they land.
			footprint = { token = "F-M" },
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50/L01 precedent).
			tier = "Heavy",
			windup = 0.55,
			travel = 0.25,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 0.6 } },
			hookOps = { FISSION },
		},
		Q = {
			id = "E03FissionBloom",
			name = "Fission bloom",
			archetype = "NOVA",
			-- It curls its tail and the two suns spiral together over its back. They touch: one white frame (the Director's
			-- flash, behind Reduce flashes). Lock ground zero to the selected target, or 60 ahead on a blind cast.
			-- The fireball grows there, yellow to orange to red, and climbs
			-- into a mushroom cloud 70 tall (part 1, Launch) with a ring of dust racing out along the floor (part 2, Push):
			-- every charge on the field detonates in the ring's wake (fission detonate = "zone"). The cloud drifts and glows
			-- for seconds under a scorched sky.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.45, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } },
					{ token = "D-XL", anchor = "target", scale = 1.15, at = 0.55, damage = 0.55, verbs = { { verb = "Push", distance = 12 } } },
				},
			},
			reach = 106, -- blind centre 60 + the outer shockwave radius 46
			windup = 1.6,
			travel = 0.2,
			tail = 3.2,
			damage = 5.0,
			cooldown = 30,
			hookOps = {
				{ op = "fission", share = SHARE, radius = 10, lifetime = 6, part = 1 },
				{ op = "fission", share = SHARE, radius = 10, lifetime = 6, part = 2, detonate = "zone" },
			},
		},
	},
	variants = {},
}
