-- S29 Whiteout: Canada lynx, Tier 3, Rapid tempo, snow white and pale gold eyes. Power: self-duplication.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S29 Whiteout").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (names unchanged).
-- Times are seconds before the Rapid class multiplies cooldown and damage by 0.7. Numbers are "proposal: S29 batch 3"
-- unless tagged; damage sums follow the legacy S29 rows (ExtendedRosterCombatMoves S29) so damage per minute holds.
--
-- Hook, afterimages: in its own snowfall it is invisible and leaves snow copies. A snow copy is a disc 5 studs across
-- that stands for 4 s; an enemy that touches one is Stunned, once per enemy per copy (server op `field` with
-- verb = "Stun" and `at`, S29's extension of batch 2 S48's `field`). There is no enemy-attack seam, so "strike a copy"
-- is built as "touch a copy" (batch 3 registry). Whiteout rake leaves three copies round its disc, False spoor two
-- along its lane, Twin blind two where the lynxes land. Vanishing pride ends with the field empty: no copies.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- A snow copy: one Stun disc per point (proposal).
local function copies(at, count, extra)
	local op = { op = "field", verb = "Stun", kind = "SnowCopy", at = at, count = count, radius = 5, lifetime = 4, every = 0.25, duration = 1.5 }
	for k, v in extra or {} do
		op[k] = v
	end
	return op
end

-- E: six claw sets cross the whole disc, one every 0.1 s, each from its own direction (turn 0, 60, ... 300 deg).
local SETS = 6
local TURNS = { 0, 180, 60, 240, 120, 300 } -- alternate sides so each set reads as a new direction
local eParts = {}
for k = 1, SETS do
	table.insert(eParts, {
		token = "D-M",
		anchor = "moveEnd",
		turn = TURNS[k],
		at = (k - 1) * 0.1,
		damage = 3.65 / SETS,
		verbs = if k == SETS then { { verb = "Slow", duration = 3 } } else nil, -- snowbound (proposal)
	})
end

-- Q: three waves of the pride, then the great lynx crossing the field (all on the target point).
local CROSS = 40 -- studs left of the target where the great lynx's lane starts
local qParts = {
	{ token = "RING", inner = 20, outer = 40, anchor = "target", at = 0, damage = 0.65 }, -- wave 1 (6) lands on the rim band
	{ token = "RING", inner = 8, outer = 28, anchor = "target", at = 0.45, damage = 0.65 }, -- wave 2 (6) lands mid-field
	{ token = "D-S", anchor = "target", at = 0.9, damage = 0.75 }, -- wave 3 (8) converges on the centre
	{
		-- The last: one lynx 40 long crosses the whole field, left to right across the camera.
		token = "L-L",
		scale = 0.85,
		anchor = "target",
		turn = 90,
		forward = -CROSS,
		side = -14, -- the far half of the field (in the turned frame -side points away from the caster), so the 40-long body reads in frame
		at = 1.35,
		sweep = { duration = 0.8 }, -- long enough for the great lynx to hold the frame
		damage = 2.6,
		verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
	},
}

return {
	id = "S29",
	name = "Whiteout",
	tempo = "Rapid", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue, world dim on E, the Q gains a second phase)
	residue = "ice",
	palette = {
		core = c(248, 250, 255), -- snow white, white-hot
		saturated = c(255, 206, 92), -- pale gold: the eyes, the identity hue
		dark = c(46, 56, 78), -- cold blue-grey (shadowed snow, alpha-blended powder, outline shells)
		complement = c(176, 196, 224), -- frost blue-grey (third accent)
	},
	hook = {
		name = "Afterimages",
		description = "In its own snowfall it is invisible and leaves snow copies. An enemy that touches a snow copy is Stunned (once per copy). Whiteout rake leaves three, False spoor two along its lane, Twin blind two where the lynxes land; each stands 4 s.",
	},
	rows = {
		M1 = {
			id = "S29RimeRake",
			name = "Rime rake",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Four claw swipes from a crouch. Each leaves three parallel frost slashes hanging in the air.
			beats = {
				-- 1: right forepaw sweeps across the front; three horizontal slashes 10 tall hang over the fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.04, tail = 0.30, damage = 0.8, cooldown = 0.5 },
				-- 2: a snow copy springs from its left and rakes crosswise; three diagonal slashes.
				{ archetype = "CLONES", footprint = { token = "F-M", scale = 0.85 }, windup = 0.12, travel = 0.05, tail = 0.30, damage = 0.8, cooldown = 0.5 },
				-- 3: it pounces onto the target and both forepaws rake down; three vertical slashes 11 tall.
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.05, tail = 0.32, damage = 0.85, cooldown = 0.5 },
				-- 4 (finisher): it rears and spins; three concentric slash arcs 14 tall stand round it.
				{ archetype = "SPIN", footprint = { token = "RING", inner = 5, outer = 20 }, windup = 0.22, travel = 0.04, tail = 0.45, damage = 1.25, cooldown = 0.65 },
			},
		},
		E = {
			id = "S29WhiteoutRake",
			name = "Whiteout rake",
			archetype = "BLINK",
			-- Snow closes in. Six sets of claw marks appear across the disc from six directions in half a second. The
			-- lynx is seen only as gold eyes between them.
			footprint = { token = "MULTI", parts = eParts },
			movement = { kind = "Blink", distance = 30, behind = 0, duration = 0.05, immune = true, immuneFor = 0.6 },
			reach = 30,
			windup = 0.6,
			travel = 0.05,
			tail = 1.0, -- counted from the last set (gate r1: 1.35 left anticipation at 20%)
			damage = 3.65,
			cooldown = 18,
			hookOps = { copies("ring", 3, { part = SETS, phase = 30 }) },
		},
		F = {
			id = "S29FalseSpoor",
			name = "False spoor",
			archetype = "CLONES",
			-- Three snow lynxes run the lane abreast. Two burst into powder clouds 14 tall. Slow.
			footprint = { token = "L-M", sweep = { duration = 0.5 } },
			windup = 0.4,
			travel = 0.05,
			tail = 0.6, -- counted from the sweep's end
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { copies("lane", 2) },
		},
		R = {
			id = "S29TwinBlind",
			name = "Twin blind",
			archetype = "CLONES",
			-- Two lynxes pounce from the fan's two edges and cross. Stun.
			footprint = { token = "F-M" },
			windup = 0.45, -- the pounce leaves the edges during the wind-up and crosses on the damaging frame
			travel = 0.08,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { copies("ring", 2, { phase = 90 }) },
		},
		Q = {
			id = "S29VanishingPride",
			name = "Vanishing pride",
			archetype = "CLONES",
			-- A blizzard closes the edges of the screen to white and the field becomes a small circle of visibility. Gold
			-- eyes open in the white: two, then six, then twenty. A pride of snow lynxes, each 12 long, pounces from all
			-- sides in three waves. The last is one lynx 40 long that crosses the whole field. The snow drops at once.
			footprint = { token = "MULTI", parts = qParts },
			reach = 45, -- the field lands on the target pack ahead of the caster (follow-camera readable)
			windup = 1.3,
			travel = 0.1,
			tail = 1.1, -- counted from the great lynx's sweep end; the snow drops 0.12 s after it and settles
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}
