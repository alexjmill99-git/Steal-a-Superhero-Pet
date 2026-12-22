-- S46 Mendgill (was Prismotl): axolotl, Tier 3, Standard tempo, healing pink and adaptive green.
-- Power: regeneration and adaptation.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S46 Mendgill").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/S46.patch renames them).
-- Times are seconds; Standard tempo keeps today's cooldowns and damage. Numbers are "proposal: S46 batch 6" unless
-- tagged; damage sums follow the legacy S46 rows (ExtendedRosterCombatMoves S46: 1.02 / 1.825 x 2 / 1.9 / 0.7667 x 3 /
-- 4.65) so damage per minute holds.
--
-- Hook, Regrowth (server op "regrow", AbilityMechanics/Ops/regrow.luau, batch 6, lead-approved 3 Dec): every move heals
-- the caster, the team pets within `radius` and the owner a little (`heal` x max health, PetRoleManager.HealPet and the
-- owner's Humanoid, zone-scoped); E heals the team inside the disc and Q's petals heal the team inside the field
-- (`partHeal` on the named part). "Anything it loses grows back bigger": the Growth counter (baseline `gain`) rises by
-- one per 10% of max health the caster loses (hook.taken) and by one when M1's third whip sheds the tail; clients draw
-- the limbs 7% larger per Growth (client-side only, restored at End). Studio fixture: RegrowFixture (number = Growth).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local REGROW_M1 = { op = "regrow", heal = 0.01, radius = 24 } -- proposal: a little per whip
local REGROW = { op = "regrow", heal = 0.03, radius = 24 } -- proposal: F and R
local SHED_TAIL = { op = "gain", counter = "Growth", amount = 1 } -- the tail it loses on the third whip grows back bigger

return {
	id = "S46",
	name = "Mendgill",
	tempo = "Standard", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue, world dim on E, Q second phase)
	residue = "energy", -- Studio: "organic" is not in Kits.RESIDUES; energy (palette-tinted motes) is the nearest for petals and moss
	palette = {
		core = c(255, 238, 230), -- warm white (white-hot cores of tips, blades and strikes)
		saturated = c(26, 78, 54), -- dark moss green (rework r1, lead 3 Dec: 118,36,56 still lit the Director ring/mark as a bright red floor disc; J8: reads dark on the floor)
		dark = c(16, 66, 44), -- bottle green: alpha-blended haze, floor tint and shells; not near-black
		complement = c(38, 196, 112), -- adaptive emerald: frills, gills, shell plates, coral tips
	},
	hook = {
		name = "Regrowth",
		description = "It heals itself and nearby pets a little with every move. Anything it loses grows back bigger, so its limbs get larger as the fight goes on.",
		counters = { Growth = { max = 6, lifetime = 20 } }, -- proposal: six regrowths at most; the fight's growth fades 20 s after the last
		taken = { counter = "Growth", perHealth = 10 }, -- proposal: +1 Growth per 10% of max health lost
	},
	rows = {
		M1 = {
			id = "S46GillDew",
			name = "Tail lash",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three tail whips (roster). Beat 1: the tail whips right to left, a salmon crescent 10 tall across the fan.
			-- Beat 2: back left to right, low and wide, 10 tall across the wider fan. Beat 3 (finisher): the tail detaches,
			-- flies down the short lane as a spinning pink blade 12 long, and a new tail grows in before it lands.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.14, travel = 0.03, tail = 0.3, damage = 0.9, cooldown = 0.45, hookOps = { REGROW_M1 } },
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.8 }, windup = 0.14, travel = 0.03, tail = 0.3, damage = 0.95, cooldown = 0.45, hookOps = { REGROW_M1 } },
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.3 } },
					windup = 0.3, -- Studio r02: anticipation >= 25% of the cast (was 0.22)
					travel = 0.04,
					tail = 0.5,
					damage = 1.25,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { REGROW_M1, SHED_TAIL },
				},
			},
		},
		E = {
			id = "S46AuroraWash",
			name = "Overgrowth",
			archetype = "ERUPT",
			-- Its gills branch and keep branching into a coral tree 28 tall that spears up through the disc and crumbles to
			-- petals (roster). The ERUPT: coral spears pop in three rings, centre outward, as the tree branches; the disc
			-- sits ahead of the caster so the tree stands clear of the camera line. Heals the team inside (part 3).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", scale = 0.45, forward = 14, at = 0, damage = 0.3 },
					{ token = "D-M", scale = 0.75, forward = 14, at = 0.18, damage = 0.3 },
					{ token = "D-M", forward = 14, at = 0.36, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			tier = "Heavy",
			reach = 36,
			windup = 0.7,
			travel = 0.05,
			tail = 1.4,
			damage = 3.65,
			cooldown = 18,
			hookOps = { { op = "regrow", heal = 0.03, radius = 24, partHeal = 0.08, part = 3 } },
		},
		F = {
			id = "S46BleachedBand",
			name = "Shed skin",
			archetype = "CLONES",
			-- It sheds a full copy of itself that runs the lane (part 1, the sweep) and bursts in a healing pink cloud 14
			-- tall at the lane's end (part 2, a disc that also heals the team inside it).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.45, sweep = { duration = 0.5 } },
					{ token = "D-S", scale = 0.6, forward = 60, at = 0.55, damage = 0.55 },
				},
			},
			reach = 70,
			windup = 0.5, -- Studio r02: anticipation >= 25% of the cast (was 0.35)
			travel = 0.05,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { { op = "regrow", heal = 0.03, radius = 24, partHeal = 0.05, part = 2 } },
		},
		R = {
			id = "S46SpectralMolt",
			name = "Adapt",
			archetype = "NOVA",
			-- A ripple of colour runs over its skin (the wind-up) and out as a ring; it takes on a hard green shell for
			-- 3 s. Guard (roster). The ring pushes; the shell is the Guard construct.
			footprint = { token = "D-S" },
			reach = 16,
			windup = 0.8, -- the colour ripple runs nose to tail (anticipation >= 25%)
			travel = 0.05,
			tail = 2.3, -- the shell plates hold on the body through the tail
			damage = 2.3,
			cooldown = 11.8,
			verbs = {
				{ verb = "Push", distance = 10 },
				{ verb = "Guard", duration = 3, radius = 16 }, -- roster: a hard green shell for 3 s
			},
			hookOps = { REGROW },
		},
		Q = {
			id = "S46PolarDaylight",
			name = "Hydra",
			archetype = "STAMP",
			-- It rears and a second head grows beside the first; then four, then eight hydra heads on necks 40 long rise
			-- behind the field (wind-up). The heads strike down one after another across the area (parts 1-8); each that
			-- hits splits into two; sixteen strike together (part 9, the whole field) and wither to petals that heal the
			-- team inside the field. Strike points are (forward, side) from the caster, all inside the D-XL disc.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", scale = 0.75, forward = 50, side = -14, at = 0, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 46, side = 18, at = 0.16, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 36, side = -26, at = 0.32, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 34, side = 4, at = 0.48, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 26, side = 26, at = 0.64, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 22, side = -12, at = 0.8, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 16, side = 16, at = 0.96, damage = 0.06 },
					{ token = "D-S", scale = 0.75, forward = 12, side = -22, at = 1.12, damage = 0.06 },
					{
						token = "D-XL",
						forward = 24,
						at = 1.6,
						damage = 0.52,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 64, -- forward 24 + the D-XL radius
			windup = 1.5,
			travel = 0.05,
			tail = 2.2,
			damage = 4.65,
			cooldown = 30,
			hookOps = { { op = "regrow", heal = 0.04, radius = 24, partHeal = 0.12, part = 9 } },
		},
	},
	variants = {},
}
