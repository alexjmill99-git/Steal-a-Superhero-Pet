-- P02 Spearwing Gyrfalcon: gyrfalcon, Tier open (built as 4), Standard tempo, ivory, gold and blue-grey.
-- Power: Armoury of spears. It calls golden spears out of rings of light in the air.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-5-paid-and-event.md ("P02 Spearwing Gyrfalcon").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Roster 5: no body, PackCatalog, Starters or move rows exist yet; this module is the whole kit (no B-moves patch). It is
-- built and tested on a stand-in body through the Studio fixture seam; nothing here names the stand-in.
-- Times are seconds; Standard tempo leaves cooldown and damage as written. Every number is "proposal: P02 batch 7"
-- unless the roster line states it (the 24 line, the dozen 16-long spears, seven spears 18 tall, the 16 x 50 arms, a
-- hundred rings, three volleys, the 50-long spear). Decisions: D:\Roblox\SuperheroPets\ability\P02\PROGRESS.md.
--
-- Hook, Planted spears (server op "spears", AbilityMechanics/Ops/spears.luau, lead-approved 10 Dec): spears that land
-- stay planted for 6 s (M1 finisher 3, E 12, F 7, Q 8 + 12 + 16 + the 50-long spear), whether or not they hit. R and Q
-- pull every spear an earlier cast planted: each tears free and flies to the target (R: the talon cross's centre; Q:
-- the caster), striking a 6-wide line from the spear to the target for share x the cast's damage, no hit cap. Spears
-- die when the caster leaves the zone. Every row and beat names the op so each accept prunes and publishes the live
-- spears (abilityKit.hook.spears) for the client's spear field.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SPEARS = { op = "spears" } -- accept only: prune to the zone and publish the live spears
local PULL_SHARE = 0.02 -- per pulled spear per enemy on its line; held-damage band (lead, merged check 11 Dec: own 200-cast fixture at 0.035 gave R +12.7% vs OFF, +17.3% vs zero-hook; linear -> 0.02)

return {
	id = "P02",
	name = "Spearwing",
	power = "Armoury of spears",
	tempo = "Standard", -- roster-5
	rarityTier = 4, -- roster-5: Tier open, build as 4 (the Q changes the sky, R gains an impact frame)
	residue = "energy", -- gold light motes; the residue that feeds the next move is the planted spear
	palette = {
		core = c(246, 206, 120), -- warm gold-white: the Director's release light (never a pure white wash; the client keeps its own white-hot)
		saturated = c(204, 146, 34), -- spear gold, deep enough that the Director's rings read on the floor
		dark = c(46, 56, 78), -- slate blue-grey: outline shells, haze, dust; never near-black
		complement = c(112, 130, 160), -- blue-grey: the overcast sky, cut grooves cooling
	},
	hook = {
		name = "Planted spears",
		description = "Spears that land stay planted for 6 s. R and Q pull every planted spear back out through whatever stands between.",
		spears = { lifetime = 6, share = PULL_SHARE },
	},
	rows = {
		M1 = {
			id = "P02PrimaryCut",
			name = "Primary cut",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three wing cuts (roster). Beat 1 the right wing cuts across the F-M fan and its leading feather throws a gold
			-- spear on as a line 24 long; beat 2 the left wing cuts the F-S fan (a mirrored, lower cut); the finisher opens
			-- three rings abreast and throws three spears that stay planted. Beats differ by token or archetype (G6).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, sweep = { duration = 0.12 } }, windup = 0.16, travel = 0.05, tail = 0.38, damage = 1.0, cooldown = 0.42, hookOps = { SPEARS } },
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.0, sweep = { duration = 0.12 } }, windup = 0.16, travel = 0.05, tail = 0.38, damage = 1.0, cooldown = 0.42, hookOps = { SPEARS } },
				{
					archetype = "BARRAGE", -- the finisher: three abreast (Q is BARRAGE L-XL, no archetype + token repeat, law 4)
					footprint = { token = "F-M", scale = 1.0 },
					windup = 0.26, -- stage law: anticipation >= 25% of the beat
					travel = 0.12, -- the three spears' flight from the rings to the fan's end
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { { op = "spears", plant = { at = "abreast", count = 3, frac = 0.8, spread = 12 }, lifetime = 6 } },
				},
			},
		},
		E = {
			id = "P02GildedSpearfall",
			name = "Gilded Spearfall",
			archetype = "RAIN",
			-- Both wings rack back. A dozen rings of gold light open in a slanted row overhead and a spear 16 long drops from
			-- each; they land in sequence across the disc (part 1, Stun: pinned) and stay standing. Part 2: the second rank
			-- of impacts settles. Tier 2 second set piece: a lattice of light snaps between the standing spears (part 3, Push).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 26, at = 0, damage = 0.45, verbs = { { verb = "Stun", duration = 1.2 } } },
					{ token = "D-M", anchor = "caster", forward = 26, at = 0.35, damage = 0.25 },
					{ token = "D-M", anchor = "caster", forward = 26, scale = 1.1, at = 0.8, damage = 0.3, verbs = { { verb = "Push", distance = 8 } } },
				},
			},
			reach = 51, -- centre 26 + the D-M x1.1 radius 24.2
			windup = 0.8,
			travel = 0.1,
			tail = 1.4,
			damage = 4.0,
			cooldown = 18,
			hookOps = { { op = "spears", plant = { at = "row", count = 12, slant = 40, frac = 0.8, zig = 3 }, lifetime = 6, part = 1 } },
		},
		F = {
			id = "P02WingguardFan",
			name = "Wingguard fan",
			archetype = "NOVA",
			-- Wings cup forward. A fan of seven spears stands point-out as a wall 18 tall in front of the caster (Guard),
			-- then fires outward across the fan; they plant at its arc.
			footprint = { token = "F-L", scale = 0.85, sweep = { duration = 0.25 } },
			reach = 36,
			windup = 0.45,
			travel = 0.05,
			tail = 1.0,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Guard", duration = 2.0, radius = 14 }, { verb = "Push", distance = 10 } },
			hookOps = { { op = "spears", plant = { at = "arc", count = 7, frac = 0.85, fill = 0.85 }, lifetime = 6 } },
		},
		R = {
			id = "P02TalonCross",
			name = "Talon cross",
			archetype = "RETURN",
			-- A short dive. Talons carve a planted cross, two lanes 16 x 50 at right angles (turned +-45 deg off the aim so
			-- neither arm runs down the camera axis), centred 24 ahead. Every planted spear on the field tears free and
			-- flies to the cross's centre (part 3: the spears converge, Pull). The return is the spears coming home.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-S", anchor = "caster", turn = 45, forward = -8.03, side = -16.97, at = 0, damage = 0.4, sweep = { duration = 0.1 }, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "L-S", anchor = "caster", turn = -45, forward = -8.03, side = 16.97, at = 0.15, damage = 0.4, sweep = { duration = 0.1 } },
					{ token = "D-S", anchor = "caster", scale = 0.85, forward = 24, at = 0.5, damage = 0.2, verbs = { { verb = "Pull", distance = 8, duration = 0.4 } } },
				},
			},
			movement = { kind = "Dive", distance = 14, height = 6, duration = 0.3, start = -0.3, immune = true },
			reach = 50, -- the arms' far ends: 24 + 25 along the aim
			windup = 0.5,
			travel = 0.05,
			tail = 1.3,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { { op = "spears", pull = "centre", share = PULL_SHARE, width = 6, part = 3 } },
		},
		Q = {
			id = "P02GoldenPhalanx",
			name = "Golden Phalanx",
			archetype = "BARRAGE",
			-- It rises and spreads its wings to full span. Behind it the slate-blue sky fills with a hundred rings of gold
			-- light, rank on rank, a spear point showing in each. Every spear already planted tears free and flies back to it
			-- (part 1). It brings its wings forward: the formation fires down the lane in three volleys, each denser than
			-- the last (8, 12, 16 planted), the lane bristling with planted gold. One spear 50 long comes last (part 4).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", anchor = "caster", at = 0, damage = 0.2, verbs = { { verb = "Stun", duration = 1.0 } } },
					{ token = "L-XL", anchor = "caster", at = 0.45, damage = 0.25 },
					{ token = "L-XL", anchor = "caster", at = 0.9, damage = 0.3 },
					{
						token = "L-XL",
						anchor = "caster",
						at = 1.45,
						damage = 0.25,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 130,
			windup = 1.7,
			travel = 0.1,
			tail = 2.3,
			damage = 5.0,
			cooldown = 30,
			hookOps = {
				{ op = "spears", pull = "caster", share = PULL_SHARE, width = 6, part = 1 },
				{ op = "spears", plant = { at = "grid", count = 8, files = 4, from = 0.15, to = 0.95, across = 0.8 }, lifetime = 6, part = 1 },
				{ op = "spears", plant = { at = "grid", count = 12, files = 4, from = 0.15, to = 0.95, across = 0.8 }, lifetime = 6, part = 2 },
				{ op = "spears", plant = { at = "grid", count = 16, files = 4, from = 0.15, to = 0.95, across = 0.8 }, lifetime = 6, part = 3 },
				{ op = "spears", plant = { at = "abreast", count = 1, frac = 0.6 }, lifetime = 6, part = 4 },
			},
		},
	},
	variants = {},
}
