-- S34 Bowhorn (was Beacorn): gemsbok, Tier 3, Standard tempo, signal red and bowstring white. Power: trick archer.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S34 Bowhorn").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
-- Numbers are "proposal: S34 batch 2" unless tagged. Damage holds the legacy S34 rows (ExtendedRosterCombatMoves S34):
-- M1 1.02 per 0.59 s, E 3.65, F 1.9, R 1.15 x 2, Q 1.55 x 3 (owner: hold damage; no hook multiplier).
--
-- Hook, Trick arrows: the long horns are a bow's limbs with a string of light between them. Every move fires a
-- different trick arrow (light, explosive, net, glove, storm flare) and each M1 beat draws a different shot, so no two
-- in a row are the same by construction. No server op (batch-2 ops REGISTRY: S34 "none expected").

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Q: the slanted sheet of arrows falls across the whole field for 2 s (four strikes of the whole disc, 0.5 s apart),
-- then the last arrow, 40 long, hits the centre and every arrow on the field detonates (Ultimate K.O. launch).
local qParts = {}
-- The field is centred 28 studs ahead of the caster (the whole field in front of the follow camera, caster inside it).
for k = 0, 3 do
	table.insert(qParts, { token = "D-XL", anchor = "caster", forward = 28, at = k * 0.5, damage = 0.1 })
end
table.insert(qParts, { token = "D-XL", anchor = "caster", forward = 28, at = 2.3, damage = 0.6, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } })

-- R: the glove punches the lane, three afterimage gloves hang along it and re-punch in turn. The Push verb clamps at
-- 18 studs, so "push to the end" is four pushes of 18 (lead decision requested 30 Nov; see S34 design-step1.md).
local rParts = {}
for k = 0, 3 do
	table.insert(rParts, {
		token = "L-L",
		at = k * 0.3,
		damage = if k == 0 then 0.4 else 0.2,
		sweep = { duration = 0.45 },
		verbs = { { verb = "Push", distance = 18 } },
	})
end

return {
	id = "S34",
	name = "Bowhorn",
	tempo = "Standard", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 246, 236), -- white-hot, warm (arrow cores, the flare heart)
		saturated = c(236, 34, 44), -- signal red
		dark = c(62, 12, 20), -- oxblood (alpha-blended haze and smoke); the palette's dark, not near-black
		complement = c(214, 236, 255), -- bowstring white (Tier 3 third accent: flare amber in the module)
	},
	hook = {
		name = "Trick arrows",
		description = "Its long horns are a bow's limbs with a string of light between them. Each move fires a different trick arrow, and no two in a row are the same.",
	},
	rows = {
		M1 = {
			id = "S34BeaconTap",
			name = "Quick draw",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Four shots in about a second, each a light arrow with a 12-stud trail. The fourth splits into five in flight.
			beats = {
				-- 1, a flat shot that sticks in the far fan and flings a red draw-wake across it;
				{ archetype = "BARRAGE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.06, tail = 0.3, damage = 0.5, cooldown = 0.3 },
				-- 2, a piercing shot down a lane, its trail left lying along it;
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.9 }, windup = 0.12, travel = 0.06, tail = 0.3, damage = 0.5, cooldown = 0.3 },
				-- 3, a lob that drops point-first on the target and sparks a ring;
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, reach = 26, windup = 0.12, travel = 0.1, tail = 0.32, damage = 0.5, cooldown = 0.3 },
				-- 4 (finisher): the arrow splits into five in flight; each sticks and erupts a 13-tall flare spike.
				{
					archetype = "BARRAGE",
					footprint = { token = "F-M", scale = 0.85 },
					windup = 0.2,
					travel = 0.1,
					tail = 0.45,
					damage = 0.92,
					cooldown = 0.5,
					verbs = { { verb = "Push", distance = 6 } },
				},
			},
		},
		E = {
			id = "S34TwinMastArc",
			name = "Explosive tip",
			archetype = "METEOR",
			residue = "fire",
			-- One arrow lobbed high with a blinking red point. It lands and a fireball 28 tall goes up. Launch. Tier 2/3
			-- second set piece: six cluster bomblets pop in a ring round the fireball.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.7, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "D-M", anchor = "target", scale = 1.1, at = 0.35, damage = 0.3 },
				},
			},
			reach = 60,
			windup = 0.6, -- the draw and the high lob (anticipation >= 25% of the cast)
			travel = 0.55, -- the arrow's fall, point blinking
			tail = 0.85, -- after the cluster part (+0.35): the server tail runs from the last part, so anticipation stays >= 25%
			damage = 3.65,
			cooldown = 18,
		},
		F = {
			id = "S34SignalLoss",
			name = "Net arrow",
			archetype = "CAGE",
			-- The arrow bursts into a net of light that drops over the pack and pins it. Stun.
			footprint = { token = "D-S", anchor = "target" },
			reach = 40,
			windup = 0.35,
			travel = 0.3, -- flight, burst at 20 studs and the drop
			tail = 0.7,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Stun", duration = 1.6 } },
		},
		R = {
			id = "S34BearingSweep",
			name = "Boxing glove",
			archetype = "RUSH",
			-- An arrow with a red glove 8 across on its tip punches the whole lane. Push to the end (four pushes of 18).
			footprint = { token = "MULTI", parts = rParts },
			windup = 0.75, -- the heavy draw with the glove nocked (anticipation >= 25% of the whole cast)
			travel = 0.1,
			tail = 0.7, -- after the last re-punch ends (1.35 after contact)
			damage = 2.3,
			cooldown = 11.8,
		},
		Q = {
			id = "S34BeaconArray",
			name = "Arrow storm",
			archetype = "RAIN",
			-- It rears and fires one arrow into the sky. It bursts at the top into a signal flare. A thousand arrows answer
			-- it, falling in a slanted sheet across the whole field for 2 s, each sticking and glowing. The last arrow is
			-- 40 long. It hits the centre and every arrow on the field detonates (Tier 3 second phase).
			footprint = { token = "MULTI", parts = qParts },
			reach = 50,
			windup = 1.6, -- rear, the sky shot and the flare (anticipation >= 25% of the whole cast)
			travel = 0.25, -- the first arrows fall
			tail = 2.1, -- after the last arrow (part at 2.3): the detonation ripple and the pillar
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}
