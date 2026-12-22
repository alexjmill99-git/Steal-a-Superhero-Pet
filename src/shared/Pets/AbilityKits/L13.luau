-- L13 Silverglass (was Winterglass): snowy owl, Tier 4, Heavy tempo, mirror silver and cold blue. Power: mirror magic.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("L13 Silverglass").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- is "proposal: L13, batch 3" unless tagged. Damage sums are S50's Tier 4 Heavy totals x 0.72: the mirrors add
-- reflected strikes on top (numbers.md shows damage per minute at 0, 6 and 12 live mirrors).
--
-- Hook, Mirrors (server op `mirror`, batch-3 registry, owner L13, lead approved 1 Dec): Hall of mirrors hangs six
-- mirrors round its disc, Through the glass leaves one where it steps in and one where it bursts out, and Shattered
-- world leaves its twelve shards, each for 8 s (baseline `plant at="ring"` and the op's `plant = "move"`). Every later
-- damaging part of every move also leaves from every live mirror at 0.06 of its damage (a lane or fan re-aimed from the
-- mirror at the part's centre, a disc landing where it lands); the M1 rakes leave from the nearest mirror only, at 0.4.
-- Through the glass steps out of the live mirror nearest the target when one is within its blink.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local MIRROR_LIFE = 8 -- roster: "hangs floating mirrors around the field for 8 s"
local MIRROR_RADIUS = 8 -- proposal: a mirror's floor disc (sigil and hook objects only; reflections use the part's own shape)
local SHARE = 0.06 -- proposal: each live mirror re-casts a part at 0.06 of its damage (about 8 live on average: numbers.md)
local REFLECT = { op = "mirror", kind = "Mirror", share = SHARE } -- the hook: attacks leave through every mirror at once
local NEAREST = { op = "mirror", kind = "Mirror", share = 0.4, from = "nearest", range = 60 } -- M1: its reflection in the nearest mirror

local QRING = 36 -- studs from the Q centre to each shard (shards 46 tall; L-S 0.85 lanes, 42.5 long, run through the centre)

return {
	id = "L13",
	name = "Silverglass",
	tempo = "Heavy", -- roster-2
	rarityTier = 4, -- roster-2: Tier 4 (Q changes the sky, R gains an impact frame, residue feeds the next move)
	residue = "ice", -- silver glass flakes (closest package-5 residue style)
	palette = {
		core = c(240, 246, 255), -- white-hot glass edge
		saturated = c(112, 150, 236), -- cold cobalt blue facets
		dark = c(22, 26, 44), -- black glass
		complement = c(196, 206, 222), -- mirror silver
	},
	hook = {
		name = "Mirrors",
		description = "It hangs floating mirrors around the field for 8 s. It can step out of any mirror, and its attacks leave through every mirror at once.",
		counters = {},
		mirrorLifetime = MIRROR_LIFE,
		mirrorShare = SHARE,
	},
	rows = {
		M1 = {
			id = "L13GlassGaze",
			name = "Reflected strike",
			archetype = "CLONES",
			reach = 28, -- design: M1 reach 22-30
			-- Three talon rakes. Its reflection in the nearest live mirror makes the same strike from the mirror's side.
			-- Every beat has its own token or archetype (Combos rule, G6).
			beats = {
				-- 1: right talon rake, wing raised: three silver crescents 9 tall across a short fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1, turn = 12 }, windup = 0.12, travel = 0.05, tail = 0.36, damage = 0.68, cooldown = 0.45, hookOps = { NEAREST } },
				-- 2: left talon lunge: two black-glass afterimage owls rake the lane from both flanks.
				{ archetype = "CLONES", footprint = { token = "L-S", scale = 0.85 }, windup = 0.12, travel = 0.05, tail = 0.36, damage = 0.68, cooldown = 0.45, hookOps = { NEAREST } },
				-- 3 (finisher): a 14-tall hand mirror snaps up at the flank; the owl and its reflection rake together.
				{
					archetype = "CLONES",
					footprint = { token = "F-M" },
					windup = 0.20,
					travel = 0.05,
					tail = 0.45,
					damage = 1.08,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { NEAREST },
				},
			},
		},
		E = {
			id = "L13WinterglassFall",
			name = "Hall of mirrors",
			archetype = "BEAM",
			-- Six mirrors 16 tall ring the disc. The owl rises and one beam from its eyes enters the first and bounces between
			-- all six, drawing a star through the last half of the wind-up; the star closes at release, the disc is struck and a
			-- reflected column 28 tall rises from the star's centre (release peaks at once: law 6).
			footprint = { token = "D-M", anchor = "target" },
			reach = 44,
			windup = 0.9,
			travel = 0.05,
			tail = 1.3,
			damage = 2.6,
			cooldown = 18,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = {
				-- phase 30: no mirror stands on the camera-to-centre line (mirrors at 30, 90, ..., 330 degrees from the aim)
				{ op = "plant", kind = "Mirror", at = "ring", count = 6, ringRadius = 20, phase = 30, lifetime = MIRROR_LIFE, radius = MIRROR_RADIUS },
				REFLECT,
			},
		},
		F = {
			id = "L13ShutterSweep",
			name = "Through the glass",
			archetype = "BLINK",
			-- It steps into a mirror and bursts out of another behind the pack (or out of the live mirror whose line crosses the
			-- pack) in a spray of shards that tears back through the pack toward where it stepped in.
			movement = { kind = "Blink", distance = 40, behind = 6, duration = 0.05, start = 0, immune = true, immuneFor = 0.35 },
			footprint = { token = "L-M" }, -- the line through the glass, from where it steps in, through the pack, past the exit
			windup = 0.30,
			travel = 0.05,
			tail = 0.7,
			damage = 1.37,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = {
				{ op = "mirror", kind = "Mirror", share = SHARE, exit = true, plant = "move", lifetime = MIRROR_LIFE, radius = MIRROR_RADIUS },
			},
		},
		R = {
			id = "L13PolarAperture",
			name = "Trapped",
			archetype = "CAGE",
			-- A mirror falls flat over the pack and folds up into a mirror box; the pack is seen inside, pounding on the glass.
			-- Stun. It shatters.
			footprint = { token = "D-S", anchor = "target" },
			reach = 40,
			-- Tier 4 "R gains an impact frame": the row tier plays the Heavy stack (S50 convention).
			tier = "Heavy",
			windup = 0.50, -- the slab falls through the last 0.3 s of the wind-up
			travel = 0.08,
			tail = 1.2,
			damage = 1.66,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.6 } },
			hookOps = { REFLECT },
		},
		Q = {
			id = "L13FullOcclusion",
			name = "Shattered world",
			archetype = "TIME",
			-- A mirror wall 50 tall stands beyond the pack and a crack runs across it. It breaks into a dozen shards 46 tall
			-- that drift into a ring round the pack, an owl striking in every one. The shards slam together over the centre and
			-- the damage from every reflection lands at once. The sky turns to black glass (Tier 4).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.2 }, -- the wall cracks and breaks over the pack
					{ token = "D-XL", anchor = "target", at = 0.85, damage = 0.3 }, -- every owl strikes in its shard
					{ token = "D-L", anchor = "target", at = 1.45, damage = 0.5, verbs = { { verb = "Launch", height = 14, duration = 1.0 } } }, -- the slam
				},
			},
			reach = 45, -- the shards ring the target pack, ahead of the caster (follow-camera readable)
			windup = 1.35,
			travel = 0.1,
			tail = 1.8,
			damage = 3.35,
			cooldown = 30,
			hookOps = {
				-- the twelve shards (phase 15: none on the camera-to-centre line); they hang as mirrors for 8 s after the slam
				{ op = "plant", kind = "Mirror", at = "ring", count = 12, ringRadius = QRING, phase = 15, lifetime = MIRROR_LIFE, radius = MIRROR_RADIUS, part = 1 },
				-- the slam: every live mirror (its own twelve included) strikes a lane from the mirror into the centre
				{ op = "mirror", kind = "Mirror", share = 0.1, own = true, token = { token = "L-S", scale = 0.85 }, part = 3 },
			},
		},
	},
	variants = {},
}
