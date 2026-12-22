-- E02 Brickwright Beaver: beaver, Tier open (built as 4), Standard tempo, brown fur, hard-hat yellow and brick red.
-- Power: master builder. It builds real studded-brick structures in seconds and knocks them down on purpose.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E02 Brickwright Beaver").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds; Standard tempo leaves cooldown and damage as written. Every number is "proposal: E02 batch 7"
-- (the roster line states none except the heights and sizes noted). Decisions:
-- D:\Roblox\SuperheroPets\ability\E02\PROGRESS.md ("Decisions").
--
-- Hook, Structures (server op "siege", AbilityMechanics/Ops/siege.luau, L17's op reused as is, lead pre-ruling 10 Dec):
-- what it builds stands for 8 s (the M1 stack from beat 2 and E's fallen brick are planted structures); any later
-- damaging part whose footprint meets a live structure's base line knocks it over onto everything under it: a lane strike
-- from the structure's base, as wide as it is long and as long as it is tall, away from the striking move, for half the
-- part's damage, no hit cap. "Blocks enemy shots" is not built (no projectile-blocking seam; lead ruling 10 Dec: out of
-- scope for batch 7, owner-open deviation). Clients read abilityKit.hook.siege.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SIEGE = { op = "siege", share = 0.5, lifetime = 8 } -- knock only

return {
	id = "E02",
	name = "Brickwright",
	power = "Master builder",
	tempo = "Standard", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "sand", -- mortar-dust piles (GroundReaction has no brick style; the residue that feeds the next move is the standing structure)
	palette = {
		core = c(236, 150, 92), -- warm mortar amber: the Director's release light and cores (lead return 2, 10 Dec: dim the early white; the client keeps its own white-hot ART.core)
		saturated = c(150, 40, 30), -- brick red, deep enough that the Director's rings and skirts read dark on the floor (J8)
		dark = c(78, 46, 30), -- umber: outline shells, mortar dust, haze; never near-black
		complement = c(232, 178, 24), -- hard-hat yellow: scaffolding, the hard hat, mortar seams
	},
	hook = {
		name = "Structures",
		description = "What it builds stands for 8 s. Knocking a structure over with a later move hits everything under it.",
		siege = { lifetime = 8, share = 0.5 },
	},
	rows = {
		M1 = {
			id = "E02StudTap",
			name = "Stud tap",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three flicks (roster). Beat 1 flicks a volley of red bricks across the fan that land and start a stack 13
			-- ahead; beat 2 flicks a row of bricks down the short lane and tops the stack out at 13 tall (planted: it
			-- stands 8 s); beat 3, the finisher, spins and tail-slaps the stack over (the siege knock) behind a skidding
			-- brick wall across the fan. Beats differ by token or archetype (kit loader, ruling G6).
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.18, travel = 0.05, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { SIEGE } },
				{
					archetype = "BARRAGE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.15 } },
					windup = 0.18,
					travel = 0.05,
					tail = 0.4,
					damage = 1.0,
					cooldown = 0.42,
					hookOps = { { op = "siege", share = 0.5, lifetime = 8, plant = { forward = 13, length = 7, height = 13 } } },
				},
				{
					archetype = "WALL", -- the finisher: R is FISSURE L-M, F is WAVE D-S (no archetype + token repeat, law 4)
					footprint = { token = "F-S", scale = 1.05, sweep = { duration = 0.2 } },
					windup = 0.26, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.55,
					damage = 1.5,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { SIEGE },
				},
			},
		},
		E = {
			id = "E02Brickfall",
			name = "Brickfall",
			archetype = "METEOR",
			-- It lifts a red brick over its hard hat; the brick grows as it rises, to 30 across, flips and drops flat, studs
			-- down (part 1, Stun: pinned). Tier 2 second set piece: the floor round it heaves into a ring of torn slabs and
			-- a mortar-dust wall (part 2, Push). The brick lies as a planted structure (30 long, 11 tall) for 8 s; stud-shaped
			-- craters show in the floor when it is knocked or expires.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 24, at = 0, damage = 0.75, verbs = { { verb = "Stun", duration = 1.2 } } },
					{ token = "D-M", anchor = "caster", forward = 24, scale = 1.1, at = 0.45, damage = 0.25, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 48, -- centre 24 + the D-M x1.1 radius 24.2
			windup = 0.8,
			travel = 0.1,
			tail = 1.4,
			damage = 4.0,
			cooldown = 18,
			hookOps = { { op = "siege", share = 0.5, lifetime = 8, plant = { part = 1, forward = 0, length = 30, height = 11 } } },
		},
		F = {
			id = "E02PaddleGrade",
			name = "Paddle grade",
			archetype = "WAVE",
			-- One slap of the paddle tail (a brick-and-leather paddle construct 18 long rears 16 tall ahead of the caster and
			-- slaps flat): the floor in the disc snaps level like a smoothed slab, a brick lip races out to its edge and
			-- everything on it bounces (Launch). Planted structures inside are knocked by the slap.
			footprint = { token = "D-S", anchor = "caster", forward = 6 },
			reach = 22,
			windup = 0.45,
			travel = 0.05,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = { SIEGE },
		},
		R = {
			id = "E02CourseSetter",
			name = "Course setter",
			archetype = "FISSURE",
			-- A brick wall builds itself down the lane course by course in half a second, 16 tall (part 1: the courses are
			-- laid across the lane as the floor ruptures along it, Slow), and topples sideways across the lane (part 2,
			-- Stun). The wall stands on the lane's left edge and falls right, so it is never end-on to the follow camera.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", anchor = "caster", scale = 0.85, at = 0, damage = 0.4, sweep = { duration = 0.5 }, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "L-M", anchor = "caster", scale = 0.85, at = 0.85, damage = 0.6, verbs = { { verb = "Stun", duration = 1.5 } } },
				},
			},
			reach = 60,
			windup = 0.55,
			travel = 0.05,
			tail = 1.2,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { SIEGE },
		},
		Q = {
			id = "E02KeystoneDrop",
			name = "Keystone drop",
			archetype = "CAGE",
			-- Scaffolding shoots up round the field ahead (centre 62 ahead); hundreds of bricks fly in from every side and
			-- click into four great arches 50 tall that meet over the centre, one gap left at the top (the wind-up). The
			-- beaver holds up the gold keystone and taps it in (part 1: the vault locks, Stun); it steps back and pulls it
			-- out again: the arches lean in (part 2, Pull) and the whole structure comes down inward (part 3, K.O. Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", scale = 1.1, forward = 62, at = 0, damage = 0.2, verbs = { { verb = "Stun", duration = 2.0 } } },
					{ token = "D-XL", anchor = "caster", scale = 1.1, forward = 62, at = 0.75, damage = 0.2, verbs = { { verb = "Pull", distance = 10, duration = 0.4 } } },
					{
						token = "D-XL",
						anchor = "caster",
						scale = 1.1,
						forward = 62,
						at = 1.15,
						damage = 0.6,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 106, -- centre 62 + the D-XL x1.1 radius 44: near edge 18 ahead
			windup = 1.7,
			travel = 0.05,
			tail = 2.4,
			damage = 5.0,
			cooldown = 30,
			hookOps = { SIEGE },
		},
	},
	variants = {},
}
