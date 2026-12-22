-- E04 Fracture Hound: hound, Tier open (built as 4), Heavy tempo, golden yellow, black plate and crimson seam.
-- Power: cursed arm. One foreleg is a jagged black limb that breaks whatever it touches, including the air.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E04 Fracture Hound").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds; the Heavy tempo (x1.4 cooldown and damage, +0.15 wind-up) is applied by the loader to the values
-- written here. Every number is "proposal: E04 batch 7" (the roster line states none except the heights and the R lanes).
-- Decisions: D:\Roblox\SuperheroPets\ability\E04\PROGRESS.md ("Decisions").
--
-- Hook, Cracks (pre-ruled reuse, batch 7 ops registry: baseline `plant` + `detonate planted`, no new op): every damaging
-- hit of M1, E, F and R plants a crack on the floor under the hit point for 5 s (plant at="hits", kind "Crack"; the
-- client hangs the red crack in the air above it); R also plants three along each of its two lanes (at="lane"). Q's
-- second part shatters every live crack of the caster in its zone at once: a disc of radius 8 at each crack
-- (detonate planted="Crack"), no cap, an enemy under several cracks is hit once per crack. Clients read the ground Mark
-- CastVerbs (echo = crack id).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local CRACK = { op = "plant", kind = "Crack", at = "hits", lifetime = 5, radius = 6 } -- the hook: every hit cracks the air
local CRACK_E = { op = "plant", kind = "Crack", at = "hits", lifetime = 5, radius = 6, part = 1 } -- E's tear only (not the shard fall)

-- R: two L-S lanes crossing at their midpoints 26 ahead, each turned 35 deg off the aim (an X). A lane's origin is its
-- start; forward/side are in the turned frame: forward = 26 cos35 - 25 = -3.70, side = -/+ 26 sin35 = -/+ 14.91.
local X_TURN, X_FWD, X_SIDE = 35, -3.70, 14.91

return {
	id = "E04",
	name = "Fracture",
	power = "Cursed arm",
	tempo = "Heavy", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "ice", -- broken glass wedges (GroundReaction has no glass style; the ice wedges in the palette read as black glass)
	palette = {
		core = c(255, 222, 150), -- golden white-hot: the Director's release light and cores (never pure white)
		saturated = c(190, 22, 42), -- crimson seam, deep enough that the Director's rings and skirts read dark on the floor
		dark = c(74, 30, 36), -- oxblood charcoal: haze, dust and outline shells (never near-black)
		complement = c(255, 186, 36), -- golden yellow: plate rims, glints, the hound's coat
	},
	hook = {
		name = "Cracks",
		description = "Its hits leave red cracks hanging in the world for 5 s. Q shatters along every crack at once.",
		cracks = { lifetime = 5, radius = 8 },
	},
	rows = {
		M1 = {
			id = "E04ShardJab",
			name = "Shard jab",
			archetype = "WAVE",
			reach = 27, -- design: M1 reach 22-30
			-- Three jabs with the black paw (roster). Each jab breaks the air ahead: a red crack hangs there like broken glass
			-- (10 tall; the finisher's 14) and black glass flakes shear off it as a wave front across the footprint. Beats
			-- differ by token (kit loader, ruling G6): a fan jab, a straight lane jab, a wide fan finisher.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.16, travel = 0.04, tail = 0.36, damage = 1.0, cooldown = 0.42, hookOps = { CRACK } },
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.12 } },
					windup = 0.16,
					travel = 0.04,
					tail = 0.36,
					damage = 1.0,
					cooldown = 0.42,
					hookOps = { CRACK },
				},
				{
					archetype = "WAVE", -- the finisher: F-M, so no beat repeats a token + archetype pair
					footprint = { token = "F-M", scale = 0.85 },
					windup = 0.24, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { CRACK },
				},
			},
		},
		E = {
			id = "E04FractureClaw",
			name = "Fracture Claw",
			archetype = "FISSURE",
			-- It pulls the black shoulder back and the plates open. One claw stroke: a red fracture tears down the lane
			-- through floor and air together, 24 tall (part 1, sweeping down the lane, Stun), and black shards fall out of it
			-- and the floor plates along it heave (part 2, Tier 2 second set piece, Slow).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = 0, damage = 0.75, sweep = { duration = 0.3 }, verbs = { { verb = "Stun", duration = 1.2 } } },
					{ token = "L-L", anchor = "caster", at = 0.55, damage = 0.25, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 95,
			windup = 0.85,
			travel = 0.08,
			tail = 1.5,
			damage = 4.0,
			cooldown = 18,
			hookOps = { CRACK_E },
		},
		F = {
			id = "E04SeamStamp",
			name = "Seam stamp",
			archetype = "ERUPT",
			-- A black knuckle on the floor. A circular crack opens round it and the disc inside drops, then bursts up as a
			-- ring of black floor plates popping in sequence (Launch).
			footprint = { token = "D-M", anchor = "caster", forward = 10 },
			reach = 32,
			windup = 0.45,
			travel = 0.05,
			tail = 0.95,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 12, duration = 0.8 } },
			hookOps = { CRACK },
		},
		R = {
			id = "E04FaultCross",
			name = "Fault cross",
			archetype = "MARK",
			tier = "Heavy", -- Tier 4: R gains an impact frame (design, "Rarity adds spectacle")
			-- Two strokes carve an X of cracks, two lanes 16 x 50 crossing 26 ahead (roster). The X stands in the air over the
			-- crossing (18 tall) and runs down both lanes on the floor; the cracks stay (three planted along each lane plus
			-- one under every hit, 5 s) and every enemy it touches is Marked.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-S", anchor = "caster", turn = -X_TURN, forward = X_FWD, side = X_SIDE, at = 0, damage = 0.5, sweep = { duration = 0.16 }, verbs = { { verb = "Mark", lifetime = 5 }, { verb = "Slow", duration = 3 } } },
					{ token = "L-S", anchor = "caster", turn = X_TURN, forward = X_FWD, side = -X_SIDE, at = 0.22, damage = 0.5, sweep = { duration = 0.16 }, verbs = { { verb = "Mark", lifetime = 5 }, { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 49, -- far ends 46.5 ahead, 14.3 to the side
			windup = 0.55,
			travel = 0.05,
			tail = 1.3,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { CRACK, { op = "plant", kind = "Crack", at = "lane", count = 3, lifetime = 5, radius = 6 } },
		},
		Q = {
			id = "E04Riftbreaker",
			name = "Riftbreaker",
			archetype = "TIME",
			-- The black arm swells to three times its size, seams blazing; the hound's happy face does not change. It hammers
			-- the floor (part 1: the world freezes, Stun): the whole view cracks like a struck window, a black glass pane 84
			-- wide and 48 tall standing 22 ahead, red lines spreading from the paw to every edge and joining every crack
			-- already hanging. The pieces slide a little out of place. They fall away, and the hit lands along every line
			-- (part 2: K.O. Launch, and every live crack shatters, detonate planted).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = 22, at = 0, damage = 0.3, verbs = { { verb = "Stun", duration = 2.0 } } },
					{
						token = "D-XL",
						anchor = "caster",
						forward = 22,
						at = 1.0,
						damage = 0.7,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 62, -- centre 22 + the D-XL radius 40: near edge 18 behind the caster
			windup = 1.6,
			travel = 0.05,
			tail = 2.4,
			damage = 5.0,
			cooldown = 30,
			hookOps = { { op = "detonate", planted = "Crack", radius = 8, damage = 0.12, part = 2 } }, -- held damage (lead ruling 10/11 Dec): 1.0 gave Q +71%, overall +6.8% at ~24 cracks per Q; 0.12 per crack
		},
	},
	variants = {},
}
