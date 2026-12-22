-- S22 Clocktide (field cricket), pet ability overhaul Phase 4 batch 3. Its presence migrates S22.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S22 Clocktide"):
--   Tier 2 · Standard · brass and pale green · Power: Time manipulation · Hook: Borrowed time.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs (Standard tempo: today's values).
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S22), so the hotbar, cooldowns and PetMoveNames still match.
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs named in the roster line are the owner-approved
-- design; every other number is "proposal: S22 batch 3" for the owner's review. Damage per cast follows the legacy S22
-- rows (M1 0.51 x 2 contacts per beat, E 1.2167 x 3, F 1.9, R 1.15 x 2, Q 1.1625 x 4), so damage per minute holds.
--
-- Hook "Borrowed time": a pocket-watch dial follows the cricket. Every damaging part that hits stores one second (`gain
-- onHit`, counter `time`, max 3). With 3 s stored, E, F and Q spend them: every damaging part of that cast also Slows
-- what it hits for 3 s, so the cricket acts while the others are slowed. That is batch 2's op `spend` + `verb` (owner
-- S09, AbilityMechanics/init.luau hunk batch-2\hunks\S09; reused, not copied). The state reaches clients as
-- abilityKit.hook.charge = { counter, before, need } (E, F, Q) and abilityKit.hook.empowered on the cast that spends.
-- Studio gate runs may pin the counter with the player or Workspace attribute TimeFixture = n (0 never, 3 always).
-- R's bubble of slow time is batch 2's op `field` + `verb = "Slow"` (owner S48, batch-2\hunks\S48; reused): a 4 s field on
-- the bubble's disc that keeps every enemy inside Slowed.
--
-- Body (cloud, 1 Dec): atlas body (AtlasPetRig recipe "cricket"; no rig model, no BodyPlanProfiles row). The species
-- module keys every performance by anatomical channel through one channel -> group map, so a later skinned rig
-- (rebuild b04) is a map edit.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook (proposal numbers): 3 s of stored time, refilled one second per hitting part, cooling off 20 s after the last.
local TIME_GAIN = { op = "gain", counter = "time", amount = 1, onHit = true }
local TIME_SPEND = { op = "spend", counter = "time", need = 3, verb = { verb = "Slow", duration = 3 }, fixture = "TimeFixture" }
local SPEND_AND_GAIN = { TIME_SPEND, TIME_GAIN } -- spend runs at acceptance, gains on each damaging part afterwards
local GAIN_ONLY = { TIME_GAIN }

-- Q: the world stops (part 1, Freeze on the whole field), then all twelve stored kicks land in the same frame.
local Q_FIELD = { token = "D-XL", forward = 20 } -- the field opens ahead of the caster; the clock stands on its far edge
local STAR_AT = 2.0 -- seconds after the stop: twelve 0.15 s hops and the hop back (proposal)
local qParts = {
	{ token = Q_FIELD.token, forward = Q_FIELD.forward, at = 0, damage = 0.16, verbs = { { verb = "Freeze", duration = 2.0 } } },
}
for _ = 1, 12 do
	table.insert(qParts, { token = Q_FIELD.token, forward = Q_FIELD.forward, at = STAR_AT, damage = 0.07 })
end

local kit = {
	id = "S22",
	name = "Clocktide",
	power = "Time manipulation",
	tempo = "Standard",
	residue = "energy", -- pale lime time-dust that clings and glows, then cools (package 5 residue style)
	rarityTier = 2,
	-- core: warm white-hot; saturated: aged brass (the clock, gear teeth, bezels), kept olive of the gold Qs (S12, S30,
	-- S57); dark: graphite, the alpha-blended haze, the clock face and the frozen world's floor; complement: the
	-- Director's dim tint, a cold desaturated grey (the stopped world). accent: pale lime green, the second hue (time
	-- light: after-images, impact stars, the watch segments, the bubble's lit edges).
	palette = { core = c(255, 250, 232), saturated = c(200, 152, 70), dark = c(54, 58, 62), complement = c(118, 124, 128), accent = c(190, 240, 112) },
	hook = {
		name = "Borrowed time",
		description = "A pocket-watch dial follows it. It can spend up to 3 s of stored time to act while others are slowed, and earns it back by hitting.",
		counters = { time = { max = 3, lifetime = 20 } },
	},
	rows = {
		M1 = {
			id = "S22RidgeScrape",
			name = "Ridge scrape",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			hookOps = GAIN_ONLY,
			-- Three leg scrapes, each a ticking wave 10 tall whose after-images trail it at quarter-second steps. The
			-- roster gives one token; each beat needs its own token:archetype (Combos rule, batch 2 G6): beat 1 a crescent
			-- front (WAVE), beat 2 a second-hand blade sweeping the fan (SPIN), the finisher a taller bezel crescent with
			-- minute ticks on a wider fan (WAVE on F-M, 15 tall).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.85, sweep = { duration = 0.2 } }, windup = 0.19, travel = 0.03, tail = 0.3, damage = 1.02, cooldown = 0.4 },
				{ archetype = "SPIN", footprint = { token = "F-S" }, windup = 0.19, travel = 0.03, tail = 0.45, damage = 1.02, cooldown = 0.4 },
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.9, sweep = { duration = 0.24 } },
					windup = 0.28,
					travel = 0.04,
					tail = 0.42,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 6 } },
				},
			},
		},
		E = {
			id = "S22ClockworkPeal",
			name = "Clockwork peal",
			archetype = "ERUPT",
			-- Gear teeth 24 tall rise through the floor in a ring round the target (part 1, Launch), turn one notch (part
			-- 2), then another (part 3), grinding. A brass pendulum swings over the ring, one tick per notch (Tier 2
			-- second set piece). The floor cog plate fills the disc on the first damaging frame (law 10).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
					{ token = "D-M", anchor = "target", at = 0.45, damage = 0.3 },
					{ token = "D-M", anchor = "target", at = 0.9, damage = 0.3 },
				},
			},
			reach = 40,
			windup = 0.62,
			travel = 0.08,
			tail = 0.75, -- after the second notch (parts at 0, 0.45, 0.9): 2.35 s on screen
			damage = 3.65,
			cooldown = 18,
			hookOps = SPEND_AND_GAIN,
		},
		F = {
			id = "S22SkippedBeat",
			name = "Skipped beat",
			archetype = "BLINK",
			-- One frame here, the next at the far end; the lane between takes the hit a beat later (travel 0.3). Built as
			-- a 0.05 s Dash (a server Blink lands just past the nearest target; the kit ends at the far end of the lane,
			-- S07 E precedent). The lane is placed from the start point.
			movement = { kind = "Dash", distance = 62, duration = 0.05, start = 0, immune = true, immuneFor = 0.3 },
			footprint = { token = "L-M" },
			reach = 70,
			windup = 0.38,
			travel = 0.3,
			tail = 0.75, -- the stage law: tail >= anticipation + travel (0.71)
			damage = 1.9,
			cooldown = 7.8,
			hookOps = SPEND_AND_GAIN,
		},
		R = {
			id = "S22BorrowedSecond",
			name = "Borrowed second",
			archetype = "TIME",
			-- A bubble of slow time 22 tall on the target. Inside, dust hangs and enemies move through treacle (Slow, and
			-- the hook's 4 s Slow field on the bubble's disc). Slow, strong.
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.6,
			travel = 0.1,
			tail = 1.7, -- the bubble holds its peak 1.2 s and thins; the 4 s Slow field shows on the enemies (Slow residue)
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { { op = "field", verb = "Slow", kind = "SlowTime", lifetime = 4, every = 0.5 }, TIME_GAIN },
		},
		Q = {
			id = "S22MidnightBacklog",
			name = "Midnight backlog",
			archetype = "TIME",
			-- A clock strikes. The world turns grey and stops (part 1, Freeze on the whole field). The cricket alone
			-- moves, hopping through the frozen field; each kick leaves a bright impact star hanging on its target. Twelve
			-- stars. It returns to its start and chirps once. Colour returns and all twelve hits land in the same frame
			-- (parts 2-13, one `at`).
			footprint = { token = "MULTI", parts = qParts },
			reach = 60,
			windup = 1.25,
			travel = 0.1,
			tail = 1.4, -- after the twelve land (2.0 s after the stop): 4.75 s on screen
			damage = 4.65,
			cooldown = 30,
			hookOps = SPEND_AND_GAIN,
		},
	},
	variants = {},
}

return kit
