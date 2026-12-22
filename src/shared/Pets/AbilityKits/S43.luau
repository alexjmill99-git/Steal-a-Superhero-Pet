-- S43 Eclipsa · ocelot · Tier 3 · Rapid · corona gold and umbra black. Power: light and dark in one body.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S43 Eclipsa").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S43 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers and the atlas ocelot's cast performance: src/client/controllers/AbilitySpecies/S43.luau.
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S43) so the hotbar, cooldowns and PetMoveNames match;
-- S43 is not re-themed (the roster keeps its move names), so no B-moves patch.
--
-- Hook "Eclipse meter", built as written with baseline ops only (Phase 4 batch 3, lead-approved 1 Dec): a sun disc over
-- its head is covered a little more by each hit (gain onHit: one step per damaging part that hits; the Q's dozen claw
-- marks don't count, only its final burst, `part = 13`). At ten steps (totality) the next move spends the meter and is
-- cast in darkness: S01's `spend` + `scale` widens every placed footprint part x1.5 (radius, width, lane length; damage
-- held, no cap), so it cannot miss. The totality cast's own hits start the next eclipse ("the sun returns"). The state
-- rides to clients as abilityKit.hook.wind = { counter, before, count, need, spent, scale }; the live disc between casts
-- reads the owner's AbilityHook<caster> attribute. Studio gate fixture: Workspace WindFixture = 0 (meter empty) or 10.
--
-- Numbers: windup/travel/tail are seconds (T00 header) before the Rapid class multiplies cooldown and damage by 0.7.
-- Damage and cooldowns follow the legacy S43 rows (M1 1.02 / 0.59 s, E 2 x 1.825 / 18 s, F 2 x 0.95 / 7.8 s,
-- R 2 x 1.15 / 11.8 s, Q 4.65 / 30 s) so damage per minute holds. Every other number is "proposal: S43 batch 3".

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SPEND = { op = "spend", counter = "Eclipse", need = 10, scale = 1.5 }
local GAIN = { op = "gain", counter = "Eclipse", amount = 1, onHit = true }
local HOOK = { SPEND, GAIN }

-- Q claw marks: a dozen lanes 30 long (L-S at -15% = 13.6 wide, clipped to 30) lit across the field in one second, from
-- every direction. Each mark is placed by its centre (forward, side from the target point, in the cast's aim frame)
-- and its heading (`turn`); the lane origin is its near end, so the spec's forward/side are written in the turned frame.
local MARK_LEN = 30
local MARK_STEP = 0.085 -- seconds between marks: 12 in 0.94 s
local MARKS = {
	-- { centre forward, centre side, heading in degrees off the aim (toward the caster's right) }
	{ 6, -4, 35 }, { -10, 12, -70 }, { 16, 10, 160 }, { -4, -18, 100 },
	{ 20, -12, -20 }, { -16, -6, 60 }, { 2, 18, -135 }, { 12, -20, 200 },
	{ -18, 8, 15 }, { 8, 2, -100 }, { -6, -10, 135 }, { 18, 18, -50 },
}

local function qMark(k)
	local m = MARKS[k]
	local theta = math.rad(m[3])
	-- Lane direction and its right, in the aim frame (x = forward, y = side).
	local dx, dy = math.cos(theta), math.sin(theta)
	local rx, ry = -math.sin(theta), math.cos(theta)
	local ox, oy = m[1] - dx * MARK_LEN * 0.5, m[2] - dy * MARK_LEN * 0.5 -- near end of the mark
	return {
		token = "L-S",
		scale = 0.85,
		clip = MARK_LEN,
		anchor = "target",
		turn = m[3],
		forward = math.round((ox * dx + oy * dy) * 100) / 100,
		side = math.round((ox * rx + oy * ry) * 100) / 100,
		at = (k - 1) * MARK_STEP,
		damage = 0.04,
	}
end

local qParts = {}
for k = 1, #MARKS do
	table.insert(qParts, qMark(k))
end
-- 13: the diamond-ring flash breaks on the moon's edge and the returning light floods the field; every mark bursts.
table.insert(qParts, {
	token = "D-XL",
	anchor = "target",
	at = 1.45,
	damage = 0.52,
	verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
})

local kit = {
	id = "S43",
	name = "Eclipsa",
	power = "Light and dark in one body",
	tempo = "Rapid", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "ink", -- umbra residue; R's gold fire ring overrides it
	-- core white-hot (warm corona white), saturated corona gold, dark umbra (a deep violet-brown alpha haze and outline
	-- shells, never near-black). `complement` is the Director's world-dim tint: a dusk copper-umber, so the E and Q dims
	-- go copper (the Q's dominant light; the lead's look line) instead of indigo.
	palette = { core = c(255, 248, 226), saturated = c(255, 186, 46), dark = c(38, 24, 40), complement = c(110, 56, 36) },
	accent = c(214, 104, 56), -- third hue (Tier 3): eclipse copper, the dominant light of the Q's held peak
	hook = {
		name = "Eclipse meter",
		description = "A sun disc over its head is covered a little more by each hit. At totality its next move is cast in darkness and cannot miss: every footprint is half again as wide.",
		counters = { Eclipse = { max = 10 } },
	},
	rows = {
		M1 = {
			id = "S43EclipseClaw",
			name = "Eclipse claw",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four swipes. Each claw arc is a black crescent with a thin gold corona edge, 10 tall; four different shapes.
			beats = {
				-- 1: forehand swipe, right paw: an upright crescent sweeps right to left across the 120° fan.
				{ archetype = "WAVE", footprint = { token = "F-S", sweep = { duration = 0.12 } }, windup = 0.16, travel = 0.04, tail = 0.3, damage = 0.72, cooldown = 0.42, hookOps = HOOK },
				-- 2: backhand, left paw: the crescent leaves the paw and flies down a short lane, tilted 30°.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, clip = 26, sweep = { duration = 0.14 } }, windup = 0.16, travel = 0.04, tail = 0.3, damage = 0.72, cooldown = 0.42, hookOps = HOOK },
				-- 3: overhead chop: a crescent 11 tall chops straight down onto the target and prints a crescent.
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.17, travel = 0.05, tail = 0.32, damage = 0.76, cooldown = 0.45, hookOps = HOOK },
				-- 4 (finisher): a full spin; four crescents 14 tall wheel round the ocelot as one eclipse ring and fly out.
				{
					archetype = "SPIN",
					footprint = { token = "D-S" },
					windup = 0.22,
					travel = 0.04,
					tail = 0.45,
					damage = 1.08,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = HOOK,
				},
			},
		},
		E = {
			id = "S43CrescentFall",
			name = "Crescent fall",
			archetype = "METEOR",
			-- A black disc slides over a gold one 40 up above the target. The remaining crescent, 30 across, falls like a
			-- blade edge-first and buries itself; the crater rim and a gold seam stay lit.
			footprint = { token = "D-M", anchor = "target" },
			reach = 44,
			windup = 0.62,
			travel = 0.22,
			tail = 1.3,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = HOOK,
		},
		F = {
			id = "S43UmbraEdge",
			name = "Umbra edge",
			archetype = "RUSH",
			-- A line of shadow sweeps the lane like the edge of an eclipse crossing the ground: a curved umbra wall 14 tall
			-- with a gold limb. The ocelot runs inside it, unseen, and the lane behind it is left in shadow.
			movement = { kind = "Dash", distance = 36, duration = 0.4, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.55 } },
			reach = 95,
			windup = 0.56, -- anticipation >= 25% of the cast (the dash and the sweep both run after release)
			travel = 0.05,
			tail = 0.55,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = HOOK,
		},
		R = {
			id = "S43RingContact",
			name = "Ring contact",
			archetype = "CAGE",
			residue = "fire",
			-- A thin ring of gold fire 22 tall closes around the disc with darkness inside, then touches. Stun.
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.56,
			travel = 0.3,
			tail = 1.2,
			damage = 2.3,
			cooldown = 11.8,
			verbs = {
				{ verb = "Pull", distance = 8, duration = 0.3 }, -- dragged in as the ring closes
				{ verb = "Stun", duration = 1.6 },
			},
			hookOps = HOOK,
		},
		Q = {
			id = "S43Totality",
			name = "Totality",
			archetype = "SKY",
			-- A black moon slides across the sun; the light goes copper, then out. The corona flares around the black disc
			-- and the field is dark except for two gold eyes. Claw marks light up across the field in gold, a dozen in a
			-- second, from every direction, each 30 long. The diamond-ring flash breaks on the moon's edge and every mark
			-- bursts in the returning light (second phase, Tier 3).
			footprint = { token = "MULTI", parts = qParts },
			reach = 45, -- the field lands around the target pack, ahead of the caster (follow-camera readable)
			windup = 1.4,
			travel = 0.1,
			tail = 2.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = { SPEND, { op = "gain", counter = "Eclipse", amount = 1, onHit = true, part = 13 } },
		},
	},
	variants = {},
}

return kit
