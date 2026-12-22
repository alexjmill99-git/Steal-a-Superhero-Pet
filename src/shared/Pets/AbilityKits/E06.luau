-- E06 Cindermimic: macaque, Tier open (built as 4), Rapid tempo, scarlet, crimson and glitch white. Power: mimic.
-- It copies what it sees, and its copies lag behind it as red echoes.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E06 Cindermimic").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds before the Rapid class multiplies cooldown and damage by 0.7. Every number is "proposal: E06 batch 7"
-- (the roster line states only the heights noted). Decisions: D:\Roblox\SuperheroPets\ability\E06\PROGRESS.md.
--
-- Hook, Copycat: a red echo repeats each move half a second later from where the echo stands. Built on init's `shadow`
-- op (S56's always-on echo from a second point, reused as is; no new op): every row names it with its own echo point
-- (side/forward in the cast's aim frame) and placement, share 0.04 (held-damage ruling, lead 10 Dec: hook ON within +5%
-- overall and +10% per slot of hook OFF). Pet + echo = the slot budget, so each base damage is budget / 1.04.
--   M1 0.8 / 0.8 / 0.8 / 1.2 -> 0.77 / 0.77 / 0.77 / 1.15;  E 4.0 -> 3.85;  F 1.9 -> 1.83;  R 2.3 -> 2.21;  Q 5.0 -> 4.81.
-- "Its R copies the last special any teammate used" is not built: it needs a shared PetCombatManager / CastAdvisor
-- seam (lead ruling, 10 Dec: out of scope for batch 7, owner-open deviation). The R has a fixed copy behaviour instead:
-- it always performs the crossing-hands fan (SPIN F-M); the client draws a scarlet copy of the nearest teammate pet's
-- body spinning through it at 70% of the hands' height (its own body when no teammate has a mesh body), and the hook's
-- echo repeats it half a second later like every move.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The echo: share 0.04 of the part, `delay` s later, from S = casterFloor + right * side + aim * forward.
local function echo(side, forward, delay, aim)
	return { op = "shadow", side = side, forward = forward, delay = delay or 0.5, share = 0.04, aim = aim or "toward" }
end

return {
	id = "E06",
	name = "Cindermimic",
	power = "Mimic",
	tempo = "Rapid", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "energy", -- scarlet afterglow; the residue that feeds the next move is the echo itself
	palette = {
		core = c(255, 236, 236), -- glitch white, faintly warm: the Director's release light and the tear edges
		saturated = c(214, 26, 44), -- scarlet: the echoes, the palm traces
		dark = c(70, 10, 22), -- crimson-black: outlines, haze, the Q sky; never near-black
		complement = c(150, 14, 40), -- crimson: the echo's second tone, the frozen frame
	},
	hook = {
		name = "Copycat",
		description = "A red echo repeats each of its moves half a second later, from where the echo stands.",
	},
	rows = {
		M1 = {
			id = "E06PalmTrace",
			name = "Palm trace",
			archetype = "WAVE",
			reach = 27, -- design: M1 reach 22-30
			-- Four swipes (roster). Each palm swipe leaves a scarlet outline of the arm 10 tall that repeats the swipe half a
			-- second later from the echo's spot (the hook). Beats differ by token or archetype (kit loader, G6); the finisher
			-- brings every lingering arm outline in at once from several angles (CLONES).
			beats = {
				-- 1: right palm, right to left across the front fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.16, travel = 0.04, tail = 0.36, damage = 0.77, cooldown = 0.4,
					hookOps = { echo(-7, 2) } },
				-- 2: left palm, a short overhead chop down the lane.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.15 } }, windup = 0.16, travel = 0.04, tail = 0.36,
					damage = 0.77, cooldown = 0.4, hookOps = { echo(7, 2) } },
				-- 3: right backhand, left to right across a wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.87 }, windup = 0.16, travel = 0.04, tail = 0.36, damage = 0.77, cooldown = 0.4,
					hookOps = { echo(-7, 2) } },
				-- 4 (finisher): every arm outline swipes in at once from four angles (R is SPIN F-M, E CLONES L-L, Q CLONES D-XL).
				{ archetype = "CLONES", footprint = { token = "F-S", scale = 1.1, sweep = { duration = 0.18 } }, windup = 0.26, travel = 0.04, tail = 0.55,
					damage = 1.15, cooldown = 0.6, verbs = { { verb = "Push", distance = 8 } }, hookOps = { echo(-8, 0, 0.5, "stay") } },
			},
		},
		E = {
			id = "E06GlitchEcho",
			name = "Glitch Echo",
			archetype = "CLONES",
			-- One reaching strike down the lane (part 1: a scarlet copy of the macaque lunges the lane from the hand). Three red
			-- copies peel off it, each offset by a block like a broken video frame, each bigger than the last (18, 22, 26 tall),
			-- and each lands its own strike further along (parts 2-4). The echo replays every strike half a second later in
			-- crimson ("stay": the same ground).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", scale = 0.9, at = 0, damage = 0.25, sweep = { duration = 0.3 }, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "D-S", anchor = "caster", scale = 0.85, forward = 28, side = 4, at = 0.3, damage = 0.25 },
					{ token = "D-S", anchor = "caster", scale = 0.85, forward = 41, side = -4, at = 0.45, damage = 0.25 },
					{ token = "D-S", anchor = "caster", scale = 0.85, forward = 54, side = 4, at = 0.6, damage = 0.25, verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 86, -- the lane's end (the copies' discs 28/41/54 ahead, Rework 11 Dec: strike copies 28-55 ahead)
			windup = 0.65,
			travel = 0.08,
			tail = 1.3,
			damage = 3.85,
			cooldown = 18,
			hookOps = { echo(-8, -2, 0.5, "stay") },
		},
		F = {
			id = "E06TailOffset",
			name = "Tail offset",
			archetype = "BLINK",
			-- Three sideways jumps in a blink, one block at a time (scarlet frames left at each spot), and a tail sweep from
			-- the last position: a scarlet tail curl 14 tall whips round the landing spot (Push). The echo sweeps it again.
			footprint = { token = "D-S", anchor = "moveEnd" },
			movement = { kind = "Blink", distance = 16, behind = 0, duration = 0.05, immune = true, immuneFor = 0.4 },
			reach = 32,
			windup = 0.3,
			travel = 0.05,
			tail = 0.8,
			damage = 1.83,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { echo(-6, 0, 0.5, "stay") },
		},
		R = {
			id = "E06MirrorSwipe",
			name = "Mirror swipe",
			archetype = "SPIN",
			-- It watches the nearest teammate, shrugs and crosses both hands through the fan: two arm outlines 17 tall
			-- scissor across it, with a scarlet copy of the teammate (fixed copy behaviour, header) spinning through at 70% of
			-- their height. Stun. The echo repeats the swipe from the other side.
			footprint = { token = "F-M" },
			tier = "Heavy", -- Tier 4 "R gains an impact frame": the per-slot juice override (as S50)
			reach = 32,
			windup = 0.5,
			travel = 0.06,
			tail = 0.9,
			damage = 2.21,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.2 } },
			hookOps = { echo(8, 2) },
		},
		Q = {
			id = "E06ScarletRecursion",
			name = "Scarlet recursion",
			archetype = "CLONES",
			-- It reaches forward. An echo reaches from its hand, another from the echo's, each one block on, until a chain of
			-- fifty red macaques arcs over the field like a bridge 40 tall (the wind-up). The picture tears: scan lines, a
			-- frozen frame, a skip. Every echo strikes down at once (part 1, K.O. Launch). The hook's echo is the second
			-- phase: the whole bridge skips back a frame and strikes again ("stay", 0.6 s).
			footprint = { token = "D-XL", anchor = "caster", forward = 60 },
			reach = 100, -- centre 60 + the D-XL radius 40: near edge 20 ahead
			windup = 1.9,
			travel = 0.12,
			tail = 2.2,
			damage = 4.81,
			cooldown = 30,
			verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
			hookOps = { echo(0, 0, 0.6, "stay") },
		},
	},
	variants = {},
}
