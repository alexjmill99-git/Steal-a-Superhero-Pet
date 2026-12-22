-- S26 Zephyroo (jerboa), pet ability overhaul Phase 4 batch 3. Its presence migrates S26.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S26 Zephyroo"):
--   Tier 2 · Rapid · sand gold and pale lilac · Power: Gravity control · Hook: Airtime.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo. Cooldowns not written here use Tempo.Today.
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs are the roster line (owner-approved design);
-- every other number is "proposal: S26 batch 3" for the owner's batch review.
--
-- Hook "Airtime" (server op `airtime`, batch 3, approved by the batch 3 lead 1 Dec): every move ends in a hop. Each cast
-- sets the caster's hop until 0.8 s after its last damaging part. An E, F, R or Q accepted while the caster is still in
-- that hop is cast in the air and gains one downward shock ring: a D-S disc at the caster's floor, landing with the
-- move's first damaging part, for 30% of the move's damage (no verb, no cap, zone scoped). M1 beats only start the hop.
--
-- Built differently from the roster line (lead accepted, 1 Dec):
--   E: the server moves the caster on one Leap arc (80 studs, apex 20); the five landings are five D-S rings at negative
--      `at` under the arc (the S07 precedent), and the pet's body shows the five hops.
--   R: Pull draws enemies to the fan's vertex (a Pull can't carry them past it); a set-down disc at the caster lands them.
--   Q: the pinball lasts 1.0 s, not 1.5 (Launch's longest flight is 1.0 s, and aloft enemies are outside the hit slab).
--
-- Rig (cloud, rebuild S8): ZephyrooRig, skinned body-plan (kind hopper, BodyPlanPose profile S26, no PoseSet), 24 bones
-- incl. CastOrigin, GroundFX, Label. Performances: AbilitySpecies/S26.luau (channel map, multiplied onto profile.drives).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook. Every row and beat starts the hop; E, F, R and Q also gain the in-air ring.
local HOP = { op = "airtime", window = 0.8 }
local AIR = { op = "airtime", window = 0.8, ring = { token = "D-S", share = 0.3 } }

local kit = {
	id = "S26",
	name = "Zephyroo",
	power = "Gravity control",
	tempo = "Rapid",
	residue = "sand", -- sand-gold dust that hangs and settles (package 5 residue style)
	rarityTier = 2,
	-- No near-white (lead review 2, as S33): the Director draws its floor rings and aura from `saturated` and `core`, and a
	-- pale pair came out as a white disc under every move. core: hot sand gold (leading edges, rims); saturated: deep
	-- lilac (the gravity field, rings and ribbons); dark: dusk mauve-brown (alpha dust, slabs, haze, never near-black);
	-- complement: dusk mauve, the Director's dim tint. accent: sand gold (bricks, debris, the bound arcs, the tassel band).
	palette = { core = c(240, 206, 142), saturated = c(146, 108, 214), dark = c(78, 52, 66), complement = c(108, 78, 104), accent = c(214, 168, 86) },
	hook = {
		name = "Airtime",
		description = "It never needs to land. Every move ends in a hop, and a move cast before that hop lands drops a downward shock ring for 30% more damage.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S26.TasselKick",
			name = "Tassel kick",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22–30
			-- Hop, kick, hop, kick, tail whip. Each kick throws a short air cone 8+ tall; the tassel draws a lilac ribbon
			-- through the whole string. Every beat has its own token and archetype (Combos rule, G6): a forward kick (fan
			-- cone), an axe kick down onto the target (downward cone), and a 360 tail whip (ribbon ring, the finisher).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9, sweep = { duration = 0.1 } }, windup = 0.16, travel = 0.04, tail = 0.3, damage = 1.0, cooldown = 0.36, hookOps = { HOP } },
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.18, travel = 0.06, tail = 0.32, damage = 1.05, cooldown = 0.36, hookOps = { HOP } },
				{
					archetype = "SPIN",
					footprint = { token = "D-M", scale = 1.15 },
					windup = 0.26,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.5,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { HOP },
				},
			},
		},
		E = {
			id = "S26.ZephyrVault",
			name = "Zephyr vault",
			archetype = "LEAP",
			-- Five great bounds down the lane, each 20 high. Every landing throws a ring (D-S x0.85, 27 across: the roster's
			-- 18 rounded up to the smallest token) and a dust plume 16 tall; the fifth landing throws a sand-gold gravity
			-- spout 26 tall (hero element, slot minimum 24; Tier 2's second set piece). The rings land under the arc as the
			-- caster passes (t = 0.2 .. 1.0 of the 1.3 s Leap), anchored back from the landing point. Push.
			-- behind = -80 keeps the full 80-stud arc: a Leap otherwise lands on a target inside its distance
			-- (CasterMovement.Plan lands on the target when toTarget <= distance + behind), which would strand the rings.
			movement = { kind = "Leap", distance = 80, height = 20, duration = 1.3, start = 0, behind = -80, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", scale = 0.85, anchor = "moveEnd", forward = -64, at = -1.04, damage = 0.18, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "D-S", scale = 0.85, anchor = "moveEnd", forward = -48, at = -0.78, damage = 0.18, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "D-S", scale = 0.85, anchor = "moveEnd", forward = -32, at = -0.52, damage = 0.18, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "D-S", scale = 0.85, anchor = "moveEnd", forward = -16, at = -0.26, damage = 0.18, verbs = { { verb = "Push", distance = 6 } } },
					{ token = "D-S", scale = 0.85, anchor = "moveEnd", at = 0, damage = 0.28, verbs = { { verb = "Push", distance = 8 } } },
				},
			},
			reach = 80,
			windup = 0.8,
			travel = 0,
			tail = 1.1,
			damage = 4.0,
			hookOps = { AIR },
		},
		F = {
			id = "S26.DeadStop",
			name = "Dead stop",
			archetype = "NOVA",
			-- It hops up and freezes in mid-air (a Dive: up in 0.1 s, held, down in the last 0.1 s). All its motion leaves it
			-- as one flat upright ring 14 tall (hero element, slot minimum 12) that expands to the disc's edge. Stun.
			movement = { kind = "Dive", distance = 4, height = 7, duration = 0.5, start = 0, immune = true },
			footprint = { token = "D-S", forward = 2 },
			-- The ring leaves at the middle of the hold (0.25 s before the Dive lands).
			travel = -0.25,
			reach = 16,
			windup = 0.34,
			tail = 0.7,
			damage = 1.6,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { AIR },
		},
		R = {
			id = "S26.HeelTransfer",
			name = "Heel transfer",
			archetype = "VORTEX",
			-- It kicks the air itself. Enemies in the fan are swept up a lilac spiral 18 tall (hero element, slot minimum 16)
			-- that arcs back over the caster, and set down at its heels with a thump. Pull.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.6, verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-S", scale = 0.85, at = 0.45, damage = 0.4 },
				},
			},
			reach = 32,
			windup = 0.55,
			travel = 0.08,
			tail = 1.0,
			damage = 1.8,
			hookOps = { AIR },
		},
		Q = {
			id = "S26.ZeroGravityHop",
			name = "Zero-gravity hop",
			archetype = "DOMAIN",
			-- It stamps both feet (the wind-up). Gravity lets go inside a field 45+ tall framed by faceted lilac ribs: enemies,
			-- palette bricks, dust slabs and dropped loot drift upward, turning (Launch 20 at release, back down 0.1 s before the slam so the slam finds them in the hit slab). The jerboa bounces
			-- between them like a pinball for 1.0 s, each touch a small burst, reaches the top, flips and stamps down:
			-- everything falls at once (the slam, as the Dive lands). The field is centred 26 studs ahead of the caster (the
			-- caster stamps just inside its near rim), so the follow camera, 24 studs back, always stays outside its frame
			-- (a target anchor put the field round the avatar when a target stood close). Launch then slam.
			movement = { kind = "Dive", distance = 4, height = 10, duration = 1.0, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", forward = 26, at = -1.0, damage = 0.35, verbs = { { verb = "Launch", height = 20, duration = 0.9 } } },
					{ token = "D-L", forward = 26, at = 0, damage = 0.65, verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 56, -- the field's far rim (26 ahead + radius 30)
			windup = 1.1,
			travel = 0,
			tail = 2.1,
			damage = 4.4,
			hookOps = { AIR },
		},
	},
	variants = {},
}

return kit
