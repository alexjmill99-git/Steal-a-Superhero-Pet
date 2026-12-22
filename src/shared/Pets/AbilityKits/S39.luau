-- S39 Jadestance (was Reedveil): grey heron, Tier 3, Standard tempo, jade chi and ink grey. Power: chi martial artist.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S39 Jadestance").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence migrates S39
-- (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers and the atlas crane's cast performance: src/client/controllers/AbilitySpecies/S39.luau.
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
--
-- Hook "Stances", built as written (Phase 4 batch 2, op `gain at = "idle"` plus S01's `spend` + `scale` with
-- `reachOnly`, AbilityMechanics/init.luau): between moves it holds a stance, and every second no cast of that caster
-- runs builds one chi (counter Chi, max 4; the gain is added at the next acceptance). Full chi is spent by the next
-- strike, which doubles its reach: lane lengths, radii and caster-relative offsets x2, lane widths kept, damage held
-- (owner, 29 Nov). The state rides to clients as abilityKit.hook.chi and the client draws the rising jade aura.
--
-- Numbers: windup/travel/tail are seconds (T00 header). Damage and cooldowns keep the legacy S39 rows
-- (ExtendedRosterCombatMoves S39: M1 1.02 / 0.64 s, E 3.65 / 18 s, F 2 x 0.95 / 7.8 s, R 2.3 / 11.8 s, Q 4.65 / 30 s)
-- under the Standard class. Every number the roster line doesn't state is "proposal: S39".

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook (roster: "Each second held builds chi ... full chi doubles the next strike's reach"; max 4 is a proposal).
local SPEND = { op = "spend", counter = "Chi", need = 4, scale = 2, reachOnly = true }
local STANCE = { op = "gain", counter = "Chi", at = "idle", rate = 1 }
local HOOK = { STANCE, SPEND }

return {
	id = "S39",
	name = "Jadestance",
	power = "Chi martial artist",
	tempo = "Standard", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	-- core white jade; saturated jade (yellow-leaning, so it reads apart from S06 radar green, S04 mint, S11 teal and
	-- S18 emerald glass); dark ink grey (sumi wash, alpha blended, never near-black); complement cinnabar (the
	-- Director's world-dim tint, and the third hue: the dragon's eyes and seal stamps).
	palette = { core = c(236, 255, 228), saturated = c(80, 204, 104), dark = c(38, 44, 42), complement = c(206, 58, 48) },
	accent = c(176, 226, 180), -- second hue: pale celadon (after-image bodies, feather vanes)
	hook = {
		name = "Stances",
		description = "It holds a martial stance between moves. Each second held builds chi, shown as a rising jade aura, and full chi doubles the next strike's reach.",
		counters = { Chi = { max = 4 } },
	},
	rows = {
		M1 = {
			id = "S39ReedSpit",
			name = "Heron form",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- A four-strike form. Each strike throws a jade after-image of the limb 10 tall (the finisher's knee 14).
			beats = {
				-- 1, beak jab: the neck after-image rises 10 from the caster and spears the beak 24 down a short lane. No lane
				-- token is that short (L-S -15% is 13.6 x 42.5), so the hit test is clipped to 28 (S01's `clip`, G14 ruling).
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, clip = 28, sweep = { duration = 0.1 } }, windup = 0.15, travel = 0.04, tail = 0.3, damage = 1.0, cooldown = 0.40, hookOps = HOOK },
				-- 2, wing chop: a wing after-image of seven feather strokes chops down across a 120 deg fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.15, travel = 0.04, tail = 0.3, damage = 1.0, cooldown = 0.40, hookOps = HOOK },
				-- 3, sweeping leg: a leg after-image (hip 10 up) rakes its toes round a 140 deg arc on the floor.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.8 }, windup = 0.16, travel = 0.05, tail = 0.32, damage = 1.05, cooldown = 0.42, hookOps = HOOK },
				-- 4 (finisher), rising knee: a knee after-image drives up out of the floor to 14 on the target and launches.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					reach = 18,
					windup = 0.22,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Launch", height = 10, duration = 0.7 } },
					hookOps = HOOK,
				},
			},
		},
		E = {
			id = "S39FenCurtain",
			name = "Thousand beaks",
			archetype = "BARRAGE",
			-- Its neck blurs. A hundred jade beak strikes fill the lane in a second as a wall of after-images 22 tall; the
			-- strikes at the moving front fall from 27 (added: E needs a 24+ hero). Five overlapping passes run the lane
			-- 0.05 s apart, so every enemy in it takes all five (no caps).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.2, sweep = { duration = 0.8 } },
					{ token = "L-L", at = 0.05, damage = 0.2, sweep = { duration = 0.8 } },
					{ token = "L-L", at = 0.1, damage = 0.2, sweep = { duration = 0.8 } },
					{ token = "L-L", at = 0.15, damage = 0.2, sweep = { duration = 0.8 } },
					{ token = "L-L", at = 0.2, damage = 0.2, sweep = { duration = 0.8 }, verbs = { { verb = "Push", distance = 8 } } },
				},
			},
			reach = 95,
			windup = 0.75, -- the neck draws back and coils (anticipation >= 25% of the cast)
			travel = 0.04,
			tail = 1.0, -- tail >= anticipation + release
			damage = 3.65,
			cooldown = 18,
			hookOps = HOOK,
		},
		F = {
			id = "S39FilterBed",
			name = "One-inch wing",
			archetype = "CHARGE",
			-- It rests a wingtip on the air and holds for half a second while the chi point charges in three tiers (an ink
			-- ensō closes round it). A point-blank shock sphere 16 tall bursts from the wingtip. Push, far.
			footprint = { token = "D-S", forward = 7 },
			reach = 23,
			windup = 0.55,
			travel = 0.03,
			tail = 0.7,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 18 } },
			hookOps = HOOK,
		},
		R = {
			id = "S39MarshFan",
			name = "Crane's balance",
			archetype = "SPIN",
			residue = "ink",
			-- It rises on one leg and turns once with both wings out. A ring of chi 44 across sweeps at head height, raising a
			-- crown of jade feather strokes 18 tall round it as it passes (added: R needs a 16+ hero).
			footprint = { token = "D-M" },
			reach = 22,
			windup = 0.55,
			travel = 0.05,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.2 } },
			hookOps = HOOK,
		},
		Q = {
			id = "S39RisingFen",
			name = "Jade dragon",
			archetype = "WAVE",
			residue = "ink",
			-- Phase 1: it sinks into a deep stance and its aura climbs to 40 tall, taking the shape of a dragon coiled round
			-- it (head crest 48), scales and whiskers drawn in jade light over an ink wash. Phase 2: it punches; the dragon
			-- uncoils down the lane, 100 long, roaring, jaws open, and bites down at the far end. The lane is L-XL clipped to
			-- 100 (G14); the bite is its own disc at the far end.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", clip = 100, at = 0, damage = 0.55, sweep = { duration = 0.55 }, verbs = { { verb = "Push", distance = 12 } } },
					{ token = "D-M", scale = 0.8, forward = 88, at = 0.62, damage = 0.45, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- Ultimate K.O. launch
				},
			},
			reach = 100,
			windup = 1.6,
			travel = 0.05,
			tail = 1.9,
			damage = 4.65,
			cooldown = 30,
			hookOps = HOOK,
		},
	},
	variants = {},
}
