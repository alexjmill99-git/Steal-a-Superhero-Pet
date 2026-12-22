-- Shared combat-warning test for pet effects. The legacy passive effects (one idle billboard sprite per socket and
-- the planted wake trail, from PetPassiveCatalog sheets) were removed for every pet on 11 Dec 2026 (owner).
-- Special pets wear PetAura instead; PetPassiveCatalog still feeds the paid shop's illustrated preview poses.
local CollectionService = game:GetService("CollectionService")
local Passives = {}

local warnings, nextWarningRead = {}, 0
local function nearWarning(position, now)
	if now >= nextWarningRead then
		table.clear(warnings)
		-- One read per client, shared by the entire pen/team.
		for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
			if part:IsA("BasePart") then
				table.insert(warnings, { part.Position, math.max(part.Size.X, part.Size.Z) * 0.5 + 7 })
			end
		end
		nextWarningRead = now + 0.08
	end
	for _, warning in warnings do
		if (position - warning[1]).Magnitude < warning[2] then
			return true
		end
	end
	return false
end
-- Used by PetAura, so the aura yields to the same warnings the old passive did.
Passives.nearWarning = nearWarning

return Passives
