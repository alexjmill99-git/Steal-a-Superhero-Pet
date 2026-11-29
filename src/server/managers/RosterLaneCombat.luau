local Geometry = require(script.Parent.BatCombatGeometry)

local Lane = {}
local UP = Vector3.yAxis

local function contactPoint(position, params)
	return Geometry.Floor(position + UP * 2, params)
end

local function clearEnd(start, finish, params)
	local travel = finish - start
	local distance = travel.Magnitude
	if distance > 1e-5 then
		local direction = travel / distance
		local clearance = 0.04
		local wall = workspace:Raycast(start + UP * 1.5, direction * (distance + clearance), params)
		if wall then
			return start + direction * math.clamp(wall.Distance - clearance, 0, distance), wall
		end
	end
	return finish
end

function Lane.Plan(origin, endpoint, direction, length, move, releaseAt, params)
	local markers = {}
	-- Make a reachable outbound anchor before launching a reverse front. A ray
	-- cast back from the raw collision point can hit the same wall at distance zero.
	local clearEndpoint, obstruction = clearEnd(origin, endpoint, params)
	endpoint = clearEndpoint
	length = math.min(length, (endpoint - origin).Magnitude)
	local center = origin:Lerp(endpoint, 0.5)
	local side = direction:Cross(UP) * (move.lane * 0.5)
	local left, right
	for index, authored in move.sweeps do
		local start, finish, width = origin, endpoint, move.lane
		if authored.motion == "reverse" then
			start, finish = endpoint, origin
		elseif authored.motion == "firstHalf" then
			finish = center
		elseif authored.motion == "secondHalf" then
			start = center
		elseif
			authored.motion == "leftToCenter"
			or authored.motion == "rightToCenter"
			or authored.motion == "lateral"
			or authored.motion == "backLateral"
		then
			-- A side front starts on the reachable side of a wall. Tracing from
			-- a proposed outer anchor toward center would permit damage behind it.
			if not left then
				local leftWall, rightWall
				left, leftWall = clearEnd(center, center - side, params)
				right, rightWall = clearEnd(center, center + side, params)
				obstruction = obstruction or leftWall or rightWall
			end
			width = length
			if authored.motion == "leftToCenter" then
				start, finish = left, center
			elseif authored.motion == "rightToCenter" then
				start, finish = right, center
			elseif authored.motion == "lateral" then
				start, finish = left, right
			else
				start, finish = right, left
			end
		elseif authored.from then
			start, finish = origin:Lerp(endpoint, authored.from), origin:Lerp(endpoint, authored.to)
		end
		local startsAt = releaseAt + authored.after
		markers[index] = {
			start = contactPoint(start, params),
			finish = contactPoint(finish, params),
			startsAt = startsAt,
			endsAt = startsAt + authored.duration,
			width = width,
			beat = authored.beat or index,
			instant = authored.instant,
			motion = authored.motion,
		}
	end
	return markers, obstruction
end

local function extent(hull, direction)
	local frame, half = hull.CFrame, hull.Size * 0.5
	return math.abs(frame.RightVector:Dot(direction)) * half.X
		+ math.abs(frame.UpVector:Dot(direction)) * half.Y
		+ math.abs(frame.LookVector:Dot(direction)) * half.Z
end

-- The lane axes reject most candidates. The projected hull edges complete the
-- overlap test at diagonal corners, where axis-aligned projections alone overhit.
local function overlapsHullEdges(hull, center, direction, right, halfTravel, halfWidth)
	local frame = hull.CFrame
	local offset = hull.Position - center
	for _, edge in { frame.RightVector, frame.LookVector, frame.UpVector } do
		local axis = UP:Cross(edge)
		if axis.Magnitude > 1e-5 then
			local frontExtent = math.abs(axis:Dot(direction)) * halfTravel + math.abs(axis:Dot(right)) * halfWidth
			if math.abs(offset:Dot(axis)) > extent(hull, axis) + frontExtent + 1e-5 then
				return false
			end
		end
	end
	return true
end

-- Sweep only this elapsed piece of the front. Sharing a beat between fronts
-- deduplicates applications at their seam without suppressing later genuine pulses.
function Lane.Query(sweep, from, to, candidates, applications, params)
	local span = Geometry.Horizontal(sweep.finish - sweep.start)
	local length = span.Magnitude
	if length < 1e-5 or sweep.width < 1e-5 then
		return {}
	end
	local direction = span / length
	local right = direction:Cross(UP)
	local first, last = from * length, to * length
	local halfWidth = sweep.width * 0.5
	local centerOfTravel = sweep.start + direction * ((first + last) * 0.5)
	local halfTravel = (last - first) * 0.5
	local hits = {}
	for _, enemy in candidates do
		if not applications[enemy.id] then
			local hull = enemy.hull
			local offset = hull.Position - sweep.start
			local along, across = offset:Dot(direction), offset:Dot(right)
			local alongRadius, acrossRadius = extent(hull, direction), extent(hull, right)
			if
				along + alongRadius >= first
				and along - alongRadius <= last
				and math.abs(across) <= halfWidth + acrossRadius
				and overlapsHullEdges(hull, centerOfTravel, direction, right, halfTravel, halfWidth)
			then
				local progress = math.clamp(along, first, last) / length
				local center = sweep.start:Lerp(sweep.finish, progress) + UP * 1.5
				local probe = center + right * math.clamp(across, -halfWidth, halfWidth)
				local contact = Geometry.NearestPoint(hull, probe)
				if
					math.abs(contact.Y - center.Y) <= 6
					and Geometry.Visible(center, probe, params)
					and Geometry.Visible(probe, contact, params)
				then
					table.insert(hits, { enemy = enemy, point = contact })
				end
			end
		end
	end
	return hits
end

return table.freeze(Lane)
