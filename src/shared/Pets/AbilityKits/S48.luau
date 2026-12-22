-- S48 Cometrail (stoat), pet ability overhaul Phase 4 batch 2. Its presence migrates S48.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S48 Cometrail"):
--   Tier 4 · Rapid · comet white and deep-space blue · Power: Human rocket · Hook: The tail.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo. Cooldowns not written here use Tempo.Today.
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S48), so the hotbar and PetMoveNames still match; the
-- species is not re-themed, so no B-moves patch ships. Damage sums follow the legacy S48 rows (E 3 x 1.2167, F 1.9,
-- R 2 x 1.15, Q 2 x 2.325) so damage per minute holds.
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs are the roster line (owner-approved design);
-- every other number is "proposal: S48 batch 2" for the owner's batch review.
--
-- Hook "The tail", built with the batch 2 op `field` (owner S48, registry): a comet tail of ice follows it. Long tail's
-- shattered ribbon stays on the lane as a Slow field for 4 s (12 wide, the tail's own width), and Falling trail's needle
-- wall leaves the ring frozen the same way; every enemy that crosses either is Slowed, re-applied every 0.5 s, no cap.
-- The ice of every other move Slows what it touches (Slow verbs on the E comets and the R fans), and every turn cracks
-- the tail like a whip (the M1 crescents, E's circle run): that part is presentation.
--
-- Rig (cloud, read 30 Nov 06:45): Atlas body, AtlasPetRig.Build("S48") recipe `weasel` (128 parts, 3.1 x 4.3 x 8.4):
-- groups Body, Head, FaceJaw, EarL, EarR, ForeL, HindL, ForeR, HindR, Tail, Emitter(s); CastOrigin, GroundFX, Label.
-- Performances: AbilitySpecies/S48.luau, keyed by anatomical channel through its channel map.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The tail (hook): a 12-wide Slow field on the placed lane or ring, 4 s, ticking every 0.5 s (proposal numbers).
local TAIL = { op = "field", verb = "Slow", kind = "IceTail", lifetime = 4, every = 0.5, width = 12 }

local SHOWER = 1.5 -- E: twenty comets land over 1.5 s (roster)
local COMETS = 20

-- E comet landing points: a golden-angle spiral inside radius 8 round the target. Each comet's disc is D-S at the
-- token's smallest scale (13.6), so the union reaches 21.6, the D-M radius (22) within 2% (law 10).
local function eComets()
	local parts = {}
	local golden = math.pi * (3 - math.sqrt(5))
	for k = 1, COMETS do
		local r = 8 * math.sqrt((k - 0.5) / COMETS)
		local a = k * golden
		table.insert(parts, {
			token = "D-S",
			scale = 0.85,
			anchor = "target",
			forward = math.round(r * math.cos(a) * 100) / 100,
			side = math.round(r * math.sin(a) * 100) / 100,
			at = math.round((k - 1) * SHOWER / (COMETS - 1) * 1000) / 1000,
			damage = 1 / COMETS,
			verbs = { { verb = "Slow", duration = 3 } },
		})
	end
	return parts
end

local kit = {
	id = "S48",
	name = "Cometrail",
	power = "Human rocket",
	tempo = "Rapid", -- roster-1
	rarityTier = 4, -- roster-1: the Q changes the sky, R gains an impact frame, residue feeds the next move
	residue = "ice",
	-- core: comet white (white-hot, faintly cool); saturated: deep-space blue, a cobalt with no green in it (no cyan,
	-- batch 2 rule); dark: deep-space navy (alpha-blended haze, the Q's night sky, outline shells, never near-black);
	-- complement: a warm comet-head ember (the Director's dim tint and the hot spot at each comet's head). accent: pale
	-- ice periwinkle, Tier 4's third hue, used for frozen ice bodies so ice and energy separate in greyscale.
	palette = {
		core = c(250, 251, 255),
		saturated = c(58, 92, 236),
		dark = c(14, 18, 54),
		complement = c(255, 204, 150),
		accent = c(200, 214, 255),
	},
	hook = {
		name = "The tail",
		description = "A comet tail of ice follows it. Long tail's shattered ribbon and Falling trail's needle wall stay on the floor for 4 s, and every enemy crossing that ice is Slowed. Its turns crack the tail like a whip.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S48CometPaw",
			name = "Comet paw",
			archetype = "RUSH",
			reach = 26, -- design: M1 reach 22-30
			-- Four darting passes (Rapid: beat cooldowns 0.36 x 0.7 = 0.25 s). The stoat darts a pass in its own body and
			-- the tail whips round behind it as an ice crescent 10 tall (roster); the finisher is a real 10-stud dash with a
			-- full whip of the tail, a ring crescent 14 tall. Every beat has its own token: left pass (fan turned left), a
			-- straight dart (short lane), right pass (wider fan turned right), whip ring round the dash end.
			beats = {
				{ archetype = "RUSH", footprint = { token = "F-S", scale = 0.95, turn = -16 }, windup = 0.14, travel = 0.04, tail = 0.3, damage = 0.95, cooldown = 0.36 },
				{ archetype = "RUSH", footprint = { token = "L-S", scale = 0.85 }, windup = 0.14, travel = 0.04, tail = 0.3, damage = 0.95, cooldown = 0.36 },
				{ archetype = "RUSH", footprint = { token = "F-M", scale = 0.85, turn = 16 }, windup = 0.14, travel = 0.04, tail = 0.3, damage = 0.95, cooldown = 0.36 },
				{
					archetype = "RUSH",
					finisher = true,
					footprint = { token = "D-S", scale = 1.0, anchor = "moveEnd" },
					movement = { kind = "Dash", distance = 10, duration = 0.12, start = 0 },
					windup = 0.22,
					travel = 0.03,
					tail = 0.45,
					damage = 1.4,
					cooldown = 0.55,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S48CometShower",
			name = "Comet shower",
			archetype = "RAIN",
			-- It runs a tight circle (its tail draws a ring of ice round it) and flings the tail skyward in a spiral 36
			-- tall. Twenty ice comets with long tails streak down at a 32 degree slant over 1.5 s across the D-M disc, each
			-- tail ~34 long (the hero element, ~29 tall at landing, slot minimum 24). Each comet Slows what it hits.
			footprint = { token = "MULTI", parts = eComets() },
			reach = 34,
			windup = 0.8,
			travel = 0.2,
			tail = 0.6,
			damage = 3.65,
		},
		F = {
			id = "S48LongTail",
			name = "Long tail",
			archetype = "RUSH",
			-- One sprint down the lane (Dash 40 in 0.2 s, immune). The tail stretches behind it as a blue-white ribbon 14
			-- tall (hero, slot minimum 12) and, as the stoat skids, whips on ahead of it to the lane's end, so the full lane
			-- is ribbon (proposal, gate run 0: after an 80-stud dash the whole ribbon lay under and behind the follow
			-- camera). It freezes solid (travel) and shatters (the hit, Freeze). The shards stay as the hook's Slow field.
			movement = { kind = "Dash", distance = 40, duration = 0.2, start = 0, immune = true },
			footprint = { token = "L-L" },
			reach = 95,
			windup = 0.52,
			travel = 0.3,
			tail = 1.05,
			damage = 1.9,
			verbs = { { verb = "Freeze", duration = 1.2 } },
			hookOps = { TAIL },
		},
		R = {
			id = "S48PerigeeSkip",
			name = "Perigee skip",
			archetype = "LEAP",
			-- It skips like a stone in three low arcs (one 30-stud Leap, 5 high, 0.6 s; the body bounces three times). Each
			-- touch, at a third, two thirds and the end of the leap, throws a fan of ice 16 tall forward (hero, slot
			-- minimum 16): two F-S fans on the way and the full F-M fan at the end. Push. Tier 4: R plays the Heavy stack
			-- (its impact frame).
			movement = { kind = "Leap", distance = 30, height = 5, duration = 0.6, start = 0 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-S", scale = 0.85, anchor = "moveEnd", forward = -20, at = -0.4, damage = 0.28, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "F-S", scale = 1.0, anchor = "moveEnd", forward = -10, at = -0.2, damage = 0.3, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "F-M", anchor = "moveEnd", at = 0, damage = 0.42, verbs = { { verb = "Push", distance = 10 }, { verb = "Slow", duration = 3 } } },
				},
			},
			tier = "Heavy",
			reach = 30,
			windup = 0.64,
			travel = 0.0,
			tail = 1.3,
			damage = 2.3,
		},
		Q = {
			id = "S48FallingTrail",
			name = "Falling trail",
			archetype = "METEOR",
			-- The sky goes deep blue and stars come out; a comet appears small and far with a tail across half the sky and
			-- grows for 1.5 s as the tail sweeps overhead and the light turns white (the 1.8 s wind-up; the stoat watches
			-- it). It lands on the target: an ice core 25 across, an impact column 70 tall (hero, slot minimum 45) and a
			-- ring of frozen spray to the D-XL edge (part 1, Launch: the K.O.). The tail arrives a beat later as a second
			-- wall of ice needles round the ring (part 2), which stays frozen as the hook's Slow field.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.6, verbs = { { verb = "Launch", height = 16, duration = 0.9 } } },
					{ token = "RING", inner = 12, outer = 40, anchor = "target", at = 0.45, damage = 0.4, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 45,
			windup = 1.8,
			travel = 0.25,
			tail = 2.0,
			damage = 4.65,
			hookOps = { { op = "field", verb = "Slow", kind = "IceTail", lifetime = 4, every = 0.5, part = 2 } },
		},
	},
	variants = {},
}

return kit
