-- The server supplies fixed contact points and a first arrival time. Later strikes
-- travel from the preceding contact and land on the move's authored beat spacing.
local AreaFlight = {}

function AreaFlight.Duration(distance, basic)
	-- Proposal: give even a point-blank release a readable stroke before planting.
	return math.max(if basic then 0.14 else 0.20, distance / (if basic then 68 else 52))
end

function AreaFlight.Sample(release, move, launch, now)
	local first = release.impactAt
	if not first or now < release.releaseAt then
		return nil
	end
	local start, startAt = launch, release.releaseAt
	for i, point in release.strikeCenters do
		local arrival = first + (if move.beats then move.beats[i] else 0)
		if now < arrival then
			local u = math.clamp((now - startAt) / math.max(0.001, arrival - startAt), 0, 1)
			local span = point - start
			local heading = if span.Magnitude > 0.01 then span.Unit else release.direction
			return start:Lerp(point, u), heading, u, i
		end
		start, startAt = point, arrival
	end
	return nil
end

return table.freeze(AreaFlight)
