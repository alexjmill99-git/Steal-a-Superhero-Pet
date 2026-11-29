-- T00: Studio-only fixture kit for the pet ability overhaul (package 2). It exercises every footprint
-- token, all eight verbs, a three- and a four-beat M1, all three tempo classes, each caster movement
-- kind and the boss rules. AbilityKits.IsMigrated("T00") is false outside Studio.
-- Every number here is "proposal: fixture" unless tagged otherwise; real species take theirs from the
-- roster files (reference-analysis/build/production/pet-ability-overhaul/roster-*.md).
--
-- Row fields (foundation-interfaces.md, "Package 2 publishes"):
--   name, archetype, footprint (FootprintTokens spec), reach, tempo, tier, windup, travel, tail, damage,
--   cooldown, verbs, movement, hookOps; M1 rows carry `beats` (each with its own footprint and values).
-- Times: windup is from acceptance to release, travel from release to the first damaging frame, tail
-- from that frame to the last visible frame (visual only, adds no hits). Multi-part footprints give each
-- part an `at` offset after the first damaging frame.
-- Verbs: { verb = "Launch", height, duration } { verb = "Pull", distance, duration } { verb = "Push", distance }
--   { verb = "Slow", duration } { verb = "Freeze" | "Stun", duration } { verb = "Mark", lifetime, ground? }
--   { verb = "Burn", duration, tick, damage, footprint } { verb = "Guard", duration, radius }
-- Movement: { kind = "Dash" | "Blink" | "Leap" | "Dive", distance, duration, height?, start?, immune?, immuneFor?, behind? }
-- Hook ops (AbilityMechanics/Hooks): gain, spend, plant, near, detonate.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local kit = {
	id = "T00",
	name = "Fixture",
	studioOnly = true,
	tempo = "Standard",
	residue = "energy", -- kit default; F, R, E, Q and the M1 finisher override it so every style is exercised
	palette ={ core = c(255, 255, 255), saturated = c(64, 214, 255), dark = c(20, 24, 48), complement = c(255, 150, 40) },
	hook = {
		name = "Charge",
		description = "R marks every enemy it hits. E detonates the marks inside its footprint and gains one Charge per detonation, plus one when it lands within 12 studs of a standing afterimage. F leaves an afterimage at the end of its dash for 4 s. The M1 finisher gains one Charge when it hits. Q spends all Charge for +25% damage per stack. Charge holds 3 and empties 10 s after the last gain.",
		counters = { Charge = { max = 3, lifetime = 10 } },
	},
	rows = {
		M1 = {
			name = "Fixture string",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22–30
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.85 }, windup = 0.12, travel = 0.04, tail = 0.30, damage = 1.0, cooldown = 0.40 },
				{ archetype = "BEAM", footprint = { token = "L-S", scale = 0.85 }, windup = 0.12, travel = 0.06, tail = 0.30, damage = 1.0, cooldown = 0.40 },
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.05, tail = 0.32, damage = 1.1, cooldown = 0.42 },
				{
					archetype = "NOVA",
					residue = "ice",
					footprint = { token = "F-M", scale = 0.9 },
					windup = 0.22,
					travel = 0.05,
					tail = 0.45,
					damage = 1.6,
					cooldown = 0.60,
					verbs = { { verb = "Push", distance = 10 } },
					hookOps = { { op = "gain", counter = "Charge", amount = 1, onHit = true } },
				},
			},
		},
		F = {
			name = "Fixture rush",
			residue = "electric",
			archetype = "RUSH",
			tempo = "Rapid",
			footprint = { token = "PATH", width = 16 },
			movement = { kind = "Dash", distance = 28, duration = 0.22, immune = true },
			windup = 0.18,
			travel = 0.08,
			tail = 0.70,
			damage = 1.65,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = { { op = "plant", kind = "Afterimage", at = "moveEnd", lifetime = 4 } },
		},
		R = {
			name = "Fixture vortex",
			residue = "ink",
			archetype = "VORTEX",
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.35,
			travel = 0.25,
			tail = 1.0,
			damage = 1.75,
			verbs = {
				{ verb = "Pull", distance = 14, duration = 0.4 },
				{ verb = "Slow", duration = 3 },
				{ verb = "Mark", lifetime = 8 },
			},
		},
		E = {
			name = "Fixture leap",
			residue = "sand",
			archetype = "LEAP",
			tempo = "Heavy",
			footprint = { token = "D-L", anchor = "moveEnd" },
			movement = { kind = "Leap", distance = 30, height = 12, duration = 0.55, start = -0.2, immune = true },
			windup = 0.50,
			travel = 0.0,
			tail = 1.6,
			damage = 4.2,
			verbs = { { verb = "Launch", height = 14, duration = 0.8 } },
			hookOps = {
				{ op = "detonate", scope = "footprint", damage = 1.2, gain = "Charge" },
				{ op = "near", kind = "Afterimage", radius = 12, gain = "Charge" },
			},
		},
		Q = {
			name = "Fixture domain",
			residue = "fire",
			archetype = "DOMAIN",
			tempo = "Heavy",
			movement = { kind = "Blink", distance = 36, behind = 4, duration = 0.05, immune = true, immuneFor = 0.45 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "RING", inner = 10, outer = 26, anchor = "moveEnd", at = 0, damage = 0.4, verbs = { { verb = "Freeze", duration = 1.6 } } },
					{
						token = "D-XL",
						anchor = "moveEnd",
						at = 0.6,
						damage = 0.6,
						verbs = { { verb = "Burn", duration = 4, tick = 0.5, damage = 0.15, footprint = { token = "D-S", scale = 0.85 } } },
					},
				},
			},
			windup = 0.70,
			travel = 0.10,
			tail = 2.5,
			damage = 4.4,
			verbs = { { verb = "Guard", duration = 2, radius = 20 } },
			hookOps = { { op = "spend", counter = "Charge", damagePerStack = 0.25 } },
		},
	},
	variants = {},
}

local v = kit.variants

-- Three-beat string in the Rapid class (the main M1 is the four-beat Standard string).
v["M1-3"] = {
	slot = "M1",
	name = "Fixture triple",
	archetype = "NOVA",
	tempo = "Rapid",
	reach = 24,
	beats = {
		{ archetype = "NOVA", footprint = { token = "D-S", scale = 0.85 }, windup = 0.10, travel = 0.03, tail = 0.28, damage = 1.0, cooldown = 0.38 },
		{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.10, travel = 0.05, tail = 0.28, damage = 1.0, cooldown = 0.38 },
		{ archetype = "SPIN", footprint = { token = "F-S" }, windup = 0.18, travel = 0.04, tail = 0.40, damage = 1.5, cooldown = 0.55, verbs = { { verb = "Stun", duration = 1.2 } } },
	},
}

-- One row per footprint token, Standard tempo, no verbs. Lanes and fans open from the caster; discs
-- and the ring land on the target point.
local function tokenRow(token, footprint, extra)
	local row = { slot = "E", name = "Token " .. token, archetype = "NOVA", footprint = footprint, windup = 0.3, travel = 0.05, tail = 0.6, damage = 1, cooldown = 18 }
	for key, value in extra or {} do
		row[key] = value
	end
	return row
end
for _, token in { "L-S", "L-M", "L-L", "L-XL" } do
	v["Token:" .. token] = tokenRow(token, { token = token }, { archetype = "BEAM" })
end
for _, token in { "F-S", "F-M", "F-L" } do
	v["Token:" .. token] = tokenRow(token, { token = token }, { archetype = "WAVE" })
end
for _, token in { "D-S", "D-M", "D-L", "D-XL" } do
	v["Token:" .. token] = tokenRow(token, { token = token, anchor = "target" }, { archetype = "STAMP", reach = 60 })
end
v["Token:RING"] = tokenRow("RING", { token = "RING", inner = 8, outer = 20, anchor = "target" }, { archetype = "NOVA", reach = 60 })
v["Token:MULTI"] = tokenRow("MULTI", {
	token = "MULTI",
	parts = { { token = "L-S", at = 0 }, { token = "D-S", anchor = "target", at = 0.3 } },
}, { archetype = "ERUPT", reach = 50 })
v["Token:PATH"] = tokenRow("PATH", { token = "PATH", width = 16 }, {
	archetype = "RUSH",
	movement = { kind = "Dash", distance = 24, duration = 0.22, immune = true },
})

-- One row per verb.
local function verbRow(name, footprint, verbs, extra)
	local row = { slot = "R", name = "Verb " .. name, archetype = "VORTEX", footprint = footprint, reach = 50, windup = 0.3, travel = 0.05, tail = 0.8, damage = 0.6, cooldown = 11.8, verbs = verbs }
	for key, value in extra or {} do
		row[key] = value
	end
	return row
end
local disc = { token = "D-M", anchor = "target" }
v["Verb:Launch"] = verbRow("Launch", disc, { { verb = "Launch", height = 14, duration = 0.8 } })
v["Verb:Pull"] = verbRow("Pull", disc, { { verb = "Pull", distance = 14, duration = 0.4 } })
v["Verb:Push"] = verbRow("Push", { token = "F-M" }, { { verb = "Push", distance = 18 } }, { archetype = "NOVA", reach = 32 })
v["Verb:Slow"] = verbRow("Slow", disc, { { verb = "Slow", duration = 3 } })
v["Verb:Freeze"] = verbRow("Freeze", disc, { { verb = "Freeze", duration = 1.6 } })
v["Verb:Stun"] = verbRow("Stun", disc, { { verb = "Stun", duration = 1.5 } })
v["Verb:Mark"] = verbRow("Mark", disc, { { verb = "Mark", lifetime = 8 } }, { archetype = "MARK" })
v["Verb:MarkGround"] = verbRow("MarkGround", { token = "D-S", anchor = "target" }, { { verb = "Mark", lifetime = 8, ground = true } }, { archetype = "MARK" })
v["Verb:Detonate"] = verbRow("Detonate", { token = "D-L", anchor = "target" }, {}, {
	archetype = "MARK",
	hookOps = { { op = "detonate", scope = "all", damage = 1.2, gain = "Charge" } },
})
v["Verb:Burn"] = verbRow("Burn", { token = "D-S", anchor = "target" }, {
	{ verb = "Burn", duration = 4, tick = 0.5, damage = 0.15, footprint = { token = "D-S" } },
}, { archetype = "TOTEM" })
v["Verb:Guard"] = verbRow("Guard", { token = "D-S" }, { { verb = "Guard", duration = 2, radius = 20 } }, { archetype = "NOVA", reach = 16 })

-- One base row per tempo class; only the class differs.
for _, tempo in { "Rapid", "Standard", "Heavy" } do
	v["Tempo:" .. tempo] = { slot = "R", name = "Tempo " .. tempo, archetype = "STAMP", tempo = tempo, footprint = { token = "D-M", anchor = "target" }, reach = 50, windup = 0.3, travel = 0.05, tail = 0.8, damage = 2, cooldown = 11.8 }
end

-- One row per caster movement kind.
v["Move:Dash"] = { slot = "F", name = "Move dash", archetype = "RUSH", footprint = { token = "D-S", anchor = "moveEnd" }, movement = { kind = "Dash", distance = 24, duration = 0.22, immune = true }, windup = 0.18, travel = 0.05, tail = 0.6, damage = 1, cooldown = 7.8 }
v["Move:Blink"] = { slot = "F", name = "Move blink", archetype = "BLINK", footprint = { token = "D-S", anchor = "moveEnd" }, movement = { kind = "Blink", distance = 30, behind = 4, duration = 0.05, immuneFor = 0.3, immune = true }, windup = 0.25, travel = 0.05, tail = 0.6, damage = 1, cooldown = 7.8 }
v["Move:Leap"] = { slot = "E", name = "Move leap", archetype = "LEAP", footprint = { token = "D-M", anchor = "moveEnd" }, movement = { kind = "Leap", distance = 30, height = 12, duration = 0.55, immune = true }, windup = 0.4, travel = 0, tail = 1.2, damage = 1, cooldown = 18 }
v["Move:Dive"] = { slot = "E", name = "Move dive", archetype = "DIVE", footprint = { token = "PATH", width = 16 }, movement = { kind = "Dive", distance = 36, height = 10, duration = 0.6, immune = true }, windup = 0.4, travel = 0.05, tail = 1.2, damage = 1, cooldown = 18 }
-- A blink and a dash with no immunity, for the immunity contrast.
v["Move:BlinkOpen"] = { slot = "F", name = "Move blink open", archetype = "BLINK", footprint = { token = "D-S", anchor = "moveEnd" }, movement = { kind = "Blink", distance = 30, behind = 4, duration = 0.05 }, windup = 0.25, travel = 0.05, tail = 0.6, damage = 1, cooldown = 7.8 }
v["Move:DashOpen"] = { slot = "F", name = "Move dash open", archetype = "RUSH", footprint = { token = "D-S", anchor = "moveEnd" }, movement = { kind = "Dash", distance = 24, duration = 0.22 }, windup = 0.18, travel = 0.05, tail = 0.6, damage = 1, cooldown = 7.8 }

-- Delivery archetypes that need more than one damaging instant (pet-ability-overhaul.md "Delivery archetypes").
local function archRow(name, archetype, footprint, extra)
	local row = { slot = "E", name = "Arch " .. name, archetype = archetype, footprint = footprint, reach = 95, windup = 0.3, travel = 0.05, tail = 0.8, damage = 1, cooldown = 18 }
	for key, value in extra or {} do
		row[key] = value
	end
	return row
end
-- WAVE / FISSURE: a front races the full L-L lane in 0.6 s and reaches each enemy when it gets there.
v["Arch:WAVE"] = archRow("wave", "WAVE", { token = "L-L", sweep = { duration = 0.6 } })
-- RETURN: out and back along the lane; each pass hits once for half the damage.
v["Arch:RETURN"] = archRow("return", "RETURN", { token = "L-M", sweep = { duration = 0.5, passes = 2 } })
-- WALL: a wall sweeps the lane and shoves what it reaches 10 studs on along the lane.
v["Arch:WALL"] = archRow("wall", "WALL", { token = "L-M", sweep = { duration = 0.7 } }, { verbs = { { verb = "Push", distance = 10 } } })
-- NOVA: a ring expands from the target point across a D-L disc in 0.5 s.
v["Arch:NOVA"] = archRow("nova", "NOVA", { token = "D-L", anchor = "target", sweep = { duration = 0.5 } }, { reach = 60 })
-- CLONES: three afterimage lanes strike at once from -40, 0 and +40 degrees off the aim.
v["Arch:CLONES"] = archRow("clones", "CLONES", {
	token = "MULTI",
	parts = { { token = "L-S", turn = -40 }, { token = "L-S" }, { token = "L-S", turn = 40 } },
})
-- CHAIN: an L-S bolt, then arcs jump up to 3 times (20 studs) with a 10-radius blast at each node.
v["Arch:CHAIN"] = archRow("chain", "CHAIN", { token = "L-S", chain = { jumps = 3, range = 20, radius = 10, delay = 0.12 } })
-- ROAMER: a D-S hazard planted on the target rolls 30 studs along the aim over 5 s, ticking every 0.5 s.
v["Arch:ROAMER"] = archRow("roamer", "ROAMER", { token = "D-S", anchor = "target" }, {
	reach = 60,
	verbs = { { verb = "Burn", duration = 5, tick = 0.5, damage = 0.2, travel = 30, hazard = true, footprint = { token = "D-S", scale = 0.85 } } },
})

return kit
