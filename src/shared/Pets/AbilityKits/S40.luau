-- S40 Shifttail (was Vanetail) (Indian grey mongoose), pet ability overhaul Phase 4 batch 4. Its presence migrates S40.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S40 Shifttail"):
-- Tier 3 · Rapid · rust and jungle green · Power: Beast forms · Hook: Beast forms.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: S40 batch 4" for the owner's review. M1 beats 2-4 use L-S, L-S and D-S (and RUSH,
-- WAVE, SPIN) because the kit loader needs a different token or archetype per beat (ruling G6); the roster's F-S is
-- beat 1. Q is a MULTI of the roster's D-XL roar plus the footfalls and the tail sweep the line describes.
-- Decisions: D:\Roblox\SuperheroPets\ability\S40\PROGRESS.md ("Decisions").
--
-- Hook "Beast forms" (server op `sequence`, AbilityMechanics/Ops/sequence.luau, lead-approved 2 Dec 09:45): every move
-- is a different animal. Four different slots in a row by the same caster (the avatar and each pet keep their own run;
-- the beats of one M1 string are one form) arm the fifth strike: the next cast also lands "True form", a D-S pounce of
-- the giant mongoose on the move's far point for half the move's damage. A repeated slot starts the run again; the run
-- empties 12 s after the last form. Clients read abilityKit.hook.sequence.
--
-- Rig (cloud, b05 S8, v278): ShifttailRig, skinned body-plan kind `quadruped_jointed`, 23 bones; sockets are bones
-- (CastOrigin, GroundFX, Label). During a cast the species module hides the pet on the client and draws the form.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: four distinct forms arm a fifth strike of half the move's damage, D-S on the move's far point, 0.25 s
-- after the move's last part; the run lasts 12 s from the last form.
local SEQUENCE = { op = "sequence", counter = "Forms", need = 4, share = 0.5, token = "D-S", delay = 0.25 }
-- R launches everything in its D-M for 0.8 s and the strike disc lies wholly inside that D-M, so at 0.25 s the bite
-- found every enemy in the air (Studio 2 Dec: 0 damage at the strike). On R the true form bites as they land.
local SEQUENCE_LAND = { op = "sequence", counter = "Forms", need = 4, share = 0.5, token = "D-S", delay = 0.9 }

local kit = {
	id = "S40",
	name = "Shifttail",
	power = "Beast forms",
	tempo = "Rapid", -- roster-4
	residue = "sand", -- the forms plough and stamp earth: clods and piles, floor-mixed
	rarityTier = 3, -- roster-4: Tier 3 (a third accent hue, world dim on E, a second Q phase)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Jungle-green darks so the Director's floor rings read as shaded jungle floor, not a bright green disc (lead return 1,
	-- 2 Dec; S31/S32 precedent). The species art (white-hot core, jungle green, dark moss, rust, lime edges) is
	-- AbilitySpecies/S40.luau ART.
	palette = { core = c(96, 150, 84), saturated = c(30, 92, 46), dark = c(20, 40, 24), complement = c(140, 62, 30) },
	hook = {
		name = "Beast forms",
		description = "Every move is a different animal. Use four different moves in a row and the next one also strikes as Shifttail's true form: a giant mongoose pounces for half the move's damage. Repeating a move starts the count again; it fades 12 s after the last form.",
		counters = { Forms = { max = 4, lifetime = 12 } },
	},
	rows = {
		M1 = {
			name = "Quick change",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four hits, four forms: a cat's swipe (claw crescents 9 tall raking the fan), a ram's butt (a short charge
			-- and an upright horn-shock crescent), a kangaroo's kick (two foot-shock crescents down the short lane) and a
			-- crocodile's tail whip 14 long (a death roll whipping a full circle, its wake 13 tall).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { SEQUENCE } },
				{
					archetype = "RUSH",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.14 } },
					movement = { kind = "Dash", distance = 8, duration = 0.14 },
					windup = 0.2,
					travel = 0.03,
					tail = 0.4,
					damage = 1.0,
					cooldown = 0.42,
					hookOps = { SEQUENCE },
				},
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.8, sweep = { duration = 0.18 } }, windup = 0.22, travel = 0.04, tail = 0.42, damage = 1.1, cooldown = 0.45, hookOps = { SEQUENCE } },
				{
					archetype = "SPIN",
					footprint = { token = "D-S", scale = 0.9, sweep = { duration = 0.22 } },
					windup = 0.32, -- stage law: anticipation >= 25% of the beat (S24 read 0.17 at 0.2)
					travel = 0.05,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.62,
					hookOps = { SEQUENCE },
				},
			},
		},
		E = {
			name = "Rhino rush",
			archetype = "RUSH",
			-- It becomes a rhino 16 tall mid-stride and ploughs the lane between two bow waves of earth 24-26 tall,
			-- turning back into a mongoose at the far end. Push. The furrow behind it erupts (the RUSH cut line).
			movement = { kind = "Dash", distance = 82, duration = 0.6, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = -0.6, damage = 0.65, sweep = { duration = 0.6 },
						verbs = { { verb = "Push", distance = 12 } } }, -- roster: Push
					{ token = "L-L", anchor = "caster", at = 0.35, damage = 0.35 },
				},
			},
			reach = 95,
			windup = 0.75,
			travel = 0.05,
			tail = 1.2,
			damage = 4.0,
			cooldown = 18, -- legacy S40CrosscutGale
			hookOps = { SEQUENCE },
		},
		F = {
			name = "Hawk form",
			archetype = "DIVE",
			-- It becomes a hawk (22 wingspan), climbs to 16 and strafes the lane with talons out: three talon rakes cut
			-- the floor under it.
			movement = { kind = "Dive", distance = 62, height = 16, duration = 0.5, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", anchor = "caster", at = -0.48, damage = 1, sweep = { duration = 0.5 } },
				},
			},
			reach = 70,
			windup = 0.6, -- Studio 2 Dec: 0.5 with tail 0.6 failed tail >= anticipation + release (gate3off); with tail 1.1
			travel = 0.05, -- the anticipation share fell to 0.23 (gate4). 0.6 / 1.2: share 0.255, tail 1.2 >= 1.15.
			tail = 1.2,
			damage = 1.9,
			cooldown = 7.8, -- legacy S40WakeCapture
			hookOps = { SEQUENCE },
		},
		R = {
			name = "Gorilla slam",
			archetype = "STAMP",
			-- It becomes a gorilla 18 tall, beats its chest and brings both fists down; a ring of studded slabs heaves up
			-- around the crater. Launch.
			footprint = { token = "D-M", forward = 10 },
			windup = 0.55,
			travel = 0.08,
			tail = 0.85,
			damage = 2.3,
			cooldown = 11.8, -- legacy S40RudderStall
			verbs = { { verb = "Launch", height = 12, duration = 0.8 } }, -- roster: Launch
			hookOps = { SEQUENCE_LAND },
		},
		Q = {
			name = "Apex form",
			archetype = "COLOSSUS",
			-- It shifts faster and faster: wolf, bear, elephant, each bigger, and settles on a tyrannosaur 50 tall. It
			-- roars, and the roar is a shock ring (the roster's D-XL). It stomps twice, each footfall a crater, and sweeps
			-- its tail through a full circle (three F-L fans from the last footfall, the Tier 3 second phase). It shrinks
			-- back to a mongoose sitting in the last footprint. The tyrannosaur stands far out (roar centre forward 44) so
			-- its roar reads whole at the default camera (S13 Q precedent: never shrink it). Fan offsets keep every fan's
			-- vertex on the second footfall (52, 10): forward' = 52 cos(turn) + 10 sin(turn), side' = 10 cos(turn) -
			-- 52 sin(turn) (FootprintTokens.Turn toward the right).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = 44, at = 0, damage = 0.25, sweep = { duration = 0.5 },
						verbs = { { verb = "Push", distance = 10 } } }, -- proposal: the roar moves the enemy (law 7)
					{ token = "D-M", anchor = "caster", forward = 48, side = -10, at = 0.8, damage = 0.15,
						verbs = { { verb = "Launch", height = 8, duration = 0.6 } } },
					{ token = "D-M", anchor = "caster", forward = 52, side = 10, at = 1.4, damage = 0.15,
						verbs = { { verb = "Launch", height = 8, duration = 0.6 } } },
					{ token = "F-L", scale = 0.95, anchor = "caster", forward = 52, side = 10, turn = 0, at = 2.0, damage = 0.15 },
					{ token = "F-L", scale = 0.95, anchor = "caster", forward = -17.34, side = -50.03, turn = 120, at = 2.15, damage = 0.15 },
					{ token = "F-L", scale = 0.95, anchor = "caster", forward = -34.66, side = 40.03, turn = 240, at = 2.3, damage = 0.15 },
				},
			},
			reach = 92,
			windup = 1.6,
			travel = 0.1,
			tail = 1.4,
			damage = 5.0,
			cooldown = 30, -- legacy S40WeavingSquall
			hookOps = { SEQUENCE },
		},
	},
	variants = {},
}

return kit
