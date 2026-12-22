-- One clock for the print, the posed pet and all gained stars.
-- Cosmetic only. Nothing here owns a grant, a follower or the gameplay camera.
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Content = game:GetService("ContentProvider")
local React = require(RS.Packages.React)
local ui = script.Parent
local Catalog = require(RS.Shared.Pets.PackCatalog)
local Art = require(ui.PackRevealArt)
local Fx = require(ui.PackRevealFx)
local Effects = require(ui.EvolutionEffects)
local Cards = require(ui.EvolutionCards)
local Burst = require(ui.Parent.feedback.FeedbackVfxSheets).EvolveBurst
local K = require(ui.HudKit)
local e, rgb, offset = React.createElement, Color3.fromHex, UDim2.fromOffset
local center = Vector2.new(0.5, 0.5)
local Focus = require(ui.PackOpeningFocus)
local Stage = {}

-- Use PackOpening's reversible visibility mask and blur strength. Keep the
-- player's actual camera, sky, terrain and storefronts throughout the receipt.
function Stage.focus(root, still, exposure)
	local player = game.Players.LocalPlayer
	local screen = root:FindFirstAncestorWhichIsA("ScreenGui")
	local focus = Focus.new()
	local connections = {}
	local function on(signal, fn)
		table.insert(connections, signal:Connect(fn))
	end
	local blur = Instance.new("BlurEffect")
	blur.Name = "EvolutionFocus"
	blur.Size = if still then 13.69 else 0
	local depth = Instance.new("DepthOfFieldEffect")
	depth.Name = "EvolutionDepth"
	depth.FocusDistance = 2.3
	depth.InFocusRadius = 1.12
	depth.NearIntensity = 0
	depth.FarIntensity = 1
	depth.Enabled = false
	local lens = Instance.new("ColorCorrectionEffect")
	lens.Name = "EvolutionExposure"
	lens.Brightness = -0.13
	exposure.current = lens
	local function attach()
		blur.Parent = workspace.CurrentCamera
		depth.Parent = workspace.CurrentCamera
		lens.Parent = workspace.CurrentCamera
	end
	attach()
	-- A single reveal can stay open through card review and a camera replacement.
	on(workspace:GetPropertyChangedSignal("CurrentCamera"), attach)
	focus:begin(player, player.Character, root, screen, { [blur] = true, [depth] = true, [lens] = true }, on)
	-- The world keeps its depth blur until the final deck disappears. Hand
	-- the lens back to the existing uniform blur under the collision flash.
	on(lens:GetAttributeChangedSignal("Cards"), function()
		depth.Enabled = lens:GetAttribute("Cards") == true
		blur.Enabled = not depth.Enabled
	end)
	focus:fade(1, 1)
	on(Run.RenderStepped, function()
		focus:fade(1, 1)
	end)
	-- Leave controls inside the safe area but let the shock front reach the glass.
	if screen then
		focus:mask(screen, "ClipToDeviceSafeArea", false)
	end
	-- The binder lives inside the same ScreenGui as the HUD. Leave the path to
	-- this receipt visible, including when the tutorial rebuilds its arrow.
	local branch = root
	while branch and branch ~= screen do
		local parent = branch.Parent
		local keep = branch
		local function mask(other)
			if other ~= keep and other:IsA("GuiObject") then
				focus:mask(other, "Visible", false)
			end
		end
		for _, child in parent:GetChildren() do
			mask(child)
		end
		on(parent.ChildAdded, mask)
		on(parent.ChildRemoved, function(other)
			if focus.masked[other] then
				focus:release(other)
			end
		end)
		branch = parent
	end
	local pull = game:GetService("TweenService")
		:Create(blur, TweenInfo.new(0.34, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Size = 13.69 })
	if not still then
		pull:Play()
	end
	return function()
		for _, c in connections do
			c:Disconnect()
		end
		pull:Cancel()
		focus:restore()
		blur:Destroy()
		depth:Destroy()
		exposure.current = nil
		lens:Destroy()
	end
end

-- Keep the existing EvolveBurst across the transition from print to 3D.
local sheets = { Burst.id }
for _, page in Burst.layers[1].chain do
	table.insert(sheets, page.id)
end

local function unit(x)
	return math.clamp(x, 0, 1)
end

local function zoom()
	return e("UIScale", { Scale = 1 })
end

local function glow(x, y, w, h, tint, opacity, z)
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = "rbxasset://textures/glow.png",
		ImageColor3 = tint,
		ImageTransparency = 1 - opacity,
		AnchorPoint = center,
		Position = offset(x, y),
		Size = offset(w, h),
		ZIndex = z,
	})
end

function Stage.warm()
	task.spawn(function()
		local images = Fx.images()
		for _, id in sheets do
			table.insert(images, id)
		end
		Effects.warm(images)
	end)
end

function Stage.rays(w, h)
	local size = h * 2.24
	return K.frame(
		w / 2,
		h * 0.386,
		size,
		size,
		Art.rays(rgb("FFCE72")),
		{ AnchorPoint = center, ZIndex = 2, Visible = false }
	)
end

function Stage.title(w, h, maximum)
	local size = h * (if maximum then 0.098 else 0.107)
	local art = Art.heading(if maximum then "MAX EVOLUTION!" else "EVOLVED!", size, true)
	art.Zoom = zoom()
	art.Left = React.cloneElement(art.Left, { Position = UDim2.fromScale(-0.02, 0.5) })
	art.Right = React.cloneElement(art.Right, { Position = UDim2.fromScale(1.02, 0.5) })
	return K.frame(
		w / 2,
		h * 0.077,
		size * (if maximum then 5.4 else 3.36),
		size,
		art,
		{ AnchorPoint = center, ZIndex = 6, Visible = false, Rotation = -3 }
	)
end

-- Use the pack's legendary charge, impact sparks and shock front
-- around each silhouette. The collection bake runs above them, across all three sheets.
function Stage.hero(w, h, portrait, row, atX, atY)
	local x, y = w / 2, h * 0.367
	local span = math.min(h * 0.83, w * 1.22)
	local charge, aura, tell = Fx.heavySprites("Legendary", x, y, span)
	local light, sparks = Fx.cardSprites("Legendary", x, y, span * 1.23)
	local stars = {}
	for i = 1, row.toLevel do
		local d = math.min(h * 0.068, w / 5.3)
		local n = i - (row.toLevel + 1) / 2
		stars["Rank" .. i] = e("TextLabel", {
			AnchorPoint = center,
			Position = offset(x + n * d * 0.9, h * (0.624 + 0.004 * n * n)),
			BackgroundTransparency = 1,
			Size = offset(d, d),
			Text = "★",
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			TextColor3 = rgb("FFFFFF"),
			Visible = false,
			ZIndex = 9,
		}, {
			Zoom = zoom(),
			Gold = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb("FFFCC4")),
					ColorSequenceKeypoint.new(0.48, rgb("FFE851")),
					ColorSequenceKeypoint.new(0.52, rgb("FFB015")),
					ColorSequenceKeypoint.new(1, rgb("FF700F")),
				}),
			}),
			Rim = e("UIStroke", { Thickness = math.clamp(d * 0.052, 1.4, 3), Color = rgb("55210E") }),
		})
	end
	local layers = {
		Halo = glow(x, y, span * 1.42, span * 1.42, rgb("FFAB39"), 0.54, 1),
		Pool = glow(x, h * 0.59, span * 0.93, h * 0.115, rgb("FFDB66"), 0.75, 2),
		Ring = Fx.snapSprite(x, y, span * 0.59),
		Charge = charge,
		Aura = aura,
		Tell = tell,
		Light = light,
		Sparks = sparks,
	}
	local nodes = {
		Reverse = Cards.reverse(),
		Portrait = K.frame(x, y, 1, 1, { Zoom = zoom(), Face = portrait }, { AnchorPoint = center, ZIndex = 3 }),
		Pet = e("ViewportFrame", {
			Size = offset(w, h * 0.648),
			Position = offset(x, y),
			AnchorPoint = center,
			Ambient = rgb("D5D3E9"),
			LightColor = rgb("FFE9C3"),
			LightDirection = Vector3.new(0.38, -0.78, 0.6),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 4,
		}),
		Crown = K.frame(0, 0, w, h, stars, { ZIndex = 7 }),
	}
	Effects.build(layers, nodes, row)
	for i, id in sheets do
		nodes["Burst" .. i] = e("ImageLabel", {
			Image = id,
			ImageRectSize = Vector2.new(256, 256),
			AnchorPoint = center,
			Position = offset(x, y),
			Size = offset(span * 1.39, span * 1.39),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 5,
		})
	end
	return K.frame(0, 0, w, h, nodes, { ZIndex = 2 }), K.frame(atX, atY, w, h, layers, { ZIndex = 1 })
end

-- Local viewports use the same rig factory and species-specific motion as the picker.
-- Keep the print if an asset fails or the follower controller has not initialized yet.
local function mount(view, id)
	local world = Instance.new("WorldModel")
	world.Parent = view
	local ok, actor = pcall(function()
		local pet = require(ui.Parent.controllers.PetController).DisplayRig(world, id)
		if pet then
			pet:Step(CFrame.identity, workspace:GetServerTimeNow(), 1 / 60)
		end
		return pet
	end)
	if not ok or not actor then
		world:Destroy()
		return nil
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.Parent = view
	view.CurrentCamera = camera
	local pose, bounds = actor.model:GetBoundingBox()
	local rig =
		{ actor = actor, camera = camera, world = world, center = pose.Position, bounds = bounds, ready = false }
	task.spawn(function()
		local loaded = true
		local success = pcall(function()
			Content:PreloadAsync({ actor.model }, function(_, status)
				if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
					loaded = false
				end
			end)
		end)
		rig.ready = success and loaded
	end)
	return rig
end

-- The shared renderer has already made a still, 2:3 print of this pet.
-- Clone only on visible, animated rows and release these faces at the hit.
local function clearCopies(item)
	if item.deck then
		Cards.destroy(item.deck)
		item.deck = nil
	end
end

local function clear(item)
	clearCopies(item)
	local rig = item.rig
	if rig then
		if rig.theme then
			Fx.clearTheme(rig.theme)
		end
		rig.world:Destroy()
		rig.camera:Destroy()
		item.rig = nil
	end
end

local function pose(rig, t, dt, side, still, rank)
	local cam = rig.camera
	if not still then
		rig.actor:Step(CFrame.identity, workspace:GetServerTimeNow(), math.min(dt, 1 / 20))
	end
	local size = rig.bounds
	local aspect = cam.Parent.AbsoluteSize.X / math.max(1, cam.Parent.AbsoluteSize.Y)
	local power, orbit, rise, lift, roll = Effects.camera(rank, t)
	if still then
		power, orbit, rise, lift, roll = 1, 0, 0, 0, 0
	end
	local yaw = side * (0.52 + orbit + (if still then 0 else 0.08 * math.sin(t * 1.55)))
	local eye = Vector3.new(math.sin(yaw), 0.12 + rise, -math.cos(yaw)).Unit
	local width = size.X * math.abs(math.cos(yaw)) + size.Z * math.abs(math.sin(yaw))
	local depth = size.X * math.abs(math.sin(yaw)) + size.Z * math.abs(math.cos(yaw))
	local extent = math.max(size.Y + math.abs(eye.Y) * depth, width / math.max(0.1, aspect))
	local distance = extent * 2.90 / math.max(power, 0.08) + depth * 0.26
	local aim = rig.center - Vector3.yAxis * (lift * size.Y)
	cam.CFrame = CFrame.lookAt(aim + eye * distance, aim) * CFrame.Angles(0, 0, roll * side)
end

-- 48 frames at 30 fps, 4 by 4, advancing without changing the Image of a live sprite.
local function burst(node, age, rank)
	local frame = math.floor(age * Burst.fps)
	for i = 1, #sheets do
		local sprite = node["Burst" .. i]
		local localFrame = frame - (i - 1) * 16
		sprite.Visible = localFrame >= 0 and localFrame < 16
		if sprite.Visible then
			sprite.ImageRectOffset = Vector2.new(localFrame % 4 * 256, math.floor(localFrame / 4) * 256)
			sprite.ImageTransparency = if age < 0.28
				then 0.8
				elseif age > 0.52 then 0.81
				elseif rank == 5 then 0.08
				elseif rank == 2 then 0.28
				else 0.66
			-- Let the trailing central star pass behind the pet's face.
			sprite.ZIndex = if age < 0.51 then 5 else 2
		end
	end
end

local function showTheme(hero, rig, id, t, dt, still, kick, flash)
	if not rig.theme then
		rig.theme = Fx.theme(hero, rig.actor.model, id, rig.world)
		flash.Halo.ImageColor3 = rig.theme.main
		flash.Pool.ImageColor3 = rig.theme.second
	end
	local h = math.min(hero.Size.Y.Offset, hero.Size.X.Offset * 1.14)
	Fx.showTheme(hero, rig, if still then 1 else t, dt, h, 0.84 + 0.16 * kick, still)
end

local function update(item, time, dt, still)
	local box, row, plan = item.box, item.row, item.plan
	local hero = box.Hero
	local t = time - plan.hit
	local released = t >= 0
	local kick = if still then 0 else math.sin(unit(t / 0.38) * math.pi)
	local hasRig = item.rig and item.rig.ready and released
	if hasRig and not pcall(pose, item.rig, t, dt, item.side, still, plan.rank) then
		clear(item)
		hasRig = false
	end
	if hasRig then
		local rig = item.rig
		if not rig.noTheme and not (still and rig.theme) then
			rig.noTheme = not pcall(showTheme, hero, rig, row.species, t, dt, still, kick, item.lights)
		end
	end
	hero.Pet.Visible = hasRig == true
	hero.Pet.ImageTransparency = if still then 0 else (1 - unit(t / 0.19)) ^ 2
	hero.Portrait.Visible = released and not hasRig
	if time < plan.clash then
		item.deck = item.deck or Cards.new(hero, plan.slots)
	else
		clearCopies(item)
		if released and not hasRig then
			hero.Portrait.Zoom.Scale = if still then 1 else math.max(0.05, unit(t / 0.23) + kick * 0.12)
			hero.Portrait.Rotation = 0
			hero.Portrait.Position = offset(hero.Size.X.Offset / 2, hero.Size.Y.Offset * 0.367)
		end
	end
	if not item.settled then
		Effects.draw(item, time, still)
		Effects.stars(item, time, still)
		burst(hero, if still then -1 else t + 0.43, plan.rank)
		local details = box.Details
		local show = if plan.rank == 5 then 0.49 else 0.23
		details.Visible = t >= show
		local name = Catalog.Pets[row.species].name
		local rank = if plan.rank == 5 then "Lv. 5 MAX" else "Lv. " .. plan.rank
		details.Level.Text = name .. '  <font color="#FFDC60">' .. rank .. "</font>"
		details.Level.TextColor3 = if still or kick < 0.25 then rgb("FFE273") else rgb("FFFFFF")
		details.Stats.Visible = t >= show + 0.18
		for i, key in row.moves do
			local slot = details["Unlock" .. key]
			local reveal = time - Effects.unlock(plan, i)
			slot.Visible = reveal >= 0
			slot.Zoom.Scale = if still
				then 1
				else 1 - (1 - unit(reveal / 0.24)) ^ 3 + 0.23 * math.sin(unit(reveal / 0.42) * math.pi)
		end
		item.settled = still or time >= plan.finish + 0.49
	end
end

-- Skip, resume and device changes all show the saved result. Only the visible row
-- of a scrolling receipt needs animated meshes, including on a small phone.
function Stage.start(root, rows, still, exposure, finish)
	local area = root.Body:FindFirstChild("All") or root.Body
	local scroll = area:IsA("ScrollingFrame")
	local items = {}
	local lead
	for i, row in rows do
		local plan = Effects.timeline(row)
		if not lead or plan.finish > lead.finish then
			lead = plan
		end
		table.insert(items, {
			box = area[row.species],
			lights = area["FX" .. row.species],
			row = row,
			plan = plan,
			solo = #rows == 1,
			side = if i <= #rows / 2 then 1 else -1,
		})
	end
	local stopScore = if not still then Effects.play(lead, rows) else nil
	local started = os.clock()
	local finished = false
	local current = true
	local lastFrame = 0
	local function draw(dt)
		if not current or not root.Parent then
			return
		end
		local now = os.clock()
		if finished and now - lastFrame < (if still then 1 / 12 else 1 / 40) then
			return
		end
		if lastFrame > 0 then
			dt = now - lastFrame
		end
		lastFrame = now
		local time = if still then lead.finish + 2 else now - started
		if not finished then
			Effects.direct(lead, root, time, still, exposure.current)
			if exposure.current and exposure.current:GetAttribute("Cards") ~= (time < lead.clash) then
				exposure.current:SetAttribute("Cards", time < lead.clash)
			end
		end
		for _, item in items do
			local visible = true
			if scroll then
				local y = item.box.AbsolutePosition.Y - area.AbsolutePosition.Y
				visible = y < area.AbsoluteSize.Y and y + item.box.AbsoluteSize.Y * 0.92 > 0
				item.box.Visible = visible
				item.lights.Visible = visible
			end
			if visible and not item.mounted then
				item.mounted = true
				item.rig = mount(item.box.Hero.Pet, item.row.species)
			elseif not visible and item.mounted then
				item.mounted = false
				clear(item)
			end
			if visible then
				update(item, time, dt, still)
			end
		end
		if not finished and time >= lead.finish then
			finished = true
			finish()
		end
	end
	draw(0)
	local connection = Run.RenderStepped:Connect(draw)
	local function dispose()
		if not current then
			return
		end
		current = false
		connection:Disconnect()
		if stopScore then
			stopScore()
		end
		if exposure.current then
			exposure.current:SetAttribute("Cards", false)
			exposure.current.Brightness = -0.13
			exposure.current.Saturation = 0
		end
		for _, item in items do
			clear(item)
		end
	end
	local destroying = root.Destroying:Once(dispose)
	return function()
		destroying:Disconnect()
		dispose()
	end
end
return Stage
