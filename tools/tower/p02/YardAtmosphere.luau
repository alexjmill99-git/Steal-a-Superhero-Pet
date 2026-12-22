--!nonstrict
-- P02 local staging only. No interaction, reward, combat or network authority.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local Packages = game:GetService("ReplicatedStorage").Packages

local Yard = {}
local stage = "Sleep"
local stop, refresh
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local floors = require(shared.FloorProgression)
local catalog = require(shared.Pets.PackCatalog)

-- Both faces use the inventory print, fallback and embossed seal.
local function mountFace(art, part, face, wrapper)
	local gui = Instance.new("SurfaceGui")
	gui.Name = face.Name .. "Print"
	gui.Face = face
	gui.MaxDistance = 120
	gui.CanvasSize = Vector2.new(504, 744)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.LightInfluence = 0.08
	gui.Brightness = 1.12
	gui.ClipsDescendants = false
	gui.Active = false
	gui.Parent = part

	local root = art.renderer.createRoot(gui)
	local e = art.element
	root:render(e("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, {
		Print = e(art.print.Body, { pack = wrapper, z = 1 }),
		Seal = e(art.print.Seal, { pack = wrapper, z = 2 }),
	}))
	return root
end

-- Re-time existing baked Niagara captures for sustained, local displays.
local cosmetics = require(shared:WaitForChild("CosmeticArt"))
local vortex = require(shared:WaitForChild("Vfx"):WaitForChild("S07SwitchstepNiagara")).RiftSwirl
local function sprite(gui, key, id, width, x, y, color, z, cell)
	local img = Instance.new("ImageLabel")
	img.Name = key
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(x, y)
	img.Size = UDim2.fromScale(width, width)
	img.Image = id
	img.ImageColor3 = color
	img.BackgroundTransparency = 1
	img.ZIndex = z
	img.ImageRectSize = Vector2.new(cell, cell)
	img.Parent = gui
	return img
end
local function frame(img, index, grid, cell)
	img.ImageRectOffset = Vector2.new(index % grid * cell, math.floor(index / grid) % grid * cell)
end
function Yard.Vortex(gui, tint)
	local spiral = sprite(gui, "Rift", vortex.emissive.textureId, 0.88, 0.5, 0.43, tint, 2, 128)
	local core = sprite(gui, "Crest", vortex.core.textureId, 0.88, 0.5, 0.43, Color3.new(1, 1, 1), 4, 128)
	local bolts = {}
	for i = 1, 5 do
		local a = i * 2 * math.pi / 5
		local img = sprite(
			gui,
			"Arc" .. i,
			cosmetics.Fx.bolt,
			0.42,
			0.5 + 0.342 * math.cos(a),
			0.43 + 0.342 * math.sin(a),
			tint:Lerp(Color3.new(1, 1, 1), 0.6),
			4,
			128
		)
		img.Rotation = math.deg(a)
		bolts[i] = img
	end
	return function(t, reduced)
		local phase = math.floor(t * 64 / 3) % 34
		frame(core, phase, 8, 128)
		frame(spiral, phase, 8, 128)
		for i, v in bolts do
			v.Visible = not reduced or i % 2 == 0
			frame(v, (math.floor(t * 35) + i * 13) % 64, 8, 128)
		end
	end
end

-- The print is two-sided. One world-space particle follows the carrier
-- from either direction, using the menu's actual Niagara take and timing.
local function mountAura(aura, plane, wrapper)
	local period = aura.period(wrapper)
	local anchor = Instance.new("Attachment")
	anchor.Name = "PackLight"
	anchor.Parent = plane
	local fx = Instance.new("ParticleEmitter")
	fx.Name = "SealLight"
	fx.Texture = aura.sheet(wrapper)
	fx.Color = ColorSequence.new(aura.tint(wrapper))
	fx.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	fx.FlipbookMode = Enum.ParticleFlipbookMode.Loop
	fx.FlipbookFramerate = NumberRange.new(16 / period)
	fx.FlipbookStartRandom = false
	-- A tiny normal velocity locks the sheet to the face even edge-on.
	fx.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	fx.EmissionDirection = Enum.NormalId.Front
	fx.Speed = NumberRange.new(0.001)
	fx.LightInfluence = 0
	fx.LightEmission = 0.45
	fx.LockedToPart = true
	fx.Enabled = false
	fx.Rate = 0
	-- Size is a radius. Fit the 496 x 648 light over the 320 x 472 print.
	local w = plane.Size.X * 496 / 320
	local h = plane.Size.Y * 648 / 472
	fx.Size = NumberSequence.new(math.sqrt(w * h) / 2)
	fx.Squash = NumberSequence.new(math.log(h / w) / 2)
	fx.Lifetime = NumberRange.new(period * 5)
	fx.Parent = anchor

	-- Renew on a loop boundary before expiration. Manual emission keeps
	-- this single sheet continuous even when quality throttles Rate.
	local renew, dim = 0, nil
	local provider = game:GetService("ContentProvider")
	if provider:GetAssetFetchStatus(fx.Texture) ~= Enum.AssetFetchStatus.Success then
		task.defer(function()
			pcall(provider.PreloadAsync, provider, { fx })
			renew = 0
		end)
	end
	return function(now, reduced)
		if reduced ~= dim then
			dim = reduced
			fx.Transparency = NumberSequence.new(if reduced then 0.38 elseif wrapper == "Apprentice" then 0.18 else 0)
		end
		if now >= renew and plane:IsDescendantOf(workspace) then
			fx:Clear()
			fx:Emit(1)
			renew = now + period * 4
		end
	end
end

-- The stolen signature over its pedestal. BossChest presents the award itself.
local function makePack(art, parent, socket, wrapper)
	local h = 14
	local w = h * 504 / 744
	local body = Instance.new("Model")
	body.Name = "Signature"
	body:SetAttribute("PackKey", wrapper)

	local plane = Instance.new("Part")
	plane.Name = "Print"
	plane.Size = Vector3.new(w, h, 0.03)
	plane.Anchored = true
	plane.CanCollide = false
	plane.CanTouch = false
	plane.CanQuery = false
	plane.CastShadow = false
	plane.Transparency = 1
	plane.Parent = body
	body.PrimaryPart = plane
	local base = socket * CFrame.new(0, 11.15, 0)
	local emit = mountAura(art.aura, plane, wrapper)
	local function pose(t, reduced)
		local now = os.clock()
		emit(now, reduced or art.settings.ReduceFlashes() or art.settings.Quality() == 1)
		local sway = math.sin(t) * (if reduced then 0.32 else 1)
		body:PivotTo(base * CFrame.new(0, 0.28 * sway, 0) * CFrame.Angles(0, 0.11 * sway, 0))
	end
	pose(0, false)
	body.Parent = parent
	local front = mountFace(art, plane, Enum.NormalId.Front, wrapper)
	local back = mountFace(art, plane, Enum.NormalId.Back, wrapper)
	return {
		pose = pose,
		remove = function()
			front:unmount()
			back:unmount()
			body:Destroy()
		end,
	}
end

-- Music.Start still owns the outdoor playhead and all setting/duck gains.
-- Route only its background loops to silence, including a late crossfade.
-- Do not touch pooled stings, positional effects or either bus volume.
local function enterAudio(sound, index)
	local musicBus = sound.Group("Music")
	local ambientBus = sound.Group("Ambience")
	local muted = Instance.new("SoundGroup")
	muted.Name = "YardOutsideLoops"
	muted.Volume = 0
	muted.Parent = SoundService
	local routed = {}
	local listeners = {}
	local live = true
	local function route(s)
		if live and s:IsA("Sound") and s.Parent and s.Name:match("^FeedbackLoop") and s.SoundGroup ~= muted then
			routed[s] = s.SoundGroup
			s.SoundGroup = muted
		end
	end
	for _, bus in { musicBus, ambientBus } do
		table.insert(listeners, bus.ChildAdded:Connect(route))
		for _, child in bus:GetChildren() do
			route(child)
		end
	end
	local function play(cue, bus)
		local voice = sound.StartLoop(cue, { fadeIn = 0.33 })
		if voice then
			-- ChildAdded can run immediately or deferred.
			local s = voice.sound
			s.Name = "Yard_" .. cue
			routed[s] = nil
			s.SoundGroup = bus
		end
		return voice
	end
	local bed = play("AmbienceBedZone" .. index, ambientBus)
	local music
	local function setMusic(cue)
		if music and music.cue == cue and not music.stopped then
			return
		end
		local nextTrack = play(cue, musicBus)
		if nextTrack then
			if music then
				music.Stop(0.33)
			end
			music = nextTrack
		end
	end
	local function leave()
		live = false
		for _, listener in listeners do
			listener:Disconnect()
		end
		if music then
			music.Stop()
		end
		if bed then
			bed.Stop()
		end
		for s, group in routed do
			if s.Parent and s.SoundGroup == muted then
				s.SoundGroup = group
			end
		end
		muted:Destroy()
	end
	return { setMusic = setMusic, leave = leave }
end

-- Follow the avatar in the prepared P01 room volumes, never the camera.
local function locate(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return nil
	end
	local tower = workspace:FindFirstChild("Tower")
	local rooms = tower and tower:FindFirstChild("Interiors")
	if not rooms then
		return nil
	end
	for _, plan in floors.Zones do
		if not plan.ready then
			break
		end
		for _, key in { plan.mobRoom, plan.courtRoom } do
			local room = rooms:FindFirstChild(key)
			local floor = room and room:FindFirstChild("Floor")
			if floor and floor:IsA("BasePart") then
				local p = floor.CFrame:PointToObjectSpace(root.Position)
				local half = floor.Size * 0.5
				if math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and p.Y >= 0 and p.Y <= 100 then
					return key, floor, plan
				end
			end
		end
	end
	return nil
end

function Yard.SetStage(state)
	assert(state == "Sleep" or state == "Wake" or state == "Victory", "Unknown Yard stage")
	stage = state
	if refresh then
		refresh()
	end
end

-- A shared two-triangle surface keeps the reflection opaque. A transparent
-- SurfaceGui here sorts in front of the floor at grazing angles.
local A = game:GetService("AssetService")
local function makePanel()
	local mesh = A:CreateEditableMesh()
	if not mesh then
		return
	end
	local vs, uvs = {}, {}
	for i, v in
		{ Vector3.new(-0.5, 0.5, 0), Vector3.new(-0.5, -0.5, 0), Vector3.new(0.5, -0.5, 0), Vector3.new(0.5, 0.5, 0) }
	do
		vs[i] = mesh:AddVertex(v)
		uvs[i] = mesh:AddUV(Vector2.new(v.X + 0.5, 0.5 - v.Y))
	end
	local function tri(i, j, k)
		local face = mesh:AddTriangle(vs[i], vs[j], vs[k])
		mesh:SetFaceUVs(face, { uvs[i], uvs[j], uvs[k] })
	end
	tri(1, 2, 3)
	tri(1, 3, 4)
	-- A dynamic mesh reserves the editor budget even for a quad. Retain
	-- only fixed geometry so the next zone can still build its templates.
	local converted, fixed = pcall(function()
		return A:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	mesh:Destroy()
	if not converted or not fixed then
		return
	end
	mesh = fixed
	local ok, p = pcall(function()
		return A:CreateMeshPartAsync(Content.fromObject(mesh))
	end)
	if not ok then
		mesh:Destroy()
		return
	end
	return p, mesh
end
-- A low-resolution, prefiltered image of each lighting bay sits below the
-- walkable plane. Its perspective follows the real camera without updating
-- any pixels on a render step. Only the large, static light sources belong here.
local function bayMap(count, windows, ceiling, zoneIndex, outward)
	local w, h = count * 16, if ceiling then count * 8 else 24
	local im = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(w, h) })
	if not im then
		return
	end
	local pixels = buffer.create(w * h * 4)
	for y = 0, h - 1 do
		local v = (y + 0.5) / h
		for x = 0, w - 1 do
			local u = ((x + 0.5) % 16) / 8 - 1
			local bay = 1 + math.floor(x / 16)
			local open = windows and (count == 4 or (bay ~= 2 and bay ~= 5))
			if zoneIndex and zoneIndex > 1 and windows then
				open = zoneIndex == 7 or not outward
					or (if zoneIndex == 2 then bay > 1 and bay < count else count == 6 and bay ~= 3 and bay ~= 4)
			end
			local edge = math.abs(u)
			local arch = math.clamp((0.87 - edge) * 5, 0, 1) * math.clamp((0.32 - math.abs(v - 0.39)) * 9, 0, 1)
			local lamp = math.exp(-((1 - edge) ^ 2 * 60 + (v - 0.39) ^ 2 * 42))
			local fill = if open then 1 - 0.48 * math.exp(-u ^ 2 * 90) - 0.38 * math.exp(-(v - 0.39) ^ 2 * 280) else 0.5
			local power = arch * fill * math.clamp((0.92 - v) * 1.35, 0, 1)
			local k = (y * w + x) * 4
			buffer.writeu8(pixels, k, math.min(255, 24 + lamp * 226 + power * (if open then 100 else 162)))
			buffer.writeu8(pixels, k + 1, 37 + lamp * 160 + power * (if open then 155 else 117))
			buffer.writeu8(pixels, k + 2, 61 + lamp * 45 + power * (if open then 194 else 70))
			if open and zoneIndex and zoneIndex > 1 then
				-- Keep the reflected windows broad and soft. Grove has two narrow glazing
				-- bars. Sunwell reflects its open arches and the warm cliff band below.
				local grove = zoneIndex == 2
				local sky = math.clamp((v - 0.20) * 3.8, 0, 1)
				local shade = if grove then 1 - 0.44 * math.exp(-((edge - 0.39) ^ 2) * 76) else 1
				local energy = 1.05 * arch * shade
				local r = if grove then 102 + sky * 80 else 229 - sky * 97
				local g = if grove then 180 + sky * 32 else 149 + sky * 48
				local b = if grove then 62 + sky * 169 else 84 + sky * 166
				if zoneIndex == 4 then
					r, g, b = 90 + sky * 60, 165 + sky * 38, 234
				elseif zoneIndex == 7 then
					r, g, b = 159 + sky * 43, 125 + sky * 63, 185 + sky * 64
				elseif zoneIndex == 6 then
					r, g, b = 92 + sky * 36, 177 + sky * 27, 179 + sky * 65
				elseif zoneIndex == 5 then
					r, g, b = 229 - sky * 53, 104 + sky * 19, 64 + sky * 123
				end
				buffer.writeu8(pixels, k, math.min(255, 24 + lamp * 226 + energy * r))
				buffer.writeu8(pixels, k + 1, math.min(255, 37 + lamp * 160 + energy * g))
				buffer.writeu8(pixels, k + 2, math.min(255, 61 + lamp * 45 + energy * b))
			end
			if ceiling then
				local rail = math.abs((x + 0.5) / w - 0.5)
				local strip = math.exp(-(rail / 0.046) ^ 2) * (if y % 8 == 0 then 0.16 else 1)
				local gold = math.exp(-((rail - 0.045) / 0.016) ^ 2)
				buffer.writeu8(pixels, k, 22 + strip * 98 + gold * 85)
				buffer.writeu8(pixels, k + 1, 37 + strip * 122 + gold * 57)
				buffer.writeu8(pixels, k + 2, 62 + strip * 144 + gold * 27)
			end
			buffer.writeu8(pixels, k + 3, 255)
		end
	end
	im:WritePixelsBuffer(Vector2.zero, im.Size, pixels)
	return im
end

local function reflection(folder, origin, radius, count, images, template, index)
	local function board(cf, size, im)
		local p = if im then template:Clone() else Instance.new("Part")
		p.Name = "ReflectedLight"
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Color = Color3.fromRGB(30, 46, 73)
		p.Parent = folder
		if im then
			p.Material = Enum.Material.Neon
			p.Color = if index == 2
				then Color3.fromRGB(172, 255, 207)
				elseif index == 3 then Color3.fromRGB(255, 219, 156)
				elseif index == 10 then Color3.fromRGB(255, 237, 195)
				elseif index == 9 then Color3.fromRGB(229, 220, 255)
				elseif index == 8 then Color3.fromRGB(224, 240, 255)
				elseif index == 7 then Color3.fromRGB(246, 225, 255)
				elseif index == 6 then Color3.fromRGB(205, 253, 234)
				elseif index == 5 then Color3.fromRGB(255, 208, 171)
				else Color3.new(0.97, 0.97, 0.97)
			p.TextureContent = Content.fromObject(im)
		end
		return p
	end
	local span = radius * 2
	local front = bayMap(count, false)
	local side = bayMap(count, true, false, index)
	if front then
		table.insert(images, front)
	end
	if side then
		table.insert(images, side)
	end
	if not front or not side then
		return false
	end
	local farWall
	if index == 2 or (index == 3 and count == 6) then
		farWall = bayMap(count, true, false, index, true)
		if farWall then
			table.insert(images, farWall)
		end
	end
	for i = 0, 3 do
		board(
			origin * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, -45, -radius),
			Vector3.new(span, 90, 1),
			if i == 2 then farWall or front elseif i == 0 then front else side
		)
	end
	local roof = bayMap(count, false, true)
	if roof then
		table.insert(images, roof)
		board(origin * CFrame.new(0, -90, 0) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(span, span, 1), roof)
	else
		board(origin * CFrame.new(0, -90, 0), Vector3.new(span, 1, span))
	end
	return true
end
-- Static contact occlusion for the two large props. The visible art can
-- switch between a pedestal and chest without changing the collision floor.
local function shadeMap()
	local image = A:CreateEditableImage({ Size = Vector2.new(48, 48) })
	if not image then
		return
	end
	local pixels = buffer.create(48 * 48 * 4)
	for y = 0, 47 do
		for x = 0, 47 do
			local r = ((x - 23.5) ^ 2 + (y - 23.5) ^ 2) / 576
			local i = (y * 48 + x) * 4
			buffer.writeu8(pixels, i, 9)
			buffer.writeu8(pixels, i + 1, 16)
			buffer.writeu8(pixels, i + 2, 38)
			buffer.writeu8(pixels, i + 3, 164 * math.clamp(1 - r, 0, 1) ^ 2)
		end
	end
	image:WritePixelsBuffer(Vector2.zero, image.Size, pixels)
	return image
end

local function contact(parent, img, origin, width, depth)
	local p = Instance.new("Part")
	p.Name = "ContactShade"
	p.Size = Vector3.new(width, 0.02, depth)
	p.CFrame = origin * CFrame.new(0, 0.024, 0)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.Active = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(128, 128)
	local ink = Instance.new("ImageLabel")
	ink.Size = UDim2.fromScale(1, 1)
	ink.ImageContent = Content.fromObject(img)
	ink.BackgroundTransparency = 1
	ink.Parent = gui
	gui.Parent = p
	p.Parent = parent
	return gui
end
local RGB = Color3.fromRGB

local function dress(part)
	if not part:IsA("MeshPart") then
		return
	end
	local name = part.Name
	if name:match("_Brass$") then
		part.Color = RGB(241, 162, 43)
		part.Reflectance = 0.115
	elseif name:match("_Steel$") then
		part.Color = RGB(45, 65, 110)
		part.Reflectance = 0.075
	elseif name:match("_Lamp$") then
		part.Color = RGB(255, 179, 73)
	end
	if name:match("^Cradle_") or name:match("^Coffer_") or name:match("^Portal_") then
		part.CastShadow = true
	end
end

-- Reserve the same two triangles across visits, before loading upper-tier kits.
-- Room images still belong to their visit and the floor stays opaque on failure.
local panel, surface
function Yard.PrepareReflection()
	if not panel then
		panel, surface = makePanel()
	end
end

-- P10. Wall lamps, side light and the shaded court rim share the
-- architecture's palette. Keep the actor key neutral enough for red warnings.
local lightingByZone = {
	-- wall, reflected colour, court rim, hall contrast, hall value
	{ "FFC177", "A4D6FF", "FFDA93", 0.056, 0.006 },
	{ "FFCA76", "8CDBB4", "AFFFD0", 0.058, 0.003 },
	{ "FFE296", "9BE8E2", "FFE198", 0.046, -0.010 },
	{ "ACEEFF", "90C5FF", "BAEFFF", 0.045, -0.014 },
	{ "FF802E", "FC936F", "FFA25A", 0.071, -0.012 },
	{ "A0F2B1", "87E0CE", "82FFC9", 0.048, -0.012 },
	{ "FFBF81", "D2A1FF", "FFB7ED", 0.064, -0.006 },
	{ "FFD58A", "85BCFA", "BDDFFF", 0.059, -0.005 },
	{ "D3C6FF", "B79DFF", "C8B8FF", 0.071, -0.010 },
	{ "FFE7AF", "B3ECD9", "8CFFD9", 0.034, -0.030 },
}
local function illuminate(model, floor, sky, settings, plan)
	local court = model.Name == plan.courtRoom
	local summit = plan.index == 10
	local celestial = plan.index == 9
	local fortress = plan.index == 8
	local electric = plan.index == 7
	local garden = plan.index == 6
	local rime, cinder = plan.index == 4, plan.index == 5
	local grove, sun = plan.index == 2, plan.index == 3
	local palette = lightingByZone[plan.index]
	local radius = if court then 112 else 156
	local count = if court then 4 else 6
	local origin = CFrame.new(floor.Position.X, 0, floor.Position.Z)
	local ceiling = floor.Parent:FindFirstChild("Ceiling")
	local folder = Instance.new("Folder")
	folder.Name = "YardLighting"
	folder.Parent = model
	local images, connections, emitters = {}, {}, {}
	local live = true
	local original = { Color = floor.Color, Reflectance = floor.Reflectance, Transparency = floor.Transparency }
	local roof = ceiling and ceiling.Color
	-- Participate in the same stack as pet casts. No changes to the shared
	-- bloom, skybox, cast exposure or server lighting.
	local piece = sky.Push(plan.title, {
		Lighting = {
			EnvironmentSpecularScale = 0.78,
			EnvironmentDiffuseScale = 0.32,
			Ambient = if summit then RGB(88, 82, 98) elseif celestial then RGB(86, 78, 116) elseif fortress then RGB(79, 89, 111) elseif electric then RGB(78, 68, 89) elseif garden then RGB(88, 101, 104) elseif cinder then RGB(98, 76, 89) elseif rime then RGB(79, 91, 129) elseif grove then RGB(68, 94, 88) elseif sun then RGB(102, 80, 70) else RGB(64, 68, 87),
			OutdoorAmbient = if summit then RGB(163, 176, 204) elseif celestial then RGB(165, 161, 215) elseif fortress then RGB(145, 166, 204) elseif electric then RGB(150, 142, 176) elseif garden then RGB(146, 176, 185) elseif cinder then RGB(155, 127, 136) elseif rime then RGB(133, 163, 209) elseif grove then RGB(119, 154, 143) elseif sun then RGB(158, 138, 110) else RGB(87, 98, 116),
			Brightness = if summit then 1.16 elseif celestial then 1.21 elseif fortress then 1.26 elseif electric then 1.1 else 1.32,
		},
	})
	floor.Color = if summit then RGB(226, 214, 203) elseif celestial then RGB(171, 166, 200) elseif fortress then RGB(146, 157, 180) elseif electric then RGB(174, 161, 171) elseif garden then RGB(166, 157, 150) elseif cinder then RGB(132, 124, 128) elseif rime then RGB(147, 172, 207) elseif grove then RGB(84, 121, 122) elseif sun then RGB(201, 169, 134) else RGB(97, 108, 129)
	floor.Reflectance = 0.06
	if ceiling then
		ceiling.Color = if summit then RGB(174, 199, 242) elseif celestial then RGB(93, 79, 156) elseif fortress then RGB(64, 89, 136) elseif electric then RGB(143, 167, 228) elseif garden then RGB(109, 164, 167) elseif cinder then RGB(74, 55, 67) elseif rime then RGB(63, 89, 146) elseif grove then RGB(85, 57, 42) elseif sun then RGB(244, 214, 154) else RGB(54, 73, 105)
	end
	for _, p in model:GetDescendants() do
		dress(p)
	end
	table.insert(connections, model.DescendantAdded:Connect(dress))

	local function bulb(pos, color, power, range)
		local socket = Instance.new("Attachment")
		socket.Name = "YardEmitter"
		socket.Parent = floor
		socket.WorldPosition = pos
		table.insert(emitters, socket)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = if summit then power * 0.66 elseif celestial then power * 0.86 elseif fortress then power * 0.89 elseif electric then power * 0.71 else power
		light.Range = range
		light.Parent = socket
		return light
	end
	-- Each pair of neighboring lamp meshes shares one pool. Only the key
	-- over the prize casts a local shadow.
	for side = 0, 3 do
		local face = origin * CFrame.Angles(0, side * math.pi / 2, 0)
		for j = 0, count do
			local x = math.clamp((j * 2 / count - 1) * radius, -radius + 9, radius - 9)
			local pos = face * Vector3.new(x, 33 * radius * 2 / count / 52, -radius + 12)
			bulb(pos, Color3.fromHex(palette[1]), if court then 1.16 else 1.05, 32)
		end
	end
	local function at(x, y, z, c, b, r)
		return bulb(origin * Vector3.new(x, y, z), c, b, r)
	end
	for _, s in { -1, 1 } do
		if court then
			at(s * 34, 36, 91, RGB(255, 191, 94), 1.1, 34)
		end
		for i = -1, 1 do
			at(s * (if court then 51 else 82), 22, i * (if court then 38 else 69), Color3.fromHex(palette[2]), if court then 0.79 else 1.12, 54)
		end
	end
	if summit then
		for _, s in { -1, 1 } do
			for i = -2, 2 do
				at(s * (if court then 75 else 94.8), 11, i * (if court then 31 else 46), RGB(124, 255, 213), 1.15, 23)
			end
		end
	elseif grove then
		for _, side in { -1, 1 } do
			if court then
				at(side * 29, 50, 83, RGB(92, 252, 165), 1.55, 35)
			else
				for _, z in { 5, 112 } do
					at(side * 47, 33, z, RGB(255, 193, 91), 1.48, 45)
				end
			end
		end
	elseif sun then
		at(0, 42, if court then 89 else 126, RGB(255, 186, 69), 1.74, 54)
	end
	-- Recessed daylight pools light the reveals and planter rims. They do
	-- not reach the middle of the arena or the reward and warning surfaces.
	if grove or sun or rime or cinder or garden or electric or fortress or celestial or summit then
		local span = radius * 2 / count
		for _, side in { -1, 1 } do
			for i = 1, count do
				local z = (i - (count + 1) / 2) * span
				local daylight = if summit then RGB(207, 255, 236) elseif celestial then RGB(180, 197, 255) elseif fortress then RGB(190, 228, 255) elseif electric then RGB(200, 199, 255) elseif garden then RGB(184, 245, 255) elseif cinder then RGB(255, 158, 104) elseif rime then RGB(173, 220, 255) elseif grove then RGB(199, 242, 222) else RGB(255, 231, 190)
				at(side * (radius - 3), 20, z, daylight, if grove then 1.35 else 0.95, 42)
			end
		end
	end
	local key, rim, footing, seat
	if court then
		local map = shadeMap()
		if map then
			table.insert(images, map)
			footing = contact(folder, map, CFrame.new(floor.Pedestal.WorldPosition), 33, 31)
			seat = contact(folder, map, CFrame.new(floor.Sleeper.WorldPosition + Vector3.new(1, 0, -6)), 37, 30)
		end
		key = at(3, 11, -17, RGB(255, 182, 77), 0.84, 26)
		rim = at(-25, 16, 7, Color3.fromHex(palette[3]), 1.28, 28)
	end
	local colors = { Home = RGB(37, 155, 255), Previous = RGB(255, 156, 47) }
	for _, gate in model:GetChildren() do
		if gate:GetAttribute("Niagara") then
			local body = gate:FindFirstChild("Body")
			if body then
				local lamp = bulb(
					body.Position - Vector3.yAxis * (body.Size.Y * 0.14),
					colors[gate.Name] or RGB(52, 246, 150),
					1.7,
					body.Size.Y * 1.1
				)
				lamp.Enabled = false
				local function bind(gui)
					if not gui:IsA("SurfaceGui") then
						return
					end
					local signal = gui:FindFirstChild("Signal")
					if not signal then
						return
					end
					local function sync()
						lamp.Enabled = signal.Visible and gui.Enabled
					end
					table.insert(connections, signal:GetPropertyChangedSignal("Visible"):Connect(sync))
					table.insert(connections, gui:GetPropertyChangedSignal("Enabled"):Connect(sync))
					sync()
				end
				table.insert(connections, body.ChildAdded:Connect(bind))
				for _, gui in body:GetChildren() do
					bind(gui)
				end
			end
		end
	end
	local function cue(state)
		if key then
			key.Enabled = state ~= "Wake"
			key.Shadows = not settings.Reduced()
			rim.Enabled = state == "Sleep"
			if footing then
				footing.Enabled = key.Enabled
				seat.Enabled = rim.Enabled
			end
		end
	end
	cue(stage)
	-- Keep the actual floor opaque until the reflection is complete. If
	-- the device cannot allocate another mesh, keep just the local lights.
	task.spawn(function()
		if not panel or not live then
			return
		end
		local ok, ready = pcall(reflection, folder, origin, radius, count, images, panel, plan.index)
		if live and ok and ready then
			floor.Transparency = 0.285
		end
	end)
	return {
		model = model,
		floor = floor,
		cue = cue,
		remove = function()
			live = false
			for _, c in connections do
				c:Disconnect()
			end
			for _, t in emitters do
				t:Destroy()
			end
			if floor.Parent then
				for k, v in original do
					floor[k] = v
				end
			end
			if ceiling and ceiling.Parent then
				ceiling.Color = roof
			end
			folder:Destroy()
			for _, image in images do
				image:Destroy()
			end

			piece:Pop()
		end,
	}
end

function Yard.Start()
	if stop then
		return stop
	end
	local player = Players.LocalPlayer
	assert(player, "YardAtmosphere is client-only")
	local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
	local feedback = client:WaitForChild("feedback")
	local ui = client:WaitForChild("ui")
	local sound = require(feedback.Sound)
	local settings = require(feedback.Settings)
	local art = {
		settings = settings,
		renderer = require(Packages.ReactRoblox),
		element = require(Packages.React).createElement,
		print = require(ui.PrintFallback),
		aura = require(ui.PackAura),
	}
	if stop then
		return stop
	end
	local sky = require(client:WaitForChild("controllers"):WaitForChild("SkySetPiece"))
	local finish
	local audio, grade, lastRoom, lastStage, lastSocket
	local packs = {}
	local function clear()
		if finish then
			finish.remove()
			finish = nil
		end
		for _, pack in packs do
			pack.remove()
		end
		table.clear(packs)
		if audio then
			audio.leave()
			audio = nil
			grade:Destroy()
			grade = nil
		end
		lastRoom, lastStage, lastSocket = nil, nil, nil
	end

	local function update()
		local room, floor, plan = locate(player)
		if not room then
			if lastRoom then
				clear()
			end
			return
		end
		if lastRoom and lastRoom ~= room then
			clear()
		end
		local staging = workspace:FindFirstChild(plan.key .. "Art")
		local current = staging and staging:FindFirstChild(room)
		if finish and (finish.model ~= current or finish.floor ~= floor) then
			finish.remove()
			finish = nil
		end
		if not finish and current and current:GetAttribute("Ready") then
			finish = illuminate(current, floor, sky, settings, plan)
		end
		if finish then
			finish.cue(stage)
		end
		local court = room == plan.courtRoom
		local state = if court then stage else nil
		local marker = court and floor:FindFirstChild("Pedestal")
		local socket = if marker and marker:IsA("Attachment") then marker.WorldCFrame else nil
		if room == lastRoom and state == lastStage and socket == lastSocket then
			return
		end

		if not audio then
			audio = enterAudio(sound, plan.index)
			grade = Instance.new("ColorCorrectionEffect")
			grade.Name = plan.lighting
			grade.Parent = Lighting
		end
		-- Keep grade independent of exposure and cast post-processing.
		local cool = court and state ~= "Victory"
		grade.TintColor = if plan.index == 2
			then RGB(243, 255, 246)
			elseif plan.index == 3 then RGB(255, 247, 230)
			elseif plan.index == 4 then RGB(235, 246, 255)
			elseif plan.index == 10 then RGB(255, 252, 242)
			elseif plan.index == 9 then RGB(249, 246, 255)
			elseif plan.index == 8 then RGB(244, 250, 255)
			elseif plan.index == 7 then RGB(255, 246, 255)
			elseif plan.index == 6 then RGB(245, 255, 249)
			elseif plan.index == 5 then RGB(255, 239, 230)
			elseif cool then Color3.fromRGB(241, 247, 255)
			else Color3.fromRGB(255, 253, 245)
		local palette = lightingByZone[plan.index]
		grade.Contrast = palette[4] + (if cool then 0.007 else 0)
		grade.Brightness = palette[5] + (if cool then -0.009 elseif court then 0.008 else 0)
		grade.Saturation = if plan.index == 7 then -0.045 else 0.1
		audio.setMusic((if cool then "GuardianMusicZone" else "MusicZone") .. plan.index)

		for _, pack in packs do
			pack.remove()
		end
		table.clear(packs)
		if socket and state ~= "Wake" and state ~= "Victory" then
			table.insert(packs, makePack(art, workspace, socket, catalog.GuardianAward(plan.index)[1]))
		end
		lastRoom, lastStage, lastSocket = room, state, socket
	end
	refresh = update
	local elapsed = 0
	local heartbeat = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.1 then
			elapsed = 0
			update()
		end
		if #packs > 0 then
			local reduced = settings.Reduced()
			local time = os.clock() * 1.65
			for _, pack in packs do
				pack.pose(time, reduced)
			end
		end
	end)
	local destroying
	local function cleanup()
		if stop ~= cleanup then
			return
		end
		heartbeat:Disconnect()
		destroying:Disconnect()
		clear()
		if panel then
			panel:Destroy()
			surface:Destroy()
			panel, surface = nil, nil
		end
		stop, refresh, stage = nil, nil, "Sleep"
	end
	stop = cleanup
	destroying = script.Destroying:Connect(cleanup)
	update()
	return cleanup
end

return Yard
