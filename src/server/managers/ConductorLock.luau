-- Proposal for Floor 14. Sample the avatar once. Every dimension below is post-roster.
local Lock = {}
local bolt = "GildedConductor.GroundBolt"
local lane = "GildedConductor.ConductorLane"
local disc = "GildedConductor.CrownDischarge"
function Lock.aim(key, source, target, velocity)
	if key == disc then
		return target
	end -- only face the target, no offset to the disc
	local delta = (target - source) * Vector3.new(1, 0, 1)
	local lead = velocity * Vector3.new(1, 0, 1) * (if key == bolt then 0.58 else 0.48)
	local cap = math.min(if key == bolt then 14 else 12, delta.Magnitude * 0.80)
	return target + if lead.Magnitude > cap then lead.Unit * cap else lead
end

function Lock.fit(floor, key, f)
	local h = floor.Size * 0.5 - Vector3.one * 0.5
	local basis = floor.CFrame
	local o = basis:PointToObjectSpace(f.origin)
	if key == bolt then
		-- Clamp the enlarged radius, including during enrage. Keep original vertical projection.
		local half = h - Vector3.one * f.radius
		f.origin = basis:PointToWorldSpace(
			Vector3.new(math.clamp(o.X, -half.X, half.X), o.Y, math.clamp(o.Z, -half.Z, half.Z))
		)
	elseif key == disc then
		f.radius = math.min(f.radius, h.X - math.abs(o.X), h.Z - math.abs(o.Z))
		if f.radius < 4 then
			return false
		end
	elseif key == lane then
		-- Solve at the near corners first and intersect the two far rails against each wall.
		local d = basis:VectorToObjectSpace(f.direction)
		local r = basis:VectorToObjectSpace(f.direction:Cross(Vector3.yAxis))
		for _, axis in { "X", "Z" } do
			if math.abs(r[axis]) > 1e-6 then
				f.width = math.min(f.width, 2 * (h[axis] - math.abs(o[axis])) / math.abs(r[axis]))
			end
		end
		for _, side in { -1, 1 } do
			local corner = o + r * (side * f.width * 0.5)
			for _, axis in { "X", "Z" } do
				if math.abs(d[axis]) > 1e-6 then
					f.length = math.min(f.length, (h[axis] - math.sign(d[axis]) * corner[axis]) / math.abs(d[axis]))
				end
			end
		end
		if f.width < 2 or f.length < 1 then
			return false
		end
	end
	return true
end
return Lock
