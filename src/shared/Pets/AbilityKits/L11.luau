-- L11 Icewire: white-necked puffbird, Tier 3, Rapid tempo, signal cyan and static white. Power: Technopath.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L11 Icewire").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids and names keep the legacy L11 moves (ExtendedRosterCombatMoves L11 and PetMoveNames already carry the roster
-- names), so no B-moves patch ships with this kit.
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7 (AbilityMechanics/Tempo).
-- Numbers are "proposal: L11 batch 6" unless tagged; damage sums follow the legacy L11 rows (ExtendedRosterCombatMoves
-- L11: M1 1.02 per beat, E 3.65, F 1.9, R 0.7667 x 3 = 2.3, Q 4.65) so damage per minute holds at today's values.
--
-- Hook, Interference (server op "scramble", AbilityMechanics/Ops/scramble.luau, batch 6, lead-approved 3 Dec): every
-- damaging hit scrambles the enemy (flickering static, drawn by the client): a field mob's next wind-up starts `delay`
-- s later (written to its readyAt, only ever later); a guardian takes only the boss Stagger (0.3 s, once per 8 s). One
-- delay per scramble: an enemy is scrambled again only after it has begun a new cast or `lifetime` has run out.
-- Open channel (F) Marks every enemy in its disc (antenna icons); the caster's next move takes those Marks and also
-- arcs to each marked enemy: a radius-`arc.radius` strike at it for `arc.share` of that move's damage (H4 footprints in
-- abilityKit.hook.scramble.arcs). Hook state rides to clients as abilityKit.hook.scramble.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- On every row and M1 beat (proposal: delay 0.8 s on a Rapid kit, scramble lasts at most 5 s, arcs 0.25 of the move).
local SCRAMBLE = { op = "scramble", delay = 0.8, lifetime = 5, arc = { share = 0.25, radius = 5 } }

-- R Frequency hop: one fan per position (F-M x0.85 = radius 27, 140 degrees).
local function hop(at, anchor, forward, side, damage)
	return { token = "F-M", scale = 0.85, anchor = anchor, forward = forward, side = side, at = at, damage = damage }
end

-- Q Wideband: eight rings, one every quarter second, each a wall crossing the whole field (D-XL centred 28 ahead).
local Q_FORWARD = 28
local function ring(i)
	return { token = "D-XL", anchor = "caster", forward = Q_FORWARD, at = (i - 1) * 0.25, damage = 0.08 }
end
local qParts = {}
for i = 1, 7 do
	qParts[i] = ring(i)
end
qParts[8] = { token = "D-XL", anchor = "caster", forward = Q_FORWARD, at = 1.75, damage = 0.44,
	verbs = { { verb = "Stun", duration = 1.6 } } } -- roster: Stun (on the eighth ring, the static frames)

return {
	id = "L11",
	name = "Icewire",
	tempo = "Rapid", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3 (a third accent hue, world dim on E, the Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(236, 248, 255), -- static white
		saturated = c(0, 168, 205), -- signal cyan (deep enough to read on the floor, J8; the Director's rings use it)
		dark = c(34, 40, 50), -- TV-static grey-black: alpha-blended haze, wall panes and floor static; not near-black
		complement = c(60, 92, 255), -- signal blue (the colour-split fringe; the Director's wind-up tint)
	},
	hook = {
		name = "Interference",
		description = "Its hits scramble enemies, shown as flickering static. Scrambled enemies' next wind-up is delayed.",
		scramble = {
			delay = 0.8, -- proposal: seconds added before a scrambled field mob's next wind-up starts
			lifetime = 5, -- proposal: a scramble lasts until the enemy's next cast begins, at most this long
			arcShare = 0.25, -- proposal: Open channel arcs strike for this share of the next move's damage
			arcRadius = 5, -- proposal: radius of each arc strike at a marked enemy
		},
	},
	rows = {
		M1 = {
			id = "L11LoopZap",
			name = "Loop zap",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four quick head tilts. Each emits a flat loop of signal that widens to 20 across and glitches where it hits.
			beats = {
				-- 1: head tilts right, the loop leans right across the fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.10, travel = 0.05, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { SCRAMBLE } },
				-- 2: head tilts left, the loop leans left across a wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.8 }, windup = 0.10, travel = 0.05, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { SCRAMBLE } },
				-- 3: a double tilt: two loops crossing, low-left then high-right, 0.1 s apart.
				{
					archetype = "WAVE",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "F-S", scale = 0.9, turn = -15, at = 0, damage = 0.5 },
							{ token = "F-S", scale = 0.9, turn = 15, at = 0.1, damage = 0.5 },
						},
					},
					windup = 0.10,
					travel = 0.05,
					tail = 0.3,
					damage = 1.05,
					cooldown = 0.36,
					hookOps = { SCRAMBLE },
				},
				-- 4 (finisher): the head cocks back and snaps forward: one big loop 24 across flies down a short lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.18 } },
					windup = 0.18,
					travel = 0.05,
					tail = 0.42,
					damage = 1.5,
					cooldown = 0.5,
					hookOps = { SCRAMBLE },
				},
			},
		},
		E = {
			id = "L11IcewireRail",
			name = "Icewire rail",
			archetype = "BEAM",
			-- A rail of cyan light holds along the lane for 1 s with data pulses racing down it (roster). Four pulses
			-- strike the whole lane as they race down (0, 0.3, 0.6, 0.9 s).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.25 },
					{ token = "L-L", at = 0.3, damage = 0.25 },
					{ token = "L-L", at = 0.6, damage = 0.25 },
					{ token = "L-L", at = 0.9, damage = 0.25 },
				},
			},
			reach = 95,
			windup = 0.6,
			travel = 0.05,
			tail = 1.6,
			damage = 3.65,
			cooldown = 18,
			hookOps = { SCRAMBLE },
		},
		F = {
			id = "L11OpenChannel",
			name = "Open channel",
			archetype = "MARK",
			-- Antenna icons lock onto every enemy in the disc (Mark, 6 s). Its next move also arcs to each (op scramble).
			footprint = { token = "D-S", anchor = "caster", forward = 14 },
			reach = 30,
			windup = 0.32,
			travel = 0.05,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Mark", lifetime = 6 } },
			hookOps = { SCRAMBLE },
		},
		R = {
			id = "L11FrequencyHop",
			name = "Frequency hop",
			archetype = "BLINK",
			-- It flickers between three positions and fires from each (roster): left, then right and ahead, then the
			-- blink's end, where the caster really lands (the blink starts with the third fire).
			movement = { kind = "Blink", distance = 16, behind = 0, duration = 0.05, start = 0.45, immune = true, immuneFor = 0.55 },
			footprint = {
				token = "MULTI",
				parts = {
					hop(0, "caster", 0, -9, 0.33),
					hop(0.22, "caster", 8, 9, 0.33),
					hop(0.47, "moveEnd", 0, 0, 0.34),
				},
			},
			reach = 43, -- blink 16 + the fan radius 27
			windup = 0.4,
			travel = 0.03,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { SCRAMBLE },
		},
		Q = {
			id = "L11Wideband",
			name = "Wideband",
			archetype = "NOVA",
			-- A broadcast tower 55 tall grows (at the far rim of the field, see the species module) and pours a signal
			-- ring off its top every quarter second, each a wall 30 tall crossing the whole field (parts 1-8). The
			-- picture breaks up more with each ring; on the eighth the screen is static for two frames, and clears. Stun.
			footprint = { token = "MULTI", parts = qParts },
			reach = 68, -- forward 28 + the D-XL radius 40
			windup = 1.1,
			travel = 0.05,
			tail = 2.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = { SCRAMBLE },
		},
	},
	variants = {},
}
