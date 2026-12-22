-- S07 Switchstep (tokay gecko), pet ability overhaul Phase 4 batch 1. Its presence migrates S07.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S07 Switchstep"):
--   Tier 1 · Rapid · portal teal and orange · Power: Portals and teleporting · Hook: Paired doors.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: S07 batch 1" for the owner's batch review.
--
-- Hook "Paired doors" (server ops `plant at="pairs"` and `relay`, batch-1 registry, owner S07): E, F, R and Q open
-- linked door pairs, teal and orange, that stay 5 s. Every damaging part of every move that covers a live door's floor
-- point leaves its paired door too: a D-S disc of the door's radius at the pair for half the part's damage (one hop,
-- no cap, the caster's current zone only). F's swap carries the enemy pack through its own pair (relay carry).
-- Lead decisions (30 Nov), built differently from the kit line: (1) the M1 slap's slot pair is drawn and closes with
-- the beat; only E/F/R/Q plant 5 s doors, and M1 still relays through live doors. (2) Every move's attacks relay;
-- enemies pass through doors only when F carries them (no walk-in teleport). (3) E is a real 0.7 s Dash through the
-- zigzag ending at the far end (Dash, not Blink: a Blink lands on the nearest target, and the kit ends the spool at the
-- far end), F a real Blink onto the pack, R a real Dive 24 high (into the floor door, down out of the sky door), Q has
-- no server move (the star run is drawn as a transit streak; the caster stays outside the field). Only the pet, on its
-- own casts, is hidden while "inside a portal"; the avatar stays visible under a portal flash and smear.
--
-- Rig (cloud): SwitchstepRig, skinned body-plan (BodyPlanPose profile "sprawler"), bones Body, Chest, Front{L,R},
-- FrontLower{L,R}, FrontPaw{L,R}, PalmL, CastOrigin, Head, PortraitAim, Hind{L,R}, HindLower{L,R}, HindPaw{L,R},
-- Tail1-4, TailTip, Label, GroundFX.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local DOOR_LIFE = 5 -- roster: the doors stay 5 s
local DOOR_RADIUS = 7 -- proposal: a door's floor disc (a 14-wide standing oval); also its relay exit disc
local RELAY = { op = "relay", kind = "Door", share = 0.5 } -- the hook: anything entering one door leaves the other

-- A door: { anchor, forward, side, lift?, stand? } (stand: "up" a standing oval, "floor" flat on the floor, "sky" flat
-- overhead at `lift`). Each pair is { teal, orange }.
local function pairs_(list, radius)
	return { op = "plant", kind = "Door", at = "pairs", pairs = list, lifetime = DOOR_LIFE, radius = radius or DOOR_RADIUS }
end

-- ── Q geometry: four corner doors on the 45° diagonals of the D-L field, and twelve star crossings between them ──
local CORNER_R = 22 -- proposal: corner doors 22 studs from the field centre, inside the 30-radius crater
local D = CORNER_R / math.sqrt(2)
-- (forward, side) from the field centre; side is toward the caster's right.
local CORNERS = { { D, -D }, { D, D }, { -D, D }, { -D, -D } } -- 1 front-left, 2 front-right, 3 back-right, 4 back-left
local STAR = { { 4, 2 }, { 2, 1 }, { 1, 3 }, { 3, 4 }, { 4, 1 }, { 1, 2 }, { 2, 3 }, { 3, 1 }, { 1, 4 }, { 4, 3 }, { 3, 2 }, { 2, 4 } }
local CUT_TIME = 0.0833 -- a dozen crossings in a second
local CUT_SHARE = 0.04
-- The field sits a fixed 34 studs ahead of the caster along its aim (not on the nearest enemy), so the caster always
-- stands outside the crater (near edge 4 studs ahead) and the follow camera frames the whole field.
local FIELD = 34

local function starCut(i)
	local a, b = CORNERS[STAR[i][1]], CORNERS[STAR[i][2]]
	local df, ds = b[1] - a[1], b[2] - a[2]
	local length = math.sqrt(df * df + ds * ds)
	local uf, us = df / length, ds / length
	local diagonal = length > CORNER_R * 1.6
	local scale = if diagonal then 0.9 else 0.85 -- L-S 50 long: 45 on a diagonal (44), 42.5 on a side (31)
	local laneLength = 50 * scale
	local overshoot = (laneLength - length) / 2
	local of, os = FIELD + a[1] - uf * overshoot, a[2] - us * overshoot -- the lane's near end, caster frame
	-- Footprint offsets apply in the turned frame (FootprintTokens placeOne): project onto the cut's own axes.
	local forward = of * uf + os * us
	local side = -of * us + os * uf
	return {
		token = "L-S",
		scale = scale,
		anchor = "caster",
		turn = math.deg(math.atan2(us, uf)),
		forward = forward,
		side = side,
		at = (i - 1) * CUT_TIME,
		damage = CUT_SHARE,
		cut = i,
	}
end

local qParts = {}
for i = 1, #STAR do
	table.insert(qParts, starCut(i))
end
-- The house falls through the sky door after the run and the skid: crater radius 30, studs up.
table.insert(qParts, { token = "D-L", anchor = "caster", forward = FIELD, at = 1.9, damage = 0.52, verbs = { { verb = "Launch", height = 20, duration = 1.0 } } })

local function corner(i)
	return { anchor = "caster", forward = FIELD + CORNERS[i][1], side = CORNERS[i][2], stand = "up" }
end

local kit = {
	id = "S07",
	name = "Switchstep",
	power = "Portals and teleporting",
	tempo = "Rapid",
	residue = "energy", -- portal light left on the floor (package 5 residue style)
	rarityTier = 1,
	-- core: white with a teal cast; saturated: portal teal; dark: deep teal (alpha haze and outline shells);
	-- complement: portal orange (the paired door, and the Director's dim tint). accent: orange, the second hue.
	palette = { core = c(236, 255, 250), saturated = c(24, 222, 204), dark = c(10, 38, 50), complement = c(255, 132, 28), accent = c(255, 150, 46) },
	hook = {
		name = "Paired doors",
		description = "Its moves open portals in pairs, teal and orange, that stay for 5 s. Anything entering one leaves the other, including its own attacks.",
		counters = {},
		doorLifetime = DOOR_LIFE,
		doorRadius = DOOR_RADIUS,
	},
	rows = {
		M1 = {
			name = "Pad sweep",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22–30
			-- Four palm slaps. Each opens a slot in the air at the hand and the other hand strikes out of a matching slot
			-- 15 studs away, 10 tall (finisher: both palms, 14). Every beat has its own token or archetype (Combos rule).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9, turn = -15 }, windup = 0.13, travel = 0.04, tail = 0.33, damage = 1.0, cooldown = 0.42, hookOps = { RELAY } },
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.13, travel = 0.05, tail = 0.33, damage = 1.0, cooldown = 0.42, hookOps = { RELAY } },
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.06, tail = 0.34, damage = 1.05, cooldown = 0.42, hookOps = { RELAY } },
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.9 },
					windup = 0.22,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { RELAY },
				},
			},
		},
		E = {
			name = "Switchback spool",
			archetype = "BLINK",
			-- Six portals 26 tall open down the lane in the wind-up. It zigzags through them, in one and out the next, each
			-- exit a burst 20 tall, and ends at the far end. The cut it leaves follows it down the lane.
			movement = { kind = "Dash", distance = 86, duration = 0.7, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = -0.75, damage = 0.34, sweep = { duration = 0.6 } },
					{ token = "D-S", scale = 0.55, forward = 30, side = 7, at = -0.615, damage = 0.18 },
					{ token = "D-S", scale = 0.55, forward = 62, side = 7, at = -0.42, damage = 0.18 },
					{ token = "D-S", scale = 0.7, anchor = "moveEnd", at = 0, damage = 0.30, verbs = { { verb = "Launch", height = 12, duration = 0.8 } } },
				},
			},
			reach = 95,
			windup = 0.9,
			travel = 0.05,
			tail = 1.75,
			damage = 4.0,
			hookOps = {
				pairs_({
					{ { anchor = "caster", forward = 6, side = 0, stand = "up" }, { anchor = "caster", forward = 30, side = 7, stand = "up" } },
					{ { anchor = "caster", forward = 40, side = -7, stand = "up" }, { anchor = "caster", forward = 62, side = 7, stand = "up" } },
					{ { anchor = "caster", forward = 72, side = -7, stand = "up" }, { anchor = "moveEnd", forward = 0, side = 0, stand = "up" } },
				}),
				RELAY,
			},
		},
		F = {
			name = "Swap print",
			archetype = "BLINK",
			-- A teal door under the caster and an orange door under the pack. It trades places with the enemy pack: it
			-- arrives at the pack with a ring burst, the pack falls out of the teal door where it stood, with a second.
			movement = { kind = "Blink", distance = 34, behind = 0, duration = 0.05, start = 0, immune = true, immuneFor = 0.3 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "moveEnd", at = 0, damage = 0.5 },
					{ token = "D-S", scale = 0.85, anchor = "caster", at = 0.15, damage = 0.5 },
				},
			},
			reach = 34,
			windup = 0.32,
			travel = 0.03,
			tail = 0.55,
			damage = 1.6,
			hookOps = {
				pairs_({ { { anchor = "caster", forward = 0, side = 0, stand = "up" }, { anchor = "moveEnd", forward = 0, side = 0, stand = "up" } } }),
				{ op = "relay", kind = "Door", own = true, carry = true, share = 0, radius = 16, part = 1 }, -- the swap
				RELAY,
			},
		},
		R = {
			name = "Upside step",
			archetype = "STAMP",
			-- A small portal opens in the floor just ahead of the caster and another 24 studs overhead. The gecko steps into the floor and comes down from
			-- the sky feet first down a 24-tall transit column; the landing launches.
			movement = { kind = "Dive", distance = 30, height = 24, duration = 0.55, start = -0.25, immune = true },
			footprint = { token = "D-M", anchor = "moveEnd" },
			windup = 0.45,
			travel = 0.0,
			tail = 0.9,
			damage = 1.7,
			verbs = { { verb = "Launch", height = 16, duration = 0.9 } },
			hookOps = {
				pairs_({ { { anchor = "caster", forward = 6, side = 0, stand = "floor" }, { anchor = "moveEnd", forward = 0, side = 0, lift = 24, stand = "sky" } } }),
				RELAY,
			},
		},
		Q = {
			name = "Four-corner transit",
			archetype = "METEOR",
			-- Four portals 20 tall open at the field's corners and a fifth, 50 across, overhead. The gecko runs a star
			-- between the four, a dozen crossings in a second, every pass a cut. It skids to a stop outside and looks up.
			-- A studs-up brick the size of a house falls through the big one. Crater radius 30.
			footprint = { token = "MULTI", parts = qParts },
			reach = 70,
			windup = 1.2,
			travel = 0.05,
			tail = 1.5,
			damage = 4.4,
			hookOps = {
				pairs_({ { corner(4), corner(2) }, { corner(3), corner(1) } }),
				RELAY,
			},
		},
	},
	variants = {},
}

kit.qCorners = CORNERS -- client geometry (corner doors, star run), relative to the field centre
kit.qField = FIELD
kit.qStar = STAR

return kit
