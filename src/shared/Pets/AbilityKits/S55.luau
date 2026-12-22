-- S55 Lodestar: gorilla, Tier 4, Heavy tempo, iron black and magnet red and blue. Power: magnetism.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S55 Lodestar").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S55), so the hotbar, cooldown display, PetMoveNames and the
-- LodestarRig profile's interim cast poses (BodyPlanProfiles/S55 `casts`) still match; no B-moves patch.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4. Numbers are
-- "proposal: S55 batch 7" unless the roster line states them; damage sums follow the legacy S55 rows so damage per minute
-- holds. Decisions: D:\Roblox\SuperheroPets\ability\S55\PROGRESS.md ("Decisions").
--
-- Hook, Polarity (server op "polarity", AbilityMechanics/Ops/polarity.luau, S55's own module, lead approved 10 Dec): hits
-- charge enemies red or blue (charges persist per caster across casts for 6 s and die when the caster leaves the zone);
-- whenever a red and a blue enemy are within 18 studs they snap together and collide: a D-S disc of 8 at the midpoint
-- strikes every zone enemy inside for 0.3 x the cast's damage, no cap. Pole swap flips every live charge first. Clients read
-- abilityKit.hook.polarity and the collide CastVerbs.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function pol(charge, extra)
	local op = { op = "polarity", charge = charge, lifetime = 6, reach = 18, radius = 8, share = 0.03, snap = 0.1 }
	for k, v in extra or {} do
		op[k] = v
	end
	return op
end

return {
	id = "S55",
	name = "Lodestar",
	power = "Magnetism",
	tempo = "Heavy", -- roster-3
	rarityTier = 4, -- roster-3: Tier 4 (the Q changes the sky, R gains an impact frame, residue feeds the next move)
	residue = "electric", -- crackling field residue where the iron lands (the charge left on enemies is the residue that feeds the next move)
	palette = {
		core = c(250, 238, 222), -- white-hot iron at every contact (the Director's release light)
		saturated = c(206, 40, 38), -- magnet red: the north pole caps, red field lines
		dark = c(38, 44, 58), -- blued iron: outline shells, iron grit, haze; never near-black
		complement = c(36, 88, 214), -- cobalt: the south pole caps, blue field lines
	},
	hook = {
		name = "Polarity",
		description = "Hits charge enemies red or blue. Opposite charges within 18 studs snap together and collide for bonus damage.",
		polarity = { lifetime = 6, reach = 18, radius = 8, share = 0.03, snap = 0.1 },
	},
	rows = {
		M1 = {
			id = "S55LodestarJab",
			name = "Lodestar jab",
			archetype = "WAVE",
			reach = 30, -- design: M1 reach 22-30
			-- Three ground punches (roster). Each raises a spray of iron bricks that hang in arcs along magnetic field
			-- lines 12 tall, then fire forward. Beat 1 charges red, beat 2 blue, the finisher splits the fan by side.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.16, travel = 0.05, tail = 0.36, damage = 0.95, cooldown = 0.5, hookOps = { pol("red") } },
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.9 }, windup = 0.16, travel = 0.05, tail = 0.36, damage = 0.95, cooldown = 0.5, hookOps = { pol("blue") } },
				{
					archetype = "BARRAGE", -- the finisher: the brick arcs fire as one volley (beats differ by archetype or token, G6)
					footprint = { token = "F-M", scale = 0.95 },
					windup = 0.26, -- stage law: anticipation >= 25% of the beat
					travel = 0.06,
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.65,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { pol("side") },
				},
			},
		},
		E = {
			id = "S55AnchorPress",
			name = "Anchor press",
			archetype = "STAMP",
			-- A magnetised iron anchor block 20 tall (roster) slams down ahead, drags itself down the lane on a chain of
			-- bricks and is yanked back (the sweep's second pass). Stun on the way out, Pull on the way back.
			footprint = { token = "L-L", sweep = { duration = 0.6, passes = 2 } },
			reach = 95,
			windup = 0.6,
			travel = 0.05,
			tail = 1.1,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.2 }, { verb = "Pull", distance = 12, duration = 0.4 } },
			hookOps = { pol("red") }, -- the anchor is the north pole
		},
		F = {
			id = "S55IronFall",
			name = "Iron fall",
			archetype = "METEOR",
			-- The gorilla points up; a girder of iron bricks assembles 40 studs overhead and drops (roster).
			footprint = { token = "D-S", anchor = "caster", forward = 22 },
			reach = 38, -- centre 22 + the D-S radius 16
			windup = 0.42,
			travel = 0.08,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Stun", duration = 1.2 } },
			hookOps = { pol("alt") },
		},
		R = {
			id = "S55PoleSwap",
			name = "Pole swap",
			archetype = "VORTEX",
			-- Field lines flare red and blue between two pole pylons on the lane's edges; every enemy in the lane swaps
			-- ends (part 1: Pull to the lane's middle, every live charge flips, the left half charges red and the right
			-- blue so the pairs collide in the middle) and the clash stuns (part 2). Tier 4: R gains an impact frame.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", anchor = "caster", at = 0, damage = 0.4, verbs = { { verb = "Pull", distance = 10, duration = 0.4 } } },
					{ token = "L-M", anchor = "caster", at = 0.5, damage = 0.6, verbs = { { verb = "Stun", duration = 1.5 } } },
				},
			},
			tier = "Heavy",
			reach = 70,
			windup = 0.5,
			travel = 0.05,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { pol("side", { swap = true, part = 1 }), pol("alt", { part = 2 }) },
		},
		Q = {
			id = "S55LoadBearing",
			name = "Load bearing",
			archetype = "VORTEX",
			-- The gorilla beats its chest and raises both arms: every loose brick, debris piece and mob lifts along visible
			-- field lines into a ball overhead, 30 across, 40 up, which spins and compacts with red and blue arcs (part 1
			-- at the release: Pull to the centre and Stun, every enemy charged by side so the pairs collide inside the
			-- ball). It brings both fists down and the ball follows (part 2): crater radius 30 (roster), K.O. Launch.
			-- Lock both beats to one target point. Blind casts retain the 70-stud offset.
			footprint = {
				token = "MULTI",
				parts = {
					{
						token = "D-XL",
						anchor = "target",
						at = 0,
						damage = 0.3,
						verbs = { { verb = "Pull", distance = 14, duration = 0.4 }, { verb = "Stun", duration = 1.5 } },
					},
					{
						token = "D-XL",
						anchor = "target",
						at = 1.0,
						damage = 0.7,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 110, -- blind centre = reach minus the 40-stud D-XL radius
			windup = 1.8,
			travel = 0.05,
			tail = 2.0,
			damage = 4.65,
			cooldown = 30,
			hookOps = { pol("side", { reach = 30, part = 1 }), pol("alt", { part = 2 }) },
		},
	},
	variants = {},
}
