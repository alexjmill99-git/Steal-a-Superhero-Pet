-- S09 Frostveil (arctic fox), pet ability overhaul Phase 4 batch 2. Its presence migrates S09.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S09 Frostveil"):
--   Tier 1 · Standard · ice blue and stolen-heat orange · Power: Ice · Hook: Heat theft.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs (Standard tempo: today's values).
-- Cooldowns not written here use Tempo.Today. Provenance: the move pictures, archetypes, tokens, sizes and verbs named in
-- the roster line are the owner-approved design; every other number is "proposal: S09 batch 2" for the owner's review.
--
-- Hook "Heat theft": every hit draws a thread of orange warmth back to the fox (each damaging part that hits gains one
-- `heat`, the existing `gain onHit`); five threads make its next move flash-freeze. That is the batch 2 op `spend` +
-- `verb` (S09 owns it; AbilityMechanics/init.luau hunk): at acceptance, when `heat` holds `need`, the cast takes it and
-- every damaging part of that cast also Freezes what it hits. The state rides to clients as abilityKit.hook.empowered
-- = { verb, counter, stacks, need } (only on the cast that spends) and abilityKit.hook.charge = { counter, before, need }
-- (every cast with the op), so the client draws the flash-freeze version and the fox's ember count. Studio gate runs may
-- pin the counter with the player or Workspace attribute ThreadFixture = n (0 = never empowered, 5 = always).
--
-- Rig (cloud): FrostveilRig, skinned body-plan (quadruped_jointed, BodyPlanPose profile S09), 25 bones incl. CastOrigin
-- (muzzle), GroundFX, Label sockets. Performances: AbilitySpecies/S09.luau (channel map, multiplied onto profile.drives).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook. One counter, five threads (roster). lifetime: the threads cool off 20 s after the last hit (proposal).
local HEAT_GAIN = { op = "gain", counter = "heat", amount = 1, onHit = true }
local HEAT_SPEND = { op = "spend", counter = "heat", need = 5, verb = { verb = "Freeze", duration = 1.6 }, fixture = "ThreadFixture" }
local HEAT = { HEAT_SPEND, HEAT_GAIN } -- spend runs at acceptance, gains on each damaging part afterwards

local kit = {
	id = "S09",
	name = "Frostveil",
	power = "Ice",
	tempo = "Standard",
	residue = "ice", -- rime crystals and frost (package 5 residue style)
	rarityTier = 1,
	-- core: blue-white ice glare; saturated: glacier blue (a true blue, kept off cyan and teal, which five migrated Qs
	-- use); dark: slate, the alpha-blended haze and the dark faces of the ice; complement: the Director's dim tint, a
	-- drained blue-grey (Q's world). accent: stolen-heat orange, the second hue (Tier 1: two hues plus the dark), on the
	-- heat threads, the F stream and the ember fur.
	palette = { core = c(236, 246, 255), saturated = c(88, 150, 236), dark = c(36, 48, 72), complement = c(66, 78, 100), accent = c(255, 124, 34) },
	hook = {
		name = "Heat theft",
		description = "Every hit draws a thread of orange warmth back to the fox. Five threads make its next move flash-freeze.",
		counters = { heat = { max = 5, lifetime = 20 } },
	},
	rows = {
		M1 = {
			id = "S09.FrostFang",
			name = "Frost fang",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22–30 ("bites at range")
			hookOps = HEAT,
			-- Three snapping bites at range. Each closes a pair of ice jaws 10 tall on the target area (beat 1 bites top
			-- to bottom, beat 2 side to side, a little further on); the finisher's jaws (14 tall) stay as a crystal 13 tall.
			-- Every beat needs its own token:archetype (Combos rule) and the roster gives one token, so the beats differ by
			-- archetype (proposal): WAVE (the snap), CAGE (the jaws close round the target from both sides), STAMP (the
			-- finisher's jaws slam down from above and stay).
			beats = {
				{ archetype = "WAVE", footprint = { token = "D-S", scale = 0.8, anchor = "target" }, windup = 0.16, travel = 0.06, tail = 0.3, damage = 1.0, cooldown = 0.38 },
				{ archetype = "CAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target", forward = 3 }, windup = 0.16, travel = 0.06, tail = 0.3, damage = 1.05, cooldown = 0.38 },
				{
					archetype = "STAMP",
					footprint = { token = "D-S", anchor = "target" },
					windup = 0.24,
					travel = 0.06,
					tail = 0.55,
					damage = 1.5,
					cooldown = 0.55,
				},
			},
		},
		E = {
			id = "S09.GlacierVeil",
			name = "Glacier veil",
			archetype = "WALL",
			-- A curtain of blue ice 28 tall drops from above across the field (travel 0.25: it falls 40 studs onto the near
			-- edge of the disc) and slides through it like a blade (the tail), leaving a frost sheet. The landing's frost
			-- sheet floods the whole disc on the first damaging frame (law 10); enemies are thrown aside (Push, proposal).
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.7,
			travel = 0.25,
			tail = 1.3,
			damage = 4.0,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = HEAT,
		},
		F = {
			id = "S09.ColdSink",
			name = "Cold sink",
			archetype = "BEAM",
			-- A reverse beam. Orange heat streams out of the lane into the fox's mouth: the lane is placed from its far end
			-- back to the caster (turn 180, forward -70) and its front sweeps toward the mouth, so the lane turns white
			-- behind it. Slow (roster).
			footprint = { token = "L-M", turn = 180, forward = -70, sweep = { duration = 0.5 } },
			reach = 70,
			windup = 0.33,
			travel = 0.04,
			tail = 0.4,
			damage = 1.7,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = HEAT,
		},
		R = {
			id = "S09.WhiteBreath",
			name = "White breath",
			archetype = "WAVE",
			-- A long exhale. A rolling cone of frost fog 18 tall rolls out across the fan (part 1 sweeps it); ice lace
			-- crawls over everything it touches (Slow, proposal), then cracks (part 2).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.6, sweep = { duration = 0.5 }, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "F-M", at = 0.85, damage = 0.4 },
				},
			},
			reach = 32,
			windup = 0.5,
			travel = 0.05,
			tail = 0.6,
			damage = 1.9,
			hookOps = HEAT,
		},
		Q = {
			id = "S09.HeatEclipse",
			name = "Heat eclipse",
			archetype = "NOVA",
			-- Colour drains from the whole field toward the fox as hundreds of orange threads until the world is blue-grey
			-- and still; its fur glows like an ember (the 1.7 s wind-up). It lifts its muzzle and howls (release). A
			-- flash-freeze ring races out (part 1 sweeps D-L outward, Freeze: "every enemy cased inside"); a crown of ice
			-- spires 50 tall erupts behind the ring. The crown shatters from the centre outward (part 2).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", at = 0, damage = 0.4, sweep = { duration = 0.4 }, verbs = { { verb = "Freeze", duration = 2.0 } } },
					{ token = "D-L", at = 1.5, damage = 0.6 },
				},
			},
			reach = 30,
			windup = 1.7,
			travel = 0.15,
			tail = 1.9,
			damage = 4.6,
			hookOps = HEAT,
		},
	},
	variants = {},
}

return kit
