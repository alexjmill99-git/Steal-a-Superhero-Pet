local Evolution = require(script.Parent.Evolution)
local Names = require(script.Parent.Names)
local Catalog = require(script.Parent.PackCatalog)

local Echowing = {
	Id = "S02",
	Name = Names.S02,
	MaxLevel = Evolution.MaxLevel,
	PlaceCount = 10,
	PenReach = 9,
	TrainingPower = 5,
	TrainingInterval = 0.25,
	Moves = {
		{ name = "Echo sweep", level = Evolution.Unlocks[1] },
		{ name = "Resonant burst", level = Evolution.Unlocks[2] },
		{ name = "Needle note", level = Evolution.Unlocks[3] },
		{ name = "Echo fan", level = Evolution.Unlocks[4] },
		{ name = "Overdrive chorus", level = Evolution.Unlocks[5] },
	},
}

function Echowing.Rate(level)
	return Catalog.Rate(Echowing.Id, level)
end

-- Derived from A 00:48/02:00 and Fresh 01:14: the server carries fractional
-- threshold costs. Only the HUD's per-level denominator and remainder are floored.
local function rawLevelCost(level)
	return 100 * 1.15 ^ (level - 1)
end

local levelStarts = { 0 }
function Echowing.PowerAtLevel(level)
	for prior = #levelStarts, level - 1 do
		levelStarts[prior + 1] = levelStarts[prior] + rawLevelCost(prior)
	end
	return levelStarts[level]
end

function Echowing.LevelCost(level)
	-- Fresh 01:02: the level-two HUD explicitly reads 20/114 at 120 Power.
	return if level == 2 then 114 else math.floor(rawLevelCost(level))
end

function Echowing.Plot(number)
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	local plots = hub and hub:FindFirstChild("Plots")
	return if plots and type(number) == "number" then plots:FindFirstChild(string.format("Plot%02d", number)) else nil
end

function Echowing.Gate(plot)
	local enclosure = plot:FindFirstChild("Enclosure")
	return enclosure and enclosure:FindFirstChild("GatePier1")
end

function Echowing.Dispatch(plot)
	local dispatch = plot:FindFirstChild("PenDispatch")
	return dispatch and dispatch:FindFirstChild("Key")
end

function Echowing.TrainingDeck(plot)
	local station = plot:FindFirstChild("TrainingPoint")
	return station and station:FindFirstChild("TrainingDeckHull")
end

return Echowing
