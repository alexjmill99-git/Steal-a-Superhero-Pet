-- S32 Faultline (European mole), pet ability overhaul Phase 4 batch 4. Its presence migrates S32.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S32 Faultline"):
-- Tier 3 · Standard · loam brown and crystal pink · Power: Earth · Hook: Underground.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: S32 batch 4" for the owner's review. M1 beats 2 and 3 use MULTI and D-S instead of the
-- line's F-S because the kit loader needs a different token or archetype per beat (ruling G6).
--
-- Hook "Underground" (no new server op): E, F and Q each start with a dive. Each states a real caster movement with
-- `immune = true` (CasterMovement + EnemyService: AbilityImmuneUntil on the avatar, PetImmuneUntil<id> on a pet), so the
-- caster is untargetable from the dive until it surfaces, and the client shows it as a moving mound. Every damaging part
-- lands as the mole surfaces (E: out of the fault, F: under the pack, Q: riding the plug). M1 and R are surface moves.
--
-- Rig (cloud, b04 S8, 30 Nov): FaultlineRig, skinned body-plan kind `quadruped_jointed`, 21 bones; sockets are bones
-- (CastOrigin on the right shovel paw, GroundFX, Label). The species module keys its performance by channel.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local kit = {
	id = "S32",
	name = "Faultline",
	power = "Earth",
	tempo = "Standard",
	residue = "sand", -- loam/dust residue (no "earth" residue style exists; package 5 "sand" is the nearest)
	rarityTier = 3,
	-- Kit palette roles feed the shared layers (CastDirector release light = core, rings and contact light = saturated,
	-- haze = dark, world-dim tint = complement; enemy and ground reaction tints). They are earth tones with a muted rose
	-- core so the Director's rings read as loam on the floor, never a bright magenta disc (S31/S26 precedent). The species
	-- art carries the full palette (white-pink core, crystal pink, black-brown pit, loam, lilac accent) in
	-- AbilitySpecies/S32.luau ART.
	palette = { core = c(214, 132, 170), saturated = c(100, 64, 44), dark = c(52, 30, 22), complement = c(112, 62, 84) },
	hook = {
		name = "Underground",
		description = "Faultline spends half its moves below the floor. While it is underground (E, F and Q, from the dive until it surfaces) it cannot be hit, and a moving mound shows where it is. It surfaces with every hit.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Shovel slap",
			archetype = "FISSURE",
			reach = 26, -- design: M1 reach 22–30
			-- Three two-handed scoops, each throwing earth 10 tall with pink crystals in it: a low fan flicked across the
			-- front, twin plumes heaved out left and right, then the finisher heaves a standing wave of earth 14 tall with a
			-- crystal cluster bursting out of its crest.
			beats = {
				{ archetype = "FISSURE", footprint = { token = "F-S", scale = 0.85 }, windup = 0.14, travel = 0.05, tail = 0.35, damage = 1.0, cooldown = 0.42 },
				{
					archetype = "FISSURE",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "D-S", scale = 0.85, forward = 13, side = -8, at = 0, damage = 0.5 },
							{ token = "D-S", scale = 0.85, forward = 13, side = 8, at = 0, damage = 0.5 },
						},
					},
					windup = 0.14,
					travel = 0.05,
					tail = 0.35,
					damage = 1.0,
					cooldown = 0.42,
				},
				{ archetype = "FISSURE", footprint = { token = "D-S", forward = 10 }, windup = 0.2, travel = 0.06, tail = 0.45, damage = 1.5, cooldown = 0.6 },
			},
		},
		E = {
			name = "Fault shove",
			archetype = "FISSURE",
			-- The mole dives 8 studs into its own tunnel (untargetable) and a mound races down the lane over the wind-up,
			-- splitting the ground behind it. On the first damaging frame the left side of the split rises as a cliff 22
			-- tall the whole length of the lane, crowned with pink crystals, and the right side sags; the mole surfaces at
			-- the foot of the cliff.
			footprint = { token = "L-L" },
			reach = 95,
			movement = { kind = "Dash", distance = 8, duration = 0.65, start = -0.65, immune = true, immuneFor = 0.75 },
			windup = 0.65,
			travel = 0.0,
			tail = 1.3,
			damage = 4.0,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } }, -- proposal: the rising side throws them up
		},
		F = {
			name = "Blind tunnel",
			archetype = "BLINK",
			-- It dives (untargetable), its mound runs under the pack and it pops up under them on a geyser of dirt 18
			-- tall, then dives again into its hole and resurfaces from it 0.6 s later.
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 34,
			movement = { kind = "Blink", distance = 30, behind = 0, duration = 0.4, start = -0.4, immune = true, immuneFor = 1.1 },
			windup = 0.4,
			travel = 0.05,
			tail = 0.9,
			damage = 1.6,
			verbs = { { verb = "Launch", height = 9, duration = 0.7 } }, -- proposal: the geyser throws them
		},
		R = {
			name = "Offset fault",
			archetype = "WALL",
			-- Two parallel cracks open down the lane and the strip between them drops 6 studs into a black-brown trench
			-- (first hit). Both sides rise as rock lips 18 tall and clamp shut over it from the far end to the near end,
			-- crystals squeezing out of the seam (second hit, Stun).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.5 },
					{ token = "L-M", at = 0.32, damage = 0.5, verbs = { { verb = "Stun", duration = 1.5 } } },
				},
			},
			reach = 70,
			windup = 0.55,
			travel = 0.06,
			tail = 1.1,
			damage = 2.0,
		},
		Q = {
			name = "Epicenter",
			archetype = "ERUPT",
			-- It dives and is gone (untargetable; its tunnel runs 10 studs on toward the epicenter, 18 ahead of where it
			-- comes up). A spider web of glowing pink cracks spreads slowly across the whole field from that point with a
			-- rising rumble. The centre drops into a sinkhole 30 across and every enemy slides in (Pull, phase one). Then a
			-- plug of rock and pink crystal 50 tall blasts back up out of the hole with the mole riding it, crystal
			-- geysers popping along the web (Launch, phase two).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "moveEnd", forward = 18, at = 0, damage = 0.3, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-M", anchor = "moveEnd", forward = 18, at = 0.32, damage = 0.7, verbs = { { verb = "Launch", height = 18, duration = 1.0 } } },
				},
			},
			reach = 60,
			movement = { kind = "Dash", distance = 10, duration = 1.5, start = -1.5, immune = true, immuneFor = 2.0 },
			windup = 1.5,
			travel = 0.1,
			tail = 2.0,
			damage = 4.4,
		},
	},
	variants = {},
}

return kit
