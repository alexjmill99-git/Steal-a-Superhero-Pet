-- S37 Atlasback: Hercules beetle, Tier 4, Heavy tempo, gunmetal and molten gold. Power: super strength, the lifter.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S37 Atlasback").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S37) so the hotbar, cooldown display and PetMoveNames still
-- match; the move names are unchanged (S37 is not re-themed). Times are seconds before the Heavy class adds 0.15 s of
-- wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S37 batch 2" unless tagged. Damage sums follow the legacy S37 rows times a hold factor for the
-- hook (owner: hold damage): about one hit in eight lands on a lifted enemy and doubles, so E, F, R and the M1 take
-- x0.9; Q's slam always lands on what its own tear lifted, so Q is legacy 4.65 / (0.25 + 2 x 0.75) = 2.66.
--
-- Hook, Lift (server op "markBonus" with `verb`, batch 2 registry, owner S37): it picks things up. Every lifting part
-- (E's strip, F's plate, Q's tearing disc) Marks what it lifts for 4 s. The next S37 hit on a lifted enemy (manual or
-- autonomous, `shared`) deals double and is also a Launch, and spends the Mark.
--
-- Rig (cloud, read 30 Nov 06:45): no native body and no rig model; the AtlasPetRig beetle (AtlasBodyRecipes `beetle`,
-- horns with the spade trim). Groups Body, Head, FaceJaw, HornL, HornR, ForeL, MidL, HindL, ForeR, MidR, HindR, Tail;
-- sockets CastOrigin (head), CastOriginL/R (horn tips), GroundFX. The species module poses it at Character + 2.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- roster: "Lifted enemies take the next hit as a Launch for double."
local LIFT = { op = "markBonus", factor = 2, consume = true, shared = true, verb = { verb = "Launch", height = 14, duration = 0.9 } }
local LIFTED = { verb = "Mark", lifetime = 4 } -- what a lifting part leaves on every enemy it lifts

return {
	id = "S37",
	name = "Atlasback",
	power = "Super strength",
	tempo = "Heavy", -- roster-1
	rarityTier = 4, -- roster-1: Tier 4 (Q changes the sky, R gains an impact frame, residue feeds the next move)
	residue = "sand", -- torn earth: dust and rubble
	palette = {
		core = c(255, 246, 222), -- white-hot, warm (rims, crack cores, the sky flare)
		saturated = c(255, 170, 30), -- molten gold (veins, hard light, rim plates)
		dark = c(44, 54, 64), -- gunmetal (armour undersides, haze, outline shells); the palette's dark, not near-black
		complement = c(104, 128, 158), -- steel (dim tint, secondary lines)
	},
	hook = {
		name = "Lift",
		description = "It picks things up: ground, enemies, its own constructs. Whatever its lifting moves raise is Lifted for 4 s, and the next hit on a Lifted enemy is a Launch for double.",
	},
	rows = {
		M1 = {
			id = "S37SpadeNudge",
			name = "Spade nudge",
			archetype = "FISSURE",
			reach = 28, -- design: M1 reach 22-30
			-- Three horn scoops. Each flips a slab of floor 12 wide up and over like a pancake. The finisher throws the slab.
			beats = {
				-- 1: a scoop to the left: the slab is levered up on its far edge and slapped down beyond it.
				{ archetype = "FISSURE", footprint = { token = "F-M", scale = 0.85, turn = -16 }, windup = 0.13, travel = 0.06, tail = 0.36, damage = 0.92, cooldown = 0.48, hookOps = { LIFT } },
				-- 2: a scoop to the right, a wider, shorter fan.
				{ archetype = "FISSURE", footprint = { token = "F-S", scale = 1.1, turn = 16 }, windup = 0.13, travel = 0.06, tail = 0.36, damage = 0.92, cooldown = 0.48, hookOps = { LIFT } },
				-- 3 (finisher): the third slab is thrown end over end and planted upright on the target.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", anchor = "target" },
					reach = 28,
					windup = 0.2,
					travel = 0.12,
					tail = 0.5, -- tail >= anticipation + release (gate stage rule)
					damage = 1.38,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { LIFT },
				},
			},
		},
		E = {
			id = "S37AtlasHeave",
			name = "Atlas heave",
			archetype = "WAVE",
			-- The horn hooks under the lane and rips up a strip of ground 24 wide and 60 long in one piece. The beetle whips
			-- it like a rug. A ridge 22 tall runs to the end. Launch. (L-L x0.92 is 24 wide; `clip` cuts it to 60.)
			footprint = { token = "L-L", scale = 0.92, clip = 60, sweep = { duration = 0.5 } },
			windup = 0.6, -- the horn digs under the near end while the strip's outline cracks and glows
			travel = 0.1, -- the near end tears up on the horn
			tail = 1.2,
			damage = 3.29, -- legacy 3.65 x 0.9
			cooldown = 18,
			verbs = { { verb = "Launch", height = 18, duration = 0.9 }, LIFTED }, -- lifted enemies ride the crest (lead review, 1 Dec)
			hookOps = { LIFT },
		},
		F = {
			id = "S37FalseFloor",
			name = "False floor",
			archetype = "STAMP",
			-- A gold hard-light plate appears under the enemies, lifts them 12 studs and drops out. Launch.
			footprint = { token = "D-S", anchor = "target" },
			reach = 44,
			windup = 0.35,
			travel = 0.1,
			tail = 0.7,
			damage = 1.71, -- legacy 1.9 x 0.9
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 12, duration = 1.0 }, LIFTED },
			hookOps = { LIFT },
		},
		R = {
			id = "S37Cantilever",
			name = "Cantilever",
			archetype = "WALL",
			-- Armour plates fold out from the wing cases into a beam 40 long that swings through the fan like a crane arm.
			-- (F-M x1.15: radius 36.8, so the 40-stud beam stays inside the 10% art margin.)
			footprint = { token = "F-M", scale = 1.15 },
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack, as S50's R does.
			tier = "Heavy",
			windup = 0.45,
			travel = 0.05,
			tail = 1.0,
			damage = 2.07, -- legacy 2.3 x 0.9
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 12 } },
			hookOps = { LIFT },
		},
		Q = {
			id = "S37ShoulderTheSky",
			name = "Shoulder the sky",
			archetype = "STAMP",
			-- The beetle plants all six legs. A disc of ground 80 across tears free with the enemies on it and rises 35
			-- studs on its horn, roots and bricks trailing. Gold plates lock around its rim. The sky brightens above. The
			-- beetle flips the disc and brings it down face first. Crater rim 8 tall. 4.5 s.
			-- The tear flings the enemies 20 up (the Launch limit) and Lifts them; the slam lands on them as they fall.
			-- The disc is centred 42 ahead of the caster (anchor caster, forward 42): the beetle stands at its near rim
			-- and shoulders it on its horn, and the follow camera stays outside it (no camera inside the disc).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", forward = 42, at = 0, damage = 0.25, verbs = { { verb = "Launch", height = 20, duration = 1.0 }, LIFTED } },
					{ token = "D-XL", forward = 42, at = 1.75, damage = 0.75, verbs = { { verb = "Launch", height = 16, duration = 0.9 } } }, -- face first; Ultimate K.O. launch
				},
			},
			reach = 82,
			windup = 1.2, -- six legs plant, the ring cracks open and glows, the sky starts to lift
			travel = 0.1,
			tail = 1.3, -- after the slam (the last part, +1.75): 1.2 + 0.15 (Heavy) + 0.1 + 1.75 + 1.3 = 4.5 s
			damage = 2.66,
			cooldown = 30,
			hookOps = { LIFT },
		},
	},
	variants = {},
}
