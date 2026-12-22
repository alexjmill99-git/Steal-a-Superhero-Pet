-- S20 Rainlope (Thomson's gazelle), pet ability overhaul Phase 4 batch 5. Its presence migrates S20.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S20 Rainlope"):
-- Tier 2 · Rapid · monsoon blue and savanna gold · Power: Weather · Hook: Rain follows.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S20 batch 5" for the owner's review. M1 beats 2-4 use L-S, D-S and F-S (WAVE, SPIN, LEAP)
-- because the kit loader needs a different token or archetype per beat (ruling G6); the roster's WAVE F-S is beat 1.
-- E is a MULTI: the roster's L-L ROAMER spout plus its collapse (Tier 2: a second set piece on E). R is a MULTI of two
-- D-M hits (the two crossing sheets). Q is a MULTI of the rain curtain and the stampede, both the roster's F-L.
-- Decisions: D:\Roblox\SuperheroPets\ability\S20\PROGRESS.md ("Decisions").
--
-- Hook "Rain follows" (server op `wet`, AbilityMechanics/Ops/wet.luau, lead-approved 2 Dec 17:25): one raincloud trails
-- each caster (the avatar and each pet keep their own). Every enemy of the caster's zone under it is Wet for 3 s; F, R
-- and Q also soak every enemy inside their own footprint at acceptance (the cloud empties, the squalls, the curtain).
-- The kicks (every M1 beat, F's landing and Q's stampede) carry markBonus with `verb` (S37's op, factor 1: no damage
-- change): a kick that hits a Wet enemy also Launches it. Clients read abilityKit.hook.wet.
--
-- Rig (cloud v299): RainlopeRig, skinned body-plan kind `quadruped_jointed`, 22 bones; sockets are bones (CastOrigin,
-- GroundFX, Label). The pet performs every move itself (never hidden); avatar casts send a water gazelle construct.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: the cloud trails the caster with a 0.7 s lag, radius 11, lives 8 s after the caster's last cast, and wets
-- for 3 s (re-wet every 0.2 s while under it).
local WET = { op = "wet", radius = 11, lag = 0.7, lifetime = 8, wetFor = 3, tick = 0.2 }
local WET_SOAK = { op = "wet", radius = 11, lag = 0.7, lifetime = 8, wetFor = 3, tick = 0.2, soak = true }
-- Kicks Launch wet enemies (S37 markBonus `verb`; factor 1 holds damage, no consume: the rain keeps them wet).
local KICK = { op = "markBonus", factor = 1, shared = true, verb = { verb = "Launch", height = 12, duration = 0.8 } }

local kit = {
	id = "S20",
	name = "Rainlope",
	power = "Weather",
	tempo = "Rapid", -- roster-4
	residue = "ink", -- standing water: palette-tinted wet pools on the floor (the residue style that pools)
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E, residue 4 s)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated and dark read dark on the floor; the species art (white spray core, monsoon blue,
	-- slate storm dark, savanna gold) is AbilitySpecies/S20.luau ART.
	-- Rework r1 (lead 2 Dec 21:15): dark is a monsoon-blue dark so the `ink` puddles read as deep water, never black.
	palette = { core = c(196, 222, 246), saturated = c(26, 74, 150), dark = c(30, 70, 148), complement = c(196, 146, 52) },
	hook = {
		name = "Rain follows",
		description = "A raincloud trails Rainlope. Enemies under the cloud are Wet for 3 s, and its kicks Launch Wet enemies. Cloudburst step, Crossing squalls and Season break soak everything they cover.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Rain stride",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four leaping kicks, each a crescent of water 9 tall thrown off the hooves: a fore kick (the roster's F-S
			-- crescent), a bounding kick that sends the crescent down the short lane, a spinning buck (a crescent ring
			-- round the disc) and the finisher, a leaping double hind kick that splits a 13-tall crescent wave. Rain falls
			-- along its path from the trailing cloud.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { WET, KICK } },
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.16 } },
					movement = { kind = "Dash", distance = 6, duration = 0.14 },
					windup = 0.2,
					travel = 0.03,
					tail = 0.4,
					damage = 1.0,
					cooldown = 0.42,
					hookOps = { WET, KICK },
				},
				{ archetype = "SPIN", footprint = { token = "D-S", scale = 0.9, sweep = { duration = 0.2 } }, windup = 0.22, travel = 0.04, tail = 0.42, damage = 1.1, cooldown = 0.45, hookOps = { WET, KICK } },
				{
					archetype = "LEAP",
					footprint = { token = "F-S", scale = 1.1 },
					windup = 0.32, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.62,
					hookOps = { WET, KICK },
				},
			},
		},
		E = {
			name = "Monsoon spindle",
			archetype = "ROAMER",
			-- A waterspout 26 tall spins up from its hooves and walks the lane (the L-L front travels the lane in 1.1 s and
			-- pulls what it reaches in). Tier 2 second set piece: at the lane's end the spout collapses into a downpour
			-- that slams a D-S splash crown.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = 0, damage = 0.75, sweep = { duration = 1.1 },
						verbs = { { verb = "Pull", distance = 6, duration = 0.4 } } },
					{ token = "D-S", anchor = "caster", forward = 80, at = 1.2, damage = 0.25,
						verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 95,
			windup = 0.8, -- proposal; Studio r02: 0.75 gave anticipation 0.242 (< 0.25)
			travel = 0.05,
			tail = 1.1,
			damage = 4.0,
			cooldown = 18, -- legacy S20MonsoonSpindle
			hookOps = { WET },
		},
		F = {
			name = "Cloudburst step",
			archetype = "LEAP",
			-- It springs 25 studs up through its own cloud and lands; the cloud empties at once: a downpour column 18 tall
			-- over the landing and a splash crown 12 tall. The landing is a kick (wet enemies Launch); the burst soaks
			-- the whole D-M first.
			movement = { kind = "Leap", distance = 25, height = 10, duration = 0.45, start = -0.35, immune = true },
			footprint = { token = "D-M", anchor = "moveEnd" },
			reach = 40,
			windup = 0.6,
			travel = 0.1,
			tail = 1.2,
			damage = 1.9,
			cooldown = 7.8, -- legacy S20CloudburstStep
			hookOps = { WET_SOAK, KICK },
		},
		R = {
			name = "Crossing squalls",
			archetype = "WALL",
			-- Two sheets of slanting rain 22 tall sweep in from opposite sides of the D-M and cross over its centre: the
			-- crossing drags enemies in (Pull), the passing sheets leave them soaked and slowed. Soaks the disc.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 18, at = 0, damage = 0.55,
						verbs = { { verb = "Pull", distance = 8, duration = 0.4 } } },
					{ token = "D-M", anchor = "caster", forward = 18, at = 0.35, damage = 0.45,
						verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 40,
			windup = 0.6,
			travel = 0.08,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8, -- legacy S20CrossingSqualls
			hookOps = { WET_SOAK },
		},
		Q = {
			name = "Season break",
			archetype = "RUSH",
			-- The sky splits from dry gold to black cloud along a line overhead; the rain hits the fan like a curtain and
			-- the floor floods ankle deep (part 1, soaks everything). Thirty water gazelles form out of the flood and
			-- stampede across the fan in a wave 20 tall, leaping over each other, the real one leading (part 2, a radial
			-- sweep: the herd's front). Sun breaks through behind them.
			-- The real one leads: the caster dashes 14 with the herd from the release (contact = the dash's end + travel, so
			-- the parts sit at negative offsets: the curtain at the release, the stampede front from release + 0.5).
			-- Rework r1: 14 (was 30) so the follow camera stays behind the herd's rows (33-45 out) instead of running into them.
			movement = { kind = "Dash", distance = 14, duration = 1.0, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-L", anchor = "caster", at = -1.1, damage = 0.3, verbs = { { verb = "Slow", duration = 2 } } },
					{ token = "F-L", anchor = "caster", at = -0.6, damage = 0.7, sweep = { duration = 1.0 } },
				},
			},
			reach = 60,
			windup = 1.5,
			travel = 0.1,
			tail = 2.0,
			damage = 5.0,
			cooldown = 30, -- legacy S20SeasonBreak
			hookOps = { WET_SOAK, KICK },
		},
	},
	variants = {},
}

return kit
