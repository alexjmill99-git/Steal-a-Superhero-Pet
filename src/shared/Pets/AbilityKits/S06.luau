-- S06 Fennecho: fennec fox, Tier 1, Rapid tempo, amber and radar green. Power: radar sense and acrobatics.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S06 Fennecho").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (RosterCombatMoves S06, unprefixed) so the hotbar, cooldown display and PetMoveNames
-- (B-moves patch) still match. Times and damage are before the Rapid class multiplies cooldown and damage by 0.7.
-- Numbers are "proposal: S06 batch 1" unless tagged. Damage sums follow the legacy S06 rows times the weak-point hold
-- factor 1.1 / (1.1 + 0.9 p), p = the expected share of hits landing on a weak point (M1 and F 0.55, R 0.5, E and Q ~1),
-- so damage per minute holds at today's values (owner: hold damage).
--
-- Hook, Radar sense (server op "markBonus", AbilityMechanics): the ears ping the field. At most once every 4 s, a cast's
-- acceptance pings every enemy of the caster's zone within 40 studs; each pinged enemy carries a weak point (a Mark) for
-- 2.5 s. R's Sound map pins weak points for 6 s, E's pulse and Q's darkness for the cast. Any hit on an enemy carrying
-- this fox's weak point (manual or autonomous, `shared`) is a guaranteed critical. The ping rides to clients as
-- abilityKit.hook.ping.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- roster: "Its ears ping the field every few seconds. Pinged enemies show a glowing weak point, and hits on a weak point
-- always crit."
local RADAR = { op = "markBonus", crit = true, shared = true, ping = { every = 4, radius = 40, lifetime = 2.5 } }

-- Q: twelve strikes of the run, all landing at once when sight returns: an outer ring of eight and an inner ring of four
-- around the field centre (each a D-S 0.85, 13.6 radius; outer reach 19 + 13.6 = 32.6, inside the D-L edge + 10%).
local qParts = {
	-- Every enemy's weak point burns bright as the world goes black.
	{ token = "D-L", anchor = "target", at = 0, damage = 0.08, verbs = { { verb = "Mark", lifetime = 4 } } },
}
local STRIKES_AT = 1.35 -- the run: twelve strike flashes 0.1 s apart from +0.1, then all land at once
for k = 1, 12 do
	local outer = k <= 8
	local angle = if outer then math.rad((k - 1) * 45 + 22.5) else math.rad((k - 9) * 90)
	local r = if outer then 19 else 7
	table.insert(qParts, {
		token = "D-S",
		scale = 0.85,
		anchor = "target",
		forward = math.round(r * math.cos(angle) * 100) / 100,
		side = math.round(r * math.sin(angle) * 100) / 100,
		at = STRIKES_AT,
		damage = 0.068,
		strike = k, -- the order of the run (client: flash k at +0.1 * k)
	})
end
-- Sight returns: the whole field takes the finale with the Ultimate K.O. launch.
table.insert(qParts, {
	token = "D-L",
	anchor = "target",
	at = STRIKES_AT,
	damage = 0.104,
	verbs = { { verb = "Launch", height = 12, duration = 0.9 } },
})

return {
	id = "S06",
	name = "Fennecho",
	tempo = "Rapid", -- roster-1
	rarityTier = 1, -- roster-1: Tier 1 (the floor: two hues plus the dark accent)
	residue = "energy",
	palette = {
		core = c(255, 250, 228), -- white-hot, warm
		saturated = c(64, 255, 136), -- radar green
		dark = c(12, 52, 40), -- deep radar teal (alpha-blended haze, the radar screen, outline shells); not near-black
		complement = c(255, 170, 40), -- amber (weak points, the baton)
	},
	hook = {
		name = "Radar sense",
		description = "Its ears ping the field every few seconds. Pinged enemies show a glowing weak point, and hits on a weak point always crit.",
	},
	rows = {
		M1 = {
			id = "ForkFlick",
			name = "Ear flick",
			archetype = "BLINK",
			reach = 26, -- design: M1 reach 22-30
			-- A four-hit acrobatic string. Each hit lands on a radar ring 10 tall that shows the target's outline in green.
			beats = {
				-- 1: flip kick, a forward somersault across the front fan.
				{ archetype = "BLINK", footprint = { token = "F-S" }, windup = 0.12, travel = 0.05, tail = 0.3, damage = 0.64, cooldown = 0.42, hookOps = { RADAR } },
				-- 2: spinning heel, a full turn that sweeps the disc around the fox.
				{ archetype = "BLINK", footprint = { token = "D-S", scale = 0.85 }, windup = 0.12, travel = 0.05, tail = 0.3, damage = 0.64, cooldown = 0.42, hookOps = { RADAR } },
				-- 3: the thrown baton ricochets down a short lane and back.
				{ archetype = "RETURN", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.15, passes = 2 } }, windup = 0.22, travel = 0.04, tail = 0.32, damage = 0.68, cooldown = 0.45, hookOps = { RADAR } },
				-- 4 (finisher): a handspring that slams down on the target.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", anchor = "target" },
					reach = 26,
					windup = 0.2,
					travel = 0.06,
					tail = 0.45,
					damage = 0.94,
					cooldown = 0.58,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { RADAR },
				},
			},
		},
		E = {
			id = "TremoloBurst",
			name = "Blind fury",
			archetype = "CLONES",
			-- It closes its eyes. A radar pulse 28 tall sweeps the disc and every enemy lights up as a green wireframe (the
			-- pulse marks them). It strikes all of them in one blur, a strike line joining each to the next.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.1, verbs = { { verb = "Mark", lifetime = 2.5 } } }, -- the pulse
					{ token = "D-M", anchor = "target", at = 0.45, damage = 0.9, verbs = { { verb = "Stun", duration = 1.2 } } }, -- the blur
				},
			},
			reach = 44,
			windup = 0.8, -- eyes closed, the ears gather the pulse (anticipation >= 25%)
			travel = 0.1,
			tail = 1.0,
			damage = 2.05, -- legacy 1.18 x 3 = 3.54, x 0.58 (every blur hit lands on a weak point)
			cooldown = 18,
			hookOps = { RADAR },
		},
		F = {
			id = "SilentInterval",
			name = "Ricochet baton",
			archetype = "CHAIN",
			-- A baton bounces from enemy to enemy off invisible angles, each bounce a ring burst 12 tall, and returns to the
			-- paw. The bounces follow the lane front's arrival order (a server CHAIN jumps past the footprint, law 10).
			footprint = { token = "L-M", sweep = { duration = 0.6 } },
			windup = 0.45,
			travel = 0.05,
			tail = 0.7,
			damage = 1.31, -- legacy 1.9 x 0.69
			cooldown = 7,
			verbs = { { verb = "Push", distance = 6 } },
			hookOps = { RADAR },
		},
		R = {
			id = "Countertone",
			name = "Sound map",
			archetype = "MARK",
			-- One sharp bark. The fan turns to a dark radar screen, and weak points pin onto every enemy in it. Marks.
			footprint = { token = "F-M" },
			windup = 0.55,
			travel = 0.1,
			tail = 0.95,
			damage = 1.53, -- legacy 2.15 x 0.71
			cooldown = 11,
			verbs = { { verb = "Mark", lifetime = 6 } },
			hookOps = { RADAR },
		},
		Q = {
			id = "StandingChoir",
			name = "World on fire",
			archetype = "DOMAIN",
			-- The world goes black. Only radar remains: the field redrawn as glowing green-amber outlines, rings sweeping
			-- out from the fox 45 tall. Every enemy's weak point burns bright. The fox crosses the field in one unbroken
			-- acrobatic run, a dozen strikes, each a white flash on the black. Sight returns and every strike lands at once.
			footprint = { token = "MULTI", parts = qParts },
			reach = 46,
			windup = 1.4,
			travel = 0.05,
			tail = 1.6,
			damage = 2.67, -- legacy 2.3 x 2 = 4.6, x 0.58
			cooldown = 30,
			hookOps = { RADAR },
		},
	},
	variants = {},
}
