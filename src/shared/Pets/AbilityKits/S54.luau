-- S54 Typhoon: wandering albatross, Tier 4, Heavy tempo, ocean grey and white gold.
-- Power: wind.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S54 Typhoon").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S54); the row names already match the kit (no B-moves patch).
-- Times are seconds; the Heavy class multiplies cooldown and damage by 1.4 and adds 0.15 s of wind-up (damage per minute
-- holds). Numbers are "proposal: S54 batch 6" unless tagged; damage sums follow the legacy S54 rows
-- (1.02 / 3.65 / 0.95 x 2 / 2.3 / 2.325 x 2).
--
-- Hook, Layers (server op "layers", AbilityMechanics/Ops/layers.luau, batch 6, lead-approved 3 Dec): every damaging part
-- works one wind layer (floor, body or sky). An enemy the caster hits in all three layers within 6 s takes a lightning
-- strike (a D-S disc of 8 at its feet, 1.2 units to every enemy inside, no cap). Layers: M1 body; E floor (the cyclone
-- rolls along the ground); F knee sheet floor + head sheet body; R sky (the dive from the sky); Q rain sky, first eyewall
-- floor, far eyewall body (its lightning is the strike). Clients read abilityKit.hook.layers and the CastPulse
-- beat = "layers". Studio fixture: LayersFixture ("off" = inert, the gate entry; "all" = strike on every hit).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function L(layer, part)
	return { op = "layers", layer = layer, part = part }
end

-- Q: the field is a D-XL disc 42 ahead of the caster (near edge at the caster, the follow camera 22 behind stays
-- outside every shape). The far eyewall crosses back as three L-XL lanes (0.85: 29 x 110.5) running from 110 ahead
-- toward the caster: a straight front 87 wide that ends at the caster's line.
local Q_FWD = 42
local qParts = {
	-- 1: rain bands sweep in over the whole field (sky).
	{ token = "D-XL", anchor = "caster", forward = Q_FWD, at = 0, damage = 0.15, verbs = { { verb = "Slow", duration = 3 } } },
	-- 2: the eyewall: a ring of dark wind 50 tall opens from the eye and crosses the field outward (floor).
	{ token = "D-XL", anchor = "caster", forward = Q_FWD, at = 0.2, damage = 0.3, sweep = { duration = 0.9 }, verbs = { { verb = "Push", distance = 10 } } },
	-- 3-5: calm for 0.5 s, then the far eyewall crosses back from the far side with lightning in it (body). Launch.
	{ token = "L-XL", scale = 0.85, anchor = "caster", turn = 180, forward = -110.5, side = -29, at = 1.6, damage = 0.183, sweep = { duration = 0.9 }, verbs = { { verb = "Launch", height = 14, duration = 1.0 } } },
	{ token = "L-XL", scale = 0.85, anchor = "caster", turn = 180, forward = -110.5, side = 0, at = 1.6, damage = 0.184, sweep = { duration = 0.9 }, verbs = { { verb = "Launch", height = 14, duration = 1.0 } } },
	{ token = "L-XL", scale = 0.85, anchor = "caster", turn = 180, forward = -110.5, side = 29, at = 1.6, damage = 0.183, sweep = { duration = 0.9 }, verbs = { { verb = "Launch", height = 14, duration = 1.0 } } },
}

return {
	id = "S54",
	name = "Typhoon",
	tempo = "Heavy", -- roster-4
	rarityTier = 4, -- roster-4: Tier 4 (Q changes the sky, R impact frame, residue feeds the next move)
	residue = "sand", -- package 5 residue style: palette-tinted dust that hangs and settles (wind-blown dust; the loader has no wind residue)
	palette = {
		core = c(255, 248, 226), -- white gold core (white-hot cores, the sunshaft)
		saturated = c(74, 98, 120), -- ocean grey-blue: reads dark on the floor (J8: the Director's rings use it)
		dark = c(30, 40, 52), -- blue-black sea grey: alpha-blended haze and cloud undersides; not near-black
		complement = c(236, 204, 120), -- white gold: crests, rims and the sunshaft
	},
	hook = {
		name = "Layers",
		description = "It works three wind layers: floor, body and sky. Hitting the same enemy in all three within 6 s triggers a lightning strike on it.",
		layers = {
			window = 6, -- roster: within 6 s
			-- r1 (lead ruling, hold damage): the strike lands ON the enemy (kit: "a lightning strike on it"): a disc of
			-- radius 1.5 at its floor point (its own hull plus any enemy overlapping it, no cap), cast.unit x 1.0. The r0
			-- disc of 8 x 1.2 struck ~6 of a packed pack per strike (real Q x3.1 against fixture off); radius 3 still
			-- reached the neighbours 4 studs apart (x1.87).
			radius = 1.5, -- proposal
			share = 1.0, -- proposal
		},
	},
	rows = {
		M1 = {
			id = "S54PrimarySweep",
			name = "Primary sweep",
			archetype = "WAVE",
			reach = 30, -- design: M1 reach 22-30
			-- Three slow sweeps of an enormous wing (roster). Each throws an upright wind crescent 14 tall and 30 wide
			-- across the fan; the finisher is both wings at once: a nested crescent 18 tall rolling out across the wide fan.
			beats = {
				-- 1: right wing, a crescent swept right to left across the fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.95 }, windup = 0.16, travel = 0.05, tail = 0.32, damage = 1.0, cooldown = 0.45, hookOps = { L("body") } },
				-- 2: left wing, the mirrored crescent across the narrower, longer fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.12 }, windup = 0.16, travel = 0.05, tail = 0.32, damage = 1.0, cooldown = 0.45, hookOps = { L("body") } },
				-- 3 (finisher): both wings clap forward; a nested crescent 18 tall rolls outward across the wide fan.
				{
					archetype = "WAVE",
					footprint = { token = "F-L", scale = 0.9, sweep = { duration = 0.28 } },
					windup = 0.22,
					travel = 0.05,
					tail = 0.48,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 10 } },
					hookOps = { L("body") },
				},
			},
		},
		E = {
			id = "S54TyphoonTurn",
			name = "Typhoon turn",
			archetype = "SPIN",
			-- It banks hard down the lane on one wingtip (roster). A horizontal cyclone 24 across, its axis across the lane,
			-- rolls along just ahead of it like a drill (the hero: 24 tall, 26 wide, side-on to the follow camera).
			movement = { kind = "Dash", distance = 55, duration = 0.8, start = 0, immune = true }, -- Studio: 55 (was 70) so the drum ends 28 ahead of the bird, in frame
			-- Studio phase (3 Dec): the lane's server front sweeps DURING the dash (one MULTI part at -0.85 from contact,
			-- 0.75 s), so the drum rolls just ahead of the banked bird and never back through the follow camera (r01: the
			-- after-dash sweep started 70 behind the bird and crossed the camera). L05's dash-lane precedent.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = -0.85, damage = 1.0, sweep = { duration = 0.75 },
						verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 95,
			windup = 0.55,
			travel = 0.05,
			tail = 1.2,
			damage = 3.65,
			cooldown = 18,
			hookOps = { L("floor", 1) },
		},
		F = {
			id = "S54WindShear",
			name = "Wind shear",
			archetype = "WALL",
			-- Two flat layers of wind slide over each other in opposite directions at knee and head height (roster): a
			-- knee sheet (part 1, floor) and a head sheet 7-13 up (part 2, body, the 12+ hero) on the D-S disc. Stun.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", at = 0, damage = 0.5 },
					{ token = "D-S", at = 0.15, damage = 0.5, verbs = { { verb = "Stun", duration = 1.5 } } },
				},
			},
			reach = 16,
			windup = 0.35,
			travel = 0.05,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { L("floor", 1), L("body", 2) },
		},
		R = {
			id = "S54DynamicSoar",
			name = "Dynamic soar",
			archetype = "DIVE",
			-- It climbs on the wind, wheels and comes down across the fan in a long shallow pass (roster). The wake (a
			-- ribbon of wind from the top of the climb, 20 tall, down to the floor) is the hero; at the pull-out the
			-- downwash runs out across the fan as a low front.
			movement = { kind = "Dive", distance = 26, height = 16, duration = 0.8, start = -0.5, immune = true },
			footprint = { token = "F-M", anchor = "moveEnd", forward = -8, sweep = { duration = 0.35 } },
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			reach = 50,
			windup = 0.6,
			travel = 0.05,
			tail = 0.95,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 12 } },
			hookOps = { L("sky") },
		},
		Q = {
			id = "S54EyeCrossing",
			name = "Eye crossing",
			archetype = "SKY",
			-- A cyclone cloud disc 150 across forms overhead and turns. Rain bands sweep in. The eyewall, a ring of dark wind
			-- 50 tall, crosses the field. Then calm: a shaft of sunlight in the eye and silence for half a second. The far
			-- eyewall crosses from the other side with lightning in it. 5 s. Launch on the second (roster).
			footprint = { token = "MULTI", parts = qParts },
			reach = 110,
			windup = 1.25,
			travel = 0.1,
			tail = 1.5,
			damage = 4.65,
			cooldown = 30,
			hookOps = { L("sky", 1), L("floor", 2), L("body", 3), L("body", 4), L("body", 5) },
		},
	},
	variants = {},
}
