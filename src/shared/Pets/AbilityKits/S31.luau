-- S31 Blueflash (eastern firefly), pet ability overhaul Phase 4 batch 4 (test pet). Its presence migrates S31.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S31 Blueflash"):
-- Tier 4 · Standard · firefly green-gold and night blue · Power: Delayed fireworks · Hook: Delay.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs. With the delay op a row's
-- `tail` runs from its LAST FLASH (the op inserts the flash parts, and tailUntil = last part + tail).
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every
-- number not written there is "proposal: S31 batch 4" for the owner's review. M1 beats 1 and 2 use F-S and MULTI
-- instead of the line's D-S because the kit loader needs a different token or archetype per beat (ruling G6).
--
-- Hook "Delay" (server op `delay`, AbilityMechanics/Ops/delay.luau, lead-approved 2 Dec): nothing hits at once.
-- Every damaging part of a move lands one LIGHT on each enemy in its footprint, holding that part's damage. The op's
-- `flashes` strike them: `own` = this cast's lights, `here` = the caster's lights on enemies inside the flash
-- footprint (`along` clips a lane to that fraction of its length), `all` = every live light of this caster in its
-- current zone. Each enemy takes one hit of sum(held) x (1 + perLight x (lights - 1)). No cap. A light whose enemy
-- has left the caster's zone is dropped at the flash; an unflashed light expires after `wait` s.
--
-- Rig (cloud, b04 S8, 1 Dec 18:31): BlueflashRig, skinned body-plan kind `hexapod`, 22 bones; sockets are bones
-- (CastOrigin on the Abdomen lantern, GroundFX, Label). The species module keys its performance by channel.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local PER_LIGHT = 0.1 -- proposal: +10% per extra light on a target at its flash
local WAIT = 6 -- proposal: an unflashed light (only after a canceled cast) is dropped after 6 s

local function delay(flashes)
	return { op = "delay", perLight = PER_LIGHT, wait = WAIT, flashes = flashes }
end

local POP = { { at = 0.5, scope = "own" } } -- "pops after half a second"

local kit = {
	id = "S31",
	name = "Blueflash",
	power = "Delayed fireworks",
	tempo = "Standard",
	residue = "energy",
	rarityTier = 4,
	-- Kit palette roles feed the shared layers (CastDirector cast light, aura and impact rings, ground mark; enemy and
	-- ground reaction tints), so they are all night blue: the Director's rings and cast light read as the night, not
	-- as yellow floor discs (lead return 1, 2 Dec, S26 batch 3 precedent). The species art carries its own palette
	-- (white-gold core, firefly chartreuse, night blue, lantern amber) in AbilitySpecies/S31.luau ART.
	palette = { core = c(52, 76, 150), saturated = c(26, 42, 104), dark = c(16, 28, 74), complement = c(20, 32, 84) },
	hook = {
		name = "Delay",
		description = "Nothing Blueflash does hits at once. Its lights land on enemies, wait and flash together. More lights on a target at the flash means more damage (+10% for each extra light).",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Lantern snap",
			archetype = "MARK",
			reach = 28, -- design: M1 reach 22–30
			-- Three blinks. Each sets a drifting cluster of lights 9 tall on the area that pops half a second later:
			-- a tossed fan spray, twin clusters, then the finisher's lantern crown (13 tall, pops 14 across).
			beats = {
				{ archetype = "MARK", footprint = { token = "F-S", scale = 0.85 }, windup = 0.12, travel = 0.05, tail = 0.35, damage = 1.0, cooldown = 0.42, hookOps = { delay(POP) } },
				{
					archetype = "MARK",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "D-S", scale = 0.85, forward = 14, side = -9, at = 0, damage = 0.5 },
							{ token = "D-S", scale = 0.85, forward = 14, side = 9, at = 0, damage = 0.5 },
						},
					},
					windup = 0.12,
					travel = 0.05,
					tail = 0.35,
					damage = 1.0,
					cooldown = 0.42,
					hookOps = { delay(POP) },
				},
				{ archetype = "MARK", footprint = { token = "D-S", forward = 10 }, windup = 0.2, travel = 0.06, tail = 0.45, damage = 1.5, cooldown = 0.6, hookOps = { delay(POP) } },
			},
		},
		E = {
			name = "Beacon rail",
			archetype = "MARK",
			-- A double row of six lantern pairs lights down the lane far to near (wind-up); the nearest pair lights on
			-- the first damaging frame and every enemy in the lane takes its light. Then the pairs fire near to far:
			-- each lantern launches a rocket column 26 tall that bursts at the top, flashing the lights in its quarter.
			footprint = { token = "L-L" },
			reach = 95,
			windup = 0.7,
			travel = 0.0,
			tail = 1.0,
			damage = 4.0,
			hookOps = {
				delay({
					{ at = 0.4, scope = "here", along = { 0, 0.25 } },
					{ at = 0.52, scope = "here", along = { 0.25, 0.5 } },
					{ at = 0.64, scope = "here", along = { 0.5, 0.75 } },
					{ at = 0.76, scope = "here", along = { 0.75, 1 } },
				}),
			},
		},
		F = {
			name = "Blackout blink",
			archetype = "BLINK",
			-- The lantern goes out and the scene with it for two frames. The firefly is 24 studs on when the light
			-- returns in a starburst 14 tall; the arrival lands lights in a D-S disc, and 0.3 s later every light the
			-- caster has waiting in the area flashes together.
			footprint = { token = "D-S", anchor = "moveEnd" },
			movement = { kind = "Blink", distance = 24, duration = 0.08, immune = true, immuneFor = 0.3 },
			windup = 0.35, -- Studio 2 Dec (lead ruling): 0.28 gave anticipation 0.215 of the held cast
			travel = 0.04,
			tail = 0.6,
			damage = 1.6,
			hookOps = { delay({ { at = 0.3, scope = "all" } }) },
		},
		R = {
			name = "Double exposure flash",
			archetype = "NOVA",
			-- Two flashes a quarter second apart. The first, a standing arc wall 18 tall racing out through the fan,
			-- burns a silhouette of every enemy it lights onto the air; the second flash detonates the silhouettes
			-- and every other light the caster has waiting.
			footprint = { token = "F-M" },
			windup = 0.45,
			travel = 0.08,
			tail = 0.9,
			damage = 1.7,
			hookOps = { delay({ { at = 0.25, scope = "all" } }) },
		},
		Q = {
			name = "Night display",
			archetype = "MARK",
			-- Night falls. One light rises, then ten, then a thousand: fireflies stream up from the floor into a swarm
			-- 55 tall and settle on every enemy (light 1). They pulse out of time, fall into rhythm, and three slow
			-- synchronised pulses (lights 2-4), each brighter, hold the field; on the fourth the whole field flashes
			-- white from every point at once.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", at = 0, damage = 0.4 },
					{ token = "D-XL", at = 1.0, damage = 0.2 },
					{ token = "D-XL", at = 1.7, damage = 0.2 },
					{ token = "D-XL", at = 2.4, damage = 0.2 },
				},
			},
			reach = 40,
			windup = 1.45, -- Studio 2 Dec (lead ruling): night falls longer; 1.2 gave anticipation 0.218
			travel = 0.1,
			tail = 1.1,
			damage = 4.4,
			hookOps = { delay({ { at = 3.1, scope = "all" } }) },
		},
	},
	variants = {},
}

return kit
