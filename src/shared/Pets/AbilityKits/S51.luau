-- S51 Crownfang: Indian cobra, Tier 4, Heavy tempo, royal gold and hypnotic violet. Power: hypnosis and mind control.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S51 Crownfang").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S51 batch 3" unless tagged. Damage sums follow the legacy S51 rows (ExtendedRosterCombatMoves
-- S51); E and Q lower their direct share because charmed enemies strike each other (op "charm") and the break doubles
-- the next hit (op "markBonus"), so expected damage per minute in a World 1 pocket holds near today's values.
--
-- Hook, Hypnosis: enemies that look at its hood are charmed, shown by spiral eyes. Charmed enemies attack each other
-- (server op "charm": a charmed enemy strikes every other enemy within 10 studs of it), and breaking the charm with a
-- hit deals double (op "markBonus" factor 2, consume: the charm is the Mark markBonus reads). F's Sleep is a long Stun
-- that any hit ends (op "sleep").

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The break: the next hit from this kit (avatar or pet) on a charmed enemy deals double and ends the charm.
local BREAK = { op = "markBonus", factor = 2, consume = true, shared = true } -- roster: "breaking the charm with a hit deals double"

return {
	id = "S51",
	name = "Crownfang",
	tempo = "Heavy", -- roster-2
	rarityTier = 4, -- roster-2: Tier 4 (Q changes the sky, R gains an impact frame, residue feeds the next move)
	residue = "energy",
	palette = {
		core = c(255, 236, 250), -- white-hot, faintly rose (spiral cores, eye-spots)
		saturated = c(186, 52, 170), -- hypnotic red-violet amethyst
		dark = c(38, 12, 44), -- black-violet (alpha-blended haze, the hood's body, outline shells); not near-black
		complement = c(236, 184, 72), -- royal gold (hood rims, the control cross, the crown)
	},
	hook = {
		name = "Hypnosis",
		description = "Enemies that look at its hood are charmed, shown by spiral eyes. Charmed enemies attack each other, and breaking the charm with a hit deals double.",
	},
	rows = {
		M1 = {
			id = "S51FangSpark",
			name = "Swaying strike",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three slow sways and a strike. Violet spiral rings drift off the hood and burst on contact; the strike's ring
			-- is 13 tall. Every beat has its own shape (schema, G6).
			beats = {
				-- 1, sway left: one spiral ring 9 tall drifts across the front fan and bursts in a ripple;
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.16, travel = 0.12, tail = 0.45, damage = 0.85, cooldown = 0.5, hookOps = { BREAK } },
				-- 2, sway right: three small spiral rings 8 tall roll down a lane, one after another;
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.16, travel = 0.12, tail = 0.45, damage = 0.85, cooldown = 0.5, hookOps = { BREAK } },
				-- 3, sway back: the hood flares and a ring of spiral discs 8 tall pulses out around the cobra;
				{ archetype = "NOVA", footprint = { token = "D-S", scale = 0.75 }, windup = 0.18, travel = 0.08, tail = 0.45, damage = 0.85, cooldown = 0.5, hookOps = { BREAK } },
				-- 4 (finisher), the strike: the cobra lunges and a spiral ring 13 tall rides the strike and bursts at contact.
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.9 },
					windup = 0.26,
					travel = 0.06,
					tail = 0.55,
					damage = 1.35,
					cooldown = 0.65,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { BREAK },
				},
			},
		},
		E = {
			id = "S51CrownCircuit",
			name = "Look into my eyes",
			archetype = "BEAM",
			-- The hood flares. Twin cones of spiral light leave its eye-spots and sweep the fan from the middle out to both
			-- edges (0.3 s), leaving the swept floor lit; every enemy touched is charmed for 3 s and strikes its neighbours
			-- every 0.75 s (op "charm": four strikes).
			footprint = { token = "F-L" },
			windup = 0.55,
			travel = 0.3, -- the sweep: the first damaging frame is the moment both cones reach the fan's edges
			tail = 1.15,
			damage = 2.7, -- legacy 3.65; the charm strikes (~1.1 per enemy in a 4-mob pocket) and the 2x break carry the rest (proposal)
			cooldown = 18,
			hookOps = {
				{ op = "charm", duration = 3.05, every = 0.75, radius = 10, share = 0.035 }, -- roster: "attacks its neighbour for 3 s"
				BREAK,
			},
		},
		F = {
			id = "S51CoilCapacitor",
			name = "Sleep",
			archetype = "NOVA",
			-- A soft violet pulse rolls out from the cobra under a crescent moon 14 tall. Everything in the disc nods off,
			-- shown by drifting Z shapes. Stun, long (4 s, op "sleep"); any hit wakes them.
			footprint = { token = "D-M" },
			windup = 0.35,
			travel = 0.25, -- the pulse reaches the disc edge
			tail = 0.95,
			damage = 1.5, -- legacy 1.9; a long Stun (proposal)
			cooldown = 7.8,
			verbs = { { verb = "Stun", duration = 2 } }, -- bosses: Flinch and Stagger (Verbs boss rule)
			hookOps = { { op = "sleep", duration = 4 }, BREAK },
		},
		R = {
			id = "S51HoodShutter",
			name = "Puppet strings",
			archetype = "VORTEX",
			-- A gold control cross hangs 20 studs over the pack. Threads of light drop onto every enemy and march the pack
			-- into a tight knot (Pull), then the strings twist shut on it.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "target", at = 0, damage = 0.4, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-S", anchor = "target", scale = 0.6, at = 0.55, damage = 0.6 }, -- the knot (radius 9.6)
				},
			},
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			reach = 40,
			windup = 0.5,
			travel = 0.35, -- the strings drop
			tail = 1.0,
			damage = 1.7, -- legacy 1.15 x two beats, less the Heavy 1.4 (proposal)
			cooldown = 11.8,
			hookOps = { BREAK },
		},
		Q = {
			id = "S51CrownedInduction",
			name = "All hail the king",
			archetype = "DOMAIN",
			-- A spectral hood 55 tall opens over the field and its eye-spots become two turning spirals that fill the sky;
			-- the world tints violet. Every enemy on the field stops, turns to face the cobra and bows (charmed and held).
			-- It rises over them. On its hiss they all turn on each other at once (op "charm" burst). It snaps the charm and
			-- the backlash hits every one of them (the snap is a 2x break on every charmed enemy, op "markBonus").
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", scale = 1.15, at = 0, damage = 0.15 }, -- the field bows (radius 46)
					{ token = "D-XL", scale = 1.15, at = 1.0, damage = 0.12, jinx = true }, -- the hiss: strikes on neighbours only
					{ token = "D-XL", scale = 1.15, at = 1.6, damage = 0.5, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } }, -- the snap (Ultimate K.O. launch)
				},
			},
			windup = 1.55,
			travel = 0.2,
			tail = 1.55,
			damage = 3.4, -- legacy 4.65; the hiss strikes and the 2x snap carry the rest (proposal: ~5.1 per enemy in a 4-mob pocket)
			cooldown = 30,
			hookOps = {
				{ op = "charm", part = 1, duration = 2.0 }, -- held still (no ticks) from the bow to just after the snap
				{ op = "charm", part = 2, burst = true, radius = 12, share = 0.12 },
				BREAK,
			},
		},
	},
	variants = {},
}
