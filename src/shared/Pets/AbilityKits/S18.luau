-- S18 Glassbolt (mantis), pet ability overhaul Phase 4 batch 2. Its presence migrates S18.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S18 Glassbolt"):
--   Tier 2 · Rapid · emerald and white · Power: Energy-blade assassin · Hook: Cut lines.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo. Cooldowns not written here use Tempo.Today.
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs are the roster line (owner-approved design);
-- every other number is "proposal: S18 batch 2" for the owner's batch review.
--
-- Hook "Cut lines", built with the existing ops (no new server op): every slash is drawn as a thin bright line and
-- detonates 0.5 s later. Each line is its own footprint part whose damaging frame lands 0.5 s after the client draws
-- it, so lines that cross one enemy are separate overlapping parts and each one hits (no cap, the caster's current
-- zone only). The drawn line is the move's anticipation; the release is the first detonation (law 6).
-- Built differently from the kit line (lead rulings 30 Nov; E revised at the first gate run, see method-gaps M4):
-- (1) E has no server move. The pet's runner draws the vanish, the six-segment path and the reappearance at the far
-- end on the cast clock; the circuit node at the far end bursts last. Any avatar move during the cast relocates the
-- follow camera past the walls (a dash after the burst put the camera inside the circuit at every held frame). (2) Q has no server move (S07 precedent): the pet's runner is the bouncing streak and lands at the far end;
-- the avatar stays outside the lane. Q's sixteen lines detonate in four waves of four (near to far), each wave at
-- least 0.5 s after its lines were drawn, so the Ultimate's per-phase impact frames stay four, not sixteen.
--
-- Rig (cloud): GlassboltRig, skinned body-plan (BodyPlanPose profile S18, hexapod kind), 24 bones incl. CastOrigin,
-- BladeTipL/BladeTipR (release sockets), GroundFX, Label. Performances: AbilitySpecies/S18.luau (channel map,
-- multiplied onto profile.drives).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local HANG = 0.5 -- roster: a cut line hangs 0.5 s before it detonates

-- A lane part drawn as one straight cut from point a to point b, given in the caster frame as { forward, side }
-- (side toward the caster's right). The lane's near end sits at a, it is turned onto a->b and clipped to |ab|
-- (L-S at 0.85 is 13.6 wide, the narrowest token: the S35 G14 ruling, nearest token clipped in the hit test).
local function cut(a, b, at, damage, extra)
	local df, ds = b[1] - a[1], b[2] - a[2]
	local length = math.sqrt(df * df + ds * ds)
	local uf, us = df / length, ds / length
	-- FootprintTokens placeOne: offsets apply in the turned frame (aim u, right(u) = -us*f + uf*s).
	local part = {
		token = "L-S",
		scale = 0.85,
		anchor = "caster",
		turn = math.deg(math.atan2(us, uf)),
		forward = a[1] * uf + a[2] * us,
		side = -a[1] * us + a[2] * uf,
		clip = math.max(8, length),
		at = at,
		damage = damage,
	}
	for key, value in extra or {} do
		part[key] = value
	end
	return part
end

-- ── M1 finisher: the X, two lanes crossing 15 studs ahead ──
local finisherParts
do
	local X = 15 -- the crossing, studs ahead
	local half = 15 -- each stroke is 30 long, centred on the crossing
	local a1, b1 = { X - half * math.cos(math.rad(25)), -half * math.sin(math.rad(25)) }, { X + half * math.cos(math.rad(25)), half * math.sin(math.rad(25)) }
	local a2, b2 = { X - half * math.cos(math.rad(25)), half * math.sin(math.rad(25)) }, { X + half * math.cos(math.rad(25)), -half * math.sin(math.rad(25)) }
	finisherParts = {
		cut(a1, b1, 0, 0.5),
		cut(a2, b2, 0.05, 0.5, { verbs = { { verb = "Push", distance = 8 } } }),
	}
end

-- ── E: six straight segments zigzagging down the L-L lane (26 x 95) ──
-- Bounce points (forward, side). Segment i is drawn 0.06 s after segment i-1 and detonates HANG later.
-- Steep zigzag (about 53 degrees off the lane) so each wall shows its face to the follow camera in perspective.
local CIRCUIT = { { 3, 0 }, { 17, -10 }, { 31, 10 }, { 45, -10 }, { 59, 10 }, { 73, -10 }, { 89, 0 } }
local SEGMENT_TIME = 0.06
local ePartsList = {}
for i = 1, #CIRCUIT - 1 do
	local at = (i - 1) * SEGMENT_TIME
	table.insert(ePartsList, cut(CIRCUIT[i], CIRCUIT[i + 1], at, 0.13, { verbs = { { verb = "Stun", duration = 1.2 } }, segment = i }))
end
-- Tier 2 second set piece: the circuit node where the mantis reappears bursts (the caster arrives on it).
table.insert(ePartsList, { token = "D-S", scale = 0.7, anchor = "caster", forward = 88, at = 6 * SEGMENT_TIME, damage = 0.22, verbs = { { verb = "Push", distance = 10 } }, node = true })

-- ── F: the landing strike and a star of twelve cut lines radiating 16 studs from the landing point ──
local fPartsList = { { token = "D-S", anchor = "moveEnd", at = 0, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.7 } } } }
for j = 0, 11 do
	table.insert(fPartsList, { token = "L-S", scale = 0.85, anchor = "moveEnd", turn = j * 30, forward = 0, side = 0, clip = 16, at = HANG, damage = 0.05, ray = j + 1 })
end

-- ── Q: twelve mirrors along both sides of the lane; sixteen zigzag lines bounce between them ──
local Q_LINES = 16
local Q_STEP = 6.8 -- studs along the lane between bounces
local Q_SIDE = 13 -- bounce points sit 13 studs off the centreline, at the mirror faces (mirrors at 15)
local Q_DRAW = 1.2 / Q_LINES -- roster: the zigzag is drawn in 1.2 s
local Q_WAVE = 4 -- lines per detonation wave
local qPartsList = {}
for j = 1, Q_LINES do
	local a = { 6 + Q_STEP * (j - 1), if j % 2 == 1 then -Q_SIDE else Q_SIDE }
	local b = { 6 + Q_STEP * j, if j % 2 == 1 then Q_SIDE else -Q_SIDE }
	local wave = math.ceil(j / Q_WAVE)
	-- wave w detonates HANG after its last line is drawn: contact (wave 1) is HANG after line 4
	local at = (wave - 1) * Q_WAVE * Q_DRAW
	table.insert(qPartsList, cut(a, b, at, 0.04, { line = j, wave = wave }))
end
-- The mirrors shatter last: the whole L-XL lane (scale 0.9: 30.6 x 117), Stun.
table.insert(qPartsList, { token = "L-XL", scale = 0.9, anchor = "caster", forward = 2, at = 3 * Q_WAVE * Q_DRAW + 0.35, damage = 0.36, verbs = { { verb = "Stun", duration = 1.6 } }, shatter = true })

local kit = {
	id = "S18",
	name = "Glassbolt",
	power = "Energy-blade assassin",
	tempo = "Rapid",
	residue = "energy", -- emerald cut scars on the floor (package 5 residue style)
	rarityTier = 2,
	-- core: glass white; saturated: emerald (the cut lines); dark: deep bottle green (pane backs, alpha haze and smoke,
	-- never near-black); complement: a deep green, the Director's dim tint so the Ultimate's world reads bottle green.
	-- accent: pale glass sheen for facet highlights (Tier 2: two hues plus the dark).
	palette = { core = c(248, 255, 250), saturated = c(22, 214, 96), dark = c(10, 50, 30), complement = c(30, 74, 52), accent = c(214, 255, 226) },
	hook = {
		name = "Cut lines",
		description = "Its slashes hang as thin bright lines for 0.5 s before they detonate. More lines crossing one enemy means more hits.",
		counters = {},
		hang = HANG,
		circuit = CIRCUIT,
		segmentTime = SEGMENT_TIME,
		qLines = Q_LINES,
		qStep = Q_STEP,
		qSide = Q_SIDE,
		qDraw = Q_DRAW,
		qWave = Q_WAVE,
	},
	rows = {
		M1 = {
			id = "S18.SickleSnap",
			name = "Sickle snap",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22–30
			-- Four beats, two arms (beat cooldowns 0.33 x Rapid 0.7 = 0.23 s, so lines from several beats hang at once).
			-- Each cut is drawn as a thin emerald line at the start of the wind-up, hangs 0.5 s, then detonates as a glass
			-- crescent 12 tall. Every beat has its own token (Combos rule): left sickle (left-turned fan), right sickle (wider
			-- fan), double thrust (short lane), and the finisher X (two crossing lanes, so the crossing takes both hits).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9, turn = -12 }, windup = 0.56, travel = 0.03, tail = 0.62, damage = 1.0, cooldown = 0.33 },
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, turn = 12 }, windup = 0.56, travel = 0.03, tail = 0.62, damage = 1.0, cooldown = 0.33 },
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, clip = 28 }, windup = 0.56, travel = 0.03, tail = 0.62, damage = 1.05, cooldown = 0.33 },
				{
					archetype = "WAVE",
					footprint = { token = "MULTI", parts = finisherParts },
					windup = 0.62,
					travel = 0.03,
					tail = 0.72,
					damage = 1.5,
					cooldown = 0.5,
				},
			},
		},
		E = {
			id = "S18.GlassCircuit",
			name = "Glass circuit",
			archetype = "BLINK",
			-- The mantis coils and vanishes (0.30 s). An angular path of light draws itself down the lane in six straight
			-- segments, 0.06 s each, and the mantis reappears at the far end (the runner, on the clock). A glass wall stands
			-- on each segment as it is drawn, across the view, climbing near to far 8, 11, 14, 18, 22, 26 (lead ruling 1 Dec,
			-- rising staircase: a row of 20-tall walls hid itself behind the nearest from the follow camera; the far wall's
			-- crest to 32 is the hero, slot minimum 24). Each bursts 0.5 s after it was drawn, near to far, and the circuit
			-- node where the mantis stands bursts last (Tier 2 second set piece).
			footprint = { token = "MULTI", parts = ePartsList },
			reach = 95,
			windup = 0.3 + SEGMENT_TIME + HANG, -- 0.86: the first wall bursts HANG after segment 1 is drawn
			travel = 0,
			tail = 0.9,
			damage = 4.0,
		},
		F = {
			id = "S18.CriticalAngle",
			name = "Critical angle",
			archetype = "LEAP",
			-- A deep crouch, then it springs 25 studs up and comes down blade first onto the target (Leap, lands on it).
			-- The landing strikes (D-S, Launch) and draws a star of twelve cut lines along the floor; 0.5 s later all twelve
			-- detonate into glass blades jutting 13 tall (hero element, slot minimum 12).
			movement = { kind = "Leap", distance = 22, height = 25, duration = 0.45, start = -0.45, immune = true },
			footprint = { token = "MULTI", parts = fPartsList },
			reach = 22,
			windup = 0.7,
			travel = 0,
			tail = 0.5,
			damage = 1.6,
		},
		R = {
			id = "S18.DoubleBevel",
			name = "Double bevel",
			archetype = "SPIN",
			-- Both arms sweep in opposite directions through the fan (0.25-0.45 s), drawing two arcs of light at knee and
			-- head height. 0.5 s later each detonates into a flat plane of glass 30 wide that scissors across the fan, and
			-- the seam where the two planes cross bursts into a row of glass fins 18 tall (hero element, slot minimum 16).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.36, verbs = { { verb = "Slow", duration = 3 } }, plane = "knee" },
					{ token = "F-M", at = 0.05, damage = 0.36, plane = "head" },
					{ token = "L-S", scale = 0.85, clip = 30, at = 0.1, damage = 0.28, seam = true },
				},
			},
			reach = 32,
			windup = 0.75,
			travel = 0.03,
			tail = 0.75,
			damage = 1.8,
		},
		Q = {
			id = "S18.TotalReflection",
			name = "Total reflection",
			archetype = "BLINK",
			-- Twelve mirror panes 18 tall rise along both sides of the long lane (0-0.6 s). The mantis becomes a streak of
			-- light that bounces between them, drawing a dense zigzag of sixteen cut lines in 1.2 s, lands at the far end
			-- and sheathes its arms. Every line detonates in order from near to far (four waves) into a glass fin that rises
			-- higher with distance, 20 to 50 (hero element, slot minimum 45); the last fins crash toward the camera. The
			-- mirrors shatter last across the whole lane (L-XL, Stun).
			footprint = { token = "MULTI", parts = qPartsList },
			reach = 120,
			windup = 0.6 + Q_WAVE * Q_DRAW + HANG, -- 1.4: wave 1 detonates HANG after its last line is drawn
			travel = 0,
			tail = 1.3,
			damage = 4.4,
		},
	},
	variants = {},
}

return kit
