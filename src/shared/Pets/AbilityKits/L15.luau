-- L15 Sunstreak: caracal, Tier 2, Rapid tempo, saffron and hot pink.
-- Power: light-ribbon acrobat.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("L15 Sunstreak").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves L15); the row names already match the kit (no B-moves).
-- Times are seconds before the Rapid class multiplies cooldown and damage by 0.7.
-- Numbers are "proposal: L15" unless tagged; damage sums follow the legacy L15 rows
-- (ExtendedRosterCombatMoves L15: 1.02 / 1.825 x 2 / 1.9 / 1.15 x 2 / 4.65) so damage per minute holds at today's values.
--
-- Hook, Ribbons (server op "ribbon", AbilityMechanics/Ops/ribbon.luau, batch 5, lead-approved 2 Dec 17:50): M1, E, F and
-- R lay ribbons of light in the air (8 off the floor). Each ribbon stays 5 s and cuts as it fades: every enemy in its
-- lane takes the cast's damage unit x share. While the owner's avatar runs within 5 studs of a live ribbon it moves at
-- double speed (PetRoleManager.SetSpeedFactor, batch 5 hunk). The Q's net slices its own circuit and plants none.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function ribbon(at, share, extra)
	local op = { op = "ribbon", at = at, share = share, lifetime = 5, height = 8 }
	for k, v in extra or {} do
		op[k] = v
	end
	return op
end

return {
	id = "L15",
	name = "Sunstreak",
	tempo = "Rapid", -- roster-1
	rarityTier = 2, -- roster-1: Tier 2 (a second set piece on E, ground residue 4 s)
	residue = "energy", -- Studio: "light" is not in Kits.RESIDUES; energy is the light-ribbon residue
	palette = {
		core = c(255, 246, 228), -- warm white-hot ribbon core
		saturated = c(64, 10, 34), -- deep hot pink (Studio r02/r03: 168,22,92 and 126,14,64 drew a bright Director disc on F; return 1: 100,12,52 read as a dark-red Q disc over the circuit), dark enough on the floor for the Director's caster rings (J8); the
		-- Neon ribbons themselves use the bright hot pink (255, 46, 150) in the species module
		dark = c(86, 24, 44), -- maroon (alpha-blended haze behind the ribbons, the Q's field grade); not near-black
		complement = c(255, 172, 28), -- saffron (the second ribbon colour)
	},
	hook = {
		name = "Ribbons",
		description = "It runs on ribbons of light it lays in the air. Ribbons stay for 5 s and cut as they fade, and it moves at double speed on them.",
		ribbon = { lifetime = 5, speed = 2, band = 5 },
	},
	rows = {
		M1 = {
			id = "L15AnkleCut",
			name = "Ankle cut",
			archetype = "RUSH",
			reach = 26, -- design: M1 reach 22-30
			-- Four low passes, in and out. Each leaves a short ribbon 8 off the floor that cuts as it fades (roster).
			-- Every beat its own token and shape (G6): right pass, the dash in, left pass, the loop finisher.
			beats = {
				-- 1: a low pass to the right; a saffron ribbon blade whips up 9 tall across the turned fan.
				{ archetype = "RUSH", footprint = { token = "F-S", scale = 0.95, turn = 18 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 0.9, cooldown = 0.4,
					hookOps = { ribbon("chord", 0.08, { length = 10, width = 6 }) } },
				-- 2: the dash in: a short real dash; a hot-pink ribbon streams behind it down the short lane.
				{ archetype = "RUSH", footprint = { token = "L-S", scale = 0.8 }, movement = { kind = "Dash", distance = 8, duration = 0.1, start = -0.1 },
					windup = 0.14, travel = 0.03, tail = 0.32, damage = 0.9, cooldown = 0.4,
					hookOps = { ribbon("lane", 0.08, { width = 6 }) } },
				-- 3: a low pass back out to the left; a ribbon blade 9 tall across the wider fan turned left.
				{ archetype = "RUSH", footprint = { token = "F-M", scale = 0.8, turn = -18 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 0.95, cooldown = 0.4,
					hookOps = { ribbon("chord", 0.08, { length = 10, width = 6 }) } },
				-- 4 (finisher): a backflip loop; the ribbon draws an upright loop 14 tall round the caster that snaps out
				-- into the disc.
				{
					archetype = "RUSH",
					finisher = true,
					footprint = { token = "D-S", scale = 0.8 },
					windup = 0.2,
					travel = 0.03,
					tail = 0.45,
					damage = 1.4,
					cooldown = 0.55,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { ribbon("chord", 0.08, { length = 12, width = 6, reach = 0.5 }) },
				},
			},
		},
		E = {
			id = "L15TasselGale",
			name = "Tassel gale",
			archetype = "WAVE",
			-- Its ear tassels whip. Two spiralling ribbons 20 tall corkscrew down the lane around each other (roster). The
			-- helix's envelope reaches 24+ at the crest; Tier 2's second set piece: at the lane end the two ribbons knot
			-- into a bow 26 tall that snaps. The two ribbons stay laid along the lane for 5 s and cut as they fade.
			footprint = { token = "L-L", sweep = { duration = 0.6 } },
			reach = 95,
			windup = 0.55,
			travel = 0.05,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { ribbon("lane", 0.15, { count = 2, offset = 4, width = 8 }) },
		},
		F = {
			id = "L15AirTread",
			name = "Air tread",
			archetype = "LEAP",
			-- It runs up an invisible stair, 25 studs, and pounces. A star of ribbons bursts from the landing (roster).
			movement = { kind = "Leap", distance = 22, height = 25, duration = 0.7, start = -0.1, immune = true },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 24,
			windup = 0.3,
			travel = 0.03,
			tail = 0.7,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = { ribbon("star", 0.05, { count = 6, reach = 0.9, width = 5 }) },
		},
		R = {
			id = "L15RibbonSwitch",
			name = "Ribbon switch",
			archetype = "BLINK",
			-- It lays a ribbon down the lane, then appears at each end in turn, three times. Each switch cuts the lane
			-- (roster). Built differently (lead 2 Dec 17:50, recorded for the owner): one server Blink to the far end on
			-- the first switch; the return to the near end and the last switch are drawn as a light double. Three cuts =
			-- three lane parts. The lane ribbon stays 5 s and cuts as it fades.
			movement = { kind = "Blink", distance = 66, behind = 0, duration = 0.05, start = 0, immune = true, immuneFor = 0.9 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.34 },
					{ token = "L-M", at = 0.3, damage = 0.33 },
					{ token = "L-M", at = 0.6, damage = 0.33, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 70,
			windup = 0.35,
			travel = 0.03,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { ribbon("lane", 0.2, { width = 10, part = 1 }) },
		},
		Q = {
			id = "L15SunCircuit",
			name = "Sun circuit",
			archetype = "CAGE",
			-- It draws a rollercoaster of light through the air over the field: loops, a corkscrew, a figure eight, 45 studs
			-- high, in 1.5 s. It runs the whole circuit once as a streak. The ribbons pull tight like a net closing and slice
			-- down through the field (roster). The field dims to maroon-brown under the circuit (SkySetPiece).
			footprint = { token = "D-L", anchor = "target" },
			reach = 40,
			windup = 2.0, -- 1.5 s drawing + 0.5 s streak, then the net closes
			travel = 0.15,
			tail = 2.4, -- law 6: the tail outlasts anticipation + release (2.15)
			damage = 4.65,
			cooldown = 30,
			verbs = { { verb = "Pull", distance = 12, duration = 0.4 } },
		},
	},
	variants = {},
}
