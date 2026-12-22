-- What every dressed pen shares: which plain parts it replaces, where the fence stands, and how
-- pieces arrive during a change. Plot frame: x across, z towards the lodge, ground at y = -6.76.
local C, V = CFrame.new, Vector3.new
local GROUND = -6.76
local function yaw(degrees)
	return CFrame.Angles(0, math.rad(degrees), 0)
end

local Common = {
	GROUND = GROUND,
	Hidden = {
		PenRail = true, PenPost = true, PenGatePost = true,
		ResidentLodge = true, LodgeRoof = true, ShelterBadge = true, BayNumber = true,
		["SideCap-1"] = true, SideCap1 = true, RearCap = true, ["FrontCap-1"] = true, FrontCap1 = true, PlotBand = true,
		DeadliftPlatform = true, MatTread = true, Crown = true, Neck = true, Foot = true,
	},
	Lodge = { ResidentLodge = true, LodgeRoof = true, ShelterBadge = true, BayNumber = true },
	Bar = V(0, 1.362, -0.13),
	Board = C(-11.6, GROUND + 2.75, -23.62),
	Heart = V(0, 0, 30), -- the lodge, on the pen's own frame
}

function Common.Badge(index)
	return Common.Board * C(-((index - 1) % 5 - 2) * 1.4, 0.74 - 1.48 * math.floor((index - 1) / 5), -0.2)
end

-- { template, frame, x stretch }. Kits may add PostCorner and Post2 (every second post).
function Common.Fence(models)
	local fence = {}
	local function add(key, frame, stretch)
		table.insert(fence, { key, frame, stretch or 1 })
	end
	local function post(x, z, i)
		local corner = math.abs(x) > 20 and (z == -23 or z == 37)
		add(if corner and models.PostCorner then "PostCorner" elseif i % 2 == 1 and models.Post2 then "Post2" else "Post", C(x, GROUND, z))
	end
	for _, s in { -1, 1 } do
		for i = 0, 5 do
			post(s * 20.25, -23 + 12 * i, i)
		end
		-- Every edge piece faces out of the pen.
		for z = -17, 31, 12 do
			add("Rail", C(s * 20.25, GROUND, z) * yaw(-s * 90))
		end
		add("Rail", C(s * 13.48, GROUND, -23), 13.55 / 12)
		add("Rail", C(s * 10.12, GROUND, 37) * yaw(180), 20.25 / 12)
		add(if s < 0 then "GatePost" else "GatePostL", C(s * 6.7, GROUND, -23))
		for i = 1, 10 do
			add("Grate", C(s * 21.45, GROUND, -23.4 + 6.08 * (i - 0.5)) * yaw(-s * 90), 6.08 / 6)
		end
		for i = 1, 7 do
			add("Grate", C(-20.4 + 5.829 * (i - 0.5), GROUND, 7 + s * 31.45) * yaw(if s < 0 then 0 else 180), 5.829 / 6)
		end
		add("GrateCorner", C(s * 21.45, GROUND, 7 - 31.45) * yaw(if s < 0 then 0 else 90))
		add("GrateCorner", C(s * 21.45, GROUND, 7 + 31.45) * yaw(if s < 0 then -90 else 180))
	end
	post(0, 37, 0)
	return fence
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function back(t)
	t = math.clamp(t, 0, 1) - 1
	return 1 + 2.4 * t * t * t + 1.4 * t * t
end
Common.ease, Common.back = ease, back

-- How one piece arrives. Each takes progress, the piece's depth and its seat, and returns a world
-- offset, a turn about its own base and a size.
local still = CFrame.identity
Common.Enter = {
	rise = { 0.42, function(u, depth)
		return V(0, -depth * (1 - back(u)), 0), still, 1
	end },
	drop = { 0.4, function(u, depth)
		local fall = math.min(u / 0.62, 1)
		local hop = if u > 0.62 then math.sin((u - 0.62) / 0.38 * math.pi) * 0.5 else 0
		return V(0, (12 + depth) * (1 - fall * fall) + hop, 0), still, 1
	end },
	grow = { 0.6, function(u)
		return V(0, 0, 0), CFrame.Angles(0, (1 - ease(u)) * 1.2, 0), math.max(0.03, back(u))
	end },
	pop = { 0.3, function(u)
		return V(0, 0, 0), still, math.max(0.03, math.min(1, u * 5) * (1 + 0.28 * math.sin(math.clamp(u, 0, 1) * math.pi)))
	end },
	strike = { 0.22, function(u)
		return V(0, 0, 0), still, 1 + 0.45 * (1 - u) * (1 - u)
	end },
	bubble = { 0.75, function(u)
		return V(0, 0, 0), still, math.max(0.03, 1 - math.exp(-6 * u) * math.cos(u * 15))
	end },
	orbit = { 0.8, function(u, depth, away)
		local k = 1 - ease(u)
		local swing = CFrame.Angles(0, k * 2.6, 0) * (away * (1 + k * 0.7)) - away
		return swing + V(0, k * (8 + depth), 0), CFrame.Angles(0, k * 5, 0), math.max(0.05, 1 - k * 0.8)
	end },
	float = { 0.95, function(u, depth)
		local k = (1 - math.clamp(u, 0, 1)) ^ 3
		return V(0, k * (9 + depth * 0.6), 0), CFrame.Angles(0, k * 1.6, 0), math.max(0.05, 1 - k * 0.7)
	end },
	unfold = { 0.9, function(u)
		local k = 1 - back(u)
		return V(0, 0, 0), CFrame.Angles(0, 0, 0) * CFrame.Angles(-k * 0.9, 0, 0), math.max(0.05, 1 - 0.85 * (1 - ease(u * 1.4)))
	end },
}

-- When each fence piece starts, in seconds after the trophy lands.
Common.Order = {
	wave = function(p, wave)
		return (V(p.X, 0, p.Z) - V(0, 0, 32)).Magnitude / wave
	end,
	-- Clock hand order from behind the lodge, in steps like a second hand.
	clock = function(p)
		local a = (math.atan2(-p.X, p.Z - 7) + 2 * math.pi) % (2 * math.pi) / (2 * math.pi)
		return math.floor(a * 12 + 0.5) / 12 * 1.45
	end,
	-- One post after another down both sides, as a spark would jump.
	jump = function(p)
		return math.floor((V(p.X, 0, p.Z) - V(0, 0, 32)).Magnitude / 11) * 0.2 + 0.05
	end,
	gate = function(p)
		return (V(p.X, 0, p.Z) - V(0, 0, -23)).Magnitude / 44
	end,
}

-- The trophy's own entrance: seconds and beats in, then frame relative to its seat (studs) and size.
-- It has already flown from the winner's hands to a hover above the lodge.
local HIGH = 17
Common.Trophy = {
	slam = function(t, b)
		if t < b.slam then
			local u = math.clamp((t - (b.slam - 0.24)) / 0.24, 0, 1)
			return C(0, HIGH * (1 - u * u * u) + math.sin((t - b.hover) * 5) * 0.5 * (1 - u), 0), 1
		end
		local s = math.clamp((t - b.slam) / 0.7, 0, 1)
		return C(0, -math.sin(s * math.pi * 3) * 0.55 * (1 - s), 0), 1
	end,
	-- Ratchets down a notch at a time, turning like a crown wheel.
	tick = function(t, b)
		local n = 5
		local u = math.clamp((t - b.hover) / (b.slam - b.hover), 0, 1) * n
		local step = math.min(n, math.floor(u) + ease((u % 1) * 3))
		local k = 1 - step / n
		local s = math.clamp((t - b.slam) / 0.35, 0, 1)
		return C(0, HIGH * k * k - (if t > b.slam then math.sin(s * math.pi) * 0.4 else 0), 0) * yaw(-k * 150), 1
	end,
	-- Sinks into the ground as a seed and grows from there.
	sprout = function(t, b, seat)
		local down = ease((t - b.hover) / 0.35)
		if t < b.hover + 0.4 then
			return C(0, HIGH * (1 - down) - seat * down, 0), math.max(0.06, 1 - down)
		end
		local u = math.clamp((t - b.hover - 0.4) / 1.5, 0, 1)
		local size = math.max(0.06, back(u ^ 0.8))
		return C(0, -seat * (1 - size), 0) * yaw((1 - ease(u)) * -110), size
	end,
	-- Drops behind the roof, then climbs like the sun.
	sunrise = function(t, b)
		local fall = ease((t - b.hover) / 0.4)
		if t < b.hover + 0.42 then
			return C(0, HIGH - (HIGH + 24) * fall, 7 * fall), 1
		end
		local u = ease((t - b.hover - 0.42) / 1.25)
		return C(0, -24 * (1 - u), 7 * (1 - u)), 0.8 + 0.2 * u
	end,
	freeze = function(t, b)
		local u = ease((t - b.hover) / (b.slam - b.hover))
		local s = math.clamp((t - b.slam) / 0.45, 0, 1)
		return C(0, HIGH * (1 - u), 0) * yaw((1 - u) * 60), 1 + (if t > b.slam then 0.09 * math.sin(s * math.pi) else 0)
	end,
	splash = function(t, b)
		local u = math.clamp((t - (b.slam - 0.3)) / 0.3, 0, 1)
		local s = math.max(0, t - b.slam)
		return C(0, HIGH * (1 - u * u) + math.sin((t - b.hover) * 6) * 0.4 * (1 - u), 0) * CFrame.Angles(0, 0, math.sin(t * 9) * 0.07 * (1 - u)),
			1 + (if t > b.slam then math.exp(-5 * s) * math.sin(s * 22) * 0.12 else 0)
	end,
	-- Gone in a flash, home in the next.
	strike = function(t, b)
		if t < b.slam - 0.16 then
			local jitter = math.floor(t * 24) % 2
			return C(jitter * 0.35, HIGH, 0), 1
		elseif t < b.slam then
			return C(0, HIGH, 0), 0.05
		end
		local s = math.clamp((t - b.slam) / 0.3, 0, 1)
		return CFrame.identity, 1 + 0.3 * (1 - s) ^ 2
	end,
	-- Lands, and lands again.
	stomp = function(t, b)
		if t < b.slam then
			local u = math.clamp((t - (b.slam - 0.3)) / 0.3, 0, 1)
			return C(0, HIGH * (1 - u * u), 0), 1
		end
		local s = (t - b.slam) / 0.5
		if s < 1 then
			return C(0, math.sin(s * math.pi) * 3.2, 0), 1
		end
		return C(0, -math.sin(math.clamp(s - 1, 0, 1) * math.pi * 2) * 0.35 * (2 - math.min(s, 2)), 0), 1
	end,
	spiral = function(t, b)
		local u = ease((t - b.hover) / (b.slam + 0.5 - b.hover))
		local k = 1 - u
		return CFrame.Angles(0, k * 7, 0) * C(k * 13, HIGH * k, 0) * yaw(-k * 700), 0.6 + 0.4 * u
	end,
	descend = function(t, b)
		local u = math.clamp((t - b.hover) / (b.slam + 0.35 - b.hover), 0, 1)
		return C(0, HIGH * (1 - u) ^ 2, 0) * yaw(-(1 - u) ^ 2 * 180), 1
	end,
}

return Common
