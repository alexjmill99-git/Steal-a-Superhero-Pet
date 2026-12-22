-- L12 Melonmind (was Berguga): beluga, Tier 3, Standard tempo, brain pink and psi cyan. Power: mega-mind psionics.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("L12 Melonmind").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (re-themed: the
-- B-moves patch renames them in the same change). Numbers are "proposal: L12 batch 3" unless the roster line states
-- them; damage sums follow the legacy L12 rows (ExtendedRosterCombatMoves L12) so damage per minute holds.
--
-- Hook, Mega-mind: its domed head glows as it thinks. On every E, F, R and Q it reads the next attack of the enemies
-- around it (server op `foresight`, AbilityMechanics): when it predicts one, the team takes the encounter's 30% Guard
-- until the predicted attacks have landed. Built differently (lead, 1 Dec): the cut also applies to any other enemy
-- hit inside that window, because no per-attack seam exists.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local FORESIGHT = { op = "foresight", radius = 40, ahead = 2.5, after = 1.5, pad = 0.25, maxWindow = 4 }

return {
	id = "L12",
	name = "Melonmind",
	tempo = "Standard", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 244, 232), -- cream-white thought core and drawing lines
		saturated = c(238, 92, 148), -- rose brain-pink
		dark = c(56, 18, 52), -- deep plum (alpha-blended haze, outline shells)
		complement = c(64, 226, 240), -- psi cyan (thin accent only)
	},
	hook = {
		name = "Mega-mind",
		description = "Its domed head glows as it thinks. Each E, F, R and Q reads the next attack of the enemies within 40 studs; when it predicts one, the team takes 30% less damage until the predicted attacks have landed (up to 4 s).",
	},
	rows = {
		M1 = {
			id = "L12MelonNote",
			name = "Psi bolt",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three bolts of cyan thought fired from its forehead, each a rippling ring-dart that bursts 10 tall.
			beats = {
				-- 1: a fan of three ring-darts, left, centre and right; each bursts in an upright ring 10 tall at the rim.
				{ archetype = "BARRAGE", footprint = { token = "F-S", scale = 0.85 }, windup = 0.13, travel = 0.08, tail = 0.30, damage = 1.0, cooldown = 0.45 },
				-- 2: one long ring-dart threaded with rings straight down a short lane; it bursts 10 tall at the far end.
				{ archetype = "BEAM", footprint = { token = "L-S", scale = 0.8 }, windup = 0.13, travel = 0.06, tail = 0.30, damage = 1.0, cooldown = 0.45 },
				-- 3 (finisher): the third dart lobs high and slams down on the target as a stacked ring column 14 tall.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", scale = 0.8, anchor = "target" },
					windup = 0.22, -- gate run 1: anticipation >= 25% and the burst within 0.1 s of release
					travel = 0.09,
					tail = 0.45,
					damage = 1.4,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "L12IcebergSounding",
			name = "Brain blast",
			archetype = "BEAM",
			-- Its head swells with light. A beam of concentric psi rings 22 wide fires the lane. Enemies stagger with
			-- spirals over their heads. Stun.
			footprint = { token = "L-L", scale = 0.85 }, -- 22 wide (roster), 81 long
			windup = 0.55,
			travel = 0.06,
			tail = 1.05,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.6 } },
			hookOps = { FORESIGHT },
		},
		F = {
			id = "L12SubsurfaceBounce",
			name = "Mind over matter",
			archetype = "STAMP",
			-- It lifts every loose brick nearby with a thought and drops them on the disc.
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.45,
			travel = 0.22,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 8, duration = 0.7 } },
			hookOps = { FORESIGHT },
		},
		R = {
			id = "L12FocalShift",
			name = "Psychic scream",
			archetype = "NOVA",
			-- A silent ring of warped air. Colours invert inside it for an instant.
			footprint = { token = "D-S", sweep = { duration = 0.45 } },
			windup = 0.5, -- gate run 1: 0.38 gave 21% anticipation
			travel = 0.04,
			tail = 0.95,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Slow", duration = 3 }, { verb = "Push", distance = 10 } },
			hookOps = { FORESIGHT },
		},
		Q = {
			id = "L12DeepReturn",
			name = "Big idea",
			archetype = "METEOR",
			-- Its head glows until it lights the field. A thought bubble 40 across forms overhead, and inside it a
			-- drawing takes shape. The bubble pops and the idea is real, a brick-built object 50 tall, different in each
			-- fight (a rocket, a giant hammer, a whale). It falls on the field; Tier 3's second phase: it shatters.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.7, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "D-L", anchor = "target", at = 0.55, damage = 0.3, verbs = { { verb = "Push", distance = 12 } } },
				},
			},
			reach = 70, -- the crash lands far enough ahead that the 50-tall idea reads in frame lying toward the camera
			windup = 1.6,
			travel = 0.35,
			tail = 1.8,
			damage = 4.65,
			cooldown = 30,
			hookOps = { FORESIGHT },
		},
	},
	variants = {},
}
