-- Private seraph costume. Coordinates are in studs on the dressed floor 20 rig.
local Wings = {}
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local rad = math.rad
local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local service = game:GetService("AssetService")
local quill
local records = setmetatable({}, { __mode = "k" })
-- Tapered double ridge with three cuts at the trailing edge, shared by the costume and attack.
local function create()
	local mesh = assert(service:CreateEditableMesh())
	local profile = {
		{ -0.5, 0 },
		{ -0.42, 0.29 },
		{ -0.24, 0.46 },
		{ -0.02, 0.47 },
		{ -0.10, 0.27 },
		{ 0.06, 0.43 },
		{ 0.23, 0.34 },
		{ 0.16, 0.18 },
		{ 0.28, 0.29 },
		{ 0.5, 0 },
		{ 0.25, -0.28 },
		{ 0.08, -0.46 },
		{ 0.02, -0.30 },
		{ -0.01, -0.48 },
		{ -0.20, -0.5 },
		{ -0.18, -0.31 },
		{ -0.27, -0.44 },
		{ -0.41, -0.29 },
	}
	local edge = {}
	for i, p in profile do
		edge[i] = mesh:AddVertex(V(p[1], p[2], 0))
	end
	-- Bevel each stone feather on both faces.
	for _, s in { -1, 1 } do
		local spine = mesh:AddVertex(V(-0.13, 0, s * 0.5))
		for i, a in edge do
			local b = edge[i % #edge + 1]
			if s < 0 then
				mesh:AddTriangle(spine, a, b)
			else
				mesh:AddTriangle(spine, b, a)
			end
		end
	end
	-- One immutable feather is shared by all wing rows and all moving heads.
	-- Return the mutable allocation to the other enemy and pet builders.
	local ok, fixed = pcall(function()
		return service:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	mesh:Destroy()
	assert(ok and fixed, "Unable to freeze the quill")
	local part = service:CreateMeshPartAsync(Content.fromObject(fixed))
	part:SetAttribute("SealFixed", fixed.FixedSize)
	part.Name = "Quill"
	part.Anchored = true
	part.CanQuery = false
	part.CanTouch = false
	part.CanCollide = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	quill = part
end
if game:GetService("RunService"):IsClient() then
	task.spawn(function()
		local ok, err = pcall(create)
		if not ok then
			warn("Keeping the original Sealkeeper wings", err)
		end
	end)
end
function Wings.clone()
	return quill and quill:Clone()
end
local function make(m)
	local torso = m:FindFirstChild("UpperTorso")
	if not torso or not quill then
		return
	end
	local r = { parts = {}, tips = {}, torso = torso }
	records[m] = r
	local f = Instance.new("Folder")
	f.Name = "SixPinions"
	f.Parent = m
	for _, a in m:GetChildren() do
		if a:IsA("Accessory") and string.find(a.Name, "Six Wings") then
			local h = a:FindFirstChild("Handle")
			if h then
				h.LocalTransparencyModifier = 1
			end
		end
	end
	for i = 1, 6 do
		local row = {}
		for j = 1, 10 do
			local q = quill:Clone()
			q.Color = Color3.fromHex(
				({ "7C528D", "A37246", "F7C450", "FFFCF6", "E5D8F3", "FFFAEF", "E2D7F6", "FFF6DA", "FEBC39", "FFF1A6" })[j]
			)
			if j == 9 or j == 10 then
				q.Material = Enum.Material.Neon
			end
			q.Parent = f
			row[j] = q
		end
		r.parts[i] = row
	end
	return r
end
function Wings.update(m, now, move, phase, age, wake)
	local r = records[m] or make(m)
	if not r then
		return
	end
	local scale = r.torso.Size.X / 13.474
	local base = r.torso.CFrame
	local j = 0
	for k = 1, 3 do
		local lag = (k - 1) * 0.115
		local swing = 0
		local breathe = math.sin(2.5 * now - 1.47 * k)
		local pitch = ({ 40, 7, -27 })[k] + breathe * 1.6
		local fold = 18 + breathe * 2
		local reach = ({ 31, 33, 26 })[k]
		if wake then
			local rise = ease((wake - 0.23 - lag * 2) / 0.94)
			local settle = ease((wake - 1.1 - lag) / 0.57)
			fold += 46 * (1 - rise) - 18 * (rise - settle)
			pitch += (-16 + 5 * k) * (1 - rise) + 13 * (rise - settle)
			reach *= 0.74 + 0.26 * rise
		elseif move then
			local load = ease((phase - lag) / 0.57)
			local peak = ease((age + 0.08 - lag) / 0.19)
			local rest = ease((age - 0.35 - lag) / 0.9)
			local lock = load * (1 - peak)
			if move == "SpireSealkeeper.RecedingCrown" then
				pitch += ({ 36, 48, 61 })[k] * lock - 14 * peak * (1 - rest)
				fold -= 19 * lock
				swing = 22 * lock
			elseif move == "SpireSealkeeper.SealCleave" then
				pitch += (18 - k * 3) * lock - 17 * peak * (1 - rest)
				fold += 14 * lock - 13 * peak * (1 - rest)
			else
				local open = ease((age - 0.30 - lag * 0.5) / 0.2)
				local close = ease((age - 0.58 - lag) / 0.61)
				local home = ease((age - 1.27 - lag) / 0.55)
				pitch += 12 * (load - open) - 13 * (open - home)
				fold += 17 * load - 34 * open + 49 * close - 32 * home
			end
		end
		for _, s in { -1, 1 } do
			j += 1
			local row = r.parts[j]
			local pivot = base
				* C(s * 4.25 * scale, (5 - k * 2.75) * scale, (4.7 + k * 1.25) * scale)
				* A(rad(swing), -s * rad(fold), s * rad(pitch))
				* A(0, s == -1 and math.pi or 0, 0)
			local function feather(n, x, y, z, angle, len, w, h)
				local q = row[n]
				local frame = pivot * C(x * scale, y * scale, z * scale * s) * A(0, 0, rad(angle))
				q.CFrame = frame * C(len * 0.5 * scale, 0, 0)
				q.Size = V(len, w, h) * scale
				q.Transparency = r.torso.Transparency
				if n == 4 then
					r.tips[j] = frame:PointToWorldSpace(V(len * scale, 0, 0))
				end
			end
			feather(1, 0, 0, 1, -3, reach * 0.85, 8, 1.8)
			feather(2, 0, 0.65, 0.68, 4, reach * 0.88, 5, 1.6)
			feather(3, 0, 1.1, 0.1, 6, reach * 0.8, 4, 1.2)
			for i = 0, 4 do
				feather(
					4 + i,
					i * 0.71,
					1.6 - i * 0.81,
					-0.25 - i * 0.27,
					7 - i * 5,
					reach * (1 - i * 0.132),
					4.9 - i * 0.33,
					1.5
				)
			end
			feather(9, 0, 1.4, -1.7, 5, reach * 0.67, 1.55, 0.73)
			feather(10, 1, 1.45, -2, 5, reach * 0.55, 0.51, 0.57)
		end
	end
	return r.tips
end
function Wings.tips(m)
	local r = records[m]
	return r and r.tips
end
return Wings
