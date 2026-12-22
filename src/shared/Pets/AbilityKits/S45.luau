-- S45 Starlace (European eel, a pack of four), pet ability overhaul Phase 4 batch 6. Its presence migrates S45.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S45 Starlace"):
-- Tier 3 · Rapid · star white and deep violet · Power: Stellar energy · Hook: Relay.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S45 batch 6" for the owner's review. M1 is the roster's three body whips: beat 1 the
-- roster's CHAIN L-S, beats 2 and 3 CHAIN F-S and D-S (the kit loader needs a different token or archetype per beat,
-- ruling G6). E is a MULTI: the relay (D-M, the CHAIN) and the constellation's detonation (D-M; Tier 2+ second set
-- piece on E). R is a MULTI: the current out (L-M) and back twice as bright (the same L-M turned 180 from its far end,
-- double share). Q is a MULTI of the spiral's outer and inner coils (RING bands of the D-XL) and the closed circuit's
-- white flash (D-XL; Tier 3: the Q's second phase).
-- Decisions: D:\Roblox\SuperheroPets\ability\S45\PROGRESS.md ("Decisions").
--
-- Hook "Relay" (server op `nodes`, AbilityMechanics/Ops/nodes.luau, lead-approved 3 Dec): the five lights along the
-- eel's back (Node1-Node5) charge one by one as it hits: init's `gain` (counter Nodes, onHit, max 5, empties 8 s after
-- the last gain) on every row and beat. Each lit node adds one jump to the CHAIN moves: `nodes` on the M1 beats (reads
-- the lights) and on E (reads, then discharges them into the relay). Clients read abilityKit.hook.nodes and the
-- AbilityHook<casterKey> counters.Nodes. Studio fixture: NodesFixture = 0..5.
--
-- Rig (lead's private build, 3 Dec): StarlacePackRig, skinned body-plan kind `serpent`, a pack of four eels (the lead
-- eel and PackEel2-4, 21 bones each); sockets are the lead eel's bones (CastOrigin = jaw tip, Node1-5, TailEnd, GroundFX).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: one light per damaging part that hits; five at most; they go dark 8 s after the last one lit.
local GAIN = { op = "gain", counter = "Nodes", amount = 1, onHit = true }
local NODES_READ = { op = "nodes", counter = "Nodes", perNode = 1 }
local NODES_SPEND = { op = "nodes", counter = "Nodes", perNode = 1, spend = true }

local kit = {
	id = "S45",
	name = "Starlace",
	power = "Stellar energy",
	tempo = "Rapid", -- roster-3
	residue = "electric", -- proposal: the crackling residue where the bolts, the wire and the circuit land
	rarityTier = 3, -- roster-3: Tier 3 (a third accent hue, world dim on E, a second Q phase)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated and dark read dark on the floor. The species art (star white core, lit violet, deep
	-- violet, blackberry dark, gold-white stars as the third accent) is AbilitySpecies/S45.luau ART.
	palette = { core = c(238, 234, 255), saturated = c(92, 44, 168), dark = c(48, 22, 78), complement = c(236, 206, 130) },
	hook = {
		name = "Relay",
		description = "Lights along Starlace's back charge one by one as it hits. Each lit node adds a jump to Node zap and Starlace relay; Starlace relay discharges them.",
		counters = { Nodes = { max = 5, lifetime = 8 } },
	},
	rows = {
		M1 = {
			id = "S45NodeZap",
			name = "Node zap",
			archetype = "CHAIN",
			reach = 26, -- design: M1 reach 22-30
			-- Three body whips (roster): each whip cracks a bolt off the jaw that arches 9 high onto the first enemy and
			-- hops on between enemies (CHAIN, 2 jumps + one per lit node), a small star bursting at each. Beat 1 a high
			-- arch down the short lane; beat 2 a forked bolt across the fan; the finisher a crown of four arches round
			-- the disc with a 12-tall star at its front.
			beats = {
				{ archetype = "CHAIN", footprint = { token = "L-S", scale = 0.9, chain = { jumps = 2 } }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { GAIN, NODES_READ } },
				{ archetype = "CHAIN", footprint = { token = "F-S", scale = 0.9, chain = { jumps = 2 } }, windup = 0.2, travel = 0.04, tail = 0.4, damage = 1.0, cooldown = 0.42, hookOps = { GAIN, NODES_READ } },
				{
					archetype = "CHAIN",
					footprint = { token = "D-S", chain = { jumps = 3 } },
					windup = 0.3, -- stage law: anticipation >= 25% of the beat
					travel = 0.05,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.62,
					hookOps = { GAIN, NODES_READ },
				},
			},
		},
		E = {
			id = "S45StarlaceRelay",
			name = "Starlace relay",
			archetype = "CHAIN",
			-- One bolt jumps through every enemy in the disc and back (part 1: the D-M strikes every enemy in it, then the
			-- chain jumps on, 6 + one per lit node; the lit nodes discharge into it), drawing a constellation that hangs
			-- 26 high over the disc and then detonates (part 2, the Tier 2+ second set piece: every star bursts).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 24, at = 0, damage = 0.6, chain = { jumps = 6 } },
					{ token = "D-M", anchor = "caster", forward = 24, at = 0.7, damage = 0.4, verbs = { { verb = "Stun", duration = 1.0 } } },
				},
			},
			reach = 46,
			windup = 0.85,
			travel = 0.05,
			tail = 1.0,
			damage = 4.0,
			cooldown = 18,
			hookOps = { GAIN, NODES_SPEND },
		},
		F = {
			id = "S45OpenCircuit",
			name = "Open circuit",
			archetype = "RUSH",
			-- It swims through the air across the fan as a ribbon of light 14 high (the caster dashes 26), leaving a live
			-- wire in its wake: a Burn along its path for 3 s.
			movement = { kind = "Dash", distance = 26, duration = 0.35, start = 0, immune = true },
			footprint = { token = "F-M", sweep = { duration = 0.3 } },
			reach = 32,
			windup = 0.42,
			travel = 0.05,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Burn", duration = 3, tick = 0.5, damage = 0.06, footprint = { token = "L-S", scale = 0.85 } } }, -- the live wire
			hookOps = { GAIN },
		},
		R = {
			id = "S45ReversePolarity",
			name = "Reverse polarity",
			archetype = "RETURN",
			-- A current 16 tall runs the lane (part 1, a sweep out), stops at its end, flips and runs back twice as bright
			-- (part 2: the same lane from its far end, double share, Stun).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", anchor = "caster", at = 0, damage = 1 / 3, sweep = { duration = 0.45 } },
					{ token = "L-M", anchor = "caster", turn = 180, forward = -70, at = 0.75, damage = 2 / 3, sweep = { duration = 0.35 },
						verbs = { { verb = "Stun", duration = 0.8 } } },
				},
			},
			reach = 70,
			windup = 0.72,
			travel = 0.05,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = { GAIN },
		},
		Q = {
			id = "S45ConstellationCircuit",
			name = "Constellation circuit",
			archetype = "SKY",
			-- Night falls; stars appear and lines join them into a great eel across the sky. It uncoils and descends as a
			-- lightning dragon 100 long, body 10 thick, winding a descending spiral through the field from rim to centre
			-- (parts 1 and 2: the outer and inner coils), and bites its own tail: the closed circuit flashes white
			-- (part 3, the Tier 3 second phase). The field sits 48 ahead so the follow camera stays outside the spiral.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "RING", inner = 24, outer = 40, anchor = "caster", forward = 48, at = 0.3, damage = 0.3,
						verbs = { { verb = "Pull", distance = 8, duration = 0.4 } } },
					{ token = "RING", inner = 10, outer = 26, anchor = "caster", forward = 48, at = 0.9, damage = 0.3,
						verbs = { { verb = "Pull", distance = 8, duration = 0.4 } } },
					{ token = "D-XL", anchor = "caster", forward = 48, at = 1.6, damage = 0.4, verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 88,
			windup = 1.6,
			travel = 0.1,
			tail = 1.6,
			damage = 5.0,
			cooldown = 30,
			hookOps = { GAIN },
		},
	},
	variants = {},
}

return kit
