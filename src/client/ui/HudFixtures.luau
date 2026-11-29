-- U1 review data. Runtime progression and marketplace quotes belong to later phases.
local Fixtures = {}
Fixtures.order = { "First plot", "Training", "Field", "Guardian", "Carrying", "Mature", "High Power", "Solo" }
Fixtures.steps = {
	"Train with your pet",
	"Reach Level 2",
	"Defeat enemies in the Yard",
	"Reach Level 10",
	"Defeat the Yard guardian",
	"Collect the guardian pack",
	"Bank the pack at home",
	"Open your first pack",
	"Assign a pet to the pen",
	"Upgrade your training station",
	"Claim your health upgrade",
	"Equip your first trail",
	"Equip your first aura",
	"Collect your daily reward",
}
local fresh = {
	level = 1,
	xp = 0,
	goal = 100,
	power = 0,
	hp = 100,
	maxHp = 100,
	cash = 100,
	rebirth = 0,
	percent = 0,
	petLevel = 1,
	step = 1,
	progress = 0,
	mature = false,
	cargo = 0,
}

local changes = {
	Training = { power = 85, xp = 85, step = 2, progress = 0.85 },
	Field = { level = 7, power = 1080, xp = 115, goal = 220, hp = 150, maxHp = 172, step = 4, progress = 0.7 },
	Guardian = { level = 10, power = 2200, xp = 35, goal = 350, hp = 140, maxHp = 208, step = 5, progress = 0.4 },
	Carrying = { level = 10, power = 2500, xp = 134, goal = 350, hp = 208, maxHp = 208, step = 7, cargo = 1 },
	Mature = {
		level = 27,
		xp = 1120,
		goal = 3790,
		power = 25700,
		hp = 875,
		maxHp = 875,
		cash = 5910,
		percent = 100,
		mature = true,
		petLevel = 3,
		step = 0,
	},
	["High Power"] = {
		horizonPacks = 2, -- U1 fixture for the eight-card batch.
		level = 150,
		xp = 499e9,
		goal = 900e9,
		power = 6.5e12,
		hp = 547000,
		maxHp = 547000,
		cash = 1.03e12,
		rebirth = 1,
		percent = 88,
		mature = true,
		petLevel = 5,
		step = 0,
	},
	Solo = {
		level = 27,
		xp = 1120,
		goal = 3790,
		power = 25700,
		hp = 875,
		maxHp = 875,
		cash = 5910,
		percent = 100,
		mature = true,
		petLevel = 0,
		step = 0,
	},
}

function Fixtures.read(name)
	local state = table.clone(fresh)
	for k, v in changes[name] or {} do
		state[k] = v
	end
	return state
end

function Fixtures.short(n)
	for _, unit in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= unit[1] then
			local digits = string.format("%.2f", n / unit[1]):gsub("0+$", ""):gsub("%.$", "")
			return digits .. unit[2]
		end
	end
	return tostring(n)
end

Fixtures.routes = { "Rebirth", "Shop", "Upgrades", "Pets", "Worlds", "Rewards" }
Fixtures.moves = {
	{ key = "M1", icon = "Jab", name = "Spring jab", level = 0, seconds = 0.5 },
	{ key = "E", icon = "Wave", name = "Pressure wave", level = 1, seconds = 4 },
	{ key = "F", icon = "Roll", name = "Coil dash", level = 1, seconds = 3 },
	{ key = "R", icon = "Power", name = "Kinetic surge", level = 3, seconds = 6 },
	{ key = "T", icon = "Spikes", name = "Quill burst", level = 5, seconds = 8 },
}
return Fixtures
