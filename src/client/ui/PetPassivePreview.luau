-- Details-only stage. The trading card, signature layer, prices and odds are separate siblings.
local R = game.ReplicatedStorage
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local React = require(R.Packages.React)
local Atlas = require(R.Shared.Pets.AtlasPetRig)
local Native = require(R.Shared.Pets.NativePetRig)
local Recipes = require(R.Shared.Pets.AtlasBodyRecipes)
local Catalog = require(R.Shared.Pets.PetPassiveCatalog)
local Passives = require(script.Parent.Parent.controllers.PetPassives)
local Settings = require(script.Parent.Parent.feedback.Settings)
local K = require(script.Parent.HudKit)
local center = Vector2.new(0.5, 0.5)
local e = React.createElement

local function sprite(parent, name, image)
	local item = Instance.new("ImageLabel")
	item.Name, item.Image = name, image
	item.AnchorPoint, item.BackgroundTransparency = center, 1
	item.ZIndex = 4
	item.Parent = parent
	return item
end

local function physical(panel, viewport, id, style)
	local model = Atlas.Build(id)
	if not model then
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world
	local rig = Native.Bind(model)
	local fx = Passives.bind(model, id, 0, world)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 35
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	local recipe = Recipes[id]
	local extent = math.max(recipe.width, recipe.height, recipe.length)
	local aim = Vector3.yAxis * recipe.height * 0.48
	cam.CFrame = CFrame.lookAt(aim + Vector3.new(0.57, 0.31, -1).Unit * extent * 2.18, aim)
	local travel = cam.CFrame.RightVector * extent * 0.62
	local mirrors = {}
	local function project(source, point, width)
		local view = cam.CFrame:PointToObjectSpace(point)
		local scale = 1 / (2 * math.tan(math.rad(cam.FieldOfView * 0.5)) * -view.Z)
		local aspect = viewport.AbsoluteSize.Y / math.max(1, viewport.AbsoluteSize.X)
		local item = mirrors[source]
		if not item then
			item = sprite(panel, source.gui.Name, style.sheet)
			mirrors[source] = item
		end
		item.Position = UDim2.fromScale(0.5 + view.X * scale * aspect, 0.5 - view.Y * scale)
		item.Size = UDim2.fromScale(width * scale * aspect, width * scale)
		item.Rotation = source.image.Rotation
		item.ImageRectSize, item.ImageRectOffset = source.image.ImageRectSize, source.image.ImageRectOffset
		item.ImageTransparency, item.Visible = source.image.ImageTransparency, true
	end
	local lastProgress = 0
	local function update(t, progress, moving, dt, elapsed)
		local wave = math.sin(progress * math.pi * 4)
		local bank = if recipe.flying then 0.14 * wave else 0
		local position = travel * (progress - 0.38)
		local root = CFrame.new(position) * CFrame.Angles(0, -0.84, bank)
		rig.motion.Body = CFrame.new(0, 0.03 * math.sin(t * 1.58) + 0.065 * math.abs(wave), 0)
		for _, side in { "L", "R" } do
			local v = if side == "L" then wave else -wave
			rig.motion["Fore" .. side] = CFrame.Angles(v * 0.35, 0, 0)
			rig.motion["Hind" .. side] = CFrame.Angles(-v * 0.35, 0, 0)
			rig.motion["Leg" .. side] = CFrame.Angles(v * 0.25, 0, 0)
			rig.motion["Wing" .. side] = CFrame.Angles(0, 0, 0.38 * v)
			rig.motion["Fin" .. side] = CFrame.Angles(0, 0, 0.26 * v)
		end
		rig.motion.Tail = CFrame.Angles(0, 0.24 * wave, 0)
		Native.Pose(rig, root, 0, world)
		Passives.step(
			fx,
			root,
			moving,
			"Preview",
			0,
			progress < lastProgress,
			false,
			Players.LocalPlayer,
			elapsed,
			dt,
			cam
		)
		lastProgress = progress
		for _, item in mirrors do
			item.Visible = false
		end
		for i, source in fx.images do
			project(source, fx.idle[i].WorldPosition + source.gui.StudsOffsetWorldSpace, source.gui.Size.X.Scale)
		end
		for i, source in fx.accents do
			if source.gui.Enabled then
				project(source, fx.idle[i].WorldPosition + source.gui.StudsOffsetWorldSpace, source.gui.Size.X.Scale)
			end
		end
		for _, mark in fx.marks do
			project(mark, mark.part.Position, mark.gui.Size.X.Scale)
		end
		for source, item in mirrors do
			if not source.gui.Parent then
				item:Destroy()
				mirrors[source] = nil
			end
		end
	end
	return update, function()
		for _, item in mirrors do
			item:Destroy()
		end
		world:Destroy()
		cam:Destroy()
	end
end

local function printed(panel, style)
	local actor = sprite(panel, "IllustratedPose", style.print)
	actor.ZIndex = 3
	actor.ImageRectSize = Vector2.new(192, 240)
	local idle, marks = {}, {}
	local previous, lastTime = -1, -1
	local function update(_t, progress, moving, _dt, elapsed)
		local aspect = panel.AbsoluteSize.Y / math.max(panel.AbsoluteSize.X, 1)
		local w, h = 0.68 * aspect, 0.85
		local f = if moving then math.floor(progress * 32) % 16 else 0
		local pose = style.poses[f + 1]
		local x = 0.38 + 0.24 * progress
		local y = 0.53 - 0.025 * math.abs(math.sin(progress * 4 * math.pi))
		actor.Position, actor.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
		actor.ImageRectOffset = Vector2.new(f % 4 * 192, math.floor(f / 4) * 240)
		local function posed(pt)
			return UDim2.fromScale(x + (pt.X - 0.5) * w, y + (pt.Y - 0.5) * h)
		end
		local reduced = Settings.Quality() == 1
		local frame = if reduced then 4 else math.floor((elapsed % 4) * 4)
		local function paint(item, isWake, n)
			item.ImageRectSize = Vector2.new(128, 128)
			item.ImageRectOffset =
				Vector2.new((if isWake then 512 else 0) + n % 4 * 128, style.row + math.floor(n / 4) * 128)
		end
		for i, pt in pose.idle do
			if not idle[i] then
				idle[i] = sprite(panel, "PrintedAura", style.sheet)
			end
			local item = idle[i]
			item.Position, item.Size = posed(pt), UDim2.fromScale(0.24 * aspect, 0.24)
			paint(item, false, frame)
		end
		if moving and progress > previous and elapsed - lastTime > (if reduced then 0.15 else 0.085) then
			lastTime = elapsed
			for _, pt in pose.wake do
				local item = sprite(panel, "PrintedWake", style.sheet)
				item.Position, item.Size = posed(pt), UDim2.fromScale(0.20 * aspect, 0.20)
				item.ZIndex = 2
				table.insert(marks, { image = item, born = elapsed, origin = progress })
			end
		end
		for i = #marks, 1, -1 do
			local m = marks[i]
			local age = math.max(
				(elapsed - m.born) / (style.band.life * (if reduced then 0.5 else 1)),
				(progress - m.origin) / (if reduced then 0.15 else 0.3)
			)
			if age >= 1 or progress < previous then
				m.image:Destroy()
				table.remove(marks, i)
			else
				paint(m.image, true, math.clamp(math.floor(age * 16), 0, 15))
				m.image.ImageTransparency = age
			end
		end
		previous = progress
	end
	return update,
		function()
			actor:Destroy()
			for _, item in idle do
				item:Destroy()
			end
			for _, m in marks do
				m.image:Destroy()
			end
		end
end

return function(p)
	local stage, view = React.useRef(nil), React.useRef(nil)
	React.useEffect(function()
		local style = Catalog.species[p.id]
		if not style then
			return
		end
		local update, cleanup
		if style.print then
			update, cleanup = printed(stage.current, style)
		else
			update, cleanup = physical(stage.current, view.current, p.id, style)
		end
		if not update then
			return
		end
		local start, last = os.clock(), -1
		local function tick()
			local elapsed = os.clock() - start
			if elapsed - last < 1 / 24 then
				return
			end
			local dt = math.min(elapsed - last, 0.12)
			last = elapsed
			local t = elapsed % 6
			local f = math.clamp((t - 2) / 2.25, 0, 1)
			local progress = f * f * (3 - 2 * f)
			update(t, progress, f > 0 and f < 1, dt, elapsed)
		end
		tick()
		local conn = RunService.RenderStepped:Connect(tick)
		return function()
			conn:Disconnect()
			cleanup()
		end
	end, { p.id })
	return e(
		"Frame",
		{
			Position = UDim2.fromOffset(p.x or 0, p.y or 0),
			Size = UDim2.fromOffset(p.w, p.h),
			BackgroundColor3 = Color3.fromRGB(43, 53, 66),
			BorderSizePixel = 0,
			ClipsDescendants = true,
			ref = stage,
		},
		{
			Corner = K.corner(7),
			View = e(
				"ViewportFrame",
				{
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 2,
					ref = view,
					Ambient = Color3.fromRGB(172, 172, 181),
					LightColor = Color3.fromRGB(255, 237, 210),
					LightDirection = Vector3.new(-1, -1, -0.7),
				}
			),
		}
	)
end
