-- S57 Sunwheel (cheetah), pet ability overhaul Phase 4 batch 2. Its presence migrates S57.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S57 Sunwheel"):
--   Tier 4 · Rapid · gold and white · Power: Super speed, lightning runner · Hook: Footfalls.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens, sizes (12, 35, 45) and the 3 s disc life are the roster line
-- (owner-approved design); every other number is "proposal: S57 batch 2" for the owner's batch review. Row ids keep
-- the legacy move ids (ExtendedRosterCombatMoves S57) so the hotbar, cooldowns and PetMoveNames still match; damage
-- sums follow the shape of S50's Tier 4 kit.
--
-- Hook "Footfalls" (batch 2 registry op `plant at="path"`, owner S57, lead-approved 30 Nov): every step at speed leaves a
-- disc of daylight for 3 s. M1's paw strikes (one per dash end, two on the finisher), F's sprint (six strides along the
-- validated dash route) and R's kicked discs (twelve, zigzag along the fan spine) plant "Footfall" objects; Q's rim run
-- plants twelve on its ring (the existing plant at="ring"). E plants its own inward spiral of nine and then ignites
-- EVERY standing Footfall of this caster in its zone (detonate planted, a D-S disc of radius 7 at each, no cap); Q
-- ignites them all when its wheel bursts. Each planting and ignition goes out as a ground Mark CastVerb (echo id),
-- which the client draws as a disc of daylight and, on ignition, a pillar of light.
--
-- Body (cloud, 30 Nov): atlas `AtlasPetRig.Build("S57")`, recipe gazelleCat, groups Body, Head, FaceJaw, EarL, EarR,
-- ForeL, ForeR, HindL, HindR, Tail, Emitter(L/R); sockets CastOrigin(L/R), GroundFX, Label, PortraitAim.
-- Performances: AbilitySpecies/S57.luau (channel map -> atlas groups, re-posed at Character + 2).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local DISC_LIFE = 3 -- roster: "leaves a disc of daylight for 3 s"
local DISC_RADIUS = 7 -- proposal: each disc's ignition strike (a D-S disc of this radius at the disc)
-- Q's geometry (proposal; lead review 30 Nov: the crossing must fill the frame and the payoff must read whole). The rim
-- lap runs round a field centred FIELD ahead of the caster (near side 17 ahead, passed early while the wheel is still
-- small); the crossing lane runs left to right CROSS_AT ahead, turned 90 deg (aim = the caster's right), forward -40
-- along it, side -CROSS_AT; it leans back 20 deg with its hub about 18 up (square to the follow camera), coasts to the
-- middle and falls back flat, so the disc of daylight lands BURST_AT ahead, where the D-XL burst is placed (lead, 1 Dec).
-- The rim discs sit mid-annulus (ring radius 35) so they stay inside the RING part (law 10).
local FIELD = 55
local CROSS_AT = 28
local BURST_AT = 52

local function footfalls(count, extra)
	local op = { op = "plant", kind = "Footfall", at = "path", count = count, lifetime = DISC_LIFE, radius = DISC_RADIUS }
	for key, value in extra or {} do
		op[key] = value
	end
	return op
end

local function stride(dash, footprint, values)
	-- One M1 beat: a short real dash, the paw strike's footprint at the dash end, one Footfall disc there.
	local beat = {
		archetype = "RUSH",
		movement = { kind = "Dash", distance = dash, duration = 0.1, start = -0.1 }, -- the dash fills the end of the wind-up, so the strike lands on release
		footprint = footprint,
		hookOps = { footfalls(values.discs or 1) },
	}
	values.discs = nil
	for key, value in values do
		beat[key] = value
	end
	return beat
end

return {
	id = "S57",
	name = "Sunwheel",
	power = "Super speed, lightning runner",
	tempo = "Rapid", -- roster-1
	rarityTier = 4, -- roster-1: Tier 4 (Q changes the sky, R gains an impact frame, residue feeds the next move)
	residue = "energy",
	-- core: white-hot daylight; saturated: sun gold; dark: umber (alpha-blended haze, scorch, outline shells, never
	-- near-black); complement: burnt amber, the Director's dim tint (so the dim deepens the gold instead of greying it);
	-- accent: pale white-gold, the second light value on rims and disc faces.
	palette = { core = c(255, 251, 234), saturated = c(255, 190, 40), dark = c(74, 40, 14), complement = c(128, 60, 18), accent = c(255, 232, 160) },
	hook = {
		name = "Footfalls",
		description = "Every step at speed leaves a disc of daylight for 3 s. E and Q ignite all standing discs.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S57Sunstep",
			name = "Sunstep",
			archetype = "RUSH",
			reach = 26, -- design: M1 reach 22-30
			-- Four short dashes in a zigzag (9 studs each). Each paw strike leaves a glowing disc at the dash end and throws a
			-- shaft of light 12 tall (finisher: twin shafts 16 tall and a sunburst). The strike's shape opens from where the
			-- dash began, so the disc lies inside it (law 10 drawn edge, gate run 2). Every beat has its own shape (Combos rule): left-turned fan,
			-- right-turned wider fan, a stamp disc at the dash end, then a short sprint lane.
			beats = {
				stride(9, { token = "F-S", scale = 0.9, turn = -22 }, { windup = 0.15, travel = 0.02, tail = 0.3, damage = 1.0, cooldown = 0.42 }),
				stride(9, { token = "F-M", scale = 0.85, turn = 22 }, { windup = 0.15, travel = 0.02, tail = 0.3, damage = 1.0, cooldown = 0.42 }),
				stride(6, { token = "D-S", scale = 0.85, anchor = "moveEnd" }, { windup = 0.16, travel = 0.02, tail = 0.3, damage = 1.05, cooldown = 0.42 }),
				-- Finisher: the light runs back down the whole string; the lane starts 31 studs behind the caster, so the three
				-- earlier discs of the string (hook residue, 3 s) lie inside the finisher's own shape (law 10, gate run 3).
				stride(9, { token = "L-S", forward = -31 }, {
					windup = 0.24,
					travel = 0.03,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				}),
			},
		},
		E = {
			id = "S57SunwheelPeal",
			name = "Sunwheel peal",
			archetype = "PILLAR",
			-- It sprints a spiral inward (the light runner traces it over the wind-up, laying nine discs). Each footfall
			-- disc erupts as a pillar of light 35 tall in the order it was laid, and every older standing disc ignites with
			-- them. Launch.
			-- Placed 40 ahead of the caster (proposal, gate run 1): on the nearest enemy the spiral's near rim passed the
			-- caster and its 35-stud pillars stood between the follow camera and the caster.
			footprint = { token = "D-M", scale = 1.15, forward = 30 },
			reach = 56,
			windup = 0.85,
			travel = 0.05,
			tail = 1.5,
			damage = 3.6,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = {
				footfalls(9, { spiral = 1.25 }),
				{ op = "detonate", planted = "Footfall", radius = DISC_RADIUS, damage = 0.5 },
			},
		},
		F = {
			id = "S57StrideExposure",
			name = "Stride exposure",
			archetype = "RUSH",
			-- One straight sprint (Dash 60 in 0.14 s, immune). The cheetah becomes a line of light. The lane behind it is
			-- bleached white for a frame and bursts (a light wall 14 tall along the lane, hero element, slot minimum 12).
			-- Dash 60 (proposal, gate run 1): at 80 most of the bleached lane lay behind the follow camera.
			movement = { kind = "Dash", distance = 60, duration = 0.14, start = -0.14, immune = true }, -- the sprint ends on release
			footprint = { token = "L-L" },
			reach = 60,
			windup = 0.42,
			travel = 0.08,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = { footfalls(6) },
		},
		R = {
			id = "S57GoldenCadence",
			name = "Golden cadence",
			archetype = "BARRAGE",
			-- It runs on the spot, legs a blur. Each stride kicks a disc of light forward like a skipping stone, twelve in a
			-- second: the discs skip out across the fan in arcs that peak 18 tall (hero, slot minimum 16) and settle as
			-- footfall discs along the fan spine. The front reaches each enemy as the discs do (sweep 0.9 s). Slow.
			footprint = { token = "F-M", sweep = { duration = 0.9 } },
			-- Tier 4 "R gains an impact frame": the per-slot juice override is the row tier (S50's convention).
			tier = "Heavy",
			windup = 0.62, -- it winds up running on the spot (anticipation >= 25% of the cast)
			travel = 0.05,
			tail = 0.9,
			damage = 2.0,
			cooldown = 11.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { footfalls(12, { zigzag = 9 }) },
		},
		Q = {
			id = "S57NoonSprint",
			name = "Noon sprint",
			archetype = "ROAMER",
			-- The sky snaps to hard noon white. The cheetah runs the rim (twelve discs on the ring); its trail curls up into
			-- a wheel of solid light 45 tall that rolls beside it, spokes turning. It turns the wheel into the field and
			-- rides inside it across the field and back (a lane 40 ahead, turned to cross the camera left to right so the
			-- wheel shows its face and fills the frame, leaning back square to the camera). It coasts to the middle, falls
			-- back flat and bursts as a 46-wide disc of daylight (D-XL around it, Launch) and every standing disc ignites.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "RING", inner = 30, outer = 40, forward = FIELD, at = 0, damage = 0.25 },
					{ token = "L-L", scale = 0.85, turn = 90, forward = -40, side = -CROSS_AT, at = 0.35, damage = 0.35, sweep = { duration = 0.65, passes = 2 } },
					{ token = "D-XL", forward = BURST_AT, at = 2.15, damage = 0.4, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } },
				},
			},
			reach = FIELD + 40,
			windup = 1.6,
			travel = 0.1,
			tail = 1.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = {
				{ op = "plant", kind = "Footfall", at = "ring", count = 12, ringRadius = 35, lifetime = DISC_LIFE, radius = DISC_RADIUS, part = 1 },
				{ op = "detonate", planted = "Footfall", radius = 5, damage = 0.6, part = 3 }, -- 35 +- 5 stays inside RING 30-40 (edge trial, gate 6)
			},
		},
	},
	variants = {},
}
