-- S23 Cloudseed: spotted salamander, Tier 2, Heavy tempo, leaf green and bloom pink. Power: plant growth.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S23 Cloudseed").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S23); the display names already match the roster, so
-- there is no B-moves patch. Times in seconds and damage before the Heavy class (x1.4 cooldown and damage, +0.15 s
-- wind-up) is applied by AbilityMechanics/Tempo. Damage sums and cooldowns follow the legacy S23 rows (basic 1.02,
-- E 3.65, F 1.9, R 2.3, Q 4.65) so damage per minute holds before the hook. Every other number is
-- "proposal: S23 batch 4" for the owner's review.
--
-- Hook, growth: its seeds sprout wherever they land and keep growing for 6 s; bigger plants hit harder. The server op
-- `sprout` (AbilityMechanics/Ops/sprout.luau, batch 4 registry, owner S23, approved by the batch 4 lead 2 Dec 09:50)
-- plants a sprout (a disc of radius 6-7) at the points each move's seeds land. Every 0.5 s for 6 s each sprout strikes
-- every enemy of the caster's zone inside it for unit x share x g, g growing from 0.25 at planting to 1.0 at 6 s. The
-- plan rides to clients as abilityKit.hook.sprout, and the client draws each plant growing with g.
-- Q petal points: 12 discs on a sunflower spiral round the tree (r = 9 + 19 sqrt((k - 0.5) / 12), angle k x 137.5 deg).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function sprout(at, extra)
	local op = { op = "sprout", at = at, radius = 6, lifetime = 6, every = 0.5, share = 0.04, from = 0.25, to = 1.0 }
	for k, v in extra or {} do
		op[k] = v
	end
	return op
end

-- Q: the root tear, 12 petal bursts in 1.5 s, the autumn scatter. Part damages sum to 1.0 x the Q damage.
local PETAL_AT, PETAL_STEP = 1.2, 0.12 -- the petals fall from contact + 1.2 for 1.5 s (= the client's timeline)
-- Rework 1 (batch 4 lead, 2 Dec): the tree is planted 38 ahead of the caster on the cast direction (was the target), so
-- the follow camera sees the trunk, its blooming crown and its root ring instead of a trunk in front of the lens. The
-- D-XL disc (r 38) still reaches back to the caster. Proposal: S23 batch 4.
local Q_FORWARD = 38
local qParts = {
	{ token = "D-XL", scale = 0.95, anchor = "caster", forward = Q_FORWARD, at = 0.2, damage = 0.3,
		verbs = { { verb = "Launch", height = 14, duration = 1.0 } } }, -- the roots tear up the field in a ring
}
for k = 1, 12 do
	local r = 9 + 19 * math.sqrt((k - 0.5) / 12)
	local a = math.rad(k * 137.5)
	table.insert(qParts, { token = "D-S", scale = 0.85, anchor = "caster", side = math.floor(r * math.sin(a) * 10 + 0.5) / 10,
		forward = Q_FORWARD + math.floor(r * math.cos(a) * 10 + 0.5) / 10, at = PETAL_AT + (k - 1) * PETAL_STEP, damage = 0.025 })
end
table.insert(qParts, { token = "D-XL", scale = 1.0, anchor = "caster", forward = Q_FORWARD, at = 3.1, damage = 0.4,
	verbs = { { verb = "Push", distance = 12 } } }) -- the autumn tree scatters (part 14)

return {
	id = "S23",
	name = "Cloudseed",
	power = "Plant growth",
	tempo = "Heavy", -- roster-4
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E: the knots bloom; ground residue lasts 4 s)
	residue = "sand", -- torn earth and leaf litter (package 5 residue style; tinted by the palette)
	palette = {
		-- Rework 1 (lead, S31/S32 precedent): these roles feed the Director and GroundReaction (release light, rings,
		-- Burn film and residue). A light pink saturated drew F's Burn film as a pale pink disc, so saturated is a deep
		-- leaf green and core a mid bloom pink; the species module draws its own white-hot, bloom pink and umber.
		core = c(206, 96, 140), -- deep bloom pink (Director release light, film centre)
		saturated = c(30, 72, 28), -- deep leaf green (Burn film, residue, Director rings)
		dark = c(62, 40, 28), -- bark umber (alpha-blended soil haze, trunks, roots, thorn bodies)
		complement = c(92, 196, 70), -- leaf green (the Director's dim tint)
	},
	hook = {
		name = "Growth",
		description = "Its seeds sprout wherever they land and keep growing for 6 s. Every half second each sprout strikes everything around it, and the bigger it grows the harder it hits.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S23PodBead",
			name = "Pod bead",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three lobbed pods. Each bursts into a spiked seed-flower that snaps shut on what is near: 1 a two-lobed
			-- jaw 9 tall, 2 a five-petal tulip crown 9 tall closing upward, 3 (finisher) a lotus 13 tall whose double
			-- ring of petals folds over into a spiked ball and pulls in. Every beat has its own archetype (Combos rule).
			-- The pod flies from release, lands 0.12 s before contact, the flower opens, and it snaps shut on the
			-- contact frame (the damage); stage law: anticipation (with Heavy's +0.15) >= 25%, tail >= wind-up + travel.
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.2, travel = 0.26, tail = 0.62, damage = 1.0, cooldown = 0.45, hookOps = { sprout("origin", { share = 0.03 }) } },
				{ archetype = "ERUPT", footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.2, travel = 0.26, tail = 0.62, damage = 1.0, cooldown = 0.45, hookOps = { sprout("origin", { share = 0.03 }) } },
				{
					archetype = "VORTEX",
					footprint = { token = "D-S", scale = 1.0, anchor = "target" },
					windup = 0.3,
					travel = 0.3,
					tail = 0.8,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Pull", distance = 6, duration = 0.3 } }, -- snaps shut on what is near
					hookOps = { sprout("origin", { share = 0.03 }) },
				},
			},
		},
		E = {
			id = "S23CloudseedBank",
			name = "Cloudseed bank",
			archetype = "FISSURE",
			-- Vines thick as tree trunks burst along the lane in a wave 24 tall and knot together overhead (part 1, the
			-- front sweeps the L-L lane in 0.7 s; Launch). Tier 2 second set piece: every knot bursts into pink bloom
			-- and the bank of seed-cloud rolls over the vine tops (part 2, the whole lane).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = 0, damage = 0.7, sweep = { duration = 0.7 }, -- rework 1: 0.4 was tried (gate7: zone E hit 0 of 10 mobs), back to 0.7
						verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
					{ token = "L-L", anchor = "caster", at = 0.95, damage = 0.3 },
				},
			},
			reach = 95,
			windup = 0.7,
			travel = 0.05,
			tail = 1.5,
			damage = 3.65,
			cooldown = 18,
			hookOps = { sprout("lane", { count = 4, radius = 7, part = 1 }) },
		},
		F = {
			id = "S23FloatingNursery",
			name = "Floating nursery",
			archetype = "TOTEM",
			-- A cloud of seed fluff drifts over the D-M disc and hangs there 4 s; each pulse drops tufts, and each tuft
			-- that lands sprouts a thorn. The disc burns 4 s (real Burn field). The pulse tufts are the hook's sprouts.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.25,
						verbs = { { verb = "Burn", duration = 4, tick = 0.5, damage = 0.08, footprint = { token = "D-M" } } } },
					{ token = "D-M", anchor = "target", at = 1.0, damage = 0.25 },
					{ token = "D-M", anchor = "target", at = 2.0, damage = 0.25 },
					{ token = "D-M", anchor = "target", at = 3.0, damage = 0.25 },
				},
			},
			reach = 46, -- a blind cast hangs the cloud 24 ahead (46 - 22)
			windup = 1.2, -- Studio: stage law (anticipation >= 25% of contact + 3.0 + tail); the cloud gathers at the gills
			travel = 0.05, -- gate 2: the cloud drifts over in the wind-up; release is the first drop (burst law)
			tail = 0.5, -- the 4 s Burn is the verb's own clock; the nursery fades 0.5 s after the last pulse
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { sprout("ring", { count = 6, ringRadius = 12, part = 1 }) },
		},
		R = {
			id = "S23GerminationFront",
			name = "Germination front",
			archetype = "ERUPT",
			-- Sprouts race across the F-M fan in six rows (r 6 to 31, the front crossing 32 studs in 0.3 s), each row a
			-- line of spears, the outer rows 16-18 tall, like a field coming up in fast forward. Two parts follow the
			-- front: the inner 0.85 fan when the front passes 27.2, the full fan at 32 with Launch.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", scale = 0.85, anchor = "caster", at = 0.255, damage = 0.5 },
					{ token = "F-M", scale = 1.0, anchor = "caster", at = 0.3, damage = 0.5,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } } }, -- roster: Launch
				},
			},
			windup = 0.5,
			travel = 0.05,
			tail = 1.2,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { sprout("fan", { count = 5, reach = 0.85, part = 2 }) },
		},
		Q = {
			id = "S23SeasonInABreath",
			name = "Season in a breath",
			archetype = "COLOSSUS",
			-- It spits one glowing seed into the centre. A tree erupts from it, trunk 12 across and 60 tall in a second,
			-- its roots tearing up the field in a ring (part 1, Launch). It blooms pink all at once; for 1.5 s the petals
			-- fall and each bursts where it lands (12 discs). The tree turns autumn gold and scatters (part 14, Push);
			-- its seeds land in a ring and sprout.
			footprint = { token = "MULTI", parts = qParts },
			reach = 84, -- rework 1: the tree stands 38 ahead of the caster whatever the target
			windup = 1.45,
			travel = 0.3,
			tail = 1.0, -- Studio: stage law (anticipation 1.6 >= 25% of 1.9 + 3.1 + 1.0); the scatter plays in it
			damage = 4.65,
			cooldown = 30,
			hookOps = { sprout("ring", { count = 8, ringRadius = 24, radius = 7, part = 14 }) },
		},
	},
	variants = {},
}
