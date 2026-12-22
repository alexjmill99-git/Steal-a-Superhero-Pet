-- Decorative local R6 actors. Only VendorController owns prompts, purchases and stock.
local player = game:GetService("Players").LocalPlayer
local run = game:GetService("RunService")
local cf, angles, vec, rgb = CFrame.new, CFrame.Angles, Vector3.new, Color3.fromRGB
local sin, cos, pi = math.sin, math.cos, math.pi
local ink, milk, gold = rgb(24, 26, 56), rgb(251, 249, 233), rgb(255, 181, 32)
local mint, violet, pink = rgb(54, 231, 244), rgb(118, 63, 190), rgb(255, 54, 129)
local cast = {
	TrailCounter = { name = "Dash", coat = pink, trim = gold, skin = rgb(180, 96, 59), phase = 0 },
	AuraCounter = { name = "Vesper", coat = rgb(30, 74, 117), trim = mint, skin = ink, phase = 2 },
	SupplyCounter = { name = "Bramble", coat = violet, trim = gold, skin = rgb(240, 166, 100), phase = 4 },
}

local function part(parent, name, color, size, frame)
	local p = Instance.new("Part")
	p.Name, p.Color, p.Size, p.CFrame = name, color, size, frame
	p.Anchored = false
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Massless = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function dress(body, name, color, size, offset, shape)
	local p = part(body, name, color, size, body.CFrame * offset)
	if shape then
		p.Shape = shape
	end
	local weld = Instance.new("Weld")
	weld.Name = "Mount"
	weld.Part0, weld.Part1, weld.C0 = body, p, offset
	weld.Parent = p
	return p
end

-- Stock Motor6D axes and pivots from EnemyRigs.stockRig. No enemy tags or combat state.
local rootAxis = cf(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local function joint(a, b, name, p0, p1, axis)
	local m = Instance.new("Motor6D")
	m.Name, m.Part0, m.Part1 = name, a, b
	m.C0, m.C1 = p0 * axis, p1 * axis
	m.Parent = a
	return m
end

local function outfit(head, body, arms, style)
	local ball, tube = Enum.PartType.Ball, Enum.PartType.Cylinder
	local coat, trim = style.coat, style.trim
	local runner, mystic = style == cast.TrailCounter, style == cast.AuraCounter
	local function hat(name, c, x, y, z, w, h, d, shape)
		return dress(head, name, c, vec(w, h, d), cf(x, y, z), shape)
	end
	local function panel(name, c, x, y, z, w, h, d, tilt)
		return dress(body, name, c, vec(w, h, d), cf(x, y, z) * angles(0, 0, tilt or 0))
	end
	panel("Waistband", ink, 0, -0.76, 0, 2.04, 0.34, 1.04)
	panel("Clasp", trim, 0, -0.75, -0.55, 0.32, 0.32, 0.1, pi / 4)
	for _, s in { -1, 1 } do
		dress(arms[s], "Sleeve", coat, vec(1.035, 1.26, 1.04), cf(0, 0.38, 0))
		dress(arms[s], "Cuff", trim, vec(1.06, 0.18, 1.06), cf(0, -0.3, 0))
		panel("Lapel", if runner then milk else trim, s * 0.36, 0.55, -0.535, 0.21, 1, 0.09, -s * 0.72)
	end
	if runner then
		local decal = Instance.new("Decal")
		decal.Name = "face"
		decal.Texture = "rbxasset://textures/face.png"
		decal.Face = Enum.NormalId.Front
		decal.Parent = head
	end
	if runner then
		local hair = rgb(69, 33, 46)
		hat("Hair", hair, 0, 0.31, 0.13, 1.45, 0.94, 1.43, ball)
		hat("Tie", gold, 0, 0.5, 0.78, 0.48, 0.5, 0.42, ball)
		hat("Ponytail", hair, 0, 0.28, 1.06, 0.76, 1.05, 0.74, ball)
		hat("Cap", pink, 0, 0.68, -0.02, 1.53, 0.65, 1.6, ball)
		hat("Visor", pink, 0, 0.49, -0.61, 1.55, 0.14, 0.88)
		hat("Piping", milk, 0, 0.44, -1.03, 1.56, 0.065, 0.12)
		dress(head, "Badge", gold, vec(0.29, 0.29, 0.1), cf(0, 0.72, -0.8) * angles(0, 0, pi / 4))
		for _, s in { -1, 1 } do
			hat("Phones", ink, s * 0.695, 0, 0, 0.3, 0.66, 0.66, tube)
			hat("Pads", gold, s * 0.855, 0, 0, 0.12, 0.46, 0.46, tube)
			hat("Button", milk, s * 0.923, 0, 0, 0.05, 0.22, 0.22, tube)
			panel("Stripe", milk, s * 0.8, -0.11, -0.53, 0.13, 0.85, 0.1)
		end
		panel("Zip", ink, 0, 0.05, -0.56, 0.075, 1.32, 0.09)
		panel("Scarf", gold, 0, 0.97, 0, 1.68, 0.25, 1.25)
		panel("Tail", gold, -1.13, 0.88, 0.72, 1.52, 0.29, 0.14, 0.27)
	elseif mystic then
		hat("Cowl", coat, 0, 0.07, 0.18, 1.86, 1.85, 1.7, ball)
		hat("Mask", ink, 0, 0, -0.34, 1.37, 1.39, 0.95, ball)
		for _, s in { -1, 1 } do
			dress(head, "Eye", mint, vec(0.15, 0.32, 0.1), cf(s * 0.265, -0.04, -0.78) * angles(0, 0, -s * 0.12), ball).Material =
				Enum.Material.Neon
			dress(head, "Crest", trim, vec(0.17, 0.85, 0.22), cf(s * 0.46, 0.57, -0.58) * angles(0, 0, -s * 0.69))
			dress(arms[s], "Mantle", rgb(42, 167, 187), vec(1.15, 0.49, 1.16), cf(0, 0.83, 0))
		end
		dress(head, "Diadem", gold, vec(0.34, 0.34, 0.16), cf(0, 0.38, -0.79) * angles(0, 0, pi / 4))
		panel("Gem", mint, 0, 0.18, -0.62, 0.42, 0.42, 0.17, pi / 4)
		for i = 1, 12 do
			dress(
				head,
				"Nimbus",
				if i % 3 == 0 then mint else gold,
				vec(0.55, 0.09, 0.13),
				cf(0, 1.12, 0) * angles(0, i * pi / 6, 0) * cf(0, 0, 1.01)
			)
		end
		local gem = dress(arms[-1], "Prism", mint, vec(0.63, 0.63, 0.63), cf(0, -0.93, -1.1))
		dress(gem, "Facet", milk, vec(0.26, 0.26, 0.26), cf(0.24, 0.24, 0.24))
		dress(gem, "Core", gold, vec(0.66, 0.12, 0.66), cf())
		return gem.Mount
	else
		local frost = rgb(231, 219, 254)
		hat("Hair", frost, 0, 0.38, 0.2, 1.65, 1.18, 1.51, ball)
		hat("Beard", frost, 0, -0.55, -0.37, 1.19, 0.85, 0.92, ball)
		for _, s in { -1, 1 } do
			hat("Tuft", milk, s * 0.59, 0.46, 0, 0.69, 0.87, 0.75, ball)
			hat("Moustache", milk, s * 0.23, -0.28, -0.73, 0.61, 0.28, 0.34, ball)
			local f = cf(s * 0.31, 0.06, -0.625) * angles(0, pi / 2, 0)
			dress(head, "Goggle", gold, vec(0.23, 0.58, 0.58), f, tube)
			dress(head, "Lens", ink, vec(0.24, 0.45, 0.45), f * cf(0.03, 0, 0), tube)
			hat("Glint", mint, s * 0.31 + 0.055, 0.14, -0.795, 0.12, 0.12, 0.08, ball)
		end
		hat("Nose", rgb(240, 132, 86), 0, -0.14, -0.77, 0.25, 0.24, 0.27, ball)
		hat("Topknot", milk, 0.05, 0.96, 0.14, 0.69, 0.54, 0.65, ball)
		panel("Apron", ink, 0, -0.21, -0.57, 1.3, 1.49, 0.11)
		panel("Pocket", violet, 0, -0.32, -0.65, 1, 0.56, 0.11)
		local flask = cf(0, -0.77, -0.94) * angles(-pi / 2, 0, 0)
		dress(arms[1], "Elixir", rgb(216, 74, 250), vec(0.82, 0.89, 0.82), flask, ball)
		dress(arms[1], "NeckGlass", mint, vec(0.34, 0.45, 0.34), flask * cf(0, 0.49, 0))
		dress(arms[1], "Stopper", gold, vec(0.45, 0.19, 0.45), flask * cf(0, 0.77, 0))
		dress(arms[1], "Highlight", milk, vec(0.13, 0.22, 0.1), flask * cf(0.14, 0.11, -0.38), ball)
	end
end

local function build(hull, style)
	local model = Instance.new("Model")
	model.Name = style.name
	local origin = hull.CFrame * cf(0, 0.30 - hull.Position.Y, 3.15)
	local root = part(model, "HumanoidRootPart", ink, vec(2, 2, 1), origin * cf(0, 3, 0))
	root.Transparency, root.Anchored = 1, true
	model.PrimaryPart = root
	local torso = part(model, "Torso", style.coat, vec(2, 2, 1), root.CFrame)
	local head = part(model, "Head", style.skin, vec(2, 1, 1), origin * cf(0, 4.5, 0))
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType, mesh.Scale = Enum.MeshType.Head, vec(1.25, 1.25, 1.25)
	mesh.Parent = head
	local base = joint(root, torso, "RootJoint", cf(), cf(), rootAxis)
	local neck = joint(torso, head, "Neck", cf(0, 1, 0), cf(0, -0.5, 0), rootAxis)
	local arms, shoulders, hips = {}, {}, {}
	for _, s in { -1, 1 } do
		local side = if s == 1 then "Right" else "Left"
		local axis = angles(0, s * pi / 2, 0)
		arms[s] = part(model, side .. " Arm", style.skin, vec(1, 2, 1), origin * cf(s * 1.5, 3, 0))
		local leg = part(model, side .. " Leg", ink, vec(1, 2, 1), origin * cf(s * 0.5, 1, 0))
		shoulders[s] = joint(torso, arms[s], side .. " Shoulder", cf(s, 0.5, 0), cf(-s * 0.5, 0.5, 0), axis)
		hips[s] = joint(torso, leg, side .. " Hip", cf(s, -1, 0), cf(s * 0.5, 1, 0), axis)
	end
	local gem = outfit(head, torso, arms, style)
	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.EvaluateStateMachine = false
	hum.Parent = model
	model:ScaleTo(1.24)
	model:PivotTo(origin * cf(0, 3 * 1.24, 0))
	model.Parent = hull.Parent
	-- Parenting the R6 humanoid can turn its torso collision back on.
	torso.CanCollide = false
	return {
		model = model,
		root = root,
		base = base,
		neck = neck,
		arms = shoulders,
		hips = hips,
		style = style,
		gem = gem,
		near = false,
		greet = -10,
	}
end

local function pose(m, delta)
	local basis = m.C0.Rotation
	m.Transform = basis:Inverse() * delta * basis
end

local function animate(actor, now, viewer)
	local localPos = actor.root.CFrame:PointToObjectSpace(viewer)
	local near = localPos.Magnitude < 24 and localPos.Z < 0
	if near and not actor.near then
		actor.greet = now
	end
	actor.near = near
	local t = now + actor.style.phase
	local hello = math.clamp(1 - math.abs(now - actor.greet - 1.1) / 1.1, 0, 1)
	hello = sin(hello * pi / 2)
	local look = if near then math.clamp(math.atan2(-localPos.X, -localPos.Z), -0.65, 0.65) else 0.24 * sin(t * 0.96)
	actor.yaw = (actor.yaw or 0) * 0.85 + look * 0.15
	local nod, lean, lift, turn = 0, 0, 0, 0
	local right, left
	if actor.style == cast.TrailCounter then
		local wave = math.max(hello, math.max(0, sin(t * 1.12)) ^ 2)
		lean = 0.075 * sin(t * 3.36) + 0.09 * wave
		lift = 0.06 * sin(t * 3.36)
		nod = 0.12 * cos(t * 3.36)
		right = angles(0.35 + 0.55 * wave, 0, 0.28 + wave * (1.94 + 0.35 * sin(t * 10)))
		left = angles(0.64 + 0.17 * sin(t * 3.36), 0, -0.36)
	elseif actor.style == cast.AuraCounter then
		local cycle = sin(t * 1.64)
		lift = 0.13 * cycle + 0.15
		turn = 0.13 * cos(t * 1.64)
		nod = 0.08 * cycle - 0.18 * (1 - hello)
		left = angles(1.4 + 0.12 * cycle + 0.13 * hello, 0, -0.28)
		right = angles(0.78 + 0.24 * cos(t * 1.64), 0, 0.33 + 0.25 * hello)
		actor.gem.C0 = cf(0, -1.04, -1.89 - 0.31 * sin(t * 2)) * angles(-1.45, t * 1.8, pi / 4)
	else
		local shake = math.max(0, sin(t * 1.33)) ^ 2
		lean = 0.13 * sin(t * 1.33) - 0.12 * hello
		turn = 0.22 * cos(t * 1.33)
		nod = -0.2 + 0.21 * hello + 0.09 * sin(t * 2.66)
		right = angles(1.44 + 0.22 * hello + 0.19 * shake * sin(13 * t), 0, 0.12 + 0.21 * shake * cos(t * 13))
		left = angles(0.9 + 0.22 * cos(t * 1.33), 0, -0.08)
	end
	pose(actor.base, cf(0, lift, 0) * angles(lean, turn, 0))
	pose(actor.neck, angles(nod - lean, actor.yaw - turn, 0.06 * sin(t * 2)))
	pose(actor.arms[1], right)
	pose(actor.arms[-1], left)
	for _, hip in actor.hips do
		pose(hip, angles(-lean, -turn, 0))
	end
end

-- Streamed hulls can leave and return independently of the market model.
local actors = {}
local function refresh()
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	local court = hub and hub:FindFirstChild("VendorCourt")
	for name, style in cast do
		local stall = court and court:FindFirstChild(name)
		local hull = stall and stall:FindFirstChild("CounterHull")
		local actor = actors[name]
		if actor and (actor.hull ~= hull or actor.model.Parent ~= stall) then
			actor.model:Destroy()
			actors[name] = nil
		end
		if hull and not actors[name] then
			local new = build(hull, style)
			new.hull = hull
			actors[name] = new
		end
	end
end

local elapsed, scan = 0, 1
run.PreSimulation:Connect(function(dt)
	scan += dt
	if scan >= 0.6 then
		scan = 0
		refresh()
	end
	elapsed += dt
	if elapsed < 1 / 35 then
		return
	end
	elapsed = 0
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local eye = camera.CFrame.Position
	local now = time()
	for _, actor in actors do
		if actor.model.Parent and (actor.root.Position - eye).Magnitude < 155 then
			animate(actor, now, if root then root.Position else eye)
		end
	end
end)
