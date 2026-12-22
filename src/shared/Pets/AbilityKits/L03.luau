-- L03 Stillwind (northern harrier), pet ability overhaul Phase 4 batch 3. Its presence migrates L03.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("L03 Stillwind"):
--   Tier 5 · Heavy · pale grey and frozen cyan · Power: Stasis · Hook: Stillness.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs. Row ids keep the legacy move ids
-- (ExtendedRosterCombatMoves L03) so the hotbar, cooldown display and PetMoveNames still match (L03 is not re-themed).
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: L03 batch 3" for the owner's batch review. Damage and cooldowns are the legacy rows'
-- values before the Heavy class multiplies both by 1.4 and adds 0.15 s of wind-up (damage per minute holds).
--
-- Hook "Stillness" (server op `stage`, batch 3 registry, owner S16, reused; plus baseline `markBonus`): every damaging
-- hit adds one stillness step to an enemy (key "Still", 3 steps, each step lasts 5 s and is refreshed by every hit).
-- Below 3 steps each step applies the Slow verb (built differently, lead ruling 1 Dec: graded per-step slowing would need
-- an EnemyService change, so each step re-applies the plain Slow). At 3 steps the enemy is stopped: Freeze 1.6 s and a
-- Mark (4 s). The next hit of any L03 move (avatar or pet) on a stopped enemy deals 3x and consumes the Mark (markBonus
-- factor 3, consume, shared); its steps then start again. F adds two steps per hit ("slow by two steps"); R stops at
-- once (Stun); the Q stops the whole field (Freeze), re-stops it before the walls, and the walls then land at 3x.
-- Built differently from the roster line (proposal, step-1 kit read D:/Roblox/SuperheroPets/ability/L03/kit-read.md):
--   M1 beats differ in token and archetype (batch 2 G6): a still-air sheet 9 tall standing across a short lane and
--     sliding down it (WALL L-S), an upright ring-sheet 9 tall opening at the target (NOVA D-S), and the roster's wide
--     sheet 13 tall flying across the fan (WAVE F-M, finisher).
--   F's beam is a wide flat band along the lane (no end-on read); the 14-tall curtains of heat shimmer drawn out of the
--     lane's edges are the hero.
--   R's cylinder is drawn as a ring of tall still-air panes with frost edges (no translucent shell as hero), the
--     near arc culled in the camera cone.
--   Q's three lines form an open U facing the follow camera (back line across the view, two wing lines slanting out
--     toward the camera, 55 degrees off the view axis), so all three walls stand across the view at the held peak
--     instead of hiding each other; the walls are 50 tall and their tops may clip the frame during the rise (S13 Q
--     precedent). "Even other effects" stop: other casts' effects keep playing (no cross-species seam); hanging frost,
--     hanging debris and the world fade carry the stillness. Freeze holds 2 s at most (Verbs), so part 2 re-stops the
--     field 1 s in and the stop ends as the walls burst.
--
-- Rig (cloud): atlas body (AtlasPetRig.Build "L03", recipe raptor, "frozenCollar"), groups Body, Head, FaceJaw, LegL,
-- LegR, WingL, WingR, Tail, Emitter, EmitterL, EmitterR; attachments GroundFX, Label, PortraitAim, CastOrigin,
-- CastOriginL, CastOriginR.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local KEY = "Still"
local STAGE_NEED = 3 -- proposal: three steps stop an enemy (the three M1 glides stop it on the finisher)
local STAGE_LIFE = 5 -- proposal: a step clears 5 s after the last hit that added it
local STOP_FREEZE = 1.6 -- roster "stopped"; design range 1.2-2 s
local STOP_MARK = 4 -- proposal: a stopped enemy keeps its Mark (and its triple) for 4 s unless hit first
local STOP_FACTOR = 3 -- roster: "a stopped enemy takes triple from its next move"

-- Stillness: `amount` steps per hit; each step below the need applies Slow; at the need: `verb` and a Mark.
local function still(amount, part, verb, duration, markLife)
	return {
		op = "stage",
		key = KEY,
		need = STAGE_NEED,
		amount = amount or 1,
		lifetime = STAGE_LIFE,
		verb = verb,
		duration = duration,
		mark = true,
		markLifetime = markLife or STOP_MARK,
		slow = true,
		part = part,
	}
end

-- The triple: the next hit of any L03 move on a live stop deals STOP_FACTOR and consumes it.
local TRIPLE = { op = "markBonus", factor = STOP_FACTOR, consume = true, shared = true }

local kit = {
	id = "L03",
	name = "Stillwind",
	power = "Stasis",
	tempo = "Heavy", -- roster-2
	rarityTier = 5, -- roster-2: Tier 5 (Q 5-6 s in three phases, idle body trails between casts)
	residue = "ice", -- hanging frost left on the floor (package 5 residue style)
	-- core: white; saturated: frozen cyan (thin lines, seams, the Mark); dark: storm slate (alpha haze, wall cores);
	-- complement: glacier steel blue-grey (the Q walls, the world fade, the Director's dim tint); accent (third hue,
	-- Tier 3+): pale grey (the harrier's own plumage, snow facets).
	palette = { core = c(244, 250, 255), saturated = c(118, 224, 244), dark = c(38, 50, 66), complement = c(132, 154, 178), accent = c(206, 214, 222) },
	hook = {
		name = "Stillness",
		description = "Every hit slows an enemy a step. Three steps stop it. A stopped enemy takes triple damage from the next Stillwind hit. Thermal theft adds two steps, Hover hush and Dead calm stop enemies at once.",
		counters = {},
		stageKey = KEY,
		need = STAGE_NEED,
		stageLifetime = STAGE_LIFE,
		stopFactor = STOP_FACTOR,
	},
	rows = {
		M1 = {
			id = "L03Stillfeather",
			name = "Stillfeather",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three silent glides. Each lays a flat sheet of still air that turns the dust in it to hanging frost.
			-- Every beat has its own token and archetype (Combos rule, batch 2 G6).
			beats = {
				-- 1: still sheet, a flat pane of still air 9 tall standing across the short lane, sliding down it.
				{ archetype = "WALL", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.2 } }, windup = 0.14, travel = 0.04, tail = 0.36, damage = 0.95, cooldown = 0.5, hookOps = { TRIPLE, still(1) } },
				-- 2: still ring, an upright ring-sheet 9 tall opening outward at the target.
				{ archetype = "NOVA", footprint = { token = "D-S", scale = 0.85, anchor = "target", sweep = { duration = 0.16 } }, windup = 0.14, travel = 0.06, tail = 0.36, damage = 0.95, cooldown = 0.5, hookOps = { TRIPLE, still(1) } },
				-- 3 (finisher): still wave, a wide curved sheet 13 tall flying across the fan, frost hanging behind it.
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.9, sweep = { duration = 0.24 } },
					windup = 0.22,
					travel = 0.04,
					tail = 0.5,
					damage = 1.35,
					cooldown = 0.62,
					hookOps = { TRIPLE, still(1, nil, "Freeze", STOP_FREEZE) },
				},
			},
		},
		E = {
			id = "L03QuietSquall",
			name = "Quiet squall",
			archetype = "DOMAIN",
			-- A squall forms without a sound: faceted snow spinning in a dome 30 tall over the target. It stops dead,
			-- every flake hanging, and drops as ice (the damaging frame).
			footprint = { token = "D-M", anchor = "target" },
			reach = 34,
			windup = 0.85,
			travel = 0.12,
			tail = 1.4,
			damage = 3.65,
			cooldown = 18,
			hookOps = { TRIPLE, still(1, nil, "Freeze", STOP_FREEZE) },
		},
		F = {
			id = "L03ThermalTheft",
			name = "Thermal theft",
			archetype = "BEAM",
			-- A wide pale beam along the lane pulls heat shimmer out of everything: curtains of shimmer 14 tall are drawn
			-- off both edges into the band and the lane's colours go flat. Slow by two steps.
			footprint = { token = "L-L", sweep = { duration = 0.22 } },
			windup = 0.35,
			travel = 0.05,
			tail = 0.95,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { TRIPLE, still(2, nil, "Freeze", STOP_FREEZE) },
		},
		R = {
			id = "L03HoverHush",
			name = "Hover hush",
			archetype = "PILLAR",
			tier = "Heavy", -- Tier 4+: R gains an impact frame
			-- It hovers at 30 studs. A cylinder of perfect stillness comes down under it, edged by a ring of frost. Stun.
			footprint = { token = "D-M", anchor = "target" },
			reach = 30,
			windup = 0.55,
			travel = 0.14,
			tail = 1.3,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { TRIPLE, still(STAGE_NEED, nil, "Stun", 2) },
		},
		Q = {
			id = "L03DeadCalm",
			name = "Dead calm",
			archetype = "TIME",
			-- Phase 1 (wind-up and part 1): the wind stops, the field fades to grey-blue and every enemy stops (part 1,
			-- Freeze); debris and frost hang in the air. Phase 2: the harrier crosses the field three times in slow passes
			-- (left line, back line, right line), each drawing a thin cyan line; part 2 re-stops the field. Phase 3: it
			-- lands and folds its wings, motion returns and the three lines burst into walls of ice 50 tall (parts 3-5,
			-- at 3x on every stopped enemy).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.21, sweep = { duration = 0.5 }, verbs = { { verb = "Freeze", duration = 2 } } },
					{ token = "D-XL", anchor = "target", at = 1.0, damage = 0.04, verbs = { { verb = "Freeze", duration = 2 } } },
					-- the back line, across the view behind the target
					{ token = "L-S", scale = 0.88, anchor = "target", turn = 90, forward = -22, side = -16, at = 3.0, damage = 0.25, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					-- the left and right lines, from the back corners out toward the follow camera
					{ token = "L-S", scale = 0.85, anchor = "target", turn = -125, forward = 8.84, side = 25.73, at = 3.0, damage = 0.25, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "L-S", scale = 0.85, anchor = "target", turn = 125, forward = 8.84, side = -25.73, at = 3.0, damage = 0.25, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 56, -- the field stands ahead of the caster, the U opening toward the follow camera
			windup = 1.4, -- +0.15 Heavy: 1.55 s of phase 1 (anticipation 25% of the 6.15 s cast)
			travel = 0.1,
			tail = 1.5, -- after the last part (the walls): the server's tail runs from the last part
			damage = 4.65,
			cooldown = 30,
			hookOps = {
				TRIPLE,
				still(STAGE_NEED, 1, nil, nil, STOP_MARK),
				still(STAGE_NEED, 2, nil, nil, STOP_MARK),
				still(1, 3),
				still(1, 4),
				still(1, 5),
			},
		},
	},
	variants = {},
}

-- Client timing for the Q (seconds after the first damaging frame) and the U's geometry (target frame: f forward, r right).
kit.qPasses = { { 0.1, 0.9 }, { 0.9, 1.75 }, { 1.75, 2.55 } } -- left line, back line, right line
kit.qLand = 2.6 -- lands beside the right line's near end and folds its wings
kit.qBurst = 3.0 -- motion returns: the walls burst (parts 3-5)
kit.qLines = {
	{ from = { f = -8.4, r = -56.8 }, to = { f = 16, r = -22 } }, -- left line, drawn near -> back corner
	{ from = { f = 16, r = -22 }, to = { f = 16, r = 22 } }, -- back line
	{ from = { f = 16, r = 22 }, to = { f = -8.4, r = 56.8 } }, -- right line, back corner -> near
}
kit.qWall = { height = 50, lean = 10 } -- walls lean back from the follow camera by `lean` degrees

return kit
