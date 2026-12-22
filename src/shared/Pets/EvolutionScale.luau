-- Only primary and support bodies grow. Measurements are relative to the authored rig.
local Evolution = require(script.Parent.Evolution)
local active = require(script.Parent.PackCatalog).Rules.active
local EvolutionScale = { Steps = Evolution.Rows }

function EvolutionScale.ForLevel(level)
	level = math.clamp(level or 1, 1, Evolution.MaxLevel)
	if not active then
		level = if level >= 5 then 5 elseif level >= 3 then 3 else 1
	end
	return Evolution.Rows[level].scale
end

-- Body scale of `player`'s `species` while it is on the team.
function EvolutionScale.ForPlayer(player, species)
	return EvolutionScale.ForLevel(player:GetAttribute("PetLevel" .. species))
end

-- Copy of a StarterBodyProfile entry with every stud measurement multiplied by `k`.
function EvolutionScale.Profile(profile, k)
	if not profile or k == 1 then
		return profile
	end
	local scaled = table.clone(profile)
	scaled.Scale = (profile.Scale or 1) * k
	for _, key in { "BarHeight", "ShadowWidth", "ShadowLength", "GroundLift", "BodyRadius" } do
		if type(profile[key]) == "number" then
			scaled[key] = profile[key] * k
		end
	end
	if typeof(profile.CastOrigin) == "Vector3" then
		scaled.CastOrigin = profile.CastOrigin * k
	end
	scaled.EvolutionScale = k
	return scaled
end

return EvolutionScale
