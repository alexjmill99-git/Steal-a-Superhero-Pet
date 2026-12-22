--!nonstrict
-- YardAtmosphere owns music and the room bed. Add just the closest local
-- fixture and occasional details, on the same effects-controlled Ambience bus.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Floors = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FloorProgression"))
local Sound = require(script.Parent:WaitForChild("feedback"):WaitForChild("Sound"))
local random = Random.new()
local V = Vector3.new

-- Court points are relative to each slab's centre. The halls use their
-- authored Pack stations except for the orreries mounted above the aisle.
local fixtures = {
	CalibrationYard = { court = V(46, 9, 24), gain = 0.65 }, -- wood and ticking gears
	RelayGrove = { court = V(46, 6, 65), gain = 0.52, loop = true }, -- water and signal ping
	SunwellBasin = { court = V(46, 8, 65), gain = 0.82 }, -- sand trickling off the terraces
	RimeArray = { court = V(75, 16, 0), gain = 0.62 }, -- refractor glass
	CinderWorks = { court = V(76, 9, 22), gain = 0.65, loop = true }, -- furnaces and steam
	ReclaimYard = { court = V(55, 12, 85), gain = 0.75, loop = true }, -- cistern pressure
	ConductorTerrace = { court = V(80, 17, 26), gain = 0.42, loop = true }, -- current and thunder
	BulwarkSpan = { court = V(0, 19, 82), gain = 0.70, loop = true }, -- gate fire and banners
	MeridianReach = { court = V(0, 45, 0), gain = 0.55, clock = true },
	SealSpire = { court = V(0, 33, 78), gain = 0.58, pitch = 1.1 }, -- bell above the seal
}

local function sources(slab, fixture, court)
	local centre = V(slab.Position.X, 0, slab.Position.Z)
	if court then
		local point = fixture.court
		if point.X == 0 then
			return { centre + point }
		end
		return { centre + point, centre + V(-point.X, point.Y, point.Z) }
	end
	if fixture.clock then
		return { centre + V(0, 44, -72), centre + V(0, 44, 0), centre + V(0, 44, 72) }
	end
	local points = {}
	for i = 1, 5 do
		local mark = slab:FindFirstChild("Pack" .. i)
		if not mark then
			return nil -- allow partial streaming to finish
		end
		table.insert(points, mark.WorldPosition + V(0, 6, 0))
	end
	return points
end

local function locate()
	local floor = player:GetAttribute("TowerFloor")
	local zone = Floors.Zone(floor)
	if not zone or not zone.ready or player:GetAttribute("TowerTraveling") then
		return
	end
	local body = player.Character
	local root = body and body:FindFirstChild("HumanoidRootPart")
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local court = floor == zone.bossFloor
	local room = if court then zone.courtRoom else zone.mobRoom
	local art = workspace:FindFirstChild(zone.key .. "Art")
	local model = art and art:FindFirstChild(room)
	local tower = workspace:FindFirstChild("Tower")
	local rooms = tower and tower:FindFirstChild("Interiors")
	local base = rooms and rooms:FindFirstChild(room)
	local slab = base and base:FindFirstChild("Floor")
	if not slab or not model or not model:GetAttribute("Ready") then
		return
	end
	local p, half = slab.CFrame:PointToObjectSpace(root.Position), slab.Size * 0.5
	if math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and p.Y >= 0 and p.Y <= 100 then
		return slab, zone, court, root.Position
	end
end

local current, voice, cancelSpot
local function clear(fade)
	if voice then
		voice.Stop(fade)
		voice = nil
	end
	if cancelSpot then
		cancelSpot()
		cancelSpot = nil
	end
	current = nil
end

local function update()
	local slab, zone, court, position = locate()
	if current and slab ~= current.slab then
		clear(0.24)
	end
	if not slab then
		return
	end
	local now = os.clock()
	local fixture = fixtures[zone.key]
	if not fixture then
		return
	end
	if not current then
		local points = sources(slab, fixture, court)
		if not points then
			return
		end
		local spot = "AmbienceSpotZone" .. zone.index
		local loop = if fixture.clock then spot elseif fixture.loop then "AmbienceEmitterZone" .. zone.index else nil
		if loop and not Sound.Cues()[loop] then
			Sound.Register(loop, { bus = "Ambience", volume = 0.6, library = true, loop = true })
		end
		current = {
			slab = slab,
			points = points,
			spot = if not fixture.clock then spot else nil,
			loop = loop,
			nextSpot = now + (if court then 1.8 else 1.05),
			retry = 0,
		}
	end
	local stage = player:GetAttribute("TowerStage")
	local quiet = stage == "Waking" or stage == "Fighting" or #CollectionService:GetTagged("EchowingCombatWarning") > 0
	if quiet then
		if cancelSpot then
			cancelSpot()
			cancelSpot = nil
		end
		current.nextSpot = now + 2.5
	end

	-- Hysteresis keeps a stationary listener between two stations from
	-- bouncing across the stereo field. Keep the loop playhead as they move.
	local point = current.origin
	local distance = if point then (position - point).Magnitude else math.huge
	for _, candidate in current.points do
		local d = (position - candidate).Magnitude
		if d + 5 < distance then
			point, distance = candidate, d
		end
	end
	local near = if court then 50 else 32
	local far = if court then 168 else 120
	local gain = fixture.gain * (if court then 0.85 else 1)
	if current.loop then
		local volume = gain * (if quiet then 0.16 else 0.78)
		if (not voice or voice.stopped) and now >= current.retry then
			current.retry = now + 2
			voice = Sound.StartLoop(current.loop, {
				origin = point,
				volume = volume,
				pitch = if court then 0.92 else 1,
				fadeIn = 0.55,
				rollOffMin = near,
				rollOffMax = far,
			})
		elseif voice and not voice.stopped then
			if current.origin ~= point then
				voice.SetPosition(point)
			end
			if current.quiet ~= quiet then
				voice.SetVolume(volume, if quiet then 0.12 else 0.65)
			end
		end
	end
	current.origin, current.quiet = point, quiet
	if current.spot and now >= current.nextSpot then
		current.nextSpot = now + random:NextNumber(if court then 12 else 8, 20)
		cancelSpot = Sound.PlayLayers({
			{
				cue = current.spot,
				origin = point,
				volume = gain,
				pitch = (fixture.pitch or 1) * (if court then 0.92 else 1) * random:NextNumber(0.98, 1.02),
				rollOffMin = near,
				rollOffMax = far,
			},
		})
	end
end

local elapsed = 0
local connection = RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed >= 0.15 then
		elapsed = 0
		update()
	end
end)
script.Destroying:Connect(function()
	connection:Disconnect()
	clear()
end)
