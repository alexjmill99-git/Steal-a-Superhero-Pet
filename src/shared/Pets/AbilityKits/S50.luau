-- S50 Sevenbell: wapiti, Tier 4, Heavy tempo, storm blue and hammer bronze. Power: thunder weapon.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S50 Sevenbell").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S50 pilot" unless tagged; damage sums follow the legacy S50 rows
-- (ExtendedRosterCombatMoves S50) so damage per minute holds at today's values.
--
-- Hook, the worthy weapon: the hammer answers from the sky on every cast. Where it lies (driven into the
-- floor by Call it down, and dropped in the middle by God of thunder) lightning strikes it once a second
-- for as long as it lies there: a real Burn field (tick clamps at 1 s, AbilityMechanics/Verbs LIMITS).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local TOLL = 0.3 -- seconds between the Q's seven bolts, one per toll of the great bell
local RING = 26 -- studs from the Q centre (the target point) to each Q bolt centre (outer reach 26 + 13.6 = 39.6, the D-XL edge)

local function qBolt(k)
	-- Seven bolts on the ring, the first straight ahead, then clockwise from above (toward the caster's right).
	local angle = math.rad((k - 1) * 360 / 7)
	return {
		token = "D-S",
		scale = 0.85,
		anchor = "target",
		forward = math.round(RING * math.cos(angle) * 100) / 100,
		side = math.round(RING * math.sin(angle) * 100) / 100,
		at = (k - 1) * TOLL,
		damage = 0.075,
	}
end

local qParts = {}
for k = 1, 7 do
	table.insert(qParts, qBolt(k))
end
-- The eighth: the hammer comes down in the middle and the cloud tears open above it.
table.insert(qParts, {
	token = "D-XL",
	anchor = "target",
	at = 7 * TOLL + 0.15,
	damage = 0.475,
	verbs = {
		{ verb = "Launch", height = 12, duration = 0.9 }, -- design: Ultimate K.O. launch; bosses flinch
		{ verb = "Burn", duration = 5, tick = 1, damage = 0.1, footprint = { token = "D-S", scale = 0.85 } }, -- hook
	},
})

return {
	id = "S50",
	name = "Sevenbell",
	tempo = "Heavy", -- roster-3
	rarityTier = 4, -- roster-3: Tier 4 (Q changes the sky, residue feeds the next move)
	residue = "electric",
	palette = {
		core = c(236, 246, 255), -- white-hot bolt core
		saturated = c(58, 138, 255), -- storm blue
		dark = c(20, 24, 46), -- thunderhead navy (alpha-blended cloud, outline shells)
		complement = c(214, 152, 74), -- hammer bronze
	},
	hook = {
		name = "The worthy weapon",
		description = "A bell-headed bronze hammer answers from the sky for every cast. Call it down drives it into the floor and God of thunder drops it in the middle of the field; wherever it lies, lightning strikes it once a second (a Burn field) until it flies home.",
	},
	rows = {
		M1 = {
			id = "S50CrownNote",
			name = "Hammer swing",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three swings of the hammer held in the antlers. Each rings and throws a blue arc 12 tall.
			beats = {
				-- 1: forehand sweep, right to left, a flat arc fanned low across the front.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.15 }, windup = 0.12, travel = 0.05, tail = 0.30, damage = 0.95, cooldown = 0.45 },
				-- 2: backhand sweep, left to right, a wider arc.
				{ archetype = "WAVE", footprint = { token = "F-M" }, windup = 0.12, travel = 0.05, tail = 0.30, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): overhead chop; the vertical arc flies down a short lane, 15 tall.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.3 } },
					windup = 0.20,
					travel = 0.04,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S50SevenbellToll",
			name = "Hammer throw",
			archetype = "RETURN",
			-- The hammer spins down the lane in a lightning helix, is struck at the turn and tears back.
			footprint = { token = "L-L", sweep = { duration = 0.5, passes = 2 } },
			windup = 0.45,
			travel = 0.05,
			tail = 0.7,
			damage = 3.6,
			cooldown = 18,
			verbs = { { verb = "Pull", distance = 12, duration = 0.4 } }, -- dragged home in the hammer's wake
		},
		F = {
			id = "S50PartialPeal",
			name = "Call it down",
			archetype = "PILLAR",
			-- It lifts the hammer; one bolt 40 tall comes straight down through it into the floor. Stun.
			footprint = { token = "D-S", anchor = "target" },
			reach = 44,
			windup = 0.30,
			travel = 0.08,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			verbs = {
				{ verb = "Stun", duration = 1.5 },
				{ verb = "Burn", duration = 4, tick = 1, damage = 0.12, footprint = { token = "D-S", scale = 0.85 } }, -- hook
			},
		},
		R = {
			id = "S50OvertoneLadder",
			name = "Thunder ring",
			archetype = "NOVA",
			-- It strikes the floor; a ring of seven bolts walks outward in an expanding circle.
			footprint = { token = "D-M", sweep = { duration = 0.6 } },
			-- Tier 4 "R gains an impact frame": the kit schema's per-slot juice override is the row tier, so R
			-- plays the Heavy stack (2-frame impact frame, plus Heavy dim, shake, rings and debris).
			tier = "Heavy",
			windup = 0.40,
			travel = 0.05,
			tail = 0.8,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 10 } },
		},
		Q = {
			id = "S50SeventhInterval",
			name = "God of thunder",
			archetype = "SKY",
			-- Thunderheads blacken the sky, the elk rises and spins the hammer into a disc of light, seven bolts
			-- strike a ring one per toll, and the hammer comes down in the middle with the eighth.
			footprint = { token = "MULTI", parts = qParts },
			reach = 45, -- the ring lands around the target pack, ahead of the caster (follow-camera readable)
			windup = 1.35,
			travel = 0.1,
			tail = 1.6,
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}
