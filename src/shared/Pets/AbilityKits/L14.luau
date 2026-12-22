-- L14 Foilroll (armadillo), pet ability overhaul Phase 4 batch 5. Its presence migrates L14.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L14 Foilroll"):
-- Tier 2 · Rapid · gold foil and coral · Power: Folding shapeshifter · Hook: Folding.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: L14 batch 5" for the owner's review. Damage sums follow the legacy L14 rows
-- (ExtendedRosterCombatMoves L14: 1.02 / 3.65 / 0.95 x 2 / 2.3 / 4.65) so damage per minute holds. M1 beats 2-4 use D-S,
-- L-S and F-M (STAMP, WAVE, WAVE) because the kit loader needs a different token or archetype per beat (ruling G6); the
-- roster's RUSH F-S is beat 1. Decisions: D:\Roblox\SuperheroPets\ability\L14\PROGRESS.md ("Decisions").
--
-- Hook "Folding" (server op `sequence`, AbilityMechanics/Ops/sequence.luau, S40 batch 4, reused as is; lead pre-ruling
-- 2 Dec 17:10): every move is its own folded shape (ball, sheet, star, crane, sun). Three different moves in a row by the
-- same caster (the avatar and each pet keep their own run; the beats of one M1 string are one shape) arm the paper-burst:
-- the fourth cast also bursts a folded-paper star on the move's far point for half the move's damage. A repeated move
-- starts the count again; it fades 10 s after the last shape. Clients read abilityKit.hook.sequence.
--
-- Body: atlas `tortoise` recipe (AtlasPetRig, no rig model in the cloud at v299). During a cast the species module hides
-- the pet's body on the client while its folded form is out and draws the form.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: three distinct shapes arm a paper-burst of half the move's damage, D-S on the move's far point, 0.25 s
-- after the move's last part; the run lasts 10 s from the last shape.
local FOLDING = { op = "sequence", counter = "Folds", need = 3, share = 0.5, token = "D-S", delay = 0.25 }
-- R's snap flat launches everything in its lane for 0.8 s; the burst lands as they come down (S40 R precedent).
local FOLDING_LAND = { op = "sequence", counter = "Folds", need = 3, share = 0.5, token = "D-S", delay = 0.9 }

local kit = {
	id = "L14",
	name = "Foilroll",
	power = "Folding shapeshifter",
	tempo = "Rapid", -- roster-4
	residue = "energy", -- lit diamond flecks read as foil glints
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E; ground residue 4 s)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- saturated and dark are floor-safe (batch 4 J8): the Director's caster rings read as deep coral on the floor. The
	-- species art (coral and gold Foil faces, gold crease lines, white-hot cores) is AbilitySpecies/L14.luau ART.
	palette = {
		core = c(255, 246, 222), -- white-gold crease core
		saturated = c(108, 40, 34), -- deep coral (Studio r06: 150,52,44 drew the Director rings bright red)
		dark = c(70, 34, 30), -- deep coral-brown crease shadow (alpha-blended dust, hazes); not near-black
		complement = c(222, 168, 58), -- gold foil
	},
	hook = {
		name = "Folding",
		description = "Every move folds Foilroll into a new shape: ball, sheet, star, crane, sun. Use three different moves in a row and the next one also bursts into a folded-paper star for half its damage. Repeating a move starts the count again; it fades 10 s after the last shape.",
		counters = { Folds = { max = 3, lifetime = 10 } }, -- proposal
	},
	rows = {
		M1 = {
			id = "L14FoilBump",
			name = "Foil bump",
			archetype = "RUSH",
			reach = 26, -- design: M1 reach 22-30
			-- It curls into a foil ball and bounces three times in a short arc, each landing throwing a creased shock ring
			-- 9 tall (roster: 8). The finisher unrolls with a tail whip.
			beats = {
				-- 1: a low bounce forward (the caster dashes 6); the ring crown opens across the front fan.
				{
					archetype = "RUSH",
					footprint = { token = "F-S", scale = 0.9 },
					movement = { kind = "Dash", distance = 6, duration = 0.14 },
					windup = 0.14,
					travel = 0.04,
					tail = 0.3,
					damage = 0.9,
					cooldown = 0.42,
					hookOps = { FOLDING },
				},
				-- 2: a high bounce; a full crown ring where it lands, 9 ahead.
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.6, forward = 9 }, windup = 0.14, travel = 0.05, tail = 0.3, damage = 0.9, cooldown = 0.42, hookOps = { FOLDING } },
				-- 3: the ring is thrown as an upright pleated hoop rolling down a short lane.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.8, sweep = { duration = 0.25 } }, windup = 0.15, travel = 0.04, tail = 0.32, damage = 1.0, cooldown = 0.45, hookOps = { FOLDING } },
				-- 4 (finisher): the ball unrolls into a foil strip whipped across the fan, 14 tall.
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.85, sweep = { duration = 0.16 } },
					windup = 0.22,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 8 } }, -- proposal: the whip knocks them back
					hookOps = { FOLDING },
				},
			},
		},
		E = {
			id = "L14SunfoldPress",
			name = "Sunfold press",
			archetype = "WALL",
			-- A sheet of foil 26 wide unrolls down the lane like a carpet (sweep pass 1), then folds up from the far end in
			-- three giant creases 20 tall, crowned by a gold sun crest 27 tall, pressing everything back toward the caster
			-- (sweep pass 2 runs back from the far end). Pull (the lane's Pull point is its near end).
			footprint = { token = "L-L", sweep = { duration = 0.45, passes = 2 } },
			reach = 95,
			windup = 0.75,
			travel = 0.05,
			tail = 0.8,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Pull", distance = 14, duration = 0.4 } }, -- roster: Pull
			hookOps = { FOLDING },
		},
		F = {
			id = "L14ReverseCrease",
			name = "Reverse crease",
			archetype = "BLINK",
			-- It folds flat, slides under the floor as a sheet and pops up under the enemies as a spiked star 14 tall.
			movement = { kind = "Blink", distance = 20, behind = 0, duration = 0.05, start = 0, immune = true, immuneFor = 0.35 },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 24,
			windup = 0.35,
			travel = 0.03,
			tail = 0.65,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 8, duration = 0.7 } }, -- proposal: the star pops up under them
			hookOps = { FOLDING },
		},
		R = {
			id = "L14Concertina",
			name = "Concertina",
			archetype = "FISSURE",
			-- An origami crane 18 tall beats its wings and the lane pleats like an accordion, ridges 14 tall rising down the
			-- lane (part 1), then snaps flat (part 2). Launch.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", anchor = "caster", at = 0, damage = 0.4, sweep = { duration = 0.35 } },
					{ token = "L-M", anchor = "caster", at = 0.55, damage = 0.6,
						verbs = { { verb = "Launch", height = 12, duration = 0.8 } } }, -- roster: Launch
				},
			},
			reach = 70,
			windup = 0.55,
			travel = 0.05,
			tail = 0.75,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { FOLDING_LAND },
		},
		Q = {
			id = "L14UncreasedSun",
			name = "Uncreased sun",
			archetype = "STAMP",
			-- It leaps and its foil form rises 40 studs, unfolds into a sheet of foil 70 across that drifts down over the
			-- field like a blanket and hits flat with a metallic slam (part 1, D-L x1.15 = radius 34.5). The sheet creases
			-- itself into a giant origami sun 50 across, held, that reflects one blinding flash outward (part 2).
			movement = { kind = "Leap", distance = 12, height = 14, duration = 0.8, start = -1.7 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", scale = 1.15, anchor = "target", at = 0, damage = 0.7,
						verbs = { { verb = "Stun", duration = 1.2 } } }, -- proposal: pressed flat under the sheet
					{ token = "D-XL", anchor = "target", at = 1.6, damage = 0.3,
						verbs = { { verb = "Push", distance = 10 } } }, -- proposal: the flash throws them outward
				},
			},
			reach = 40, -- the sheet lands on the target pack, ahead of the caster (follow-camera readable)
			windup = 1.7,
			travel = 0.1,
			tail = 1.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = { FOLDING },
		},
	},
	variants = {},
}

return kit
