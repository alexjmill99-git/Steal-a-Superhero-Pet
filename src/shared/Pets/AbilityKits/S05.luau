-- S05 Mistcloak · striped skunk · Tier 1 · Standard · jade and warning yellow. Power: toxic vapour.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S05 Mistcloak").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S05 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client layers and the pet performance: src/client/controllers/AbilitySpecies/S05.luau (MistcloakRig, skinned
-- body-plan rig, channels composed onto BodyPlanPose at Character+2). Species Niagara: src/shared/Vfx/S05MistcloakNiagara.luau.
--
-- Hook "Flammable", built as written with existing ops (S02's plant/detonate planted, S10's `part = n` filter and
-- `plant at = "ring"` helper, batch 1 registry): every vapour the kit makes stays on the field as green haze for 5 s
-- (plant kind "Haze": M1 billows, E banks, F spent cloud, R ball). Any spark ignites ALL live haze in the caster's zone
-- (detonate planted = "Haze": a disc of the haze's own radius at every cloud, then it is gone): the M1 finisher's spark
-- and the Q's tail click. R's tailwind tears every wisp off the field (detonate, the torn wisps sting what stands in
-- them) and packs it into one ball of haze in front of the caster (plant at = "ring", count 1, radius 0), so the next
-- spark sets the ball off as well. No cap: an enemy under three clouds takes three ignitions; haze left in another
-- zone is removed unexploded.
--
-- Numbers: windup/travel/tail are seconds (T00 header). Cooldowns and damage keep the legacy S05 values
-- (RosterCombatMoves S05: M1 0.65 / 0.91, E 20 / 1.65, F 8 / 1.95, R 12 / 2.25, Q 30 / 1.55) under the Standard class.
-- Every other number (timings, verbs, part shares, haze radii and ignition shares) is "proposal: S05 batch 1".

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function haze(radius, extra)
	local op = { op = "plant", kind = "Haze", at = "lane", count = 1, lifetime = 5, radius = radius }
	for k, v in extra or {} do
		op[k] = v
	end
	return op
end
local IGNITE = { op = "detonate", planted = "Haze", damage = 0.45 } -- the hook: every live haze cloud goes up

local kit = {
	id = "S05",
	name = "Mistcloak",
	power = "Toxic vapour",
	tempo = "Standard",
	rarityTier = 1,
	residue = "energy", -- a lit jade film (the palette colours the residue)
	-- core white-hot with a green cast; saturated toxic jade; dark deep bottle jade (alpha haze, outline shells);
	-- complement warning yellow (the Director's world dim and sky tint, sparks and fire).
	palette = { core = c(242, 255, 222), saturated = c(40, 214, 124), dark = c(14, 46, 34), complement = c(255, 214, 40) },
	accent = c(255, 214, 40),
	hook = {
		name = "Flammable",
		description = "Its vapour lingers as green haze for 5 s. Any of its sparks ignite all haze on the field.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Mist dart",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three tail flicks lob vapour balls that burst into billows 10 tall on and beside the target; every billow
			-- stays as haze. The third flick throws its ball and a spark off the tail: all three billows (and any other
			-- haze on the field) flash into flame columns. Each beat has its own archetype on the kit's D-S token.
			beats = {
				-- 1: left fan flick, billow left of the target.
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target", side = -4 }, windup = 0.18, travel = 0.14, tail = 0.34, damage = 0.9, cooldown = 0.6, hookOps = { haze(8) } },
				-- 2: right fan flick, a higher lob, billow right of the target.
				{ archetype = "METEOR", footprint = { token = "D-S", scale = 0.85, anchor = "target", side = 4, forward = 2 }, windup = 0.18, travel = 0.14, tail = 0.34, damage = 0.9, cooldown = 0.6, hookOps = { haze(8) } },
				-- 3 (finisher): both lobes flick; the ball bursts on the target and the spark ignites all haze.
				{
					archetype = "ERUPT",
					footprint = { token = "D-S", scale = 0.9, anchor = "target" },
					windup = 0.26,
					travel = 0.08,
					tail = 0.5,
					damage = 1.3,
					cooldown = 0.75,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { haze(8), IGNITE },
				},
			},
		},
		E = {
			name = "Vapor cloak",
			archetype = "WALL",
			-- Two rolling fog banks pour down the lane, the second rolling over the first: the lower bank 22 tall, the
			-- upper bank cresting it at about 32. The second bank leaves a burning (corrosive) field on the lane for 5 s
			-- and four clouds of haze along it.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.5, sweep = { duration = 0.8 } },
					{
						token = "L-L",
						at = 0.25,
						damage = 0.5,
						sweep = { duration = 0.8 },
						verbs = { { verb = "Burn", duration = 5, tick = 0.5, damage = 0.1, footprint = { token = "L-L" } } },
					},
				},
			},
			windup = 0.75,
			travel = 0.05,
			tail = 0.9,
			damage = 1.65,
			cooldown = 20,
			hookOps = { { op = "plant", kind = "Haze", at = "lane", count = 4, lifetime = 5, radius = 11, part = 2 } },
		},
		F = {
			name = "Condensation trap",
			archetype = "RAIN",
			-- A flat cloud forms 20 studs up over the target, beads, and drops a hard shower in two waves; the second
			-- slows. The spent cloud sinks into a haze cloud on the spot.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.45 },
					{ token = "D-M", anchor = "target", at = 0.45, damage = 0.55, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 30,
			windup = 0.5,
			travel = 0.12,
			tail = 0.75,
			damage = 1.95,
			cooldown = 8,
			hookOps = { haze(14, { part = 2 }) },
		},
		R = {
			name = "Tailwind inversion",
			archetype = "VORTEX",
			-- Both tail lobes fan backward and the wind runs in reverse: every haze cloud on the field is torn off the
			-- floor (each tear stings what stands in it) and streams into a ball 18 across in front of the caster, on a
			-- funnel 20 tall. Enemies in the fan are pulled in toward the caster, onto the ball. The ball is haze.
			footprint = { token = "F-M" },
			windup = 0.45,
			travel = 0.1,
			tail = 1.2,
			damage = 2.25,
			cooldown = 12,
			verbs = { { verb = "Pull", distance = 14, duration = 0.4 } },
			hookOps = {
				{ op = "detonate", planted = "Haze", damage = 0.3 },
				{ op = "plant", kind = "Haze", at = "ring", count = 1, ringRadius = 0, lifetime = 5, radius = 12 },
			},
		},
		Q = {
			name = "Closed weather",
			archetype = "DOMAIN",
			-- A scalloped dome of green fog 45 tall closes over the field ahead of the caster and thickens until the inside is a
			-- silhouette show (slows). The skunk steps out, turns its back and clicks one spark off its tail: the dome
			-- goes up as a rolling fireball that climbs into a mushroom 60 tall (launches), and every other haze cloud
			-- on the field goes up with it.
			footprint = {
				token = "MULTI",
				parts = {
					-- Lead ruling (30 Nov): the dome is anchored ahead of the caster (centre 22 forward, radius 27) so the
					-- follow camera stays outside it; the mushroom is the held peak.
					{ token = "D-L", scale = 0.9, forward = 22, at = 0, damage = 0.25, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-L", scale = 0.9, forward = 22, at = 1.7, damage = 0.75, verbs = { { verb = "Launch", height = 16, duration = 0.9 } } },
				},
			},
			reach = 34,
			windup = 1.45,
			travel = 0.05,
			tail = 2.4,
			damage = 1.55,
			cooldown = 30,
			hookOps = { { op = "detonate", planted = "Haze", damage = 0.45, part = 2 } },
		},
	},
	variants = {},
}

return kit
