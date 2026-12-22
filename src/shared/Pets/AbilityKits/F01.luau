-- F01 Razorlynx (was Vortexlynx): Eurasian lynx, Tier 4, Rapid tempo, claw silver and feral crimson.
-- Power: feral claws and fast healing.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("F01 Razorlynx").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/F01.patch renames them).
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7 (damage per minute holds).
-- Numbers are "proposal: F01 batch 5" unless tagged; damage sums follow the legacy F01 rows
-- (ExtendedRosterCombatMoves F01: 1.02 / 3.65 / 1.9 / 1.15 x 2 / 2.325 x 2) so damage per minute holds at today's values.
--
-- Hook, Berserker (server op "berserk", AbilityMechanics/Ops/berserk.luau, batch 5, lead-approved 2 Dec 17:40): below
-- half health (the pet's PetHP, or the avatar's Humanoid on a manual cast) every cast gains extra slashes: copies of
-- the move's last damaging footprint struck 0.08 s apart for `share` of the cast's damage each (2 extra, 3 below a
-- quarter). Clients read abilityKit.hook.berserk for the crimson claw glow and draw the extra slashes. Fast healing:
-- every cast arms a regeneration of `regen` x max health per second for `regenFor` s (pet through HealPet, avatar
-- Humanoid). Studio fixture: BerserkFixture (number = health fraction, "off" = inert).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local BERSERK = { op = "berserk" } -- on every row and M1 beat: extra slashes below half health, arms the regen

return {
	id = "F01",
	name = "Razorlynx",
	tempo = "Rapid", -- roster-1
	rarityTier = 4, -- roster-1: Tier 4 (Q changes the sky, R impact frame, residue feeds the next move)
	residue = "energy",
	palette = {
		core = c(244, 247, 255), -- cold claw white (white-hot cut cores)
		saturated = c(168, 16, 36), -- feral crimson: reads dark on the floor (J8: the Director's rings use it)
		dark = c(62, 12, 20), -- oxblood-black: alpha-blended haze and gouges; not near-black
		complement = c(192, 200, 214), -- claw silver: the cut blades
	},
	hook = {
		name = "Berserker",
		description = "It heals fast and fights faster the more it is hurt. Below half health its claws glow and every string gains extra slashes.",
		berserk = {
			below = 0.5, -- roster: below half health
			deep = 0.25, -- proposal: below a quarter the string gains one more slash ("faster the more it is hurt")
			extra = 2, -- proposal: extra slashes per cast below half health
			deepExtra = 3, -- proposal: extra slashes per cast below a quarter
			share = 0.3, -- proposal: each extra slash strikes for 0.3 of the cast's damage
			spacing = 0.08, -- proposal: seconds between extra slashes (after the move's last part)
			regen = 0.04, -- proposal: fast healing, 4% of max health per second
			regenFor = 20, -- proposal: seconds the regeneration runs after the caster's last cast
		},
	},
	rows = {
		M1 = {
			id = "F01CoilJab",
			name = "Claw flurry",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Five slashes in a second from both paws (roster), as a four-beat string: right paw, left paw, a both-paws
			-- double, and the X. Every slash leaves three parallel silver cuts 12 tall; the X finisher is 16 tall.
			beats = {
				-- 1: right paw, three cuts raked down-left across the low fan, 12 tall.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.10, travel = 0.03, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { BERSERK } },
				-- 2: left paw, three cuts raked down-right across the wider fan, 12 tall.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.10, travel = 0.03, tail = 0.28, damage = 0.95, cooldown = 0.32, hookOps = { BERSERK } },
				-- 3: both paws, two flat triplets crossing low and high, 0.1 s apart (slashes 3 and 4).
				{
					archetype = "WAVE",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "F-S", scale = 0.85, turn = -15, at = 0, damage = 0.5 },
							{ token = "F-S", scale = 0.85, turn = 15, at = 0.1, damage = 0.5 },
						},
					},
					windup = 0.10,
					travel = 0.03,
					tail = 0.3,
					damage = 1.05,
					cooldown = 0.36,
					hookOps = { BERSERK },
				},
				-- 4 (finisher, slash 5): a rear-up and both paws crossed: an X of two triplets 16 tall flies down a short lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.16 } },
					windup = 0.18,
					travel = 0.04,
					tail = 0.42,
					damage = 1.5,
					cooldown = 0.5,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { BERSERK },
				},
			},
		},
		E = {
			id = "F01CyclonePress",
			name = "Feral pounce",
			archetype = "LEAP",
			-- It springs 25 studs and comes down claws first. A star of twelve claw trenches radiates from the landing
			-- (roster); twelve silver talons 26 tall burst from the trenches and close (the hero).
			movement = { kind = "Leap", distance = 25, height = 12, duration = 0.45, start = -0.45, immune = true },
			footprint = { token = "D-M", anchor = "moveEnd" },
			reach = 25,
			windup = 0.55,
			travel = 0.03,
			tail = 1.3,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 9, duration = 0.8 } },
			hookOps = { BERSERK },
		},
		F = {
			id = "F01EyePin",
			name = "Lunge",
			archetype = "RUSH",
			-- A straight blur down the lane with both claws out, cutting two parallel lines the whole way (roster). The
			-- two cut lines stand up as silver-and-crimson slash curtains 14 tall behind the blur and split open.
			movement = { kind = "Dash", distance = 90, duration = 0.22, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.22 } },
			reach = 90,
			windup = 0.30,
			travel = 0.03,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { BERSERK },
		},
		R = {
			id = "F01TorqueExchange",
			name = "Whirling claws",
			archetype = "SPIN",
			-- It spins on the spot, claws out. A red-silver buzz saw 32 across (roster) = the D-S disc; the saw tilts
			-- toward the camera so its face reads (no end-on disc) and reaches 16+ tall. Three bites as it spins.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", at = 0, damage = 0.33 },
					{ token = "D-S", at = 0.2, damage = 0.33 },
					{ token = "D-S", at = 0.4, damage = 0.34, verbs = { { verb = "Push", distance = 8 } } },
				},
			},
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			reach = 16,
			windup = 0.45,
			travel = 0.03,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { BERSERK },
		},
		Q = {
			id = "F01DoubleEyewall",
			name = "Berserker barrage",
			archetype = "BLINK",
			-- Its eyes go red and it howls; the field edge tints crimson. It vanishes into the pack and the field fills
			-- with claw marks, slashes everywhere at once, dozens a second (parts 1-4). It lands in the centre on all
			-- fours, breathing hard. Every mark opens (part 5).
			movement = { kind = "Blink", distance = 36, behind = 0, duration = 0.05, start = 0, immune = true, immuneFor = 1.75 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "moveEnd", at = 0, damage = 0.15 },
					{ token = "D-XL", anchor = "moveEnd", at = 0.35, damage = 0.15 },
					{ token = "D-XL", anchor = "moveEnd", at = 0.7, damage = 0.15 },
					{ token = "D-XL", anchor = "moveEnd", at = 1.05, damage = 0.15 },
					{
						token = "D-XL",
						anchor = "moveEnd",
						at = 1.6,
						damage = 0.4,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 76, -- blink 36 + the D-XL radius
			windup = 1.1,
			travel = 0.05,
			tail = 2.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = { BERSERK },
		},
	},
	variants = {},
}
