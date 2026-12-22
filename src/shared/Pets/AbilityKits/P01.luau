-- P01 Quasar Red Panda: red panda, Tier open (built as 4), Heavy tempo, violet, white-orange core and cream.
-- Power: singularity. It holds a tiny star between its palms that can collapse into a black hole.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("P01 Quasar Red Panda").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds. Damage and cooldowns follow S47 Sunorbit's Heavy kit (the same tempo and slot weights). Every
-- number the roster line does not state is "proposal: P01 batch 7". Decisions:
-- D:\Roblox\SuperheroPets\ability\P01\PROGRESS.md ("Decisions").
--
-- Hook, Mass (existing ops only, lead approval 10 Dec, the S09 pattern): every damaging part that hits grows the star by
-- one (`gain` onHit; five sizes: Mass max 5, cooling 20 s after the last gain). A full star is spent by the next move
-- (`spend` need = 5 with a Pull verb): every damaging part of that cast also Pulls what it hits, and the client draws the
-- star's gravity well through its wind-up. Clients read abilityKit.hook.charge = { counter, before, need } and
-- abilityKit.hook.empowered. Deviations recorded in Decisions: moves spend mass only when the star is full (no partial
-- spend: init's runSpend takes every stack before runSpendVerb sees them), and the Pull rides the damaging parts rather
-- than landing before them. Studio gate runs pin the counter with MassFixture = n (0 = never full, 5 = always).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local MASS_SPEND = { op = "spend", counter = "Mass", need = 5, verb = { verb = "Pull", distance = 12, duration = 0.4 }, fixture = "MassFixture" }
local MASS_GAIN = { op = "gain", counter = "Mass", amount = 1, onHit = true }
local MASS = { MASS_SPEND, MASS_GAIN } -- spend runs at acceptance, gains on each damaging part afterwards

return {
	id = "P01",
	name = "Quasar",
	power = "Singularity",
	tempo = "Heavy", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "energy",
	palette = {
		core = c(255, 196, 132), -- white-orange: the star's light and the Director's release light (kept off pure white, E02 lesson)
		saturated = c(84, 36, 156), -- deep violet: the Director's ShockDisc, RingWall and trails (Rework 11 Dec: 140,70,232 read magenta on the lime floor)
		dark = c(44, 20, 68), -- violet-black: the singularity, haze and dust; never near-black
		complement = c(246, 228, 196), -- cream: rims and the Director's dim tint
		accent = c(255, 142, 46), -- Tier 4 third hue: orange (jets' bodies, the accretion disc)
	},
	hook = {
		name = "Mass",
		description = "The star between its paws grows with every hit, in five sizes. A full star is spent by the next move, which pulls everything it hits.",
		counters = { Mass = { max = 5, lifetime = 20 } },
	},
	rows = {
		M1 = {
			id = "P01PalmSpark",
			name = "Palm spark",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three palm taps (roster). Beat 1 (right paw) flicks a fan of white-orange sparks that swell into stars 9 across
			-- and pop; beat 2 (left paw) flicks a line of them down the short lane on the sweep; the finisher claps both paws
			-- and the star between them flares 15 tall while a fan front of light races out (NOVA: the beats differ by
			-- token or archetype, kit loader rule G6; F-S NOVA is used by no other move).
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "F-S" }, windup = 0.14, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = MASS },
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.15 } }, windup = 0.14, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = MASS },
				{
					archetype = "NOVA",
					footprint = { token = "F-S", scale = 1.05, sweep = { duration = 0.2 } },
					windup = 0.24, -- stage law: anticipation >= 25% of the beat
					travel = 0.04,
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = MASS,
				},
			},
		},
		E = {
			id = "P01QuasarCore",
			name = "Quasar Core",
			archetype = "BEAM",
			-- It cups the star, which brightens to white and flattens into a spinning disc. Twin jets fire from its poles:
			-- one down the lane (14 wide, a violet sheath to the lane's 22-stud edge), one straight up into the sky (75
			-- tall). The jet front runs the lane on the sweep (part 1); the jets' last surge pushes (part 2) and they die;
			-- the disc keeps spinning for a second after.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", scale = 0.85, at = 0, damage = 0.6, sweep = { duration = 0.2 } },
					{ token = "L-L", anchor = "caster", scale = 0.85, at = 0.7, damage = 0.4, verbs = { { verb = "Push", distance = 12 } } },
				},
			},
			reach = 81, -- L-L x0.85: 22.1 x 80.75
			windup = 0.6,
			travel = 0.05,
			tail = 2.1,
			damage = 3.65,
			cooldown = 18,
			hookOps = MASS,
		},
		F = {
			id = "P01TailOrbit",
			name = "Tail orbit",
			archetype = "ORBIT",
			-- The ringed tail sweeps once. A small star swings round the caster on a 22-stud orbit (D-M, centred 4 ahead so
			-- the orbit's back edge stays clear of the follow camera), trailing a violet arc wall 14 tall that is complete
			-- at the first damaging frame, and returns to the paws.
			footprint = { token = "D-M", anchor = "caster", forward = 4 },
			reach = 26,
			windup = 0.42,
			travel = 0.05,
			tail = 0.85,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = MASS,
		},
		R = {
			id = "P01BinaryCrossing",
			name = "Binary crossing",
			tier = "Heavy", -- Tier 4: R gains an impact frame
			archetype = "VORTEX",
			-- Two stars set either side of the pack and fall toward each other in a tightening spiral (part 1: Pull); they
			-- merge with a flash and a light pillar 26 tall (part 2).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "target", at = 0, damage = 0.35, verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } },
					{ token = "D-S", anchor = "target", scale = 0.9, at = 0.55, damage = 0.65, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 40,
			windup = 0.5,
			travel = 0.1,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = MASS,
		},
		Q = {
			id = "P01EventHorizon",
			name = "Event horizon",
			archetype = "VORTEX",
			-- It lifts the star overhead and lets it go. The star rises 40 studs, swells, and collapses to a violet-black
			-- sphere 26-30 across in a bright ring of bent light, 40 ahead over the field's centre; the sky warps toward it.
			-- Everything on the field spirals up into it (parts 1 and 2: strong Pull). It holds a silent beat, then bursts
			-- back out as a white-orange nova that crosses the field on the sweep (part 3, K.O. launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = 40, at = 0, damage = 0.25, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-XL", anchor = "caster", forward = 40, at = 0.6, damage = 0.25, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{
						token = "D-XL",
						anchor = "caster",
						forward = 40,
						at = 1.5,
						damage = 0.5,
						sweep = { duration = 0.35 },
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 80, -- centre 40 + the D-XL radius 40: near edge at the caster (Rework 10 Dec: the singularity stands on the centre)
			windup = 1.6,
			travel = 0.05,
			tail = 2.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = MASS,
		},
	},
	variants = {},
}
