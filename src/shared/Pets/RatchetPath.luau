-- The hook commits to its outbound endpoint. The reel catches the caster at its live
-- socket on the original cast clock, even if the caster runs sideways or changes height.
local RatchetPath = {}

function RatchetPath.Sample(release, socket, age)
	local legTime = release.maxDistance / release.speed
	if legTime <= 1e-5 then
		return socket, true, true
	end
	local phase = math.clamp(age / legTime, 0, 2)
	if phase < 1 then
		return release.origin:Lerp(release.endpoint, phase), false, false
	end
	return release.endpoint:Lerp(socket, phase - 1), true, phase >= 2
end

return table.freeze(RatchetPath)
