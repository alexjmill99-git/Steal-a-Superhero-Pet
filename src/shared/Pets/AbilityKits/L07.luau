-- L07 Reapjack: brown hare, Tier 3, Rapid tempo, wheat gold and harvest red.
-- Power: scythe reaper.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("L07 Reapjack").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves L07), whose names already match the kit (no B-moves patch).
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7. Numbers are "proposal: L07" unless tagged;
-- damage sums follow the legacy L07 rows (1.02 / 3.65 / 1.9 / 1.15 x 2 / 4.65) so damage per minute holds.
--
-- Hook, Sow and reap (lead-approved 2 Dec 17:50): every damaging hit sows a Grain on the floor under the enemy (baseline
-- `plant at="hits"`, 7 s: it grows for 5 s and stands ripe 2 s). The kicks (every M1 beat) and the R sickle reap the
-- ripe grain (1 s or older) in their footprint, and the Q's scythe reaps every grain in the zone: each reaped grain is a
-- blade (server op "reap", AbilityMechanics/Ops/reap.luau) striking a 7-radius disc, scaled by the grain's growth
-- (0.3 at sowing -> 1.0 at 5 s). Reaped blade hits never sow again.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SOW = { op = "plant", kind = "Grain", at = "hits", lifetime = 7, radius = 7 } -- grows 5 s, ripe 2 s more
local REAP_KICK = { op = "reap", planted = "Grain", scope = "footprint", ripe = 1.0, grown = 5, from = 0.3, to = 1.0, damage = 0.5, radius = 7 }
local REAP_R = { op = "reap", planted = "Grain", scope = "footprint", ripe = 1.0, grown = 5, from = 0.3, to = 1.0, damage = 0.5, radius = 7 }
local REAP_ALL = { op = "reap", planted = "Grain", scope = "all", ripe = 0, grown = 5, from = 0.3, to = 1.0, damage = 0.5, radius = 7, part = 1 }

return {
	id = "L07",
	name = "Reapjack",
	tempo = "Rapid", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (third accent hue, world dim on E, the Q gains a second phase)
	residue = "sand", -- chaff and straw on the floor
	palette = {
		core = c(255, 244, 210), -- white-hot straw light (blade edges, sickle cores)
		saturated = c(168, 34, 30), -- harvest red (blades, the Q scythe); floor-safe dark-ish red for the Director rings (J8)
		dark = c(78, 46, 26), -- burnt umber earth (alpha haze, chaff smoke, outline shells); not near-black
		complement = c(226, 176, 62), -- wheat gold (sickle arcs, grain heads)
	},
	hook = {
		name = "Sow and reap",
		description = "Its hits sow grain on the floor that grows for 5 s. Its kicks reap grown grain as extra blades.",
	},
	rows = {
		M1 = {
			id = "L07HarvestKick",
			name = "Harvest kick",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four kicks; each arc is a gold sickle 10 tall and grain sprouts where each lands (roster). Distinct shapes
			-- per beat (G6): a low side sweep, an overhead axe-kick arc, a full spin ring, a flying double sickle.
			beats = {
				-- 1: right hind kick, a sickle 10 tall sweeps right to left across the fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.04, tail = 0.36, damage = 0.9, cooldown = 0.42, hookOps = { REAP_KICK, SOW } },
				-- 2: left hind axe kick, a sickle 11 tall arcs over the top and cleaves down the wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.8 }, windup = 0.12, travel = 0.04, tail = 0.36, damage = 0.9, cooldown = 0.42, hookOps = { REAP_KICK, SOW } },
				-- 3: spin kick, the sickle whips a full ring 10 tall round the hare.
				{ archetype = "SPIN", footprint = { token = "D-S", scale = 0.9 }, windup = 0.14, travel = 0.04, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { REAP_KICK, SOW } },
				-- 4 (finisher): a double mule kick throws two crossed sickles 15 tall down a short lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", sweep = { duration = 0.3 } },
					windup = 0.2,
					travel = 0.04,
					tail = 0.45,
					damage = 1.4,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { REAP_KICK, SOW },
				},
			},
		},
		E = {
			id = "L07ThreshingTurn",
			name = "Threshing turn",
			archetype = "SPIN",
			-- It cartwheels down the lane, its legs flails, a threshing drum of chaff and blades 22 across rolling with it
			-- (roster). The lane is L-L at 0.85 (22 x 81): the drum's width; the server front follows the dash.
			movement = { kind = "Dash", distance = 70, duration = 0.65, start = 0, immune = true },
			footprint = { token = "L-L", scale = 0.85, sweep = { duration = 0.65 } },
			reach = 81,
			windup = 0.6,
			travel = 0.05,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } }, -- the flails toss what they thresh
			hookOps = { SOW },
		},
		F = {
			id = "L07LodgedCrop",
			name = "Lodged crop",
			archetype = "VORTEX",
			-- Grain in the disc bends flat toward the centre and drags enemies down with it. Pull and Slow (roster).
			footprint = { token = "D-S", anchor = "target" },
			reach = 30,
			windup = 0.35,
			travel = 0.1,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Pull", distance = 12, duration = 0.4 }, { verb = "Slow", duration = 3 } },
			hookOps = { SOW },
		},
		R = {
			id = "L07SecondHarvest",
			name = "Second harvest",
			archetype = "RETURN",
			-- A thrown sickle of light 16 tall curves through the fan and back; reaped stalks fly after it as darts (roster).
			-- Out and back: each pass hits once (half the damage each).
			footprint = { token = "F-M", sweep = { duration = 0.5, passes = 2 } },
			reach = 32,
			windup = 0.4,
			travel = 0.05,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { REAP_R, SOW },
		},
		Q = {
			id = "L07GoldenField",
			name = "Golden field",
			archetype = "SPIN",
			-- The hare thumps; wheat rises across the field to 14 in a second, the sky turns harvest gold; it leaps 30 and a
			-- scythe blade of light 45 long forms on its hind leg; one full turn cuts the field at the base (part 1, which
			-- reaps every grain in the zone) and the grain explodes upward (part 2, Tier 3's second phase).
			movement = { kind = "Leap", distance = 6, height = 30, duration = 1.5, start = -0.75, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "moveEnd", at = 0, damage = 0.6 }, -- the scythe's turn (radial on the server)
					{ token = "D-XL", anchor = "moveEnd", at = 0.7, damage = 0.4, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 40,
			windup = 1.9,
			travel = 0.1,
			tail = 2.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = { REAP_ALL },
		},
	},
	variants = {},
}
