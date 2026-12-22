-- L10 Steelcoat (was Sleetcoat): alpine marmot, Tier 2, Heavy tempo, polished steel and alpine pink.
-- Power: living steel skin. Pet ability overhaul Phase 4 batch 5 (claude-ability-l10-1203). Its presence migrates L10.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("L10 Steelcoat").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/L10.patch renames them).
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: L10" unless tagged; damage sums follow the legacy L10 rows
-- (ExtendedRosterCombatMoves L10: 1.02 / 3.65 / 1.9 / 2.3 / 1.55 x 3) so damage per minute holds at today's values.
--
-- Hook, Living steel (no new server op; registry row "none"): the steel form is real on the server as caster immunity
-- (CasterMovement immune / immuneFor: AbilityImmuneUntil on the avatar, PetImmuneUntil<id> on a pet) on the steel
-- moves: E (the cannonball, leap), F (the fastball, dash), R (it plants: a 0.5-stud plant hop carries the immunity for
-- the guard window) and Q (the juggernaut: the same plant hop). R adds the encounter's Guard (Verbs.Guard) so anything
-- attacking it bounces off. "Its hits ring" is visual (the ringing shock on every hit). M1's chrome forelegs are visual.
-- Clients read the steel state from the cast's slot and clock (no hook state to publish).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

return {
	id = "L10",
	name = "Steelcoat",
	power = "Living steel skin",
	tempo = "Heavy", -- roster-1
	rarityTier = 2, -- roster-1: Tier 2 (a second set piece on E, residue 4 s)
	residue = "energy",
	-- Palette roles feed the shared layers (Director release light = core, rings and contact light = saturated, haze =
	-- dark, dim tint = complement). Floor-safe (J8): saturated is a deep rose that reads dark on the floor, dark is
	-- gunmetal (not near-black). The species art carries the full palette (mirror chrome, alpine pink rims, white-hot
	-- glints) in AbilitySpecies/L10.luau.
	palette = {
		core = c(255, 238, 246), -- white-hot pink-white glint
		saturated = c(112, 40, 72), -- deep alpine rose (floor-safe ring colour; Studio full2: 150,58,98 read as a bright magenta floor ring)
		dark = c(52, 56, 66), -- gunmetal
		complement = c(178, 188, 202), -- polished steel
	},
	hook = {
		name = "Living steel",
		description = "It turns its whole body to steel on command. In steel form it cannot be moved and its hits ring, and its changes back and forth are part of every move.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "L10SleetPad",
			name = "Steel paws",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three punches (roster). The punching foreleg flashes to chrome and the hit throws a ringing metal shock
			-- 10 tall; every beat its own shape and token (G6).
			beats = {
				-- 1: left jab, a standing chrome shock crescent 10 tall rings out across a low fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45 },
				-- 2: right straight, the shock flies down a short lane as a pair of tilted ringing crescents 11 tall.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.2 } }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): both forelegs chrome, a double punch throws a broad bell-shock wave 15 tall across the wide fan.
				{
					archetype = "WAVE",
					footprint = { token = "F-M" },
					windup = 0.20,
					travel = 0.05,
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "L10ShingleFall",
			name = "Cannonball",
			archetype = "LEAP",
			-- It curls, turns to solid steel in the air 30 studs up and drops. Crater radius 22 (roster). The leap lands on
			-- release; the steel ball is immune from take-off until 0.2 s after it lands.
			movement = { kind = "Leap", distance = 26, height = 30, duration = 0.75, start = -0.75, immune = true, immuneFor = 0.95 },
			footprint = { token = "D-M", anchor = "moveEnd" },
			reach = 30,
			windup = 0.8,
			travel = 0.0,
			tail = 1.3, -- stage law: tail >= windup + travel (0.95 with Heavy)
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 12, duration = 0.9 } },
		},
		F = {
			id = "L10SlabRelease",
			name = "Fastball",
			archetype = "RUSH",
			-- A giant spectral hand picks it up and throws it down the lane as a steel ball. Push (roster). The caster is the
			-- ball: an 80-stud dash on the lane's sweep, immune while it rolls.
			movement = { kind = "Dash", distance = 80, duration = 0.45, start = 0, immune = true, immuneFor = 0.6 },
			footprint = { token = "L-L", scale = 0.85, sweep = { duration = 0.45 } },
			reach = 81,
			windup = 0.35,
			travel = 0.03,
			tail = 0.7,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 14 } },
		},
		R = {
			id = "L10SecondCoat",
			name = "Unmovable",
			archetype = "NOVA",
			-- It plants and goes full steel. Anything attacking it bounces off. Guard. A shock ring 16 tall on the change
			-- (roster). The plant hop carries the immunity (cannot be moved) for the guard window; the ring pushes.
			movement = { kind = "Leap", distance = 0.5, height = 2.5, duration = 0.3, start = -0.3, immune = true, immuneFor = 2.6 },
			footprint = { token = "D-S" },
			windup = 0.45,
			travel = 0.05,
			tail = 1.3, -- the plate crown holds as the Guard construct; R on screen 0.6 + 0.05 + 1.3 = 1.95 s
			damage = 2.3,
			cooldown = 11.8,
			verbs = {
				{ verb = "Push", distance = 10 },
				{ verb = "Guard", duration = 2.5, radius = 16 },
			},
		},
		Q = {
			id = "L10AvalancheMolt",
			name = "Juggernaut of steel",
			archetype = "COLOSSUS",
			-- Steel plates grow out of its fur and keep growing. It becomes a chrome marmot 40 tall, the field reflected in
			-- its hide. It stands, whistles a note that is a shock ring, and slams both paws down three times, left, right,
			-- both. It curls into a ball 35 across and rolls a full circle around the field before shrinking back (roster).
			-- Parts on the target anchor: 1 the whistle ring (D-XL sweeping out), 2-4 the slams (D-M left, D-M right, D-L
			-- both), 5-12 the ball's lap (eight D-S x1.1 discs, radius 17.6 = the ball's, every 45 degrees round a
			-- 26-stud circle, one per 0.13 s, so each disc is where the ball is when it hits).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.10, sweep = { duration = 0.5 }, verbs = { { verb = "Push", distance = 10 } } },
					{ token = "D-M", anchor = "target", side = 9, at = 0.6, damage = 0.12 }, -- its left paw (it faces the caster)
					{ token = "D-M", anchor = "target", side = -9, at = 0.95, damage = 0.12 }, -- its right paw
					{ token = "D-L", anchor = "target", at = 1.35, damage = 0.18, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = 26, side = 0, at = 1.9, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = 18.38, side = 18.38, at = 2.03, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = 0, side = 26, at = 2.16, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = -18.38, side = 18.38, at = 2.29, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = -26, side = 0, at = 2.42, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = -18.38, side = -18.38, at = 2.55, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = 0, side = -26, at = 2.68, damage = 0.06 },
					{ token = "D-S", scale = 1.1, anchor = "target", forward = 18.38, side = -18.38, at = 2.81, damage = 0.06 },
				},
			},
			reach = 40, -- the colossus stands over the target pack, ahead of the caster (follow-camera readable)
			movement = { kind = "Leap", distance = 0.5, height = 2, duration = 0.3, start = -0.3, immune = true, immuneFor = 3.6 },
			windup = 1.6,
			travel = 0.1,
			tail = 3.4,
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}
