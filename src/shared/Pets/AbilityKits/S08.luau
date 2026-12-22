-- S08 Rivetclaw: honey badger, Tier 1, Heavy tempo, steel blue and rivet gold. Power: energy absorption and release.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S08 Rivetclaw").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (RosterCombatMoves S08) so the hotbar, cooldown display and PetMoveNames match;
-- S08 is not re-themed, so its move names are unchanged and no B-moves patch ships.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S08 batch 1" unless tagged; damage and cooldowns follow the legacy S08 rows
-- (RosterCombatMoves S08: jab 1.08 / 0.62 s, wave 3.55 / 20, catch 1.85 / 8.5, peen 2.4 / 12, vessel 4.8 / 30) so
-- damage per minute holds at today's values (owner: hold damage). The Absorb burst is extra damage earned by taking
-- hits.
--
-- Hook, Absorb (server op "absorb", AbilityMechanics): damage the caster takes (the avatar carrying this kit, or the
-- badger itself) heats its armour plates, Heat 0-100 (perHealth x damage / max health; 40% of a health bar is
-- white-hot). The plates cool 8 s after the last hit. Every move cast at Heat >= 20 adds a rivet burst: one more
-- strike over the move's own first footprint, 0.08 s after its last hit, for 0.2 + 0.3 x Heat/100 of the move's
-- damage, and vents 40% of the heat. The heat and the burst ride to clients as abilityKit.hook.absorb.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- roster: "Hot plates add a rivet burst to every move"
local ABSORB = { op = "absorb", hot = 20, share = 0.2, perHeat = 0.3, vent = 0.4, delay = 0.08, tail = 0.45 }

return {
	id = "S08",
	name = "Rivetclaw",
	tempo = "Heavy", -- roster-3
	rarityTier = 1, -- roster-3: Tier 1 (the floor: two hues plus the dark accent)
	residue = "energy",
	palette = {
		core = c(240, 248, 255), -- white-hot plate seams and rivet cores
		saturated = c(64, 140, 230), -- steel blue (plates at rest, force pistons)
		dark = c(22, 34, 56), -- deep steel navy (alpha-blended haze and dust, outline shells); not near-black
		complement = c(236, 178, 60), -- rivet gold
	},
	hook = {
		name = "Absorb",
		description = "Damage it takes heats its armour plates from blue to white. Hot plates add a rivet burst to every move: one more strike over the move's own ground, stronger the hotter the plates, which vents some of the heat.",
		counters = { Heat = { max = 100, lifetime = 8 } }, -- the plates cool 8 s after the last hit
		absorb = { counter = "Heat", perHealth = 250 },
	},
	rows = {
		M1 = {
			id = "RivetJab",
			name = "Rivet jab",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three punches with plated forelegs, each driving a flat-faced piston of force 10 tall across the front; the
			-- finisher is a double-fist slam onto a dented shock plate 16 wide. Every beat has its own shape (schema).
			beats = {
				-- 1: left jab, the piston face widens across a 120-degree fan.
				{ archetype = "WAVE", footprint = { token = "F-S", sweep = { duration = 0.18 } }, windup = 0.12, travel = 0.06, tail = 0.36, damage = 0.8, cooldown = 0.5, hookOps = { ABSORB } },
				-- 2: right jab, a long straight piston down a narrow lane.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.18 } }, windup = 0.12, travel = 0.06, tail = 0.36, damage = 0.8, cooldown = 0.5, hookOps = { ABSORB } },
				-- 3: left hook, a wide piston face across a 140-degree fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, sweep = { duration = 0.18 } }, windup = 0.12, travel = 0.06, tail = 0.36, damage = 0.8, cooldown = 0.5, hookOps = { ABSORB } },
				-- 4 (finisher): both fists come down as two 14-tall pistons on the target; the shock plate dents and rings.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", anchor = "target" },
					reach = 26,
					windup = 0.22,
					travel = 0.06,
					tail = 0.5,
					damage = 1.4,
					cooldown = 0.65,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { ABSORB },
				},
			},
		},
		E = {
			id = "PileDriverWave",
			name = "Pile-driver wave",
			archetype = "STAMP",
			-- Five giant pistons 27 tall slam down in sequence along the lane, each denting the floor a full stud deep; the
			-- server front reaches each piston's segment as it lands.
			footprint = { token = "L-L", sweep = { duration = 0.75 } },
			windup = 0.6, -- the five shafts drop out of the sky and cock overhead (anticipation >= 25% of the cast)
			travel = 0.05,
			tail = 1.0,
			damage = 3.55,
			cooldown = 20,
			verbs = { { verb = "Launch", height = 8, duration = 0.7 } }, -- bounced off the dented floor (proposal)
			hookOps = { ABSORB },
		},
		F = {
			id = "CatchAndSet",
			name = "Catch and set",
			archetype = "CHARGE",
			-- Both plates clap shut on nothing with a visible caught shock (release). Guard for 0.6 s while the caught shock
			-- charges between the plates (travel), then the stored hit releases under the disc as a rivet-rimmed burst 16 tall.
			footprint = { token = "D-S" },
			windup = 0.5,
			travel = 0.6, -- the guard window: Guard starts at release and lasts 0.6 s
			tail = 1.3,
			damage = 1.85,
			cooldown = 8.5,
			verbs = {
				{ verb = "Guard", duration = 0.6, radius = 14 }, -- roster: "Guard for 0.6 s"
				{ verb = "Push", distance = 12 },
			},
			hookOps = { ABSORB },
		},
		R = {
			id = "ReversePeen",
			name = "Reverse peen",
			archetype = "FISSURE",
			-- Hammer dents strike from the far end back to the caster (a lane turned to run toward the caster), each a struck
			-- crater whose dented floor plates peel up 17 tall with sparks. When the last dent lands at the caster's feet the
			-- whole lane is yanked in (Pull toward the lane start; a reversed lane's own pull point is its far end).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", forward = -70, turn = 180, at = 0, damage = 0.75, sweep = { duration = 0.7 } },
					{ token = "L-M", at = 0.7, damage = 0.25, verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } },
				},
			},
			reach = 70,
			windup = 0.45,
			travel = 0.05,
			tail = 1.0,
			damage = 2.4,
			cooldown = 12,
			hookOps = { ABSORB },
		},
		Q = {
			id = "PressureVessel",
			name = "Pressure vessel",
			archetype = "NOVA",
			-- The badger hunches and its armour swells like a boiler, seams glowing white, steam jetting from the rivets. The
			-- plates blow off outward as spinning slabs and a ring of 40 rivets fires flat across the field (part 1, a front
			-- racing out to the D-L edge); the pressure column blows 52 tall into the sky and steam fills the disc 30 tall
			-- (part 2, the K.O. launch), then clears to show the hammered floor.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", at = 0, damage = 0.55, sweep = { duration = 0.35 }, verbs = { { verb = "Push", distance = 10 } } },
					{ token = "D-L", at = 0.6, damage = 0.45, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- Ultimate K.O. launch
				},
			},
			reach = 30,
			windup = 1.25,
			travel = 0.1,
			tail = 2.0,
			damage = 4.8,
			cooldown = 30,
			hookOps = { ABSORB },
		},
	},
	variants = {},
}
