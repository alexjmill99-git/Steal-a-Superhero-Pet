--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Progression = require(ReplicatedStorage.Shared.Progression)

local PenIncome = {}

-- A single resident's contribution to PetRoleProfile.Rate.
function PenIncome.rate(species: string, level: number, multiplier: number): number
	return Catalog.Rate(species, level) * multiplier
end

function PenIncome.format(value: number): string
	local rounded = math.round(value * 100) / 100
	return if rounded >= 1000 then Progression.Short(rounded) else tostring(rounded)
end

return PenIncome
