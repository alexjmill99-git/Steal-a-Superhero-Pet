-- L08 Dawnpyre (was Dawnchime): red junglefowl, Tier 4, Heavy tempo, phoenix gold and flame orange.
-- Power: phoenix fire and rebirth.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("L08 Dawnpyre").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/L08.patch renames them).
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: L08" unless tagged; damage sums follow the legacy L08 rows
-- (ExtendedRosterCombatMoves L08: 1.02 / 3.65 / 1.9 / 2.3 / 1.55 x 3) so damage per minute holds at today's values.
--
-- Hook, Rebirth (server op "rebirth", AbilityMechanics/Ops/rebirth.luau, batch 4, lead-approved 2 Dec): when the pet
-- falls (its PetHP reaches 0) it burns to ash and, once per fight (per zone visit), rises 1.6 s later at full health
-- with a D-M blast at its position. Every pet cast arms it. The Q's fold heals the owner and every living team pet.
-- "Hotter each time it is hurt": hook.taken (batch 2's S49 gain at "taken") fills Heat from damage taken; E and Q
-- spend it as damage per stack (baseline spend). Clients read Heat for the flame colour (gold -> white-hot).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local HEAT = { op = "spend", counter = "Heat", damagePerStack = 0.06 } -- proposal: +6% per stack, +60% at 10
local ARM = { op = "rebirth" } -- every cast arms the rebirth for the zone it is cast in
local HEAL = { op = "rebirth", heal = true, part = 2 } -- Q: the rooster drops out and the team is healed

return {
	id = "L08",
	name = "Dawnpyre",
	tempo = "Heavy", -- roster-3
	rarityTier = 4, -- roster-3: Tier 4 (Q changes the sky, R impact frame, residue feeds the next move)
	residue = "fire",
	palette = {
		core = c(255, 247, 226), -- white-gold flame core
		saturated = c(255, 112, 28), -- flame orange
		dark = c(58, 40, 38), -- charcoal ash (alpha-blended ash smoke, outline shells); not near-black
		complement = c(255, 196, 54), -- phoenix gold (feather vanes, the Q bird's gold)
	},
	hook = {
		name = "Rebirth",
		description = "When it falls it burns to ash and rises once per fight at full health with a blast. Its flames grow hotter each time it is hurt.",
		counters = { Heat = { max = 10, lifetime = 15 } }, -- proposal: the heat cools 15 s after the last hurt
		taken = { counter = "Heat", perHealth = 20 }, -- proposal: half a health bar of damage taken fills the heat
		rebirth = {
			delay = 1.6, -- proposal: seconds as ash before it rises (immune, cannot cast)
			radius = 22, -- D-M (design token) blast at the risen pet
			share = 3.0, -- proposal: blast damage = the arming cast's damage unit x share (lead: accepted as proposal)
			verbs = { { verb = "Launch", height = 12, duration = 0.9 } },
			heal = 1.0, -- Q fold: fraction of max health restored to the owner and every living team pet
		},
	},
	rows = {
		M1 = {
			id = "L08CombSpark",
			name = "Ember spurs",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three kicks. Each spur draws a feather-shaped flame 12 tall (roster); every beat its own shape and token.
			beats = {
				-- 1: right spur, the feather of flame sweeps right to left across a low fan, 12 tall.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { ARM } },
				-- 2: left spur, the feather sweeps left to right across the wider fan, 13 tall.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.95 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { ARM } },
				-- 3 (finisher): a hop and a double spur; two crossed feathers 16 tall fly down a short lane as one front.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", sweep = { duration = 0.35 } },
					windup = 0.20,
					travel = 0.04,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { ARM },
				},
			},
		},
		E = {
			id = "L08DawnPeal",
			name = "Firebird dive",
			archetype = "DIVE",
			-- It rises wreathed in flame, wings of fire 30 across spread behind it, and dives the lane as a burning
			-- bird. Burn along the lane (roster).
			movement = { kind = "Dive", distance = 62, height = 16, duration = 0.85, start = -0.35, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.45 } },
			reach = 62,
			windup = 0.55,
			travel = 0.05,
			tail = 0.85, -- Studio phase: 0.75 -> 0.85 so the visible tail outlasts anticipation + release (gate g1 1.2 < 1.25)
			damage = 3.65,
			cooldown = 18,
			verbs = {
				{ verb = "Burn", duration = 4, tick = 1, damage = 0.12, footprint = { token = "L-L", scale = 0.8 } }, -- roster: burn along the lane
			},
			hookOps = { HEAT, ARM },
		},
		F = {
			id = "L08DayLine",
			name = "Ash step",
			archetype = "BLINK",
			-- It collapses to a pile of ash and bursts out of another pile 20 studs on (roster).
			movement = { kind = "Blink", distance = 20, behind = 0, duration = 0.05, start = 0, immune = true, immuneFor = 0.35 },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 24,
			windup = 0.30,
			travel = 0.03,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = { ARM },
		},
		R = {
			id = "L08FirstLight",
			name = "Wing of flame",
			archetype = "SPIN",
			-- One sweep of a fire wing 30 long (roster). The wing sweeps the 140 degree fan in the last 0.15 s of the
			-- wind-up and leaves the whole fan burning at release (fan sweeps are radial on the server, so no sweep).
			footprint = { token = "F-M" },
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			windup = 0.40,
			travel = 0.05,
			tail = 0.8,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { ARM },
		},
		Q = {
			id = "L08HighMorning",
			name = "Rise",
			archetype = "COLOSSUS",
			-- It burns away to nothing. A single ember hangs in the air while the world dims. The ember cracks like an
			-- egg. A firebird 60 across unfolds from it, tail feathers trailing to the floor, and screams. It beats its
			-- wings once and a wall of flame crosses the field (part 1). It folds inward and the rooster drops out of
			-- it, renewed, with the team healed (part 2).
			footprint = {
				token = "MULTI",
				parts = {
					{
						token = "D-XL",
						anchor = "target",
						at = 0,
						damage = 0.72,
						sweep = { duration = 0.55 }, -- the wall of flame runs outward from under the bird
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
					{ token = "D-L", anchor = "target", at = 1.5, damage = 0.28 }, -- the fold
				},
			},
			reach = 45, -- the bird hangs over the target pack, ahead of the caster (follow-camera readable)
			windup = 1.6,
			travel = 0.1,
			tail = 2.2,
			damage = 4.65,
			cooldown = 30,
			hookOps = { HEAT, ARM, HEAL },
		},
	},
	variants = {},
}
