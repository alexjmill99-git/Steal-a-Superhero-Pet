local Echowing = require(script.Parent.Pets.Echowing)

-- Release times and query shapes follow echowing/combat.md. Owner rule: every damaging input is a
-- large area-of-effect attack that hits every eligible enemy in its footprint (no target caps);
-- auto-targeting only supplies direction or centre. Sizes are the owner's large-area targets
-- (build/02 "Individual superpowers and large areas of effect"). Every footprint is centred on the
-- caster for sweeps, or the planted contact for bursts. Sector range is horizontal to the nearest point of the enemy's query
-- hull. Effect art covers the same footprint and extends at most 10% past it.
local moves = {
	{
		id = "EchoSweep",
		cooldown = 0.64,
		delay = 0.10,
		damage = 1.15,
		sector = 120,
		distance = 18,
	},
	{
		id = "ResonantBurst",
		cooldown = 25,
		delay = 0.60,
		damage = 4,
		speed = 64,
		distance = 28, -- proposal: sonic specials reach past the ground starters (Fresh 14:10–14:14 and 25:34)
		probe = 0.50,
		blast = 15,
	}, -- cooldown inferred from C 02:31.5
	{
		id = "NeedleNote",
		cooldown = 7,
		delay = 0.10,
		damage = 2,
		speed = 96,
		distance = 30,
		lane = 16,
	}, -- cooldown inferred from C 02:30.5
	{
		id = "EchoFan",
		cooldown = 9,
		delay = 0.30,
		damage = 2,
		sector = 180,
		distance = 18,
		centered = true,
	}, -- cooldown inferred from C 02:36.0
	{
		id = "OverdriveChorus",
		cooldown = 30,
		delay = 0.52,
		damage = 4.6,
		speed = 60,
		distance = 30,
		probe = 0.65,
		blast = 19,
		endpoint = true,
	},
}

-- Nearest-enemy auto-targeting, shared by client and server through BatTargeting.
-- Proposals for owner review. The reference's own targeting rule is open (combat.md).
local targeting = {
	acquireRange = 34, -- legacy default for callers without an explicit move or engagement range
	holdMargin = 4, -- proposal: companion steering may hold a target four studs beyond engagement range
	switchMargin = 2, -- proposal: switch early only when another is nearer by more than 2
	homingTurn = 240, -- proposal: projectile turn limit toward a locked target, degrees/s
}

for slot, move in moves do
	move.slot = slot
	move.level = Echowing.Moves[slot].level
	move.name = Echowing.Moves[slot].name
end

-- Keep the array iterable by slot: generic iteration does not see __index fields.
return setmetatable(moves, { __index = { Targeting = targeting } })
