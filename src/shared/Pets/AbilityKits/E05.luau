-- E05 Nullcrow: crow, Tier open (built as 4), Standard tempo, charcoal, slate and pale pinlight.
-- Power: Nullification. Its shadow cancels powers, colour and light.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("E05 Nullcrow").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds; Standard tempo leaves cooldown and damage as written. Every number is "proposal: E05 batch 7"
-- (the roster line states none except the heights and sizes noted). Decisions:
-- D:\Roblox\SuperheroPets\ability\E05\PROGRESS.md ("Decisions").
--
-- Hook, Null zones (server op "nullzone", AbilityMechanics/Ops/nullzone.luau, approved by the batch 7 lead 10 Dec): every
-- damaging part of a move leaves a grey zone over its own footprint for 5 s. A field mob inside a live zone has its next
-- wind-up delayed (enemy.readyAt pushed later by `delay`, once per enemy cast cycle, scramble's pattern); a guardian takes
-- only the boss Stagger. "Cannot use special attacks" is not built (lead ruling 10 Dec: suppressing enemy specials is out
-- of scope for batch 7, an owner-open deviation). Clients read abilityKit.hook.nullzone and the "nullzone" CastPulse.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local NULL = { op = "nullzone", lifetime = 5, delay = 0.6, every = 0.25 }
local NULL_P1 = { op = "nullzone", lifetime = 5, delay = 0.6, every = 0.25, part = 1 }

return {
	id = "E05",
	name = "Nullcrow",
	power = "Nullification",
	tempo = "Standard", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "ink", -- graphite smudge (no ash or graphite style exists; ink is the nearest dark, matte residue)
	palette = {
		core = c(206, 212, 232), -- pale pinlight: the Director's release light and cores, a cool pale, never a white hero
		saturated = c(104, 116, 142), -- slate: the grey slashes, talons, column and feathers (lit)
		dark = c(46, 48, 56), -- charcoal: shadow, haze, outline shells, floor art; never near-black
		complement = c(150, 158, 178), -- pale graphite: hatch strokes, feather rims, the drained field's grey
	},
	hook = {
		name = "Null zones",
		description = "Its moves leave grey zones for 5 s. Enemies inside have their wind-ups slowed.",
		nullzone = { lifetime = 5, delay = 0.6, every = 0.25 },
	},
	rows = {
		M1 = {
			id = "E05RookScratch",
			name = "Rook scratch",
			archetype = "WAVE",
			reach = 27, -- design: M1 reach 22-30
			-- Three talon flicks (roster). Each throws a grey slash 10 tall that leaves the colour drained where it passed
			-- (a null zone over the beat's footprint). Beat 1 a rising backhand slash across the fan, beat 2 a down-cut
			-- slash thrown down the short lane, beat 3 (finisher) a crossed pair of slashes 13 tall across a wider fan.
			-- Beats differ by token (kit loader, ruling G6).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.18, travel = 0.05, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { NULL } },
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.15 } }, windup = 0.18, travel = 0.05, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { NULL } },
				{
					archetype = "WAVE",
					footprint = { token = "F-M", scale = 0.85 }, -- radius 27.2, inside M1 reach
					windup = 0.26, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.55,
					damage = 1.5,
					cooldown = 0.62,
					verbs = { { verb = "Slow", duration = 2 } },
					hookOps = { NULL },
				},
			},
		},
		E = {
			id = "E05ShadowTalons",
			name = "Shadow Talons",
			archetype = "RUSH",
			-- A low glide down the lane (caster Dash 30). Three huge shadow claws, each 60 long, rise beside it and rake
			-- the lane (part 1, the rake front sweeps 0.45 s, Slow), leaving three grey furrows; the furrows snap shut and
			-- throw up a shadow wall (Tier 2 second set piece, part 2, Stun). The lane stays grey (null zone) for 5 s.
			movement = { kind = "Dash", distance = 30, duration = 0.35, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = 0, damage = 0.7, sweep = { duration = 0.45 }, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "L-L", anchor = "caster", at = 0.65, damage = 0.3, verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 95,
			windup = 0.8,
			travel = 0.1,
			tail = 1.4,
			damage = 4.0,
			cooldown = 18,
			hookOps = { NULL_P1 },
		},
		F = {
			id = "E05BarbedGlide",
			name = "Barbed glide",
			archetype = "DIVE",
			-- It climbs, banks and comes down the lane dragging one wing (server Dive 60 down the L-M lane); a curtain of
			-- grey feathers 16 tall falls along its path behind it (the lane's sweep front trails the caster). Slow.
			movement = { kind = "Dive", distance = 60, height = 10, duration = 0.5, start = 0, immune = true },
			footprint = { token = "L-M", anchor = "caster", scale = 0.9, sweep = { duration = 0.5 } },
			reach = 63,
			windup = 0.45,
			travel = 0.05,
			tail = 0.9,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { NULL },
		},
		R = {
			id = "E05GloamPerch",
			name = "Gloam perch",
			archetype = "PILLAR",
			tier = "Heavy", -- rarity Tier 4: R gains an impact frame (S50 precedent)
			-- It hops to a perch and looks up. A column of grey 40 tall drops out of the sky over the disc: everything
			-- inside loses its colour and its glow (enemies inside are greyed client-side). Stun.
			movement = { kind = "Leap", distance = 8, height = 6, duration = 0.35, start = -0.35 },
			footprint = { token = "D-M", anchor = "caster", forward = 22 },
			reach = 44,
			windup = 0.55,
			travel = 0.05,
			tail = 1.3,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { NULL },
		},
		Q = {
			id = "E05NightfallPinions",
			name = "Nightfall pinions",
			archetype = "DOMAIN",
			-- It spreads its wings and they keep spreading: a shadow crow's pinions reach to the edges of the sky over the
			-- field (centre 40 ahead). Colour drains from the field from the outside in during the wind-up, until the world
			-- is a pencil drawing and only two pale eyes are lit (part 1: the drained field, Stun). Every other effect goes
			-- dim. It folds its wings shut: the grey collapses to a point at the centre (part 2, Pull) and colour slams back
			-- out in a ring (part 3, K.O. Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = 40, at = 0, damage = 0.3, verbs = { { verb = "Stun", duration = 2.0 } } },
					{ token = "D-XL", anchor = "caster", forward = 40, at = 1.0, damage = 0.2, verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } },
					{
						token = "D-XL",
						anchor = "caster",
						forward = 40,
						at = 1.3,
						damage = 0.5,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 80, -- centre 40 + the D-XL radius 40: near edge at the caster
			windup = 1.7,
			travel = 0.05,
			tail = 2.3,
			damage = 5.0,
			cooldown = 30,
			hookOps = { NULL_P1 },
		},
	},
	variants = {},
}
