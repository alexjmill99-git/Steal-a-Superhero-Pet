-- L17 Sunbastion: white rhinoceros, Tier 3, Heavy tempo, sandstone gold and banner red.
-- Power: siege engineer.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L17 Sunbastion").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (names already match the
-- kit: no B-moves patch).
-- Times are seconds; the Heavy class multiplies cooldown and damage by 1.4 and adds 0.15 s of wind-up (damage per minute
-- holds). Numbers are "proposal: L17 batch 6" unless tagged; damage sums follow the legacy L17 rows
-- (ExtendedRosterCombatMoves L17: 1.02 / 3.65 / 1.9 / 1.15 x 2 / 4.65).
--
-- Hook, Siege (server op "siege", AbilityMechanics/Ops/siege.luau, batch 6, lead-approved 3 Dec): it builds brick walls
-- of hard light that stay for 6 s (the M1 finisher's battlement and R's closed gates are planted walls); any later
-- damaging part whose footprint meets a live wall's base line knocks it over onto enemies: a lane strike from the
-- wall's base, as wide as the wall and as long as it is tall, away from the striking move, for half the part's damage.
-- Clients read abilityKit.hook.siege (live walls, predicted knocks with their fall footprints, this cast's plant).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SIEGE = { op = "siege", share = 0.5, lifetime = 6 } -- knock only (every row and beat)

return {
	id = "L17",
	name = "Sunbastion",
	tempo = "Heavy", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue, world dim on E, the Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 238, 190), -- white-gold mortar light (cores and mortar lines only)
		saturated = c(122, 48, 26), -- burnt sienna: the Director's rings and skirts read dark on the floor (J8)
		dark = c(74, 42, 24), -- burnt umber: brick outline shells and dust haze; not near-black
		complement = c(196, 36, 40), -- banner red: banners, pennants, the gate bands
	},
	hook = {
		name = "Siege",
		description = "It builds brick walls of hard light that stay for 6 s. Moves that hit a wall knock it over onto enemies.",
		siege = { lifetime = 6, share = 0.5 },
	},
	rows = {
		M1 = {
			id = "L17HornBrace",
			name = "Horn brace",
			archetype = "WAVE",
			reach = 27, -- design: M1 reach 22-30
			-- Three heavy horn thrusts (roster). Each raises an arc of studded battlement segments 10 tall that shoves
			-- forward 15 studs across the fan; the third (WALL, 14 tall) leaves its middle standing as a planted wall.
			beats = {
				-- 1: right horn hook: five battlement segments on a 140-degree arc, raised at 10 and shoved to 25.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, sweep = { duration = 0.18 } }, windup = 0.16, travel = 0.03, tail = 0.36, damage = 0.95, cooldown = 0.42, hookOps = { SIEGE } },
				-- 2: left horn hook: four taller segments on the narrower 120-degree arc.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1, sweep = { duration = 0.18 } }, windup = 0.16, travel = 0.03, tail = 0.36, damage = 1.0, cooldown = 0.42, hookOps = { SIEGE } },
				-- 3 (finisher): both horns drive an arc of battlements 14 tall (banners on its merlons) forward 15 across the
				-- 120-degree fan; its middle stays standing as a planted wall.
				{
					archetype = "WALL", -- WALL F-S: R is WALL F-M, beat 2 WAVE F-S (no archetype + token repeat, law 4)
					footprint = { token = "F-S", scale = 1.1, sweep = { duration = 0.2 } },
					windup = 0.24,
					travel = 0.03,
					tail = 0.55,
					damage = 1.45,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { { op = "siege", share = 0.5, lifetime = 6, plant = { forward = 23, length = 30, height = 14 } } },
				},
			},
		},
		E = {
			id = "L17SunfoilBulwark",
			name = "Sunfoil bulwark",
			archetype = "NOVA",
			-- Four wall sections 24 tall erupt in a square around the caster (part 1: the eruption, Guard while they stand)
			-- and fall outward like a box opening (part 2: the falling front sweeps out to the D-M edge). The camera-side
			-- section is left open (camera cone). Rework r1 (3 Dec): the square is centred 4 ahead (the caster stands
			-- inside its back edge) so every standing wall is ahead of the follow camera's near plane, seen from outside.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", scale = 1.15, forward = 4, at = 0, damage = 0.35, verbs = { { verb = "Guard", duration = 2.0, radius = 16 } } },
					{ token = "D-M", scale = 1.15, forward = 4, at = 0.7, damage = 0.65, sweep = { duration = 0.25 }, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 29, -- centre 4 ahead + the D-M x1.15 radius
			windup = 0.6,
			travel = 0.03,
			tail = 1.2,
			damage = 3.65,
			cooldown = 18,
			hookOps = { SIEGE },
		},
		F = {
			id = "L17RampartRoll",
			name = "Rampart roll",
			archetype = "RUSH",
			-- The rhino charges 72 studs behind a tower shield of light on its horn (part 1, the sweeping charge); a zigzag
			-- rampart 14 tall rises along its path behind it and collapses sideways across the lane (part 2).
			movement = { kind = "Dash", distance = 72, duration = 0.32, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", scale = 0.85, at = 0, damage = 0.55, sweep = { duration = 0.32 } },
					{ token = "L-L", scale = 0.85, at = 0.6, damage = 0.45, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 81,
			windup = 0.42,
			travel = 0.03,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { SIEGE },
		},
		R = {
			id = "L17GateSwing",
			name = "Gate swing",
			archetype = "WALL",
			-- Two gate doors 22 tall stand open along the fan's sides and slam shut across it from both sides (roster); the
			-- closed gates stay as a planted wall 32 long at 20 ahead.
			footprint = { token = "F-M", scale = 0.85 },
			reach = 27,
			windup = 0.5,
			travel = 0.03,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { { op = "siege", share = 0.5, lifetime = 6, plant = { forward = 20, length = 32, height = 22 } } },
		},
		Q = {
			id = "L17CitadelFold",
			name = "Citadel fold",
			archetype = "CAGE",
			-- A citadel rises round the field ahead (centre 56 ahead): four towers 55 tall at the corners and curtain walls
			-- 20 tall between them, brick by glowing brick, with banners (the wind-up). Phase 1: the gates lock (part 1,
			-- Stun). Phase 2: the rhino bellows and the walls fold inward one after another, near wall first (parts 2-5);
			-- the four towers fall onto the centre last (part 6, K.O. launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", scale = 1.1, forward = 56, at = 0, damage = 0.15, verbs = { { verb = "Stun", duration = 2.0 } } },
					{ token = "D-XL", scale = 1.1, forward = 56, at = 0.55, damage = 0.12 },
					{ token = "D-XL", scale = 1.1, forward = 56, at = 0.8, damage = 0.12 },
					{ token = "D-XL", scale = 1.1, forward = 56, at = 1.05, damage = 0.12 },
					{ token = "D-XL", scale = 1.1, forward = 56, at = 1.3, damage = 0.12 },
					{
						token = "D-XL",
						scale = 1.1,
						forward = 56,
						at = 1.75,
						damage = 0.37,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 100, -- centre 56 + the D-XL x1.1 radius 44: near edge 12 ahead (rework r2: back from 88, which left a 44-stud dead zone; x1.1 holds the 10-wide towers inside the edge)
			windup = 1.5,
			travel = 0.05,
			tail = 2.0,
			damage = 4.65,
			cooldown = 30,
			hookOps = { SIEGE },
		},
	},
	variants = {},
}
