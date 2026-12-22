-- S12 Shellsling (was Tideshell): diamondback terrapin, Tier 1, Standard tempo, shell amber and star white. Power: thrown shield.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S12 Shellsling").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Rows carry no legacy ids (the S13 convention for a NextTen species); the B-moves patch renames the legacy rows
-- (RosterCombatMoves S12, PetMoveNames S12) so the hotbar names match.
-- Numbers are "proposal: S12 batch 1" unless tagged. Damage sums follow the legacy S12 rows (RosterCombatMoves S12:
-- KeelShove 1.04 / 0.59 s, Bowbreaker 3.65 / 20 s, BilgeSurge 1.95 / 8.5 s, HullRoll 2.3 / 12 s, DryDock 4.7 / 30 s), so
-- an enemy caught by the usual share of a move's parts takes about today's damage per minute (owner: hold damage).
--
-- Hook, The shield: its shell is a thrown shield that always comes back. Each ricochet before it returns adds damage
-- to the catch (server op "ricochet", AbilityMechanics, batch-1 registry, approved 30 Nov). Parts tagged `bank` are the
-- fixed points the shell banks off; every bank that strikes at least one enemy counts as a ricochet, and the part
-- tagged `catch` (Ricochet throw: the shell's return down the lane; Shell game: the merged shell landing) deals its
-- share x (1 + perBank x ricochets). Per cast; zone-scoped; no hit or target cap.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- E: the shell banks off five points zigzagging down the lane (each its own disc, a ring burst on the client).
local BANK_SIDE = 10 -- studs off the lane spine (the lane half-width less 3), alternating right/left so each leg of the throw crosses the frame
local eParts = {
	-- The throw: the spinning disc's front runs the whole lane (26 x 95) in 0.45 s.
	{ token = "L-L", at = 0, damage = 0.3, sweep = { duration = 0.45 } },
}
for k = 1, 5 do
	table.insert(eParts, {
		token = "D-S",
		scale = 0.85,
		forward = 2 + 16 * k, -- 18, 34, 50, 66, 82 (outer reach 95.6: the L-L end)
		side = if k % 2 == 1 then BANK_SIDE else -BANK_SIDE,
		at = 0.09 * k - 0.02, -- the disc reaches each bank on the throw's clock (95 studs / 0.45 s)
		damage = 0.1,
		bank = true,
	})
end
-- The catch: the shell curves home and the whole return trail flares as it lands back on the caster.
table.insert(eParts, {
	token = "L-L",
	at = 0.9,
	damage = 0.3,
	catch = true,
	verbs = { { verb = "Pull", distance = 10, duration = 0.4 } }, -- dragged home in the shell's wake
})

-- Q: seven shells strike the field on a ring (45-degree-spaced around the target, then the last ahead), rebound off
-- each other and off the field edge (seven inner rebounds), and merge into one shell 30 across that lands flat on the
-- centre. Ring radii keep every disc inside the D-L field (16 + 13.6 = 29.6; 8 + 13.6 = 21.6).
local qParts = {}
for k = 1, 7 do
	local a = math.rad(22.5 + (k - 1) * 360 / 7)
	table.insert(qParts, {
		token = "D-S",
		scale = 0.85,
		anchor = "target",
		forward = math.round(16 * math.cos(a) * 100) / 100,
		side = math.round(16 * math.sin(a) * 100) / 100,
		at = 0, -- the seven strike together (one Ultimate phase, not seven)
		damage = 0.05,
		bank = true,
	})
end
for k = 1, 7 do
	local a = math.rad(74 + (k - 1) * 360 / 7)
	table.insert(qParts, {
		token = "D-S",
		scale = 0.85,
		anchor = "target",
		forward = math.round(8 * math.cos(a) * 100) / 100,
		side = math.round(8 * math.sin(a) * 100) / 100,
		at = 0.7, -- the seven rebound together (one phase)
		damage = 0.05,
		bank = true,
	})
end
table.insert(qParts, {
	token = "D-L",
	anchor = "target",
	at = 1.6,
	damage = 0.55,
	catch = true,
	verbs = { { verb = "Stun", duration = 2.0 } }, -- roster: Stun (bosses flinch and Stagger instead)
})

return {
	id = "S12",
	name = "Shellsling",
	power = "Thrown shield",
	tempo = "Standard", -- roster-1
	rarityTier = 1, -- roster-1: Tier 1 (the floor: two-hue palette plus the dark accent)
	residue = "energy",
	palette = {
		core = c(250, 252, 255), -- star white
		saturated = c(255, 150, 30), -- shell amber (Neon reads it lighter)
		dark = c(30, 52, 78), -- deep navy, from the terrapin's hull (alpha-blended haze, outline shells); not near-black
		complement = c(64, 168, 196), -- sea teal, from the scutes (amber's complement), thin secondary lines only
	},
	hook = {
		name = "The shield",
		description = "Its shell is a thrown shield that always comes back. Every ricochet off an enemy before it returns adds damage to the catch.",
	},
	rows = {
		M1 = {
			name = "Shell bash",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three shield blows; every beat has its own shape (schema). 1: a backhand, a flat amber arc fanned low.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.05, tail = 0.3, damage = 0.8, cooldown = 0.45 },
				-- 2: the rim strike, the shell's edge driven straight ahead; an upright cleave line flashes down a short lane.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.9 }, windup = 0.12, travel = 0.05, tail = 0.3, damage = 0.8, cooldown = 0.45 },
				-- 3 (finisher): the overhead slam rings like a gong (an upright gong ring 14 tall at the slam) and throws a
				-- shock disc 10 tall that rolls out across a wider fan.
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.9, sweep = { duration = 0.25 } }, -- the disc rolls out across the fan
					windup = 0.27, -- anticipation >= 25% of the beat with the 0.25 s roll
					travel = 0.06,
					tail = 0.45,
					damage = 1.15,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			name = "Ricochet throw",
			archetype = "CHAIN",
			-- The shell flies as a spinning disc with a light trail, banks off five points down the lane (each bank an
			-- upright ring burst 26 tall: the roster's 20 raised to the E minimum of 24), and curves home.
			footprint = { token = "MULTI", parts = eParts },
			windup = 0.7,
			travel = 0.05,
			tail = 0.8,
			damage = 3.65,
			cooldown = 20,
			hookOps = { { op = "ricochet", perBank = 0.2 } },
		},
		F = {
			name = "Shell slide",
			archetype = "RUSH",
			-- It drops onto its shell and rides it down the lane like a sled, sparks pouring off the rim; the spark wake
			-- detonates along the lane behind it. Push.
			footprint = { token = "L-M", sweep = { duration = 0.2 } },
			movement = { kind = "Dash", distance = 42, duration = 0.25, immune = true },
			windup = 0.45,
			travel = 0.03,
			tail = 0.8,
			damage = 1.95,
			cooldown = 8.5,
			verbs = { { verb = "Push", distance = 14 } },
		},
		R = {
			name = "Hold the line",
			archetype = "NOVA",
			-- It plants the shell edge-down. A hemisphere of force 24 tall blooms from it (Guard while it stands), then
			-- the dome bursts outward.
			footprint = { token = "D-M", sweep = { duration = 0.3 } },
			windup = 0.7,
			travel = 0.4, -- the dome stands as a guard before it bursts
			tail = 0.9,
			damage = 2.3,
			cooldown = 12,
			verbs = {
				{ verb = "Guard", duration = 2.5, radius = 22 },
				{ verb = "Push", distance = 12 },
			},
		},
		Q = {
			name = "Shell game",
			archetype = "ORBIT",
			-- It throws the shell straight up; it splits into seven that come down ricocheting off each other and off the
			-- field's edge in a storm of spinning discs 40 high, light trails weaving a cage (48 tall at the rim, the Q
			-- minimum of 45), and merge back into one shell 30 across that falls flat on the centre. Stun.
			footprint = { token = "MULTI", parts = qParts },
			reach = 40, -- the field sits ahead of the caster, follow-camera readable
			windup = 1.3,
			travel = 0.25,
			tail = 1.6,
			damage = 4.7,
			cooldown = 30,
			hookOps = { { op = "ricochet", perBank = 0.06 } },
		},
	},
	variants = {},
}
