-- L09 Bigtop (was Floecrest): harbor seal, Tier 2, Rapid tempo, circus red, yellow and white.
-- Power: gag props.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L09 Bigtop").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/L09.patch renames them).
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7. Numbers are "proposal: L09" unless tagged;
-- damage sums follow the legacy L09 rows (ExtendedRosterCombatMoves L09: 1.02 / 3.65 / 1.9 / 1.15 x 2 / 4.65) so damage
-- per minute holds at today's values.
-- Body: AtlasPetRig "seal" (groups Body, Head, FaceJaw, FinL, FinR, Tail, Emitter, EmitterL, EmitterR). The props are
-- held at the flipper tips (FinL/FinR) on a pet cast and on the avatar's hand on a manual cast (client only).
--
-- Hook, Gags (baseline server op "stage", S16's module reused as is; batch 5 registry, lead pre-ruling 2 Dec 17:10):
-- every damaging part adds one gag to each enemy it hits (6 s, refreshed). At three the enemy is dazed: Stun 1.5 s
-- (bosses and guardians flinch and stagger as for every Stun) and a Gags Mark for 2.5 s, then the count resets.
-- Built differently from the kit (recorded for the owner): the server counts prop hits, not distinct props; every M1
-- beat and every Q wave is a different prop, so the two agree except for one prop hitting an enemy three times in 6 s.
-- Clients draw a star pip per gag and circling stars at the daze from the Mark CastVerb's stage targets.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local GAG = { op = "stage", key = "Gags", need = 3, amount = 1, lifetime = 6, verb = "Stun", duration = 1.5, mark = true, markLifetime = 2.5 }

return {
	id = "L09",
	name = "Bigtop",
	tempo = "Rapid", -- roster-4
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E: the high striker; ground residue 4 s)
	residue = "energy", -- confetti dust and scuffs in the palette
	palette = {
		core = c(255, 250, 236), -- white-hot cream (contact cores, the POW)
		saturated = c(186, 26, 34), -- circus red, darker than a poster red so the Director's caster rings read dark on the floor (J8)
		dark = c(72, 26, 24), -- deep red-brown tent shadow (alpha-blended haze, outline shells, floor marks); not near-black
		complement = c(255, 198, 36), -- circus yellow (trim, mallet bands, the spring, the bell)
	},
	hook = {
		name = "Gags",
		description = "Every move pulls a different oversized prop from nowhere. An enemy hit by three props is dazed, with stars circling its head.",
		stageKey = "Gags",
		stageNeed = 3,
	},
	rows = {
		M1 = {
			id = "L09ChestBrace",
			name = "Slapstick",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four beats, four props (roster): a giant flipper slap, a custard pie that splats 10 wide, a bicycle horn honk
			-- that is a ring wave, a ball bounced off its nose into the pack. Each beat its own archetype/token pair.
			beats = {
				-- 1: the flipper slap sweeps the fan (a cartoon flipper 10 tall).
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.14, travel = 0.04, tail = 0.36, damage = 0.95, cooldown = 0.63, hookOps = { GAG } },
				-- 2: the pie lands on the target and splats (the pie is 10 wide; its cream sheet runs to the disc edge).
				{ archetype = "METEOR", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.10, tail = 0.38, damage = 0.95, cooldown = 0.63, hookOps = { GAG } },
				-- 3: the horn honk: an upright ring wall 8 tall runs out around the caster.
				{ archetype = "NOVA", footprint = { token = "D-S", scale = 0.9, anchor = "caster" }, windup = 0.14, travel = 0.05, tail = 0.36, damage = 0.95, cooldown = 0.63, verbs = { { verb = "Push", distance = 6 } }, hookOps = { GAG } },
				-- 4 (finisher): a striped ball 13 across bounced off the nose down the short lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", sweep = { duration = 0.35 } },
					windup = 0.30, -- proposal: L09 (Studio full1: 0.22 gave anticipation 20%)
					travel = 0.05,
					tail = 0.5,
					damage = 1.25,
					cooldown = 0.75,
					verbs = { { verb = "Launch", height = 8, duration = 0.6 } },
					hookOps = { GAG },
				},
			},
		},
		E = {
			id = "L09FloePlate",
			name = "Big top mallet",
			archetype = "STAMP",
			-- A red and yellow mallet 26 tall appears in its flippers and comes down. Enemies pop out flat. Stun (roster).
			-- Tier 2 second set piece: a high striker on the disc rim rings its bell on the contact.
			footprint = { token = "D-M", anchor = "target" },
			reach = 30,
			windup = 0.55,
			travel = 0.06,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.6 } },
			hookOps = { GAG },
		},
		F = {
			id = "L09Underfloater",
			name = "Cannon shot",
			archetype = "RUSH",
			-- It climbs into a circus cannon and fires itself down the lane in a puff of confetti (roster). The confetti
			-- pops detonate along the lane behind the sweep front (the RUSH cut line).
			movement = { kind = "Dash", distance = 70, duration = 0.35, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.45 } },
			reach = 95,
			windup = 0.52, -- proposal: L09 (Studio r01: 0.32 gave anticipation 17% of the cast; the climb into the barrel)
			travel = 0.04,
			tail = 0.7,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { GAG },
		},
		R = {
			id = "L09IceRaftRoll",
			name = "Jack-in-the-box",
			archetype = "ERUPT",
			-- A wrapped box lands in the pack. A boxing glove on a spring 20 tall bursts out. Launch (roster). The box's walls
			-- flop open to the disc edge on the first damaging frame.
			footprint = { token = "D-S", anchor = "target" },
			reach = 34,
			windup = 0.42,
			travel = 0.12,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Launch", height = 14, duration = 0.9 } },
			hookOps = { GAG },
		},
		Q = {
			id = "L09PackIceSwell",
			name = "Greatest show",
			archetype = "RAIN",
			-- A striped big top 55 tall drops over the field and spotlights swing. Drum roll. Props rain down for 2.5 s:
			-- anvils, bowling balls, pies, a piano. The seal rides a unicycle along a high wire across the top, juggling
			-- bombs, and drops them one by one. The last thing to fall is a giant weight marked with its own face (roster).
			-- Five prop waves (parts 1-5, 0.5 s apart) and the weight (part 6) at 2.5 s.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.13 },
					{ token = "D-XL", anchor = "target", at = 0.5, damage = 0.13 },
					{ token = "D-XL", anchor = "target", at = 1.0, damage = 0.13 },
					{ token = "D-XL", anchor = "target", at = 1.5, damage = 0.13 },
					{ token = "D-XL", anchor = "target", at = 2.0, damage = 0.13 },
					{
						token = "D-L",
						anchor = "target",
						at = 2.5,
						damage = 0.35,
						verbs = { { verb = "Launch", height = 14, duration = 1.0 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 45, -- the tent stands over the target pack, ahead of the caster (its near edge 5 ahead)
			windup = 1.8, -- proposal: L09 (Studio r01: anticipation 18%; the tent drop and drum roll)
			travel = 0.1,
			tail = 2.6, -- proposal: L09 (the tent lifts by weight + 1.25)
			damage = 4.65,
			cooldown = 30,
			hookOps = { GAG },
		},
	},
	variants = {},
}
