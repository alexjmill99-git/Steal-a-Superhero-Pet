local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Targeting = require(ReplicatedStorage.Shared.BatTargeting)

local Geometry = {}
local EPSILON = 1e-5

function Geometry.Horizontal(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

function Geometry.Facing(vector, fallback)
	local flat = Geometry.Horizontal(vector)
	if flat.Magnitude > 0.001 then
		return flat.Unit
	end
	local facing = Geometry.Horizontal(fallback)
	return if facing.Magnitude > 0.001 then facing.Unit else -Vector3.zAxis
end

function Geometry.SolidParams()
	local excluded = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	-- Enemy rigs are never solids: hits on enemies go through their EnemyQueryHull candidates.
	local actors = Workspace:FindFirstChild("EnemyActors")
	if actors then
		table.insert(excluded, actors)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

function Geometry.Floor(position, params)
	local hit = Workspace:Raycast(position, -Vector3.yAxis * 30, params)
	return if hit then hit.Position else position
end

local function sweep(origin, displacement, radius, params)
	if displacement.Magnitude <= EPSILON then
		return nil
	end
	if radius > 0 then
		return Workspace:Spherecast(origin, radius, displacement, params)
	end
	return Workspace:Raycast(origin, displacement, params)
end

-- The clamp lives in the shared targeting module so client selection measures the same way.
function Geometry.NearestPoint(part, point)
	return Targeting.NearestPoint(part.CFrame, part.Size, point)
end

local function solidOverlap(point, radius, params)
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
	overlap.RespectCanCollide = true
	for _, part in Workspace:GetPartBoundsInRadius(point, radius, overlap) do
		if (Geometry.NearestPoint(part, point) - point).Magnitude < radius - EPSILON then
			return part
		end
	end
	return nil
end

function Geometry.LegalOrigin(root, proposed, probe, params)
	local radius = math.max(probe, 0.06)
	if solidOverlap(root, radius, params) then
		return root, true
	end
	local displacement = proposed - root
	local hit = sweep(root, displacement, radius, params)
	if hit then
		proposed = root + displacement.Unit * math.max(0, hit.Distance - 0.05)
	end
	if not solidOverlap(proposed, radius, params) then
		return proposed, false
	end

	-- Shapecasts skip initial overlap. Check the proxy backwards before launching.
	for step = 1, 8 do
		local sample = proposed:Lerp(root, step / 8)
		if not solidOverlap(sample, radius, params) then
			return sample, false
		end
	end
	return root, true
end

function Geometry.Visible(origin, point, params)
	local displacement = point - origin
	if displacement.Magnitude <= EPSILON then
		return true
	end
	local hit = Workspace:Raycast(origin, displacement, params)
	return not hit or hit.Distance >= displacement.Magnitude - 0.025
end

function Geometry.ProjectileContact(origin, displacement, probe, candidates, params)
	local solid = sweep(origin, displacement, probe, params)
	local selectedEnemy = nil
	local selected = solid
	local earliest = if solid then solid.Distance else math.huge
	if solidOverlap(origin, probe, params) then
		-- Find the incident face with a short reverse-origin cast if a moving solid
		-- crossed into the prior simulation position. Otherwise terminate harmlessly.
		local retreat = displacement.Unit * (probe * 2 + 0.05)
		local incident = sweep(origin - retreat, retreat, probe, params)
		return nil, incident, true
	end

	local included = {}
	for _, enemy in candidates do
		local hull = enemy.hull
		local nearest = Geometry.NearestPoint(hull, origin)
		if (nearest - origin).Magnitude <= probe + EPSILON then
			if earliest > EPSILON then
				return enemy, nil, false, nearest
			end
		else
			included[hull] = enemy
		end
	end
	if next(included) then
		local enemyParams = RaycastParams.new()
		enemyParams.FilterType = Enum.RaycastFilterType.Include
		local hulls = {}
		for hull in included do
			table.insert(hulls, hull)
		end
		enemyParams.FilterDescendantsInstances = hulls
		local enemyContact = sweep(origin, displacement, probe, enemyParams)
		if enemyContact and enemyContact.Distance < earliest - EPSILON then
			selected = enemyContact
			selectedEnemy = included[enemyContact.Instance]
		end
	end
	return selectedEnemy, selected, false
end

return Geometry
