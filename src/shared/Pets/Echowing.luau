local Names = require(script.Parent.Names)

local Echowing = {
	Id = "S02",
	Name = Names.S02,
	MaxLevel = 5,
	EvolutionCopies = 5,
	PlaceCount = 10,
	PenReach = 9,
	TrainingPower = 5,
	TrainingInterval = 0.25,
	Moves = {
		{ name = "Echo sweep", level = 1 },
		{ name = "Resonant burst", level = 1 },
		{ name = "Needle note", level = 1 },
		{ name = "Echo fan", level = 3 },
		{ name = "Overdrive chorus", level = 5 },
	},
}

function Echowing.Rate(level)
	return math.floor(5 * (1 + 0.5 * (level - 1)) + 0.5)
end

function Echowing.LevelCost(level)
	return if level == 2 then 114 else math.floor(100 * 1.15 ^ (level - 1))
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
