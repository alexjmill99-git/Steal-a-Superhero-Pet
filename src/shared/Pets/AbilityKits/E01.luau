-- E01 Hollowhoof: horse, Tier open (built as 4), Heavy tempo, coal black, foxfire green and lantern orange.
-- Power: headless rider. A hollow-collared horse whose floating jack-o'-lantern head fights apart from its body.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E01 Hollowhoof").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4. Every
-- number is "proposal: E01 batch 7" (the roster line states only the heights and sizes noted). Decisions:
-- D:\Roblox\SuperheroPets\ability\E01\PROGRESS.md ("Decisions").
--
-- Hook, Two bodies (server op "lantern", AbilityMechanics/Ops/lantern.luau, lead-approved 10 Dec): the horse and the
-- lantern strike from different places. Each row names where its lantern floats this cast (`at`, caster frame) and
-- which parts the lantern delivers; those parts are re-anchored on the lantern (discs centred on it, lanes starting
-- from it). An enemy inside the foxfire corridor between the horse and the lantern (10 wide) takes the lantern part's
-- hit again at 0.18 of it (share 0.18, Studio 11 Dec DPM fixture: 0.5 ran F +26%, R +14%, overall +8.5%) and is Slowed 3 s. Clients read abilityKit.hook.lantern.
-- Hold damage (lead condition, 10 Dec): the corridor is budgeted inside each row. With half a typical pack in the
-- corridor, the row's expected damage is d x (1 + 0.5 x 0.5 x lanternShare), so each row's damage is the roster-band
-- value (L04's Heavy sums: M1 finisher 1.5, E 3.65, F 1.9, R 2.3, Q 4.65) divided by that factor. The 200-cast
-- fixture DPM before/after is measured in the Studio phase (Decisions, "Damage budget").

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local CORRIDOR = { width = 10, share = 0.18, slow = 3 }
local function lantern(at, parts, extra)
	local op = { op = "lantern", at = at, parts = parts, width = CORRIDOR.width, share = CORRIDOR.share, slow = CORRIDOR.slow }
	for key, value in extra or {} do
		op[key] = value
	end
	return op
end

return {
	id = "E01",
	name = "Hollowhoof",
	power = "Headless rider",
	tempo = "Heavy", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "fire", -- foxfire scorch and embers
	palette = {
		core = c(214, 255, 150), -- pale foxfire: the Director's release light and cores (not pure white: the E02 lesson)
		saturated = c(62, 110, 22), -- foxfire green, deep enough that the Director's ring and light never outshine the move on a lime floor (Studio 11 Dec; the client's art keeps the bright yellow-green flame)
		dark = c(52, 58, 46), -- coal: outline shells, smoke, haze; never near-black
		complement = c(255, 132, 24), -- lantern (pumpkin) orange
	},
	hook = {
		name = "Two bodies",
		description = "The horse and its lantern head strike from different places. Enemies caught between them take both hits and are Slowed by foxfire.",
		lantern = CORRIDOR,
	},
	rows = {
		M1 = {
			id = "E01EmberHoof",
			name = "Ember hoof",
			archetype = "STAMP",
			reach = 26, -- design: M1 reach 22-30
			-- Three stamps (roster). Each throws a horseshoe-shaped front of green fire 11 tall. Beat 1 throws the front
			-- across the 140 degree fan, beat 2 straight down the short lane, and on the finisher the lantern swings round
			-- the right flank and bites (its part is struck from the lantern, 18 ahead and 9 right). Beats differ by token
			-- (kit loader, ruling G6).
			beats = {
				{ archetype = "STAMP", footprint = { token = "F-M", scale = 0.85 }, windup = 0.14, travel = 0.06, tail = 0.36, damage = 0.95, cooldown = 0.45 },
				{ archetype = "STAMP", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.18 } }, windup = 0.14, travel = 0.06, tail = 0.36, damage = 0.95, cooldown = 0.45 },
				{
					archetype = "STAMP", -- the finisher (MULTI: no archetype + token repeat with beats 1-2, law 4)
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "F-M", scale = 0.85, at = 0, damage = 0.6, verbs = { { verb = "Push", distance = 8 } } },
							-- the lantern's bite (re-anchored on the lantern by the op)
							{ token = "D-S", scale = 0.85, forward = 18, side = 9, at = 0.12, damage = 0.4 },
						},
					},
					windup = 0.24, -- stage law: anticipation >= 25% of the beat
					travel = 0.06,
					tail = 0.55,
					damage = 1.36, -- 1.5 / (1 + 0.25 x 0.4): the corridor budget
					cooldown = 0.62,
					hookOps = { lantern({ forward = 18, side = 9, height = 5 }, { 2 }) },
				},
			},
		},
		E = {
			id = "E01LanternStampede",
			name = "Lantern Stampede",
			archetype = "RUSH",
			-- It rears and charges 60 down the lane. A dozen spectral horses in green flame gallop the lane beside it, hoof
			-- fronts landing in waves 20 tall (parts 1 and 2). The lantern flies ahead laughing and lands at the lane's far
			-- end (part 3, struck from the lantern 82 ahead); the corridor runs from the horse's stop to the lantern.
			movement = { kind = "Dash", distance = 60, duration = 0.4, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.45, sweep = { duration = 0.4 } },
					{ token = "L-L", at = 0.3, damage = 0.3, sweep = { duration = 0.45 }, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
					{ token = "D-S", scale = 0.8, forward = 82, at = 0.55, damage = 0.25, verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 95,
			windup = 0.7,
			travel = 0.05,
			tail = 1.3,
			damage = 3.44, -- 3.65 / (1 + 0.25 x 0.25)
			cooldown = 18,
			hookOps = { lantern({ forward = 82, side = 0, height = 9 }, { 3 }) },
		},
		F = {
			id = "E01HollowCollar",
			name = "Hollow collar",
			archetype = "VORTEX",
			-- It lowers the empty collar at the pack: green wisps and the enemies near it are drawn toward the hole (part
			-- 1, Pull to the disc's centre 12 ahead). The lantern hangs beyond the pack, 38 ahead, and bites as they arrive
			-- (part 2, struck from the lantern), so the pulled pack sits in the corridor.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", forward = 12, at = 0, damage = 0.6, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-S", scale = 0.6, forward = 38, at = 0.45, damage = 0.4 },
				},
			},
			reach = 48,
			windup = 0.4,
			travel = 0.05,
			tail = 0.9,
			damage = 1.73, -- 1.9 / (1 + 0.25 x 0.4)
			cooldown = 7.8,
			hookOps = { lantern({ forward = 38, side = 0, height = 7 }, { 2 }) },
		},
		R = {
			id = "E01LanternReins",
			name = "Lantern reins",
			archetype = "RETURN",
			-- The lantern swings out on a chain of green fire through a wide arc, 16 tall (part 1, the arc sweeps the fan),
			-- and is reined back (part 2: a lane from the lantern at the arc's end, 30 ahead and 24 left, to the horse).
			-- The chain is the corridor.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.5, sweep = { duration = 0.55 } },
					{ token = "L-S", scale = 0.85, at = 0.75, damage = 0.5, sweep = { duration = 0.3 }, verbs = { { verb = "Pull", distance = 10, duration = 0.4 } } },
				},
			},
			reach = 50,
			windup = 0.5,
			travel = 0.05,
			tail = 1.0,
			damage = 2.04, -- 2.3 / (1 + 0.25 x 0.5)
			cooldown = 11.8,
			hookOps = { lantern({ forward = 30, side = -24, height = 14 }, { 2 }, { aim = "caster" }) },
		},
		Q = {
			id = "E01MidnightCavalcade",
			name = "Midnight Cavalcade",
			archetype = "WAVE",
			-- Night falls with a green moon. The horse rears; the lantern grows to 30 across and rises over the lane like a
			-- second moon, its grin opening. A headless rider of smoke 45 tall forms on a spectral horse with a pumpkin
			-- under its arm and throws the pumpkin down the lane (part 1, Stun). Fire pours from the lantern's mouth after
			-- it (part 2, struck from the lantern 78 ahead), and a hundred ghost hooves follow (part 3, K.O. Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", at = 0, damage = 0.35, sweep = { duration = 0.6 }, verbs = { { verb = "Stun", duration = 1.5 } } },
					{ token = "D-L", forward = 78, side = -8, at = 0.35, damage = 0.3 },
					{
						token = "L-XL",
						at = 0.85,
						damage = 0.35,
						sweep = { duration = 0.8 },
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 130,
			windup = 1.6,
			travel = 0.05,
			tail = 2.2,
			damage = 4.33, -- 4.65 / (1 + 0.25 x 0.3)
			cooldown = 30,
			hookOps = { lantern({ forward = 78, side = -14, height = 17 }, { 2 }) },
		},
	},
	variants = {},
}
