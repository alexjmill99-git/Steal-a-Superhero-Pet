-- Roster-5 paid and event pets (P01 P02 E01-E06): their companion rows (Claude, 12 Dec 2026).
-- Hand-kept, not generated: tools/build_extended_roster_combat.py reads the atlas, which has no roster-5 pets.
-- Each pet's real cast is its migrated ability kit (Shared.Pets.AbilityKits.<ID>); these rows give it the action ids,
-- names, unlock levels and legacy reach the roster needs (Starters.ByAction, maxReach, saved clocks, Equip Best).
-- Ruling: every row uses F01's legacy template (the other Exotic, also kit-driven): unlocks M1/E/F at Lv 1, R at Lv 3,
-- Q at Lv 5 (AbilityKits.LEVELS), the same clocks, damage and reach. Rarity, pen rate and coefficient live in
-- PackCatalog (owner release 11 Dec: Exotic, scaled from F01 by Robux price).
local function moves(ids, names)
	return {
		{
			id = ids[1], name = names[1],
			level = 1, rhythm = "jab",
			delay = 0.13, cooldown = 0.59, damage = 1.02,
			sector = 120, distance = 18,
			plantDelay = 0.17,
		},
		{
			id = ids[2], name = names[2],
			level = 1, rhythm = "pressRail",
			delay = 0.39, cooldown = 18, damage = 3.65,
			lane = 18, distance = 36,
			sweeps = {
				{ motion = "forward", duration = 0.57, after = 0.11 },
			},
		},
		{
			id = ids[3], name = names[3],
			level = 1, rhythm = "eye",
			delay = 0.26, cooldown = 7.8, damage = 1.9,
			disc = 15, distance = 25,
			plantDelay = 0.64,
		},
		{
			id = ids[4], name = names[4],
			level = 3, rhythm = "turnDouble",
			delay = 0.33, cooldown = 11.8, damage = 1.15,
			sector = 120, distance = 20,
			plantDelay = 0.31,
			beats = { 0, 0.31 },
		},
		{
			id = ids[5], name = names[5],
			level = 5, rhythm = "slowDouble",
			delay = 0.48, cooldown = 30, damage = 2.325,
			disc = 21, distance = 34,
			plantDelay = 0.46,
			beats = { 0, 0.55 },
		},
	}
end

-- Priority breaks a tied Equip Best score: lower prefers control (Pull, Slow, Stun and null zones first).
return {
	P01 = {
		Power = "Singularity",
		Priority = 3,
		Moves = moves(
			{ "P01PalmSpark", "P01QuasarCore", "P01TailOrbit", "P01BinaryCrossing", "P01EventHorizon" },
			{ "Palm spark", "Quasar Core", "Tail orbit", "Binary crossing", "Event horizon" }
		),
	},
	P02 = {
		Power = "Armoury of spears",
		Priority = 5,
		Moves = moves(
			{ "P02PrimaryCut", "P02GildedSpearfall", "P02WingguardFan", "P02TalonCross", "P02GoldenPhalanx" },
			{ "Primary cut", "Gilded Spearfall", "Wingguard fan", "Talon cross", "Golden Phalanx" }
		),
	},
	E01 = {
		Power = "Headless rider",
		Priority = 4,
		Moves = moves(
			{ "E01EmberHoof", "E01LanternStampede", "E01HollowCollar", "E01LanternReins", "E01MidnightCavalcade" },
			{ "Ember hoof", "Lantern Stampede", "Hollow collar", "Lantern reins", "Midnight Cavalcade" }
		),
	},
	E02 = {
		Power = "Master builder",
		Priority = 5,
		Moves = moves(
			{ "E02StudTap", "E02Brickfall", "E02PaddleGrade", "E02CourseSetter", "E02KeystoneDrop" },
			{ "Stud tap", "Brickfall", "Paddle grade", "Course setter", "Keystone drop" }
		),
	},
	E03 = {
		Power = "Atomic energy",
		Priority = 6,
		Moves = moves(
			{ "E03SolarSpit", "E03TwinSuns", "E03ThermalTail", "E03Split", "E03FissionBloom" },
			{ "Solar spit", "Twin Suns", "Thermal tail", "Split", "Fission bloom" }
		),
	},
	E04 = {
		Power = "Cursed arm",
		Priority = 4,
		Moves = moves(
			{ "E04ShardJab", "E04FractureClaw", "E04SeamStamp", "E04FaultCross", "E04Riftbreaker" },
			{ "Shard jab", "Fracture Claw", "Seam stamp", "Fault cross", "Riftbreaker" }
		),
	},
	E05 = {
		Power = "Nullification",
		Priority = 2,
		Moves = moves(
			{ "E05RookScratch", "E05ShadowTalons", "E05BarbedGlide", "E05GloamPerch", "E05NightfallPinions" },
			{ "Rook scratch", "Shadow Talons", "Barbed glide", "Gloam perch", "Nightfall pinions" }
		),
	},
	E06 = {
		Power = "Mimic",
		Priority = 6,
		Moves = moves(
			{ "E06PalmTrace", "E06GlitchEcho", "E06TailOffset", "E06MirrorSwipe", "E06ScarletRecursion" },
			{ "Palm trace", "Glitch Echo", "Tail offset", "Mirror swipe", "Scarlet recursion" }
		),
	},
}
