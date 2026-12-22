-- S24 Starglide (was Floeglide): Atlantic puffin, Tier 2, Standard tempo, silver and deep-space violet. Power: cosmic
-- surfer. Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S24 Starglide").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch S24).
-- Times are seconds (Standard tempo: no class change). Numbers are "proposal: S24 batch 4" unless tagged; damage sums
-- follow the legacy S24 rows (ExtendedRosterCombatMoves S24: basic 1.02, E 3.65, F 1.9, R 2.3, Q 4.65) so damage per
-- minute holds before the hook.
--
-- Hook, the board: it rides a floe-shaped board of cosmic silver and never touches the ground. Studs the caster travels
-- fill Speed (the `travel` op, AbilityMechanics/Ops/travel.luau, batch 4 registry, owner S24, approved by the batch 4
-- lead 2 Dec): +1 per 8 horizontal studs, at most 5, empty 2.5 s after the last gain. The next E, F, R or Q spends it
-- for +10% damage per stack (baseline `spend`), so a full board adds half again to the next blast. M1 carving passes
-- (which dash) only build it.
-- Q footprint: 16 discs along the floor projection of the upright figure eight (8 as the streak carves past them, 8 as
-- the ribbon detonates in sequence); the offsets are the curve X = 34 cos s / (1 + sin^2 s), Y = 45.1 sin s cos s /
-- (1 + sin^2 s) at s = pi/8 + k pi/4, the plane leaning 20 degrees away (forward = Y sin 20). The client draws the same curve.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local TRAVEL = { op = "travel", counter = "Speed", studs = 8 }
local SPEND = { op = "spend", counter = "Speed", damagePerStack = 0.10 }

-- Q figure-eight sample points on the floor: { side, forward } from the target anchor (k = 1..8, the carve order).
local EIGHT = {
	{ 27.4, 4.8 }, { 7.0, 2.9 }, { -7.0, -2.9 }, { -27.4, -4.8 },
	{ -27.4, 4.8 }, { -7.0, 2.9 }, { 7.0, -2.9 }, { 27.4, -4.8 },
}
local CARVE_STEP = 0.15 -- the streak passes one sample point every 0.15 s
local DETONATE_AT = 1.6 -- the ribbon starts to detonate 1.6 s after contact
local DETONATE_STEP = 0.14 -- gate 2: the sequence spans 0.98 s so the held frame catches it
local qParts = {}
for k, p in EIGHT do
	table.insert(qParts, { token = "D-S", scale = 0.85, anchor = "target", side = p[1], forward = p[2],
		at = (k - 1) * CARVE_STEP, damage = 0.04 })
end
for k, p in EIGHT do
	table.insert(qParts, { token = "D-S", scale = 0.85, anchor = "target", side = p[1], forward = p[2],
		at = DETONATE_AT + (k - 1) * DETONATE_STEP, damage = 0.085,
		verbs = { { verb = "Launch", height = 12, duration = 0.9 } } }) -- proposal: the Ultimate K.O. launch
end

return {
	id = "S24",
	name = "Starglide",
	power = "Cosmic surfer",
	tempo = "Standard", -- roster-3
	rarityTier = 2, -- roster-3: Tier 2 (a second set piece on E: the galaxy in the wave; residue lasts 4 s)
	residue = "energy",
	palette = {
		core = c(255, 253, 250), -- white-hot (blade edges, the ribbon core, the cone mouth and rim)
		saturated = c(150, 112, 255), -- cosmic violet (energy bodies, ribbon edges, the board rim)
		dark = c(34, 22, 70), -- deep-space violet (alpha-blended hazes, smoke, the board's underside)
		complement = c(236, 120, 214), -- nebula pink-violet (Q nebula, the galaxy core)
		-- Species accent (art only): cosmic silver c(206, 212, 228) for the board deck and blade bodies.
	},
	hook = {
		name = "The board",
		description = "It rides a floe-shaped board of cosmic silver and never touches the ground. Every 8 studs it travels on the board adds a Speed (up to 5; it empties 2.5 s after it stops gaining). The next E, F, R or Q spends all Speed for +10% damage per stack.",
		counters = { Speed = { max = 5, lifetime = 2.5 } },
	},
	rows = {
		M1 = {
			id = "S24ShelfShard",
			name = "Board cut",
			archetype = "RUSH",
			reach = 26, -- design: M1 reach 22-30
			-- Three carving passes, each drawing a silver arc 10 tall off the board's edge; the finisher kick-flips the
			-- board, which spins out down the lane and back. Every beat has its own token or archetype (Combos rule).
			beats = {
				-- 1: carve left to right across a fan (dash 8).
				{ archetype = "RUSH", footprint = { token = "F-S", scale = 0.9, turn = -15 }, movement = { kind = "Dash", distance = 8, duration = 0.16 },
					windup = 0.22, travel = 0.04, tail = 0.42, damage = 1.0, cooldown = 0.42, hookOps = { TRAVEL } }, -- stage law: share >= 0.25 and tail >= contact
				-- 2: a straight carve forward along its own path (dash 12).
				{ archetype = "RUSH", footprint = { token = "PATH", width = 14 }, movement = { kind = "Dash", distance = 12, duration = 0.18 },
					windup = 0.23, travel = 0.04, tail = 0.45, damage = 1.0, cooldown = 0.42, hookOps = { TRAVEL } }, -- stage law: share >= 0.25 and tail >= contact
				-- 3: a hard cut back; the spray leaves the board as a flying crescent across a wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.8, sweep = { duration = 0.2 } },
					windup = 0.22, travel = 0.04, tail = 0.42, damage = 1.05, cooldown = 0.45, hookOps = { TRAVEL } },
				-- 4 (finisher): the kick-flip; the board cartwheels down the lane inside a 13-wide silver ring and back.
				{
					archetype = "RETURN",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.24, passes = 2 } },
					windup = 0.33, -- stage law: anticipation >= 25% of the cast (gate 1 read 0.17 at 0.2)
					travel = 0.04,
					tail = 0.4,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { TRAVEL },
				},
			},
		},
		E = {
			id = "S24DriftShelf",
			name = "Star surf",
			archetype = "DIVE",
			-- It climbs a wave of starlight to its crest 22 up (the rider at 25) and rides it down the L-L lane. The
			-- breaker stands along the lane's left side and peels with the rider; a galaxy turns inside its curl. The
			-- server Dive carries the caster 80 studs (climb, ride, drop) and the lane sweeps behind it from 0.1 s
			-- after release. Launch.
			movement = { kind = "Dive", distance = 80, height = 22, duration = 0.7, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = -0.65, damage = 1, sweep = { duration = 0.7 },
						verbs = { { verb = "Launch", height = 10, duration = 0.8 } } }, -- roster: Launch
				},
			},
			reach = 80,
			windup = 0.8,
			travel = 0.05,
			tail = 1.5,
			damage = 3.65,
			cooldown = 18,
			hookOps = { SPEND, TRAVEL },
		},
		F = {
			id = "S24ShelfBreak",
			name = "Board toss",
			archetype = "RETURN",
			-- It leaps off; the board stands up as a silver blade 14 tall and skates the lane alone, out and back under
			-- its feet.
			footprint = { token = "L-M", sweep = { duration = 0.42, passes = 2 } },
			windup = 0.5, -- stage law (gate 1 read 0.20 at 0.38)
			travel = 0.04,
			tail = 0.5,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { SPEND, TRAVEL },
		},
		R = {
			id = "S24CamberIce",
			name = "Cosmic blast",
			archetype = "BEAM",
			-- Both wings forward: a wide cone of silver-violet energy 18 tall at its rim, star specks streaming
			-- through it, held for three pulses. The last pulse pushes.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.3 },
					{ token = "F-M", at = 0.3, damage = 0.3 },
					{ token = "F-M", at = 0.6, damage = 0.4, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			windup = 0.55, -- stage law (gate 1 read 0.215 at 0.45)
			travel = 0.04,
			tail = 0.85,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { SPEND, TRAVEL },
		},
		Q = {
			id = "S24ContinentalDrift",
			name = "Herald's run",
			archetype = "ROAMER",
			-- The sky opens to deep space. It drops in from orbit on its board, a silver streak with a trail across
			-- the stars, and carves an upright figure eight over the field at blinding speed, the trail hanging behind
			-- it as a ribbon 30 tall. It stops dead at the centre, raises a wing, and the whole ribbon detonates in
			-- sequence. The 16 discs follow the figure eight's floor projection (D-XL extent, 82 x 37).
			footprint = { token = "MULTI", parts = qParts },
			-- The figure eight centres on the target within reach. A blind cast unfolds reach - Tokens.Reach (90 - 41.4)
			-- = 48.6 ahead, where its 31.5-stud top stays inside the default follow frame (top visible at 13 + D tan 14.4).
			reach = 90,
			windup = 1.55, -- stage law (gate 1 read 0.197 at 1.4 / 3.4)
			travel = 0.075,
			tail = 1.8,
			damage = 4.65,
			cooldown = 30,
			hookOps = { SPEND, TRAVEL },
		},
	},
	variants = {},
}
