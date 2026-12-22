-- Details-only stage. The trading card, signature layer, prices and odds are separate siblings.
local R = game.ReplicatedStorage
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local React = require(R.Packages.React)
local Atlas = require(R.Shared.Pets.AtlasPetRig)
local Native = require(R.Shared.Pets.NativePetRig)
local Recipes = require(R.Shared.Pets.AtlasBodyRecipes)
local Catalog = require(R.Shared.Pets.PetPassiveCatalog)
local PetAura = require(script.Parent.Parent.controllers.PetAura)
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

local function physical(panel, viewport, id)
	local model = Atlas.Build(id)
	if not model then
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	model.Parent = world
	local rig = Native.Bind(model)
	-- A special pet wears its aura here too (design special-pet-auras.md 4.6). The legacy idle sprite and wake
	-- trail were removed for every pet on 11 Dec 2026.
	local aura = PetAura.bind(model, id, 0, world)
	local auraSprites = {}
	local cam = Instance.new("Camera")
	cam.FieldOfView = 35
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	local recipe = Recipes[id]
	local extent = math.max(recipe.width, recipe.height, recipe.length)
	local aim = Vector3.yAxis * recipe.height * 0.48
	cam.CFrame = CFrame.lookAt(aim + Vector3.new(0.57, 0.31, -1).Unit * extent * 2.18, aim)
	local travel = cam.CFrame.RightVector * extent * 0.62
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
		if aura then
			PetAura.step(aura, root, moving, "Preview", 0, false, false, Players.LocalPlayer, elapsed, dt, {
				camera = cam,
				preview = true,
				groundY = 0,
			})
			for _, item in auraSprites do
				item.Visible = false
			end
			for _, s in PetAura.previewSprites(aura, elapsed) do
				local view = cam.CFrame:PointToObjectSpace(s.position)
				if view.Z < -0.1 then
					local scale = 1 / (2 * math.tan(math.rad(cam.FieldOfView * 0.5)) * -view.Z)
					local aspect = viewport.AbsoluteSize.Y / math.max(1, viewport.AbsoluteSize.X)
					local item = auraSprites[s.key]
					if not item then
						item = sprite(panel, "AuraPreviewLayer", s.texture)
						item.ImageRectSize = Vector2.new(128, 128)
						auraSprites[s.key] = item
					end
					item.Image = s.texture
					item.ImageColor3 = s.color
					item.ImageTransparency = s.transparency
					item.ImageRectOffset = Vector2.new(s.frame % 8 * 128, math.floor(s.frame / 8) * 128)
					item.Position = UDim2.fromScale(0.5 + view.X * scale * aspect, 0.5 - view.Y * scale)
					item.Size = UDim2.fromScale(s.size * scale * aspect, s.size * scale * (if s.flat then 0.35 else 1))
					item.ZIndex = if s.z < 0 then 3 else 5
					item.Visible = true
				end
			end
		end
	end
	return update, function()
		for _, item in auraSprites do
			item:Destroy()
		end
		PetAura.destroy(aura)
		world:Destroy()
		cam:Destroy()
	end
end

local function printed(panel, style)
	local actor = sprite(panel, "IllustratedPose", style.print)
	actor.ZIndex = 3
	actor.ImageRectSize = Vector2.new(192, 240)
	local function update(_t, progress, moving)
		local aspect = panel.AbsoluteSize.Y / math.max(panel.AbsoluteSize.X, 1)
		local w, h = 0.68 * aspect, 0.85
		local f = if moving then math.floor(progress * 32) % 16 else 0
		local x = 0.38 + 0.24 * progress
		local y = 0.53 - 0.025 * math.abs(math.sin(progress * 4 * math.pi))
		actor.Position, actor.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
		actor.ImageRectOffset = Vector2.new(f % 4 * 192, math.floor(f / 4) * 240)
	end
	return update,
		function()
			actor:Destroy()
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
			update, cleanup = physical(stage.current, view.current, p.id)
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
