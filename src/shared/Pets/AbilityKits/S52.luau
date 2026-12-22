-- S52 Orbithorn: narwhal, Tier 3, Heavy tempo, astrolabe brass and night blue. Power: sorcery of the spheres.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S52 Orbithorn").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (not re-themed).
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S52 batch 3" unless tagged. Damage sums follow the legacy S52 rows (ExtendedRosterCombatMoves
-- S52: M1 1.02, E 3.65, F 1.9, R 1.15 x 2, Q 1.55 x 3) times 0.95, because the moons each move sets add hook damage on
-- top (deliver/numbers.md has the orbit DPM per slot at the full moon budget).
--
-- Hook, Orbits (server op "orbit", AbilityMechanics, batch 3 registry): brass rings turn round the caster. The M1
-- finisher, F and R each set one moon on a ring, E and Q three. A moon rides its ring round the caster's current
-- position for 8 s, one turn every 2.4 s, and strikes every enemy its orbit crosses (once per pass, no cap). The caster
-- holds six live moons; a seventh sends the oldest away.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Ring radii of the three hook orbits (studs from the caster): inner, middle, outer.
local RINGS = { 9, 13, 17 }
local MOON_DAMAGE = 0.05 -- per strike, x cast.unit (proposal; about 0.17 unit per enemy per moon over 8 s)

local function orbit(moons, rings)
	return { op = "orbit", moons = moons, rings = rings or RINGS, width = 5, period = 2.4, lifetime = 8, damage = MOON_DAMAGE, max = 6 }
end

return {
	id = "S52",
	name = "Orbithorn",
	tempo = "Heavy", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 238, 200), -- warm white-gold (the conjunction column, engraved ring lines)
		saturated = c(112, 90, 52), -- antique brass-bronze: olive-brown metal, not gold (review 1 Dec; the Director's floor rings take it)
		dark = c(14, 20, 50), -- night blue (alpha-blended haze, outline shells); the palette's dark, not near-black
		complement = c(176, 214, 246), -- ice-moon pale blue (Tier 3 third accent: the moons)
	},
	hook = {
		name = "Orbits",
		description = "Brass rings turn round its tusk. Each move sets a moon on a ring, and the moons strike whatever their orbit crosses for 8 seconds. It keeps six moons at once.",
	},
	rows = {
		M1 = {
			id = "S52TuskShard",
			name = "Tusk shard",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three tusk thrusts, each sending a ring of brass 12 across spinning forward on edge. Every beat has its own
			-- shape (schema, batch 2 G6):
			beats = {
				-- 1: a forward thrust; the ring rolls out low across a fan, tilted, spinning on edge.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1 }, windup = 0.12, travel = 0.06, tail = 0.45, damage = 0.95, cooldown = 0.45 },
				-- 2: a backhand flick; the ring is thrown straight and runs a short lane on edge.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.3 } }, windup = 0.12, travel = 0.04, tail = 0.45, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): a rearing thrust; a ring 16 across arcs over and slams down on edge on the target, bursting
				-- into tusk shards 14 tall (the ring is drawn 20 across so the finisher reaches 20 tall). It sets a moon.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", anchor = "target" },
					reach = 26,
					windup = 0.22,
					travel = 0.16,
					tail = 0.65, -- tail >= anticipation + release (gate stages)
					damage = 1.45,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { orbit(1, { RINGS[1] }) },
				},
			},
		},
		E = {
			id = "S52ArmillaryWinter",
			name = "Armillary winter",
			archetype = "ORBIT",
			residue = "ice",
			-- An armillary sphere 44 across assembles round the caster in three brass rings, each carrying a small ice
			-- moon. The rings turn on different axes for 1.5 s: one pulse as each ring's moon crosses the disc. Slow.
			-- The three ice moons stay as the hook's moons, one on each orbit.
			footprint = {
				token = "MULTI",
				parts = {
					-- The sphere's centre stands 10 studs ahead of the caster (still round it: the caster is inside the 22 radius),
					-- so the follow camera sees the armillary as an object (review 1 Dec).
					{ token = "D-M", forward = 10, at = 0, damage = 0.3, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-M", forward = 10, at = 0.5, damage = 0.3 },
					{ token = "D-M", forward = 10, at = 1.0, damage = 0.4, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			windup = 0.65, -- the sphere assembles ring by ring (anticipation >= 25% of the cast)
			travel = 0.05,
			tail = 1.3,
			damage = 3.47,
			cooldown = 18,
			hookOps = { orbit(3) },
		},
		F = {
			id = "S52Inclination",
			name = "Inclination",
			archetype = "WALL",
			-- One ring stands up, tilts down to 35 degrees and slides down the lane as a disc 20 across, its raised
			-- leading rim 13 tall throwing a wall of brass sparks the lane's width.
			footprint = { token = "L-L", scale = 0.85, sweep = { duration = 0.55 } },
			windup = 0.3,
			travel = 0.05,
			tail = 0.6,
			damage = 1.8,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { orbit(1, { RINGS[2] }) },
		},
		R = {
			id = "S52Precession",
			name = "Precession",
			archetype = "SPIN",
			-- One great ring 44 across leans over 55 degrees round the caster and its axis swings round slowly: the low
			-- arc and its moons sweep the disc twice, scoring the floor. The second pass drags the pack in.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", at = 0, damage = 0.5 },
					{ token = "D-M", at = 0.7, damage = 0.5, verbs = { { verb = "Pull", distance = 10, duration = 0.4 } } },
				},
			},
			windup = 0.45,
			travel = 0.05,
			tail = 0.9,
			damage = 2.19,
			cooldown = 11.8,
			hookOps = { orbit(1, { RINGS[3] }) },
		},
		Q = {
			id = "S52GrandConjunction",
			name = "Grand conjunction",
			archetype = "PILLAR",
			-- Night, and an orrery fills the sky: brass rings 100 across, turning, carrying five planets. They slow and
			-- the planets line up one by one along a slanted line from the sky down to the target, a chime each (in the
			-- wind-up). The narwhal raises its tusk along the line. On the fifth a column of warm white light 25 across
			-- comes down the row of planets into the floor (phase 1), and rings spread from it like a struck bell across
			-- the field (phase 2, Tier 3). Three planets stay as moons.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", scale = 0.8, anchor = "target", at = 0, damage = 0.4 }, -- the column, 25.6 across
					{
						token = "D-XL",
						anchor = "target",
						at = 0.15,
						damage = 0.6,
						sweep = { duration = 0.7 }, -- the bell rings walk out to 40
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } }, -- design: Ultimate K.O. launch
					},
				},
			},
			reach = 50,
			windup = 2.2, -- night falls (0-0.6), five chimes 0.3 s apart (0.75-1.95)
			travel = 0.1, -- the column comes down the line
			tail = 1.9,
			damage = 4.42,
			cooldown = 30,
			hookOps = { orbit(3) },
		},
	},
	variants = {},
}
