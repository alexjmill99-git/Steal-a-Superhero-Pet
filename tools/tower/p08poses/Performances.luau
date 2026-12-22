--!nonstrict
-- P08-07 / P08-17. Anchored theatre clones only. The personal combat rig
-- takes over on the server wake deadline. No attack, target or query hull.
local RunService = game:GetService("RunService")
local Performance = {}
Performance.Duration = table.freeze({ Wake = 1.90, RelayMarshal = 3.7, SunwellRegent = 5.6, RimeAstronomer = 5.2, FurnaceWarden = 4.8, PurgeOverseer = 4.4, GildedConductor = 3.6, ButtressColossus = 5.4, MeridianSeer = 5.8, SpireSealkeeper = 6.2 }) -- Wake follows TowerService. Sleep loops are authored.
local cf = CFrame.new
local function degrees(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- seconds, rise, hip travel, ankle reach, boot pitch, stance, torso XYZ,
-- neck XYZ, right then left shoulder pitch / spread / elbow, tool tilt.
-- Relay: a hat brim dips on the shoulder. Check the empty pedestal, gather
-- both poles, spring up, signal left then right and drop into a guard.
-- stylua: ignore
local marshal = {
	{0,     0,    0,    .983, 75,  9,    8,  5,-10, -11, 10,-17,  20,18,39,   7,10,28,  18},
	{.12,   0,    0,    .983, 75,  9,    7,  5, -8,   8,  2, -5,  20,18,39,   8,10,29,  18},
	{.28,   0,  .01,    .902, 61, 12,    2,-18, -5, -14,-17, -2,  37,16,41, -14,15,36,  27},
	{.45, .06,  .04,    .702, 34, 18,  -11,-12,  8,  -2, -6, -3,  18,20,41, -31,26,19,  35},
	{.65, .29,  .10,    .29,   0, 15,  -24,  5,  7,  15, -6, -6,   0,26,32,  21,25,34,  12},
	{.88, .75,  .08,    .10,   0, 15,  -14, 14, -3,  11,-15, -1,  22,29,53,  44,56,22, -12},
	{1.05,.99,  .04,    .04,   0, 15,    3, 10, -7,  -5, -7,  5,  29,31,47,  78,74, 8, -35},
	{1.22,.92,  .04,    .04,   0, 15,   -5, -5, -1,  -6,  6, -3,  51,62,17,  47,68,21, -49},
	{1.42,.97,  .04,    .04,   0, 15,    2,-17,  6,  -8, 16, -4,  69,77,11,  14,35,31, -32},
	{1.65,.89,  .03,    .04,   0, 15,  -11, -7,  1,   3,  9, -2,  -6,26,40,  17,14,27,  14},
	{1.90,.88,  .03,    .04,   0, 15,   -5, -9,  0,  -1,  9,  0,   2,18,26,  10,16,22,   6},
}
-- Regent: slow breath against the mantle. Head straightens, the hand
-- tightens on the staff, boots draw in, the staff sweeps up and plants.
-- stylua: ignore
local regent = {
	{0,      0,    0,   .975, 72, 15,  16,  4, -8, -10, -8,-12,  11,20, 80,   6,15,29,  0},
	{.18,    0,    0,   .975, 72, 15,  16,  4, -8,  -4, -8, -9,  11,20, 80,   6,15,29,  0},
	{.37,    0, -.02,   .964, 71, 15,  13, -3, -3,  -9,-20, -2,  14,21, 89,   5,20,27,  0},
	{.58,    0, -.03,   .797, 49, 16,   6,-12, -1, -17,-11,  2,  31,21, 83, -14,29,22,  0},
	{.82,  .10,  .05,   .369, 22, 18, -12,-11, -7,  -2,  6,  5,  43,25, 80, -25,23,18,  0},
	{1.03, .34,  .04,   .071,  0, 13, -22, -3, -8,  14, 10,  4,  34,26, 75,   7,39,27,  0},
	{1.28, .75,  .09,   .071,  0, 13, -12, 11, -4,  10, -4,  3,  19,24, 63,  36,40,30, -8},
	{1.51, .98,  .11,   .071,  0, 13,   6, 15,  2,  -1,-12, -1,  48,32, 51,  29,38,16,-32},
	{1.68, .99,  .09,   .071,  0, 13,   5, 12,  1, -13,-13,  0,  36,26, 48,  14,27,27,-18},
	{1.81, .92,  .05,   .071,  0, 13,  -7,  6, -2,  -1, -6,  2,  14,18, 30,   1,10,45,  0},
	{1.90, .92, -.072,  .071,  0, 13,  -6,  7, -1,  -6, -7,  1,   -9,14, 31,   6,17,49,  0},
}
-- The Astronomer dozes over a folded arm, checks the missing pack, sights
-- across one wrist, then pulls both hands apart to frame the orbital lens.
-- stylua: ignore
local astronomer = {
	{0,    0,    0,   .976,73,14,  -6,  6,  9, -20,-11, 14,  15,18,45,  23,20,58,0},
	{.14,  0,    0,   .976,73,14,  -6,  6,  8,   4, -8,  6,  16,18,47,  24,18,60,0},
	{.34,  0,  .01,   .935,67,13,  -2,-14,  2,  -9,-17,  0,  42,22,30,  13,27,50,0},
	{.54,.07,  .04,   .712,34,15, -19,-10, -9,   4,-16, -1,  65,18,12, -12,42,28,0},
	{.78,.24,  .14,   .49,  0,14, -26,  8, -7,  12, -7, -3,  24,24,39, -18,26,35,0},
	{1.1,.85,  .39,   .47,  0,13,  -7, 16,  4,   1,-13,  3,  54,25,72,  34,39,42,0},
	{1.31,.99, .45,   .47,  0,13,   4,  6,  2,  -6, -8,  1,  67,19,76,  59,27,55,0},
	{1.53,.96, .45,   .47,  0,13,   8, -4,  0,   8,  4,  0,  57,78,25,  55,78,26,0},
	{1.72,.91, .43,   .47,  0,13,  -7, -7, -4,   4, 10,  3,  31,44,32,  25,55,41,0},
	{1.90,.96, .45,   .47,  0,13,  -4, -5,  0,   4,  6,  0,   8,18,25,   9,16,23,0},
}
-- The Warden nods between heavy gauntlets. Brace the left fist, rock onto
-- both heels, pull the right fist up to the chest and throw both arms wide.
-- stylua: ignore
local warden = {
	{0,    0,    0,    .968,70,18, -15,  2, -3, -17, -5,  4,  36,21,26,  33,20,31,0},
	{.16,  0,    0,    .968,70,18, -15,  2, -3,  -3,-12,  5,  36,21,26,  33,20,31,0},
	{.33,  0,   .01,   .911,57,19, -11,-10, -7,  12,-16,  2,  51,24,32,  24,27,23,0},
	{.59, .09,  .07,   .62, 22,20, -28,-10,-12,  19, -8, -5,  31,27,61, -12,30,14,0},
	{.79, .31,  .15,   .49,  0,20, -33,  7, -7,  14,-10,  1,  38,24,78,  -7,36,18,0},
	{1.1, .86,  .38,   .46,  0,18, -12, 19,  6,   9,-17, -4,  66,20,87,  11,33,27,0},
	{1.28,.95,  .44,   .46,  0,18,   1,  8,  4,  -7, -6,  1,  41,13,87,  55,18,71,0},
	{1.48,1,    .45,   .46,  0,18,  11,  1,  0,  12, -2,  0,  19,83,25,  24,78,29,0},
	{1.74,.87,  .43,   .46,  0,18, -11, -9, -3,   6,  6,  0,  12,52,45,  42,39,48,0},
	{1.9, .97,  .45,   .46,  0,18,  -4, -4,  0,   4,  5,  0,   8,19,19,  12,21,24,0},
}
-- The Overseer sleeps on a low brace under the filter tank. Look up,
-- plant both wrists, roll the load left and pull the right arm in to prime it.
-- stylua: ignore
local overseer = {
	{0,    0,    0,    .968,70,18, -18, -4,  6, -19,  8, -7,  37,22,27,  38,20,28,0},
	{.17,  0,    0,    .968,70,18, -17, -4,  5,  -6, 14, -3,  37,22,27,  38,20,28,0},
	{.30, .058,  0,    .954,69,19, -14,  8,  4,  17, 13, -2,  32,25,21,  41,25,30,0},
	{.49, .155,  .01,   .84, 49,20, -26, 11,  1,  20,  5, -4,  28,30,26,  27,31,26,0},
	{.65, .31,  .08,   .55, 18,20, -36, -7,-12,  25,  2,  2,  39,37,73,   6,31,16,0},
	{.89, .67,  .31,   .46, 12,19, -18,-16,-10,  13, 16,  7,  38,29,72, -15,31,15,0},
	{1.13,.95,  .42,   .46,  0,18,   8,-19, -9, -14, 17,  3,  88,28,91,  15,17,51,0},
	{1.34,1,    .45,   .46,  0,18,   8, 10,  3, -10, -9, -5,  54,37,81,  49,16,65,0},
	{1.58,.91,  .44,   .46,  0,18,  -9, 12,  2,   7,-11,  2,  11,53,28,  29,29,49,0},
	{1.78,.94,  .45,   .46,  0,18,  -7,  3, -2,   7, -1,  1,   4,23,21,   9,25,23,0},
	{1.9, .97,  .45,   .46,  0,18,  -4,  0,  0,   4,  0,  0,   8,19,19,  12,21,24,0},
}
-- The Conductor hears a pulse. The head lifts on the pickup, the left
-- forearm sets the tempo and the right hand cuts a sharp downbeat.
-- stylua: ignore
local conductor = {
	{0,    0,    0,    .968,70,18, -16,  4, -5, -21, -6,  8,  31,17,41,  32,16,38,0},
	{.13,  0,    0,    .968,70,18, -16,  4, -5,   3, -8,  5,  32,17,41,  34,16,36,0},
	{.30, .058,  0,    .954,69,19, -10,-13, -4,   9,-15,  2,  23,18,36,  59,20,36,0},
	{.49, .155,  .01,   .84, 49,20, -21,-10,  4,  10, -6, -3,   4,24,32,  67,48,11,0},
	{.65, .31,  .08,   .55, 18,20, -28,  2,  8,  16, -6, -3, -13,32,31,  32,69,18,0},
	{.89, .67,  .31,   .46, 12,19, -11, 17,  4,   9,-18,  0,  17,55,69,  11,78,27,0},
	{1.12,.95,  .42,   .46,  0,18,   6, 12, -8,   2, -7,  4,  89,27,38,  36,54,23,0},
	{1.28,1,    .45,   .46,  0,18,  11,  4,-10, -12, -4,  4, 122,18,27,  42,44,38,0},
	{1.47,.94,  .44,   .46,  0,18, -17,-14,  6,   7, 12, -5,  24,18,17,  -9,58,31,0},
	{1.67,.95,  .43,   .46,  0,18,  -3, -4,  4,   3,  2, -4,  47,39,47,  12,41,30,0},
	{1.9, .97,  .45,   .46,  0,18,  -4,  0,  0,   4,  0,  0,   8,19,19,  12,21,24,0},
}
-- The Colossus sleeps behind folded arms. It lifts both shields, heaves
-- the cuirass up and braces with its forearms spread like a portcullis.
-- stylua: ignore
local colossus = {
	{0,    0,    0,    .968,70,18, -16, 14,  2, -25,-12,  2,  39,11,51,  39,21,45,0},
	{.22,  0,    0,    .968,70,18, -18, 14,  2, -30,-12,  1,  41,12,53,  41,20,48,0},
	{.39, .04,   0,    .944,67,20, -14,  8, -3,   9,  7, -3,  43,20,51,  40,25,43,0},
	{.62, .19,  .03,   .78, 46,22, -24,  6, -6,  15,  7,  4,  45,31,45,  43,24,38,0},
	{.84, .31,  .12,   .55, 18,22, -32,  0,  1,  18,  4,  3,   44,29,47,  43,24,45,0},
	{1.12,.76,  .32,   .46,  9,21, -13, -6,  3,   7,  7, -3, 29,46,43,  35,29,40,0},
	{1.34,.96,  .45,   .46,  0,20,  10,  0,  0,   8,  0,  0,  26,66,50,  44,45,50,0},
	{1.56,.947, .44,   .46,  0,20, -12,  0,  0,  -4, -2,  0,  57,20,64,  56,20,60,0},
	{1.74,.94,  .45,   .46,  0,19,  -7,  3,  1,   3, -3,  1,  25,36,41,  26,32,45,0},
	{1.9, .97,  .45,   .46,  0,18,  -4,  0,  0,   4,  0,  0,   8,19,19,  12,21,24,0},
}
-- A slow nod over the chart. Follow the rising inner orbit with the eyes,
-- extend one hand after the planet, then set both feet for the sight line.
-- stylua: ignore
local seer = {
	{0,    .043,  0,   .948,68,20, -20,-7,  3, -26,-15,-4, 32,19,36, 44,24,52,0},
	{.21, .043,  0,   .948,68,20, -22,-7,  3, -29,-15,-4, 33,19,38, 45,24,52,0},
	{.39,.078,0,   .921,63,20, -17,-6,  3,  15, -9, 0, 36,24,37, 45,22,52,0},
	{.64,.23,.03,  .77, 40,21, -19, 7,  2,  22,  9, 1, 49,38,31, 31,27,44,0},
	{.87,.42,.09,  .55, 16,21, -18,11,  1,  24, 14, 0, 75,42,26, 19,41,30,0},
	{1.1,.77,.25,  .46,  6,21,  -6,15,  0,  17, 21, 1, 96,31,25, 14,50,27,0},
	{1.3,.96,.39,  .45,  0,20,   6, 7, -2,   7, 16, 1,109,14,21,  8,56,24,0},
	{1.5,.95,.42,  .45,  0,20,  -7,-8, -1,  -5, -7, 0, 68,18,18, 37,40,34,0},
	{1.7,.93,.44,  .45,  0,20,  -9,-3,  0,  -3,  1, 0, 22,23,39, 25,20,32,0},
	{1.9,.97,.45,  .45,  0,18,  -4, 0,  0,   4,  0, 0,  8,19,19, 12,21,24,0},
}
-- The Sealkeeper dozes over the left shield. Raise it to catch the
-- light, turn towards the empty plinth, spread both arms, then brace.
-- stylua: ignore
local keeper = {
	{0,   .055,0,   .94,66,20, -19, 8,-3, -24, 9,-5, 29,24,40, 47,29,37,0},
	{.19, .055,0,   .94,66,20, -21, 8,-3, -26, 9,-6, 30,24,42, 48,29,38,0},
	{.38, .09, 0,   .90,61,20, -13, 4,-1,  17,-6,-3, 32,30,34, 63,33,30,0},
	{.61, .21, .04, .78,43,20, -12,-4, 0,  12,-9, 1, 17,36,41, 89,39,24,0},
	{.85, .48, .14, .55,14,21, -15,-9, 3,  10,-8, 1, 20,46,28,103,36,15,0},
	{1.1, .83, .31, .46, 4,21,  -6,-4, 0,  13, 5, 0, 61,72,22, 91,58,19,0},
	{1.3, .97, .42, .45, 0,20,   6, 3,-1,   9, 8, 0, 85,80,14, 72,78,14,0},
	{1.5, .94, .43, .45, 0,20,  -8, 6, 2,  -6, 3, 1, 55,50,31, 54,55,26,0},
	{1.7, .91, .44, .45, 0,20, -11, 3, 0,  -4, 0, 0, 19,28,43, 35,29,36,0},
	{1.9, .97, .45, .45, 0,18,  -4, 0, 0,   4, 0, 0,  8,19,19, 12,21,24,0},
}
local tracks = { RelayMarshal = marshal, SunwellRegent = regent, RimeAstronomer = astronomer, FurnaceWarden = warden, PurgeOverseer = overseer, GildedConductor = conductor, ButtressColossus = colossus, MeridianSeer = seer, SpireSealkeeper = keeper }

local function slope(a, b, c, col)
	if not a or not c then
		return 0
	end
	local l = (b[col] - a[col]) / (b[1] - a[1])
	local r = (c[col] - b[col]) / (c[1] - b[1])
	return if l * r > 0 then 2 * l * r / (l + r) else 0
end

local function sample(key, clip, t)
	local wake = tracks[key]
	if clip == "Sleep" then
		local p = table.clone(wake[1])
		local phase = t * 2 * math.pi / Performance.Duration[key]
		local inhale = (1 - math.cos(phase + 0.2 * math.sin(phase))) * 0.5
		local bob = math.max(0, -math.sin(phase)) ^ 8
		if key == "SpireSealkeeper" then
			p[7] += 3.6 * inhale
			p[10] -= 4 * bob
			p[12] += 3 * inhale
			p[16] += 4 * inhale
			p[18] += 3 * bob
		elseif key == "MeridianSeer" then
			p[7] += 3.2 * inhale
			p[10] -= 5 * bob
			p[11] += 3 * inhale
			p[15] += 3 * inhale
			p[18] += 5 * bob
		elseif key == "ButtressColossus" then
			p[7] += 2.4 * inhale
			p[10] -= 3.5 * bob
			p[13] += 2 * inhale
			p[16] += 2 * inhale
			p[18] += 3 * bob
		elseif key == "GildedConductor" then
			p[7] += 3 * inhale
			p[10] -= 5 * bob
			p[11] += 4 * inhale
			p[15] += 6 * bob
			p[16] += 4 * inhale
		elseif key == "PurgeOverseer" then
			-- Low, two-stage draw through the mask. The shoulders sag as pressure vents.
			local breath = inhale + 0.21 * math.sin(phase * 3) * inhale
			p[7] += 8 * breath
			p[9] -= 5 * breath
			p[10] += 7 * breath - 9 * bob
			p[13] += 9 * breath
			p[15] += 13 * breath
			p[18] += 6 * breath
		elseif key == "FurnaceWarden" then
			p[7] += 4 * inhale
			p[10] -= 5 * bob + 2 * inhale
			p[13] -= 3 * inhale
			p[16] -= 3 * inhale
		elseif key == "RimeAstronomer" then
			p[7] += 3 * inhale
			p[10] -= 6 * bob
			p[12] += 4 * inhale
			p[18] += 5 * inhale
		elseif key == "RelayMarshal" then
			p[7] += 3.1 * inhale
			p[10] -= 6 * bob
			p[12] += 3 * inhale
			p[15] -= 6 * inhale
			p[19] += 5 * bob
		else
			p[7] += 3.8 * inhale
			p[10] += 3.2 * inhale - 2 * bob
			p[12] -= 4 * bob
			p[18] += 5 * inhale
		end
		return p
	end
	assert(clip == "Wake", "Expected Sleep or Wake")
	-- Monotone Hermite interpolation carries velocity across intermediate
	-- keys without pushing a heel through the floor or overextending a knee.
	for i = 2, #wake do
		local a, b = wake[i - 1], wake[i]
		if t <= b[1] then
			local d = b[1] - a[1]
			local u = math.clamp((t - a[1]) / d, 0, 1)
			local p = { t }
			for j = 2, #a do
				local x = slope(wake[i - 2], a, b, j)
				local y = slope(a, b, wake[i + 1], j)
				p[j] = a[j] + (b[j] - a[j]) * u * u * (3 - 2 * u) + d * u * (1 - u) * ((1 - u) * x - u * y)
			end
			return p
		end
	end
	return wake[#wake]
end

-- Land a rotated rectangular boot exactly on its lowest edge. Solve the
-- thigh and shin angles from the fitted pivots. Feet lock after each tuck.
local function legAngles(leg, hipY, travel, p, length)
	local pitch = math.rad(p[5])
	local gap = leg.sole * math.cos(pitch) + leg.heel * math.sin(pitch)
	local down = hipY - gap
	local reach = (p[4] - travel) * leg.length
	local forward = math.min(reach, math.sqrt(math.max(0, length ^ 2 - down ^ 2)))
	local d = math.sqrt(down ^ 2 + forward ^ 2)
	local a, b = length - leg.shin, leg.shin
	local flex = math.acos(math.clamp((d * d - a * a - b * b) / (2 * a * b), -1, 1))
	local hip = math.atan2(forward, down) + math.atan2(b * math.sin(flex), a + b * math.cos(flex))
	return hip, hip - flex, pitch
end

local function around(point, rotation)
	return cf(point) * rotation * cf(-point)
end

local function prepLeg(bind, pivot, side)
	local hip, knee, ankle = pivot[side .. "UpperLeg"], pivot[side .. "LowerLeg"], pivot[side .. "Foot"]
	local foot = bind[side .. "Foot"]
	local thigh, shin = (hip - knee).Magnitude, (knee - ankle).Magnitude
	return {
		thigh = thigh,
		shin = shin,
		length = thigh + shin,
		sole = ankle.Y - foot.at.Y + foot.part.Size.Y / 2,
		heel = foot.at.Z - ankle.Z + foot.part.Size.Z / 2,
	}
end

-- Use the original fitted bind pose, saved on the staged parts so another
-- client can scrub the model without knowing or rebuilding its catalog rig.
local displays = setmetatable({}, { __mode = "k" })
local function readDisplay(model)
	local bind, pivot, costume, grips = {}, {}, {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local carrier = part:GetAttribute("StageCarrier")
			local entry = { part = part, at = part:GetAttribute("StageBind"), carrier = carrier }
			if carrier then
				if part.Name:find("PaddlePole", 1, true) then
					grips[carrier] = entry.at:PointToWorldSpace(Vector3.new(0, -part.Size.Y * 0.39, 0))
				elseif carrier == "UpperTorso" and model:GetAttribute("StageKey") ~= "RimeAstronomer" then
					local socket = part:FindFirstChildOfClass("Attachment")
					entry.pin = socket and socket.Position
					entry.size = part:GetAttribute("StageSize")
				end
				table.insert(costume, entry)
			elseif entry.at then
				bind[part.Name] = entry
				pivot[part.Name] = part:GetAttribute("StagePivot")
			end
		end
	end
	local leg = prepLeg(bind, pivot, "Right")
	local state = {
		key = model:GetAttribute("StageKey"),
		bind = bind,
		pivot = pivot,
		costume = costume,
		grips = grips,
		leg = leg,
		seat = bind.RightUpperLeg.part.Size.Z * 0.54,
		floor = model:GetAttribute("StageFloor"),
	}
	displays[model] = state
	model.Destroying:Once(function()
		displays[model] = nil
	end)
	return state
end

local SealWings = require(script.Parent:WaitForChild("SealWings"))
local function draw(model, clip, p)
	local state = displays[model] or readDisplay(model)
	state.pose, state.clip = p, clip
	local face = model.Head:FindFirstChildOfClass("FaceControls")
	if face then
		local delay = if state.key == "RelayMarshal" then 0.04 else 0.17
		local shut = if clip == "Sleep" then 1 else math.clamp(1 - (p[1] - delay) / 0.09, 0, 1)
		face.LeftEyeClosed, face.RightEyeClosed = shut, shut
	end
	local bind, pivot, leg = state.bind, state.pivot, state.leg
	-- The thigh opens the stance while each shin tracks over a planted boot.
	local spread = math.asin(p[6] * 0.01 * leg.length / leg.thigh)
	local length = leg.thigh * math.cos(spread) + leg.shin
	local hipY = state.seat + p[2] * (length + leg.sole - state.seat)
	local base = state.floor * cf(0, hipY, -p[3] * leg.length)
	local chest = base * around(pivot.UpperTorso, degrees(p[7], p[8], p[9]))
	local frames = {
		LowerTorso = base,
		HumanoidRootPart = base,
		UpperTorso = chest,
		Head = chest * around(pivot.Head, degrees(p[10], p[11], p[12])),
	}
	local hip, shin, pitch = legAngles(leg, hipY, p[3], p, length)
	for s, side in { "Left", "Right" } do
		local sign = if s == 2 then 1 else -1
		local upper, lower, hand = side .. "UpperArm", side .. "LowerArm", side .. "Hand"
		local i = if s == 2 then 13 else 16
		frames[upper] = chest * around(pivot[upper], degrees(p[i], sign * 6, sign * p[i + 1]))
		frames[lower] = frames[upper] * around(pivot[lower], degrees(p[i + 2], sign * 9, 0))
		frames[hand] = frames[lower] * around(pivot[hand], degrees(-p[i + 2] * 0.23, 0, -sign * 6))

		local thigh, calf, boot = side .. "UpperLeg", side .. "LowerLeg", side .. "Foot"
		local outward = CFrame.Angles(0, 0, sign * spread)
		local inward = CFrame.Angles(0, 0, -sign * spread)
		frames[thigh] = base * around(pivot[thigh], CFrame.Angles(hip, 0, 0) * outward)
		frames[calf] = frames[thigh] * around(pivot[calf], inward * CFrame.Angles(shin - hip, 0, 0))
		frames[boot] = frames[calf]
			* around(pivot[boot], CFrame.Angles(-shin, 0, 0) * degrees(0, -sign * 10, 0) * CFrame.Angles(pitch, 0, 0))
	end
	for name, entry in bind do
		entry.part.CFrame = frames[name] * entry.at
	end

	for _, item in state.costume do
		local frame = frames[item.carrier]
		if item.part.Name == "Staff" then
			-- The staff turns through the palm. The rounded approach to the
			-- ground limits the tilt so the lower edge never penetrates it.
			local hand = (frame * bind.RightHand.at).Position
			local grip = hand - state.floor.ZVector * bind.RightHand.part.Size.Z * 0.45
			local h = state.floor:PointToObjectSpace(grip).Y
			local a, b = item.part.Size.Y * 0.5, item.part.Size.X * 0.5
			-- Slide the shaft through the grip to strike the ground on the
			-- final downbeat. Both ends remain on the same axis.
			if p[1] > 1.68 then
				local u = math.clamp((p[1] - 1.68) / 0.13, 0, 1)
				local slide = (h - math.sqrt(a * a + b * b) - b * 0.02) * u * u * (3 - 2 * u)
				grip -= state.floor.YVector * slide
				h -= slide
			end
			local limit = math.atan2(b, a) + math.acos(math.clamp((h - b * 0.02) / math.sqrt(a * a + b * b), 0, 1))
			local tilt = math.max(limit, math.abs(math.rad(p[19])))
			if state.key == "SunwellRegent" then
				-- The lower socket sweeps outboard during the rise and turns into the live guard.
				local u = math.clamp((p[1] - 1.68) / 0.13, 0, 1)
				local lift = if clip == "Wake" then math.sin(math.pi * math.clamp((p[1] - 0.67) / 1.14, 0, 1)) else 0
				local staffRoll = (0.38 + lift * 0.68) * (1 - u)
				local sweep = math.max(tilt, 0.16 * (1 - u)) + lift * 0.16
				item.part.CFrame = cf(grip) * state.floor.Rotation * CFrame.Angles(sweep, 0, staffRoll)
			else
				item.part.CFrame = cf(grip) * state.floor.Rotation * CFrame.Angles(-tilt, 0, math.rad(p[19]))
			end
		elseif item.part.Name:find("Paddle", 1, true) then
			local side = if item.carrier == "RightHand" then 1 else -1
			local hand = bind[item.carrier]
			local anchor = frame:PointToWorldSpace(hand.at.Position) - state.floor.ZVector * hand.part.Size.Z * 0.25
			local rotation = state.floor.Rotation * degrees(0, p[8] * 0.4, side * p[19])
			item.part.CFrame = cf(anchor) * rotation * cf(-state.grips[item.carrier]) * item.at
		elseif item.carrier == "LowerTorso" then
			-- Hook the belt lantern higher until the knees release it.
			item.part.CFrame = frame * item.at * cf(0, item.part.Size.Y * 0.35 * (1 - p[2]), 0)
		elseif state.key == "SpireSealkeeper" and item.pin and item.size then
			-- Fold the wings around the back socket, then flare with the arms.
			-- Keep the full bounds of the wing tips and halo above the slab.
			local flare = 0.63 + 0.37 * p[2]
			local height = 0.42 + 0.46 * p[2]
			local offset = Vector3.new(item.pin.X * (1 - flare), item.pin.Y * (1 - height), 0)
			local pose = frame * item.at * cf(offset)
			local half = item.size * Vector3.new(flare, height, 1) * 0.5
			local reach = math.abs(pose.XVector.Y) * half.X + math.abs(pose.YVector.Y) * half.Y
				+ math.abs(pose.ZVector.Y) * half.Z
			item.part.Size = half * 2
			item.part.CFrame = pose + Vector3.yAxis * math.max(0, state.floor.Y + reach + 0.12 - pose.Y)
		elseif item.pin and item.size then
			-- Gather the mantle at its clasp while seated. Release the folds
			-- as the torso rises without moving the clasp off its socket.
			local gather = 0.49 * (1 - p[2])
			item.part.Size = item.size * Vector3.new(1, 1 - gather, 1)
			local folds = cf(0, item.pin.Y * gather, 0)
   if state.key=="SunwellRegent" and clip=="Wake" then
    local delayed=sample(state.key, clip, math.max(0,p[1]-.115))
    local follow=degrees((delayed[7]-p[7])*.51,(delayed[8]-p[8])*.70,(delayed[9]-p[9])*.5)
    folds=around(item.pin,follow)*folds
   end
   item.part.CFrame = frame * item.at * folds
		else
			item.part.CFrame = frame * item.at
		end
	end
 if state.key=="SpireSealkeeper" and RunService:IsClient() then
  SealWings.update(model,workspace:GetServerTimeNow(),nil,nil,nil,if clip=="Sleep" then 0 else p[1])
 end
end

function Performance.Pose(model, clip, t)
	local key = model:GetAttribute("StageKey")
	draw(model, clip, sample(key, clip, t))
end
local playing = setmetatable({}, { __mode = "k" })
local lastWake
function Performance.MarshalHandoff()
	local frame = lastWake
	lastWake = nil
	if frame and os.clock()-frame.at < .25 then return frame end
	return nil
end
function Performance.Play(model: Model, clip: string, began: number?)
	if clip == "Waking" then
		clip = "Wake"
	end
	assert(clip == "Sleep" or clip == "Wake", "Expected Sleep or Wake")
	local key = model:GetAttribute("StageKey")
	local wake = tracks[key]
	if playing[model] then
		playing[model].stop()
	end
	local elapsed = if began then math.max(0, workspace:GetServerTimeNow() - began) else 0
	local connection
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
			playing[model] = nil
		end
	end
	-- Preserve the live breath offset on an interrupt, including a mid-nod wake.
	local state = displays[model]
	local breath = clip == "Wake" and state and state.clip == "Sleep" and state.pose
	local marshal = clip=="Wake" and key=="RelayMarshal" and RunService:IsClient()
	if key == "PurgeOverseer" then
		model:SetAttribute("PressureStart", began or workspace:GetServerTimeNow())
		model:SetAttribute("PressureWake", clip == "Wake")
		model:AddTag("PurgeSleeper")
	end
	local function render()
		if breath and elapsed < wake[2][1] then
			local p = sample(key, "Wake", elapsed)
			local u = elapsed / wake[2][1]
			for j = 7, #p do
				p[j] += (breath[j] - wake[1][j]) * (1 - u * u * (3 - 2 * u))
			end
			draw(model, clip, p)
		else
			Performance.Pose(model, clip, elapsed)
		end
		if marshal and elapsed > 1.65 then
			lastWake = lastWake or {}
			lastWake.at = os.clock()
			for _, side in {"Right","Left"} do
				local paddle = model:FindFirstChild("Paddle"..side)
				if paddle then lastWake["Paddle"..side] = paddle.CFrame end
			end
			for name, entry in displays[model].bind do
				lastWake[name] = entry.part.CFrame
			end
		end
	end
	render()
	connection = RunService.PreSimulation:Connect(function(dt)
		if not model.Parent then
			stop()
			return
		end
		elapsed = if began then math.max(elapsed, workspace:GetServerTimeNow() - began) else elapsed + dt
		render()
		if clip == "Wake" and elapsed >= Performance.Duration.Wake then
			stop()
		end
	end)
	playing[model] = { stop = stop }
	return stop
end

-- Both stock and catalog R15 have the same segment names. The catalog
-- uses paired attachments. The offline fallback stores a local joint pivot.
local sockets = {
	Head = "Neck",
	UpperTorso = "Waist",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
}
local function jointPosition(part)
	local socket = sockets[part.Name] and part:FindFirstChild(sockets[part.Name] .. "RigAttachment")
	if socket then
		return socket.WorldPosition
	end
	for _, joint in part:GetChildren() do
		if joint:IsA("JointInstance") and joint.Part1 == part then
			return part.CFrame:PointToWorldSpace(joint.C1.Position)
		elseif joint:IsA("AnimationConstraint") then
			local attachment = joint.Attachment1
			if attachment and attachment.Parent == part then
				return attachment.WorldPosition
			end
		end
	end
	return nil
end

local function carrierFor(handle, rig)
	local acc = handle:FindFirstAncestorOfClass("Accessory")
	if not acc then
		local weld = handle:FindFirstChild("CostumeWeld")
		return if weld and weld.Part0 then weld.Part0.Name else nil
	end
	for _, target in acc:GetDescendants() do
		if target:IsA("Weld") then
			for _, part in { target.Part0, target.Part1 } do
				if part and part.Parent == rig then
					return part.Name
				end
			end
		elseif target:IsA("Attachment") then
			for _, part in rig:GetChildren() do
				if part:IsA("BasePart") and part:FindFirstChild(target.Name) then
					return part.Name
				end
			end
		end
	end
	error("No fitted carrier for " .. acc.Name)
end

function Performance.Stage(rig: Model, floor: CFrame, parent: Instance): Model
	local key = rig:GetAttribute("EnemyTemplate")
	assert(not rig.Parent and tracks[key], "Expected a supported guardian rig")
	local hull = rig:FindFirstChild("EnemyQueryHull")
	if hull then
		hull:Destroy()
	end
	rig.Name = "Sleeping" .. key
	rig:SetAttribute("StageKey", key)
	rig:SetAttribute("EnemyTemplate", nil)
	rig:SetAttribute("StageFloor", floor)
	rig:SetAttribute("SleepKey", key .. ".Sleep.v1")
	rig:SetAttribute("WakeKey", key .. ".Wake.v1")
	rig.Humanoid.EvaluateStateMachine = false
	local hip = assert(jointPosition(rig.RightUpperLeg), "Missing right hip")
	local origin = cf((hip + assert(jointPosition(rig.LeftUpperLeg), "Missing left hip")) * 0.5)
	for _, item in rig:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item:SetAttribute("StageBind", origin:ToObjectSpace(item.CFrame))
			local carrier = carrierFor(item, rig)
			if carrier then
				item:SetAttribute("StageCarrier", carrier)
				if carrier == "UpperTorso" then
					item:SetAttribute("StageSize", item.Size)
				end
			elseif item.Name ~= "HumanoidRootPart" and item.Name ~= "LowerTorso" then
				local point = assert(jointPosition(item), "Missing pivot for " .. item.Name)
				item:SetAttribute("StagePivot", origin:PointToObjectSpace(point))
			end
		elseif item:IsA("JointInstance") or item:IsA("Constraint") then
			item.Enabled = false
		end
	end
	Performance.Pose(rig, "Sleep", 0)
	rig.Parent = parent
	return rig
end

return table.freeze(Performance)
