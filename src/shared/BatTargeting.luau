-- Nearest-enemy auto-targeting shared by the owner's client and the combat server so both pick
-- the same enemy. Pure functions: no instances are read here.
--
-- A candidate is { id: string, generation: number, cframe: CFrame, size: Vector3, ... }.
-- Distance is horizontal, from the avatar root to the nearest point of the candidate's hull.
local Moves = require(script.Parent.BatMoves)

local Targeting = {}
local tuning = Moves.Targeting
Targeting.AcquireRange = tuning.acquireRange
Targeting.HoldMargin = tuning.holdMargin
Targeting.SwitchMargin = tuning.switchMargin
Targeting.HomingTurn = math.rad(tuning.homingTurn)
Targeting.TAG = "BatEnemy"

-- Clamp a world point into an oriented box.
function Targeting.NearestPoint(cframe, size, point)
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size * 0.5
	return cframe:PointToWorldSpace(
		Vector3.new(
			math.clamp(localPoint.X, -half.X, half.X),
			math.clamp(localPoint.Y, -half.Y, half.Y),
			math.clamp(localPoint.Z, -half.Z, half.Z)
		)
	)
end

-- Nearest hull point to the root, measured in the horizontal plane. The root's height is replaced
-- by the hull centre's so a tall or sunken avatar does not change the horizontal answer.
function Targeting.SurfacePoint(rootPosition, cframe, size)
	local level = Vector3.new(rootPosition.X, cframe.Position.Y, rootPosition.Z)
	return Targeting.NearestPoint(cframe, size, level)
end

function Targeting.Distance(rootPosition, cframe, size)
	local nearest = Targeting.SurfacePoint(rootPosition, cframe, size)
	return Vector3.new(nearest.X - rootPosition.X, 0, nearest.Z - rootPosition.Z).Magnitude
end

local function before(a, distanceA, b, distanceB)
	if distanceA == distanceB then
		return a.id < b.id
	end
	return distanceA < distanceB
end

-- Returns the chosen candidate and its distance, or nil.
-- held: { id, generation } of the current target, or nil.
function Targeting.Select(rootPosition, candidates, held, range)
	range = range or Targeting.AcquireRange
	local best, bestDistance
	local kept, keptDistance
	for _, candidate in candidates do
		local distance = Targeting.Distance(rootPosition, candidate.cframe, candidate.size)
		if held and candidate.id == held.id and candidate.generation == held.generation then
			if distance <= range + Targeting.HoldMargin then
				kept, keptDistance = candidate, distance
			end
		end
		if distance <= range and (not best or before(candidate, distance, best, bestDistance)) then
			best, bestDistance = candidate, distance
		end
	end
	if kept then
		-- Hold until another enemy is clearly nearer, so two enemies at similar range do not flicker.
		if best and best ~= kept and bestDistance < keptDistance - Targeting.SwitchMargin then
			return best, bestDistance
		end
		return kept, keptDistance
	end
	return best, bestDistance
end

-- Rotate a unit vector toward another by at most maxAngle radians.
function Targeting.TurnToward(current, desired, maxAngle)
	local dot = math.clamp(current:Dot(desired), -1, 1)
	local angle = math.acos(dot)
	if angle <= maxAngle or angle < 1e-4 then
		return desired
	end
	local axis = current:Cross(desired)
	if axis.Magnitude < 1e-5 then
		axis = if math.abs(current.Y) < 0.9 then current:Cross(Vector3.yAxis) else current:Cross(Vector3.xAxis)
	end
	return (CFrame.fromAxisAngle(axis.Unit, maxAngle) * current).Unit
end

-- Advance a homing projectile by `distance` studs over `dt` seconds. Shared by the server
-- simulation and the client renderer so both draw the same curve. Returns the new position
-- and direction; aimPoint may be nil for straight flight.
function Targeting.HomingStep(position, direction, aimPoint, distance, dt)
	if aimPoint then
		local offset = aimPoint - position
		if offset.Magnitude > 0.05 then
			direction = Targeting.TurnToward(direction, offset.Unit, Targeting.HomingTurn * dt)
		end
	end
	return position + direction * distance, direction
end

return Targeting
