-- S42 Meridart: barn swallow, Tier 3, Rapid tempo, chart blue and gold line. Power: folding space.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S42 Meridart").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S42), whose names already match the kit, so no B-moves patch.
-- Times and damage are before the Rapid class multiplies cooldown and damage by 0.7. Numbers are "proposal: S42"
-- unless tagged; damage sums follow the legacy S42 rows so damage per minute holds at today's values.
--
-- Hook, folded distance (server op `fold`, AbilityMechanics): E, R and Q each draw a gold meridian line along their
-- spine (E's lane, R's two crossing lanes, Q's crease), live 8 s from its first damaging frame, at most three per caster.
-- Short latitude cast from on a live line crosses along it at once (a Blink through Movement.Plan) to the line point
-- nearest its target, however far along the line that is, and folds the disc's edges in there.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local Q_FORWARD = 40 -- the field's centre: its near edge sits at the caster, so the covers never rise over the camera

return {
	id = "S42",
	name = "Meridart",
	tempo = "Rapid", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue, world dim on E, Q second phase)
	residue = "energy",
	palette = {
		core = c(255, 244, 206), -- white-hot gold
		saturated = c(34, 78, 206), -- chart ultramarine (paper-map blue)
		dark = c(14, 20, 52), -- navy ink (alpha-blended haze, cover undersides)
		complement = c(240, 190, 70), -- meridian gold (gridlines, the line)
		accent = c(236, 226, 196), -- Tier 3 third accent: chart-paper cream (map margins)
	},
	hook = {
		name = "Folded distance",
		description = "Meridian gyre, Cross meridian and Pole shift each draw a gold meridian line through the field (8 s, three at most). Short latitude cast from on a line crosses along it at once to the point nearest its target, anywhere on the line.",
	},
	rows = {
		M1 = {
			id = "S42ForkSweep",
			name = "Fork sweep",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four passes; each is a forked-tail cut 10 tall that arrives before the bird does. Each beat a different
			-- token and archetype (batch 2 G6).
			beats = {
				-- 1: forehand fork, a V-shaped twin crescent fanned low across the front.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.05, tail = 0.30, damage = 1.0, cooldown = 0.45 },
				-- 2: slip cut, the swallow slips the lane low; the standing fork lands at the far end first.
				{ archetype = "RUSH", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.18 } }, windup = 0.12, travel = 0.03, tail = 0.30, damage = 1.0, cooldown = 0.45 },
				-- 3: wheel cut, a banked turn round the caster; the fork crescent sweeps the full circle.
				{ archetype = "SPIN", footprint = { token = "D-S", scale = 0.85 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 1.0, cooldown = 0.45 },
				-- 4 (finisher): two afterimage swallows cut from both flanks; their forks cross into a 14-tall gold X.
				{
					archetype = "CLONES",
					footprint = { token = "F-M" },
					windup = 0.18,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S42MeridianGyre",
			name = "Meridian gyre",
			archetype = "DIVE",
			-- It loops the lane in a corkscrew: the map strip inside the loop twists like rope, then snaps straight. Stun.
			footprint = { token = "L-L", sweep = { duration = 0.55 } },
			movement = { kind = "Dive", distance = 36, duration = 0.6, height = 10 },
			windup = 0.72, -- anticipation >= 25% of the cast (law 6): the map lays itself out along the lane
			travel = 0.05,
			tail = 0.9,
			damage = 3.6,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { { op = "fold", plant = true, lifetime = 8, max = 3 } },
		},
		F = {
			id = "S42ShortLatitude",
			name = "Short latitude",
			archetype = "VORTEX",
			-- The disc's edges fold in to its centre for a moment. Pull. Cast from on a meridian, it crosses the line first.
			footprint = { token = "D-S", anchor = "target" },
			reach = 30,
			windup = 0.30,
			travel = 0.10,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Pull", distance = 12, duration = 0.4 } },
			hookOps = { { op = "fold", cross = true, snap = 8 } },
		},
		R = {
			id = "S42CrossMeridian",
			name = "Cross meridian",
			archetype = "RUSH",
			-- Two lines cross the field; it flies both at once as two birds, and they pass through each other. Built as
			-- two L-M lanes from either flank, turned 18 degrees inward so they cross about 31 studs ahead, where the dash
			-- ends (lead ruling 1 Dec: MULTI of two crossing L-M lanes). Each lane is half the row; an enemy at the crossing
			-- takes both (no cap).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", side = -10, turn = 18, damage = 0.5, sweep = { duration = 0.45 } },
					{ token = "L-M", side = 10, turn = -18, damage = 0.5, sweep = { duration = 0.45 } },
				},
			},
			movement = { kind = "Dash", distance = 30, duration = 0.3 },
			reach = 66,
			windup = 0.55, -- law 6 anticipation share
			travel = 0.03,
			tail = 0.75,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = { { op = "fold", plant = true, lifetime = 8, max = 3 } },
		},
		Q = {
			id = "S42PoleShift",
			name = "Pole shift",
			archetype = "WALL",
			-- Gridlines light the field like a map; the swallow flies the centre line and the map creases along it. Both
			-- halves lift like book covers, floor, enemies and all, to stand upright 60 tall facing each other, close, and
			-- fall open flat with a crease of light down the middle. Phase 1 the lift (Launch), phase 2 the close (Stun),
			-- then the crease. The crease is the meridian this move draws. Part damage is a share of the row (sums to 1).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", forward = Q_FORWARD, at = 0, damage = 0.13, verbs = { { verb = "Launch", height = 20, duration = 1.0 } } },
					{ token = "D-XL", forward = Q_FORWARD, at = 1.25, damage = 0.77, verbs = { { verb = "Stun", duration = 1.6 } } },
					{ token = "L-L", scale = 0.85, at = 1.9, damage = 0.1 }, -- the crease: 22 wide, 80.75 long from the caster
				},
			},
			reach = 84,
			windup = 1.35,
			travel = 0.1,
			tail = 1.8,
			damage = 4.65,
			cooldown = 30,
			hookOps = { { op = "fold", plant = true, lifetime = 8, max = 3, part = 3 } },
		},
	},
	variants = {},
}
