-- S58 Dronecrown (was Galecrown): red kite, Tier 4, Standard tempo, russet, steel and jet blue.
-- Power: jet wing-suit and drones.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S58 Dronecrown").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/S58.patch renames them).
-- Times are seconds; Standard tempo uses today's values. Numbers are "proposal: S58 batch 6" unless tagged; damage
-- sums follow the legacy S58 rows (ExtendedRosterCombatMoves S58: 1.02 / 3.65 / 1.9 / 0.7667 x 3 / 2.325 x 2) so damage
-- per minute holds at today's values.
--
-- Hook, Wing-suit and drones (server op "drones", AbilityMechanics/Ops/drones.luau, batch 6, lead-approved 3 Dec): every
-- enemy a damaging part hits gets one of the six drones (one drone per enemy, six live per caster: the flock is the kit's
-- content, not a target cap); a re-hit refreshes it. Every later cast fires one laser shot per drone live at its
-- acceptance: a D-S disc of `radius` at the drone's enemy (aim locked at acceptance), on the cast's first damaging part,
-- for `share` of the cast's damage to every enemy of the caster's zone inside. Clients read abilityKit.hook.drones.
-- Studio fixture: DronesFixture (number n = seat n drones on the nearest zone enemies at acceptance; "off" = inert).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local DRONES = { op = "drones" } -- on every row and M1 beat

return {
	id = "S58",
	name = "Dronecrown",
	tempo = "Standard", -- roster-4
	rarityTier = 4, -- roster-4: Tier 4 (Q changes the sky, R impact frame, residue feeds the next move)
	residue = "energy",
	palette = {
		core = c(246, 248, 255), -- white-hot (laser cores, jet shock cores)
		saturated = c(30, 100, 230), -- jet blue: lasers, afterburners, drone glow; reads dark on the floor (J8)
		dark = c(52, 58, 72), -- gunmetal: alpha-blended haze, scorch and drone bodies; not near-black
		complement = c(168, 72, 36), -- russet: the kite's harness, missile fire, the burn trail
	},
	hook = {
		name = "Wing-suit and drones",
		description = "It wears a jet harness with a flock of six small drones. Drones stay on targets it hits and add a shot to every later move.",
		drones = {
			max = 6, -- roster: a flock of six (one drone per enemy; the flock is the kit's content, not a target cap)
			lifetime = 10, -- proposal: seconds a drone stays on its enemy after the last hit that seated or refreshed it
			share = 0.08, -- proposal: each drone shot strikes for 0.08 of the cast's damage (6 drones: +0.48)
			radius = 6, -- proposal: each shot is a D-S disc of radius 6 at the drone's enemy
			stagger = 0.04, -- proposal: seconds between shots, in seat order, from the cast's first damaging part
		},
	},
	rows = {
		M1 = {
			id = "S58CrownSweep",
			name = "Wing blades",
			archetype = "WAVE",
			reach = 30, -- design: M1 reach 22-30
			-- Three banking passes (roster). Steel wing edges cut arcs 12 tall; the drones peel off and peck (drawn from
			-- the six flock drones; the real pecks are the hook's shots). Beats differ by token (G6).
			beats = {
				-- 1: banks right, the right wing's steel edge cuts a standing arc 12 tall across the wide fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.9 }, windup = 0.12, travel = 0.04, tail = 0.3, damage = 0.9, cooldown = 0.5, hookOps = { DRONES } },
				-- 2: banks left, the left wing's edge cuts a rising arc 12 tall across the narrower fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.04, tail = 0.3, damage = 0.9, cooldown = 0.5, hookOps = { DRONES } },
				-- 3 (finisher): a straight pass with both wings swept: two crossing steel arcs 16 tall fly down the lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.95, sweep = { duration = 0.18 } },
					windup = 0.2,
					travel = 0.05,
					tail = 0.45,
					damage = 1.3,
					cooldown = 0.75,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { DRONES },
				},
			},
		},
		E = {
			id = "S58KiteGyre",
			name = "Missile run",
			archetype = "BARRAGE",
			-- Shoulder pods open. Twenty micro-missiles corkscrew down the lane on smoke trails and land in a rolling line
			-- of blasts 22 tall (roster); the last salvo converges at the lane's far end in a blast 30 tall (the E 24+ hero).
			footprint = { token = "L-L", sweep = { duration = 0.6 } },
			reach = 95,
			windup = 0.75,
			travel = 0.25,
			tail = 1.3,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 9, duration = 0.8 } },
			hookOps = { DRONES },
		},
		F = {
			id = "S58TailRudder",
			name = "Afterburner",
			archetype = "RUSH",
			-- The jets flare blue. It crosses the lane in a blink with a burn trail on the floor (roster). Jet-blue flame
			-- tongues 13 tall burst from the trail behind it (the F 12+ hero); the trail is residue only (no hits).
			movement = { kind = "Dash", distance = 70, duration = 0.2, start = 0, immune = true },
			footprint = { token = "L-M", sweep = { duration = 0.2 } },
			reach = 70,
			windup = 0.35,
			travel = 0.03,
			tail = 0.85,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { DRONES },
		},
		R = {
			id = "S58FeatherVane",
			name = "Drone net",
			archetype = "CAGE",
			-- The six drones take position round the disc and link with laser lines into a hexagon 18 tall; it contracts
			-- (Pull) and closes (Stun) (roster). The disc stands 25 ahead of the caster so the caster and the camera stay outside the cage.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", forward = 25, at = 0, damage = 0.45, verbs = { { verb = "Pull", distance = 12, duration = 0.45 } } },
					{ token = "D-S", forward = 25, at = 0.5, damage = 0.55, verbs = { { verb = "Stun", duration = 1.6 } } },
				},
			},
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			reach = 47, -- forward 25 + the D-M radius
			windup = 0.6,
			travel = 0.05,
			tail = 1.2,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { DRONES },
		},
		Q = {
			id = "S58SplitStorm",
			name = "Air superiority",
			archetype = "DIVE",
			-- A hundred drones rise behind it in formation and the sky fills with their running lights. It leads three
			-- strafing runs across the field from three directions, each a carpet of laser fire and missile bursts
			-- (parts 1-3: lanes through the field centre). On the fourth it flies through the middle at ground level and
			-- every drone dives in after it (part 4, the dive's landing).
			movement = { kind = "Dive", distance = 36, height = 5, duration = 0.45, start = 1.6, immune = true, immuneFor = 2.4 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", scale = 0.85, anchor = "moveEnd", turn = 90, forward = -40, at = 0, damage = 0.17, sweep = { duration = 0.4 } },
					{ token = "L-L", scale = 0.85, anchor = "moveEnd", turn = -30, forward = -40, at = 0.55, damage = 0.17, sweep = { duration = 0.4 } },
					{ token = "L-L", scale = 0.85, anchor = "moveEnd", turn = 210, forward = -40, at = 1.1, damage = 0.17, sweep = { duration = 0.4 } },
					{
						token = "D-XL",
						anchor = "moveEnd",
						at = 1.7,
						damage = 0.49,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 76, -- dive 36 + the D-XL radius
			windup = 1.35,
			travel = 0.35,
			tail = 3.0,
			damage = 4.65,
			cooldown = 30,
			hookOps = { DRONES },
		},
	},
	variants = {},
}
