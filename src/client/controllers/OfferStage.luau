--!nonstrict
-- The spawn offers' teaser stage (owner, 22 Dec 2026): a two-sided floating wrapper with no physical board,
-- and a downsized live 3D pet above it wearing its real aura, cycling through the pack's roster.
-- The Razorlynx stand uses the same stage with one pet and a turning copies-left ticker.
--
-- Every texture is an existing Niagara bake (Shared.PetAuraArt, ui.PackRevealTextures). The pet is
-- PetController.DisplayRig at a smaller scale with PetAura bound to it, so the aura is the owner's real one
-- measured on the smaller body. One RenderStep driver runs every stage inside SHOW_RANGE of the character.
local ContentProvider = game:GetService("ContentProvider")
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Pets = require(script.Parent.PetController)
local PetAura = require(script.Parent.PetAura)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Collection = require(script.Parent.Parent.ui.PetCollection)
local Fixtures = require(script.Parent.Parent.ui.HudFixtures)
local Motion = require(script.Parent.Parent.ui.UiMotion)
local PackAura = require(script.Parent.Parent.ui.PackAura)
local PackFx = require(script.Parent.Parent.ui.PackRevealTextures)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Art = require(ReplicatedStorage.Shared.PetAuraArt)
local MeshKit = require(ReplicatedStorage.Shared.Vfx.MeshKit)

local OfferStage = {}
local player = Players.LocalPlayer
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local rad, sin, cos, pi, tau = math.rad, math.sin, math.cos, math.pi, 2 * math.pi
local hex = Color3.fromHex
local WHITE, INK = Color3.new(1, 1, 1), hex("101426")

local SHOW_RANGE, HIDE_RANGE = 170, 185 -- the teaser reads from across spawn
local AURA_RANGE = 85 -- aura particles share the client's particle budget with the player's own team
local CYCLE = 5.6 -- seconds each pet holds the stage
local BURST_AT, HOME_AT, POSE_AT, LEAVE_AT = 0.5, 1.0, 1.9, 5.15
local PACK_SIZE = V(4.4, 4.4 / Motion.packAspect(), 0.05)
local CANVAS = Vector2.new(320, 472)

-- light: the readable theme colour. hot: its core. deep: the alpha-blended haze that holds the glow on
-- snow. pop: the contrast accent. motes/burst: the pack's own drifting and bursting elements.
local themes = {
	["Sunfoil Guild"] = { light = "FFC42E", hot = "FFF6C2", deep = "D97400", pop = "FF7A1E", seal = "Field",
		motes = { "Sparkle", "Chaff" }, burst = "Chaff", ground = "Sigil" },
	["Bell Tower Court"] = { light = "B35CFF", hot = "FFE0B0", deep = "4B12A8", pop = "FF9634", seal = "Nightwatch",
		motes = { "Ember", "Sparkle" }, burst = "Ember", ground = "Dial" },
	["Polar Soundings"] = { light = "3FD2FF", hot = "EFFDFF", deep = "0A56C9", pop = "9BF3FF", seal = "Orbit",
		motes = { "Snow", "GlassGlint" }, burst = "Flake", ground = "Frost" },
	["Three Tempests"] = { light = "27E8D0", hot = "F2FFE8", deep = "0B4FA8", pop = "FFE14A", seal = "Horizon",
		motes = { "Bolt", "Streak" }, burst = "Bolt", ground = "Swirl" },
	F01 = { light = "FF3B30", hot = "FFF3D8", deep = "8E0B2B", pop = "FFC928", seal = "Crown",
		motes = { "Ember", "Bolt" }, burst = "Bolt", ground = "Target" },
}

local stages, driver = {}, nil
local world

local function quality()
	return Settings.Quality()
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function backOut(t)
	t = math.clamp(t, 0, 1) - 1
	return 1 + 2.6 * t * t * t + 1.6 * t * t
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function part(name, size, parent, props)
	local p = make("Part", {
		Name = name, Size = size, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		CastShadow = false, Transparency = 1, Massless = true,
	})
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function seq(...)
	local keys = {}
	for _, row in { ... } do
		table.insert(keys, NumberSequenceKeypoint.new(row[1], row[2], row[3] or 0))
	end
	return NumberSequence.new(keys)
end

-- One baked sheet per emitter. `add` is LightEmission: 0 keeps the palette dark on snow, 1 is a hot layer.
local function emitter(parent, name, image, grid, life, size, color, add, props)
	local e = make("ParticleEmitter", {
		Name = name, Texture = image, Enabled = false, Rate = 0,
		FlipbookLayout = if grid == 8 then Enum.ParticleFlipbookLayout.Grid8x8 else Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = false,
		Lifetime = NumberRange.new(life * 0.9, life * 1.1), LightInfluence = 0, Brightness = 1,
		Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360),
		Size = if typeof(size) == "number" then NumberSequence.new(size) else size,
		Color = ColorSequence.new(color), LightEmission = add,
	})
	for k, v in props or {} do
		e[k] = v
	end
	e.Parent = parent
	return e
end

-- Shared 3D pieces come from the ability mesh kit; the asset id is the only thing loaded.
local meshes, meshQueue = {}, {}
local function withMesh(name, callback)
	if meshes[name] then
		callback(meshes[name]:Clone())
		return
	end
	if meshQueue[name] then
		table.insert(meshQueue[name], callback)
		return
	end
	meshQueue[name] = { callback }
	task.spawn(function()
		local ok, result = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(MeshKit.Get(name).meshId))
		end)
		local waiting = meshQueue[name]
		meshQueue[name] = nil
		if not ok then
			warn("OfferStage could not load " .. name .. ": " .. tostring(result))
			return
		end
		meshes[name] = result
		for _, fn in waiting do
			fn(result:Clone())
		end
	end)
end

local function mesh(stage, name, size, color, transparency, material)
	local holder = { size = size, transparency = transparency, cframe = C(0, -50, 0) }
	withMesh(name, function(m)
		if stage.dead then
			m:Destroy()
			return
		end
		m.Name = name
		m.Anchored, m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = true, false, false, false, false
		m.Material = material or Enum.Material.Neon
		m.Color, m.Size, m.Transparency, m.CFrame = color, holder.size, holder.transparency, holder.cframe
		m.Parent = stage.folder
		holder.part = m
	end)
	function holder:Set(cf, size2, t)
		self.cframe, self.size, self.transparency = cf, size2 or self.size, t or self.transparency
		local m = self.part
		if m then
			m.CFrame = cf
			if size2 then m.Size = size2 end
			if t then m.Transparency = t end
		end
	end
	return holder
end

-- ── Light rays ─────────────────────────────────────────────────────────────────────────────────

-- Yaw, in stage space, that turns a -Z face toward the camera.
local function viewYaw(stage)
	local camera = workspace.CurrentCamera
	local v = stage.origin:PointToObjectSpace(camera.CFrame.Position)
	return math.atan2(-v.X, -(v.Z - (stage.depth or 0)))
end

local function wrapAngle(a)
	return (a + pi) % tau - pi
end

-- A real burst of shafts in every direction (owner, 22 Dec 2026: the effect must hold up from any angle).
-- Two shells counter-turn in world space, so walking around the stand moves through them. A shaft that
-- points at the viewer narrows away, which keeps the wrapper and the pet readable from every side.
local function sunburst(stage, anchor, studs, push, inner, outer, count)
	local shells, rays = {}, {}
	local reach = studs / 2
	for w = 1, 2 do
		local shell = part("RayShell" .. w, V(0.2, 0.2, 0.2), stage.folder)
		shell.CFrame = anchor.CFrame
		shells[w] = shell
		for i = 1, count do
			-- Even spread over the sphere, with the lowest directions left out so no shaft digs into the stand.
			local y = 0.97 - (i - 0.5) / count * 1.42
			local flat = math.sqrt(math.max(0, 1 - y * y))
			local a = i * 2.39996 + w * 1.1
			local dir = V(cos(a) * flat, y, sin(a) * flat)
			local long = reach * (if (i + w) % 2 == 0 then 1 else 0.78)
			local wide = (if i % 2 == 0 then 0.3 else 0.19) * reach * (if w == 1 then 1 else 0.55)
			local beam = make("Beam", {
				Name = "Ray", Attachment0 = make("Attachment", { Position = dir * reach * 0.08 }, shell),
				Attachment1 = make("Attachment", { Position = dir * long }, shell),
				Width0 = wide * 0.25, Width1 = wide, FaceCamera = true, Segments = 12, LightInfluence = 0, ZOffset = -push, -- 12: the fade is sampled per segment
				LightEmission = if w == 1 then 0 else 0.4, Brightness = if w == 1 then 1.05 else 1.5,
				Color = ColorSequence.new(if w == 1 then outer else inner, outer),
				Transparency = seq({ 0, 0.4 }, { 0.2, if w == 1 then 0.12 else 0 }, { 0.62, if w == 1 then 0.32 else 0.4 }, { 1, 1 }),
			}, shell)
			table.insert(rays, { beam = beam, dir = dir, wide = wide, shell = shell, a1 = beam.Attachment1, long = long })
		end
	end
	local home, tick = anchor.CFrame, 0
	return function(now, power, reduced)
		if not reduced then
			shells[1].CFrame = home * A(rad(6) * sin(now * 0.5), now * 0.22, 0)
			shells[2].CFrame = home * A(0, -now * 0.34, rad(6) * sin(now * 0.6))
		end
		tick += 1
		if tick % 2 == 0 then
			return
		end
		local toCamera = (workspace.CurrentCamera.CFrame.Position - home.Position).Unit
		for _, ray in rays do
			local facing = ray.shell.CFrame:VectorToWorldSpace(ray.dir):Dot(toCamera)
			local open = 1 - ease((facing + 0.02) / 0.24)
			ray.beam.Enabled = open > 0.03
			ray.beam.Width0, ray.beam.Width1 = ray.wide * 0.25 * open, ray.wide * open * power
		end
	end
end

-- ── The floating wrapper ───────────────────────────────────────────────────────────────────────

local function wrapper(stage, theme, key)
	local card = part("OfferPack", PACK_SIZE, stage.folder)
	local shines, paints = {}, {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = make("SurfaceGui", {
			Name = "OfferPackFace" .. face.Name, Face = face, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
			CanvasSize = CANVAS, LightInfluence = 0, Brightness = 1.25, ClipsDescendants = false, MaxDistance = 400,
		}, card)
		local art = make("Frame", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
		local root = ReactRoblox.createRoot(art)
		root:render(React.createElement(Motion.PackArt, { pack = key, zIndex = 3 }))
		table.insert(stage.roots, root)
		-- The same baked seam light the boss packs wear, tinted to this wrapper.
		local paint, a, b = PackAura.mount(gui, theme.seal, 10)
		if paint then
			a.ImageColor3, b.ImageColor3 = hex(theme.hot), hex(theme.light)
			table.insert(paints, paint)
		end
		local shine = make("Frame", {
			Name = "Shine", Size = UDim2.fromScale(0.985, 0.985), Position = UDim2.fromScale(0.0075, 0.0075),
			BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 12,
		}, gui)
		table.insert(shines, make("UIGradient", {
			Rotation = 24, Offset = Vector2.new(-1, 0),
			Transparency = seq({ 0, 1 }, { 0.45, 1 }, { 0.5, 0.4 }, { 0.55, 1 }, { 1, 1 }),
		}, shine))
	end
	return card, function(now, power, reduced)
		for _, paint in paints do
			paint(now, math.clamp(power, 0, 1) * 0.3, reduced)
		end
		local sweep = if reduced then -1 else math.clamp((now % 4.6) / 0.75, 0, 1) * 2 - 1
		for _, shine in shines do
			shine.Offset = Vector2.new(sweep, 0)
		end
	end
end

-- ── Name plate ─────────────────────────────────────────────────────────────────────────────────

local function label(parent, name, x, y, w, h, color, stroke, z)
	local t = make("TextLabel", {
		Name = name, Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), BackgroundTransparency = 1,
		FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy), TextScaled = true,
		TextColor3 = color, Text = "", ZIndex = z or 2,
	}, parent)
	make("UIStroke", { Color = INK, Thickness = stroke, LineJoinMode = Enum.LineJoinMode.Round }, t)
	return t
end

local function plate(stage, ids, anchor)
	local gui = make("BillboardGui", {
		-- On top of the ring, comets, aura and paws: nothing on the stage may cover the pet's text (owner, 22 Dec 2026).
		Name = "OfferTeaserBillboard", Size = UDim2.fromScale(8.2, 2.15), LightInfluence = 0, Brightness = 1.15,
		MaxDistance = 75, AlwaysOnTop = true,
	}, anchor)
	gui.Adornee = anchor
	local body = make("Frame", {
		Name = "Body", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.22, BorderSizePixel = 0,
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0.22, 0) }, body)
	local edge = make("UIStroke", { Color = WHITE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, body)
	local name = label(body, "PetName", 0.04, 0.05, 0.92, 0.46, WHITE, 2.5)
	local line = label(body, "PetLine", 0.04, 0.51, 0.92, 0.27, WHITE, 1.5)
	line.RichText = true
	local pips = {}
	local row = make("Frame", {
		Name = "Pips", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.82),
		Size = UDim2.fromScale(1, 0.1),
	}, body)
	if #ids > 1 then
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0.015, 0),
		}, row)
		for i in ids do
			local pip = make("Frame", { Size = UDim2.fromScale(0.036, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, row)
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, pip)
			make("UIStroke", { Color = INK, Thickness = 1.5 }, pip)
			pips[i] = pip
		end
	end
	return gui, body, function(id, index)
		local species = Collection.species[id]
		local tone = species and hex(species.color) or WHITE
		name.Text = if species then string.upper(species.name) else id
		name.TextColor3, edge.Color = tone, tone
		line.Text = if species
			then `<font color="#FFFFFF">{species.rarity}</font>  <font color="#7CFF8A">${Fixtures.short(species.rate)}/s</font>  <font color="#FF7BEB">×{Fixtures.short(species.power)}</font>`
			else ""
		for i, pip in pips do
			pip.BackgroundColor3 = if i == index then tone else hex("56607F")
			pip.Size = UDim2.fromScale(if i == index then 0.075 else 0.036, 1)
		end
	end
end

-- ── The live pet ───────────────────────────────────────────────────────────────────────────────

local function fitScale(id, wide, tall)
	local probe = Pets.DisplayRig(nil, id, 1)
	if not probe then
		return nil
	end
	local _, size = probe.model:GetBoundingBox()
	probe.model:Destroy()
	return math.min(wide / math.max(size.X, size.Z * 0.82), tall / size.Y)
end

local function buildPet(stage, id)
	stage.scales[id] = stage.scales[id] or fitScale(id, stage.wide, stage.tall)
	local scale = stage.scales[id]
	if not scale then
		return nil
	end
	local rig = Pets.DisplayRig(nil, id, scale)
	if not rig then
		return nil
	end
	local pet = { id = id, rig = rig, scale = scale, seed = (tonumber(id:sub(2)) or 0) * 0.37 }
	pet.highlight = make("Highlight", {
		Name = "Arrival", FillColor = hex(stage.theme.hot), OutlineColor = hex(stage.theme.light), FillTransparency = 0,
		OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false,
	}, rig.model)
	-- The rig pivot is at the feet. Measure the body once so every species stands on the same light ring.
	rig:Step(C(0, 0, 0), 0, 0)
	local box, size = rig.model:GetBoundingBox()
	pet.foot = box.Position.Y - size.Y / 2
	pet.height = size.Y
	pet.centre = V(box.Position.X, 0, box.Position.Z)
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { rig.model })
		pet.ready = true
	end)
	return pet
end

local function dropPet(pet)
	if not pet then
		return
	end
	if pet.aura then
		PetAura.destroy(pet.aura)
		pet.aura = nil
	end
	pet.rig.model:Destroy()
end

-- Its own signature wind-up, played by the same pose director as combat.
local function powerPose(pet, clock)
	local species = Starters.ById[pet.id]
	local moves = species and species.Moves
	local move = moves and (moves[2 + pet.turns % 3] or moves[2] or moves[1])
	if not move then
		return
	end
	pcall(Pets.Pose, 0, move.id, clock, clock + 0.75, species.Key, pet.rig.frame.Position + pet.rig.frame.LookVector * 12,
		true, nil, move.slot, pet.id, pet.rig)
end

-- ── Stages ─────────────────────────────────────────────────────────────────────────────────────

local function container()
	if not world or not world.Parent then
		world = make("Folder", { Name = "OfferStages" }, workspace)
	end
	return world
end

-- Comets leave the projector on one side, sweep around the BACK of the pack and climb to the ring. The path is
-- laid out from this viewer's side when each comet launches, so none of them crosses the wrapper art.
local function comets(stage, count)
	local list = {}
	for i = 1, count do
		local p = part("Comet" .. i, V(0.2, 0.2, 0.2), stage.folder)
		local a0 = make("Attachment", { Position = V(0, 0.32, 0) }, p)
		local a1 = make("Attachment", { Position = V(0, -0.32, 0) }, p)
		local trail = make("Trail", {
			Attachment0 = a0, Attachment1 = a1, Lifetime = 0.55, FaceCamera = true, LightEmission = 0.55, LightInfluence = 0,
			Color = ColorSequence.new(hex(stage.theme.hot), hex(if i % 2 == 0 then stage.theme.pop else stage.theme.light)),
			Transparency = seq({ 0, 0 }, { 0.5, 0.25 }, { 1, 1 }), WidthScale = seq({ 0, 1 }, { 1, 0 }), MinLength = 0.05,
			Enabled = false,
		}, p)
		local head = emitter(p, "CometHead", Art.Flipbook.Glow, 8, 0.35, 0.7, hex(stage.theme.hot), 1, { LockedToPart = true, ZOffset = 0.6 })
		local dust = emitter(p, "CometDust", Art.Flipbook.Sparkle, 8, 0.6, seq({ 0, 0.55 }, { 1, 0.2 }), hex(stage.theme.pop), 0.7,
			{ Speed = NumberRange.new(0.3, 1.2), SpreadAngle = Vector2.new(180, 180) })
		list[i] = { part = p, trail = trail, head = head, dust = dust, last = 0 }
	end
	return function(now, dt, reduced)
		for i, comet in list do
			local t = (now / 2.7 + (i - 1) / count) % 1
			if t < comet.last or not comet.view then
				comet.trail:Clear()
				comet.view = viewYaw(stage)
				comet.side = -(comet.side or (if i % 2 == 0 then 1 else -1))
			end
			comet.last = t
			local show = not reduced
			comet.trail.Enabled = show
			comet.head.Rate, comet.head.Enabled = 14, show
			comet.dust.Rate, comet.dust.Enabled = 16, show
			if show then
				local sweep = comet.side * rad(118) * (2 * t - 1)
				local radius = stage.cometRadius * (1 - 0.35 * t ^ 4)
				comet.part.CFrame = stage.origin * C(0, 0, stage.depth) * A(0, comet.view, 0)
					* C(sin(sweep) * radius, stage.cometLow + (stage.cometHigh - stage.cometLow) * ease(t), cos(sweep) * radius)
			end
		end
	end
end

local function motes(stage, theme, low, wide, high)
	local volume = part("MoteField", V(wide, 0.4, wide * 0.7), stage.folder)
	volume.CFrame = stage.origin * C(0, low, stage.depth)
	local list = {}
	for i, name in theme.motes do
		local small = name == "Bolt" or name == "Streak"
		list[i] = emitter(volume, "Mote" .. name, Art.Flipbook[name], 8, if small then 0.5 else 1.9,
			if small then 1.5 else (if i == 1 then 0.8 else 0.95), hex(if i == 1 then theme.light else theme.pop), if i == 1 then 0.45 else 0.7,
			{ Speed = NumberRange.new(if small then 1 else high * 0.35, if small then 3 else high * 0.55), EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(9, 9), RotSpeed = NumberRange.new(-60, 60), ZOffset = -5 })
	end
	return function(density)
		for i, e in list do
			e.Enabled = density > 0
			e.Rate = density * (if i == 1 then 9 else 6)
		end
	end
end

-- Haze (dark), halo rays (baked), and the burst that throws each pet out of the pack.
local function lights(stage, theme, y)
	local core = part("StageLight", V(0.4, 0.4, 0.4), stage.folder)
	core.CFrame = stage.origin * C(0, y, stage.depth)
	local haze = emitter(core, "Haze", Art.Flipbook.Glow, 8, 1.2, 7.5, hex(theme.deep), 0,
		{ LockedToPart = true, ZOffset = -3.4, Transparency = NumberSequence.new(0.58) })
	local halo = emitter(core, "Halo", PackFx.CommonLight, 4, 1.15, 7.4, hex(theme.light), 0.6,
		{ LockedToPart = true, ZOffset = -2.6, Transparency = NumberSequence.new(0.25) })
	local light = make("PointLight", { Color = hex(theme.light), Range = 14, Brightness = 1, Shadows = false, Enabled = not stage.solo }, core)
	return core, function(density, power)
		-- The Razorlynx aura already carries its own bloom and smoke.
		haze.Enabled, halo.Enabled = density > 0 and not stage.solo, false -- the 3D shafts replace the flat halo
		haze.Rate, halo.Rate = 3.2, 1.1
		light.Brightness = 0.7 + 1.2 * power
	end
end

local function burstKit(stage, theme)
	local p = part("PackBurst", V(0.4, 0.4, 0.4), stage.folder)
	local flash = emitter(p, "Flash", PackFx.LegendaryLight, 4, 0.7, 5.4, hex(theme.hot), 1, { ZOffset = -4 })
	local ring = emitter(p, "Ring", Art.Flipbook.ShockPop, 8, 0.5, 4.6, hex(theme.light), 0.5, { ZOffset = -3 })
	local halo = emitter(p, "HaloRing", Art.Flipbook.RingThin, 8, 0.8, 5.6, hex(theme.pop), 0.5, { ZOffset = -3 })
	local streak = emitter(p, "Sparks", Art.Flipbook.Streak, 8, 0.55, seq({ 0, 1.5 }, { 1, 0.5 }), hex(theme.pop), 0.7,
		{ Speed = NumberRange.new(14, 24), SpreadAngle = Vector2.new(75, 75), Drag = 3, EmissionDirection = Enum.NormalId.Top,
			Orientation = Enum.ParticleOrientation.VelocityParallel, Rotation = NumberRange.new(90), ZOffset = -4 })
	local own = emitter(p, "PackElement", Art.Flipbook[theme.burst], 8, 1.5, 1.3, hex(theme.light), 0.35,
		{ Speed = NumberRange.new(9, 17), SpreadAngle = Vector2.new(60, 60), Acceleration = V(0, -7, 0), Drag = 1.2, ZOffset = -5,
			EmissionDirection = Enum.NormalId.Top, RotSpeed = NumberRange.new(-160, 160) })
	local stars = emitter(p, "Stars", Art.Flipbook.StarMote, 8, 0.9, 1.5, hex(theme.hot), 1,
		{ Speed = NumberRange.new(4, 10), SpreadAngle = Vector2.new(180, 180), Drag = 2, ZOffset = -4 })
	return p, function(cf, strength, reduced)
		p.CFrame = cf
		task.defer(function()
			if stage.dead then
				return
			end
			ring:Emit(1)
			if reduced then
				streak:Emit(5)
				return
			end
			flash:Emit(if Settings.ReduceFlashes() then 0 else 1)
			halo:Emit(1)
			streak:Emit(math.floor(20 * strength))
			own:Emit(math.floor(15 * strength))
			stars:Emit(math.floor(8 * strength))
		end)
	end
end

-- A round lens replaces the riser: the light has a visible source, and the wrapper touches nothing.
local function projector(stage, theme, y, radius)
	local drum = part("Projector", V(y, radius * 2, radius * 2), stage.folder, {
		Shape = Enum.PartType.Cylinder, Transparency = 0, Color = hex("2F2A78"), Material = Enum.Material.SmoothPlastic, CastShadow = true,
	})
	drum.CFrame = stage.origin * C(0, y / 2, stage.depth) * A(0, 0, pi / 2)
	local lens = part("Lens", V(0.12, radius * 1.62, radius * 1.62), stage.folder, {
		Shape = Enum.PartType.Cylinder, Transparency = 0.05, Color = hex(theme.hot), Material = Enum.Material.Neon,
	})
	lens.CFrame = stage.origin * C(0, y + 0.03, stage.depth) * A(0, 0, pi / 2)
	local rim = mesh(stage, "RingTorus", MeshKit.SizeFor("RingTorus", radius * 2.12, "X"), hex(theme.light), 0)
	rim:Set(stage.origin * C(0, y, stage.depth))
	return lens
end

local function groundPrint(stage, theme, y, radius)
	local p = part("GroundPrint", V(0.4, 0.2, 0.4), stage.folder)
	p.CFrame = stage.origin * C(0, y, stage.depth)
	local flat = { Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.01), LockedToPart = true }
	local under = emitter(p, "PrintShadow", Art.Ground.Shadow, 8, 3.2, radius * 1.05, hex(theme.deep), 0, flat)
	under.Transparency = NumberSequence.new(0.5)
	local print = emitter(p, "Print", Art.Ground[theme.ground], 8, 3.2, radius, hex(theme.light), 0.3, flat)
	return function(density)
		under.Enabled, print.Enabled = density > 0, density > 0
		under.Rate, print.Rate = 0.7, 1.1
	end
end

-- "LIMITED ✦ 1499 LEFT" on a turning band of light around the Razorlynx.
local TICKER = 18
local function ticker(stage, theme, y, radius)
	local width = 2 * radius * math.tan(pi / TICKER)
	local size = V(width + 0.02, 1.25, 0.06)
	local px, py = 90, math.floor(90 * 1.25 / width)
	local total, copies = px * TICKER, 2
	local segments, texts = {}, {}
	for i = 1, TICKER do
		local p = part("Ticker" .. i, size, stage.folder)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local front = face == Enum.NormalId.Front
			local gui = make("SurfaceGui", {
				Name = "OfferTicker", Face = face, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(px, py),
				LightInfluence = 0, Brightness = if front then 1.5 else 0.8, ClipsDescendants = true, MaxDistance = 300,
			}, p)
			local band = make("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = hex(theme.deep),
				BackgroundTransparency = if front then 0.12 else 0.55 }, gui)
			for _, edge in { 0, 0.92 } do
				make("Frame", { Size = UDim2.fromScale(1, 0.08), Position = UDim2.fromScale(0, edge), BorderSizePixel = 0,
					BackgroundColor3 = hex(theme.pop), ZIndex = 2 }, band)
			end
			if front then
				-- Every copy of the line crosses several panels; each panel shows its own slice.
				for copy = 0, copies - 1 do
					for _, wrap in { 0, total } do
						local left = copy * total / copies - (i - 1) * px + (if wrap > 0 then total else 0)
						if left < px and left + total / copies > 0 then
							local t = make("TextLabel", {
								BackgroundTransparency = 1, Position = UDim2.fromOffset(left, 0), Size = UDim2.new(0, total / copies, 1, 0),
								FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy),
								TextSize = py * 0.62, TextColor3 = hex(theme.hot), ZIndex = 3, Text = "",
							}, band)
							table.insert(texts, t)
						end
					end
				end
			end
		end
		segments[i] = p
	end
	local function setText(text)
		for _, t in texts do
			t.Text = text
		end
	end
	return function(now, tilt)
		local spin = -now * 0.42
		for i, p in segments do
			local a = spin + (i - 1) * tau / TICKER
			p.CFrame = stage.origin * C(0, y, stage.depth) * A(rad(tilt), 0, rad(tilt * 0.6)) * A(0, a, 0) * C(0, 0, -radius)
		end
	end, setText
end

-- The purchase plate (owner, 22 Dec 2026): a rolling rainbow, letters that ripple, a shimmering price and a gleam.
-- The authored labels stay under it, hidden. The plate part, its click and the price attribute are unchanged.
local function rainbow(now, step, saturation)
	local keys = {}
	for i = 0, 8 do
		keys[i + 1] = ColorSequenceKeypoint.new(i / 8, Color3.fromHSV((i / 8 * step - now) % 1, saturation, 1))
	end
	return ColorSequence.new(keys)
end

local function shimmer(now)
	local keys = {}
	for i = 0, 8 do
		local k = 0.5 + 0.5 * sin((i / 8 * 1.4 - now * 0.9) * tau)
		keys[i + 1] = ColorSequenceKeypoint.new(i / 8, hex("FFC21E"):Lerp(hex("FFFFF0"), k))
	end
	return ColorSequence.new(keys)
end

local function pricePlate(model)
	local capsule = model:FindFirstChild("BuyCapsule")
	local gui = capsule and capsule:FindFirstChild("BuyPlateFace", true)
	local price = model:GetAttribute("OfferPrice")
	if not gui or not price then
		return function() end
	end
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = false
		end
	end
	for _, p in capsule:GetDescendants() do
		if p:IsA("BasePart") then
			p.Color = hex("1B1147")
		end
	end
	gui.Brightness = 1.35
	local function box(parent, name, x, y, w, h, z, round, props)
		local f = make("Frame", { Name = name, Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h),
			BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = z }, parent)
		make("UICorner", { CornerRadius = UDim.new(round, 0) }, f)
		for key, value in props or {} do
			f[key] = value
		end
		return f
	end
	local face = box(gui, "RainbowPlate", 0.022, 0.055, 0.956, 0.89, 2, 0.32)
	local roll = make("UIGradient", { Rotation = 14, Color = rainbow(0, 0.9, 0.78) }, face)
	local rim = make("UIStroke", { Color = WHITE, Thickness = 6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, face)
	local rimRoll = make("UIGradient", { Rotation = 14, Color = shimmer(0) }, rim)
	local gloss = box(face, "Gloss", 0.02, 0.05, 0.96, 0.4, 3, 0.5)
	make("UIGradient", { Rotation = 90, Transparency = seq({ 0, 0.42 }, { 1, 1 }) }, gloss)
	local pocket = box(face, "PricePocket", 0.475, 0.15, 0.495, 0.7, 4, 0.4, { BackgroundColor3 = INK, BackgroundTransparency = 0.12 })
	local tag = label(pocket, "Price", 0.05, 0.05, 0.9, 0.9, WHITE, 3, 6)
	tag.Text = utf8.char(0xE002) .. " " .. tostring(price)
	local tagRoll = make("UIGradient", { Color = shimmer(0) }, tag)
	local tagScale = make("UIScale", {}, tag)
	tag.AnchorPoint, tag.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	local letters = {}
	for i, char in { "B", "U", "Y" } do
		letters[i] = label(face, "Letter" .. i, 0.035 + (i - 1) * 0.14, 0.1, 0.15, 0.8, WHITE, 6, 6)
		letters[i].Text = char
	end
	local shine = box(face, "Gleam", 0, 0, 1, 1, 8, 0.32)
	local sweep = make("UIGradient", {
		Rotation = 20, Offset = Vector2.new(-1, 0),
		Transparency = seq({ 0, 1 }, { 0.42, 1 }, { 0.5, 0.25 }, { 0.58, 1 }, { 1, 1 }),
	}, shine)
	local paintedAt = 0
	return function(now, reduced)
		sweep.Offset = Vector2.new(if reduced then -1 else math.clamp((now - 0.6) % 2.3 / 0.7, 0, 1) * 2 - 1, 0)
		if reduced or now - paintedAt < 1 / 30 then
			return
		end
		paintedAt = now
		roll.Color = rainbow(now * 0.32, 0.9, 0.78)
		tagRoll.Color, rimRoll.Color = shimmer(now), shimmer(now * 0.8)
		tagScale.Scale = 1 + 0.05 * sin(now * 4.6)
		for i, letter in letters do
			local wave = sin(now * 5 - i * 0.8)
			letter.Position = UDim2.fromScale(0.035 + (i - 1) * 0.14, 0.1 - 0.07 * math.max(0, wave))
			letter.Rotation = 5 * wave
		end
	end
end

local function newStage(model, key, ids)
	local theme = themes[key] or themes["Sunfoil Guild"]
	local pedestal = model:WaitForChild("Pedestal", 5)
	local folder = make("Folder", { Name = "Stage " .. key })
	local stage = {
		model = model, key = key, ids = ids, theme = theme, folder = folder, roots = {}, scales = {},
		pedestal = pedestal, origin = pedestal.CFrame * C(0, pedestal.Size.Y / 2, 0), clock = 0, index = 0, spin = 0,
		phase = (pedestal.Position.X * 0.037) % 1,
	}
	stage.homeFrame = pedestal.CFrame
	return stage
end

local function stepPet(stage, pet, age, now, dt, near, reduced, home, launch)
	local arrive = math.clamp((age - BURST_AT) / (HOME_AT - BURST_AT), 0, 1)
	local leave = if stage.solo then 0 else ease((age - LEAVE_AT) / (CYCLE - LEAVE_AT))
	local grow = if reduced then ease(arrive) else backOut(arrive)
	local size = math.max(0.06, (0.12 + 0.88 * grow) * (1 - 0.92 * leave))
	if math.abs(size - (pet.size or 1)) > 0.002 then
		pet.size = size
		pet.rig.model:ScaleTo(pet.rig.baseScale * pet.scale * size)
	end
	local rise = ease(arrive) * (1 - leave)
	local at = launch:Lerp(home, rise)
	local bob = 0.22 * sin(now * 1.9 + pet.seed) * rise
	-- It turns to look at whoever is watching, so its face is on show from any side of the stand.
	stage.face = (stage.face or viewYaw(stage)) + wrapAngle(viewYaw(stage) - (stage.face or viewYaw(stage))) * (1 - math.exp(-4 * dt))
	local yaw = stage.face + rad(32) * sin((age - HOME_AT) * 1.15 + 0.5) + (if reduced then 0 else (1 - ease(arrive)) * tau * 1.25 + leave * pi)
	local facing = stage.origin.Rotation * A(0, yaw, 0)
	local frame = C(at + V(0, bob - pet.foot * size, 0)) * facing * C(-pet.centre * size)
	local serverNow = workspace:GetServerTimeNow()
	if age >= POSE_AT and not pet.posed and leave == 0 then
		pet.posed = true
		pet.turns = pet.turns or stage.laps or 0
		powerPose(pet, serverNow)
	end
	pet.rig:Step(frame, serverNow, dt)
	-- White-hot on arrival, then the finished pet.
	local heat = math.max(1 - ease((age - BURST_AT - 0.18) / 0.55), leave)
	pet.highlight.Enabled = heat > 0.02
	pet.highlight.FillTransparency = 1 - heat * (if reduced then 0.35 else 0.95)
	pet.highlight.OutlineTransparency = 1 - heat
	if arrive >= 1 and leave == 0 and near then
		if not pet.aura then
			pet.aura = PetAura.bind(pet.rig.model, pet.id, pet.seed)
		end
		if pet.aura then
			PetAura.step(pet.aura, pet.rig.frame, false, "Preview", 0, false, false, player, now, dt,
				{ preview = true, groundY = home.Y - 0.35 })
		end
	elseif pet.aura and (leave > 0 or not near) then
		PetAura.destroy(pet.aura)
		pet.aura = nil
	end
end

function OfferStage.Pack(model, key, ids)
	local stage = newStage(model, key, ids)
	local theme = stage.theme
	stage.depth, stage.wide, stage.tall = 2.2, 8.2, 5.1
	stage.cometRadius, stage.cometLow, stage.cometHigh = 3.9, 1.6, 10.6
	projector(stage, theme, 1.5, 1.8)
	local paintGround = groundPrint(stage, theme, 0.06, 7.5)
	local packY = 5.25
	local card, paintPack = wrapper(stage, theme, key)
	local _, paintLight = lights(stage, theme, packY)
	local raysAnchor = part("RaysAnchor", V(0.2, 0.2, 0.2), stage.folder)
	raysAnchor.CFrame = stage.origin * C(0, packY + 2, stage.depth)
	local paintRays = sunburst(stage, raysAnchor, 27, 3.2, hex(theme.hot), hex(theme.light), 14)
	local paintComets = comets(stage, 3)
	local paintMotes = motes(stage, theme, 1.8, 7.5, 12)
	local _, burst = burstKit(stage, theme)
	local ring = mesh(stage, "RingTorus", V(6, 0.3, 6), hex(theme.light), 0.1)
	local ring2 = mesh(stage, "RingTorus", V(4.2, 0.2, 4.2), hex(theme.hot), 0.25)
	-- The pack's mouth throws a cone of light onto the ring the pet stands on.
	local beamHost = part("Cone", V(0.2, 0.2, 0.2), stage.folder)
	beamHost.CFrame = stage.origin * C(0, 0, stage.depth)
	local b0 = make("Attachment", { Position = V(0, 8.3, 0) }, beamHost)
	local b1 = make("Attachment", { Position = V(0, 16, 0) }, beamHost)
	local cone = make("Beam", {
		Attachment0 = b0, Attachment1 = b1, Width0 = 1.4, Width1 = 7.4, FaceCamera = true, LightEmission = 0.6, LightInfluence = 0,
		Color = ColorSequence.new(hex(theme.hot), hex(theme.light)), Transparency = seq({ 0, 0.25 }, { 0.35, 0.6 }, { 1, 1 }), Segments = 8,
	}, beamHost)
	local ringY, petY = 11.15, 11.4 -- clear of the name card
	local paintPrice = pricePlate(model)
	local signAnchor = part("NameAnchor", V(0.2, 0.2, 0.2), stage.folder)
	signAnchor.CFrame = stage.origin * C(0, 9.55, stage.depth)
	local _, signBody, setName = plate(stage, ids, signAnchor)

	local turn
	function stage:Step(now, dt, distance, reduced)
		local near = distance < AURA_RANGE
		local density = if reduced then 0.35 elseif near then 1 else 0.6
		self.clock += dt
		local age = self.clock
		if not self.pet and not self.failed then
			self.index = self.index % #ids + 1
			self.pet = self.nextPet or buildPet(self, ids[self.index])
			self.nextPet = nil
			if self.pet then
				self.pet.turns = self.laps or 0
				self.pet.rig.model.Parent = self.folder
				setName(ids[self.index], self.index)
			else
				self.failed = #ids == 1
			end
		end
		if age > 2.6 and not self.nextPet and #ids > 1 and self.pet then
			self.nextPet = buildPet(self, ids[self.index % #ids + 1])
		end
		-- Wrapper: wind up hard before a pet leaves it.
		local wind = ease(age / BURST_AT) * (1 - ease((age - BURST_AT) / 0.55))
		-- It never stops turning; it slows while a face is toward this viewer and whips past its thin edge.
		local view = viewYaw(self)
		turn = turn or view
		if reduced then
			turn = view + rad(16) * sin(now * 0.9)
		else
			turn += dt * (0.5 + 5.2 * sin(turn - view) ^ 2 + 17 * wind)
		end
		local pop = if reduced then 0 else math.exp(-7 * math.max(0, age - BURST_AT)) * (if age >= BURST_AT then 1 else 0)
		local shake = if reduced then 0 else wind * 0.1 * sin(now * 55)
		local squash = 1 - 0.09 * wind * (if age < BURST_AT then 1 else 0)
		card.Size = V(PACK_SIZE.X * (2 - squash) * (1 - 0.1 * pop), PACK_SIZE.Y * squash * (1 + 0.16 * pop), PACK_SIZE.Z)
		card.CFrame = self.origin * C(shake, packY + 0.24 * sin(now * 2.1), self.depth) * A(rad(4), 0, 0) * A(0, turn, 0)
			* A(0, 0, rad(2.5) * sin(now * 1.3))
		paintPack(now, 0.75 + 0.25 * sin(now * 3) + wind, reduced)
		paintRays(now, 1 + 0.05 * sin(now * 2.4) + 0.16 * wind + 0.12 * pop, reduced)
		paintLight(density, wind + pop)
		paintComets(now + self.phase, dt, reduced)
		paintMotes(density)
		paintGround(density)
		paintPrice(now, reduced)
		local breathe = 1 + 0.03 * sin(now * 3) + 0.14 * pop
		ring:Set(self.origin * C(0, ringY, self.depth) * A(rad(5) * sin(now * 0.8), now * 0.6, rad(5) * cos(now * 0.8)), V(5, 0.28, 5) * breathe)
		ring2:Set(self.origin * C(0, ringY + 0.05, self.depth) * A(rad(6) * cos(now * 1.1), -now, rad(6) * sin(now * 1.1)), V(3.5, 0.2, 3.5) * breathe)
		cone.Width1 = 7.2 + 0.5 * sin(now * 4)
		if age >= BURST_AT and not self.burst then
			self.burst = true
			burst(self.origin * C(0, 10.2, self.depth), 1, reduced)
		end
		local pet = self.pet
		if pet then
			pet.rig.model.Parent = if age >= BURST_AT then self.folder else nil
			if age >= BURST_AT then
				stepPet(self, pet, age, now, dt, near, reduced, (self.origin * C(0, petY, self.depth)).Position,
					(self.origin * C(0, 7.9, self.depth)).Position)
			end
			local show = ease((age - 0.85) / 0.25) * (1 - ease((age - LEAVE_AT) / 0.2))
			signBody.Visible = show > 0.01
			signBody.Size = UDim2.fromScale(show, show)
		end
		if age >= CYCLE then
			self.clock, self.burst = 0, false
			if self.index == #ids then
				self.laps = (self.laps or 0) + 1
			end
			dropPet(self.pet)
			self.pet = nil
		end
	end
	return OfferStage.Add(stage)
end

function OfferStage.Solo(model, key, id, stockText)
	local stage = newStage(model, key, { id })
	local theme = stage.theme
	stage.solo = true
	stage.depth, stage.wide, stage.tall = 1.9, 7, 6.7
	stage.cometRadius, stage.cometLow, stage.cometHigh = 5.6, 2.4, 14
	projector(stage, theme, 1.6, 2.3)
	local paintPrice = pricePlate(model)
	local paintGround = groundPrint(stage, theme, 0.06, 8.5)
	local midY = 6
	local _, paintLight = lights(stage, theme, midY)
	local raysAnchor = part("RaysAnchor", V(0.2, 0.2, 0.2), stage.folder)
	raysAnchor.CFrame = stage.origin * C(0, midY, stage.depth)
	local paintRays = sunburst(stage, raysAnchor, 28, 4.6, hex(theme.pop), hex(theme.light), 16)
	local paintComets = comets(stage, 4)
	local paintMotes = motes(stage, theme, 2.6, 9, 12)
	local _, burst = burstKit(stage, theme)
	-- Power-up: thin rings scan up the body and tighten, then the shock lands behind it.
	local scans = {}
	for i = 1, 4 do
		scans[i] = mesh(stage, "RingTorus", V(9, 0.2, 9), hex(if i % 2 == 0 then theme.pop else theme.hot), 1)
	end
	local paintTicker, setTicker = ticker(stage, theme, 3.3, 5.1)
	local ring = mesh(stage, "RingTorus", MeshKit.SizeFor("RingTorus", 6, "X"), hex(theme.pop), 0.05)
	local species = Collection.species[id]
	function stage:Refresh()
		setTicker((if species then string.upper(species.name) else id) .. "  ★  " .. string.upper(stockText()) .. "  ★  ")
	end
	stage:Refresh()
	local beat = 6.4
	function stage:Step(now, dt, distance, reduced)
		local near = distance < AURA_RANGE
		local density = if reduced then 0.35 elseif near then 1 else 0.6
		self.clock += dt
		if not self.pet and not self.failed then
			self.pet = buildPet(self, id)
			self.failed = self.pet == nil
			if self.pet then
				self.pet.turns = 0
			end
		end
		local pet, age = self.pet, self.clock
		-- Every beat it powers up: wind-up helix, shock ring, one of its own cast poses.
		local t = math.max(0, age - 2.2) % beat
		local wind = if age < 2.2 then 0 else ease(t / 0.75) * (1 - ease((t - 0.75) / 0.5))
		local lap = if age < 2.2 then 0 else 1 + math.floor((age - 2.2) / beat)
		if pet and lap ~= self.lap and lap > 0 then
			self.lap = lap
			pet.turns = lap
			powerPose(pet, workspace:GetServerTimeNow())
			self.fired = false
		end
		if lap > 0 and t >= 0.75 and not self.fired then
			self.fired = true
			burst(self.origin * C(0, midY - 1.2, self.depth), 1.5, reduced)
		end
		if not self.burst and age >= BURST_AT then
			self.burst = true
			burst(self.origin * C(0, 4, self.depth), 1.5, reduced)
		end
		paintRays(now, 1 + 0.05 * sin(now * 2.4) + 0.2 * wind, reduced)
		paintLight(density, wind)
		paintComets(now + self.phase, dt, reduced)
		paintMotes(density)
		paintGround(density)
		paintPrice(now, reduced)
		paintTicker(if reduced then now * 0.4 else now, 4)
		for i, scan in scans do
			local k = t / 1.05 - (i - 1) * 0.16
			local live = lap > 0 and k > 0 and k < 1 and not (reduced and i > 1)
			local wide = 10.5 - 4.5 * ease(k)
			scan:Set(self.origin * C(0, 2.6 + 9.2 * ease(k), self.depth) * A(rad(7) * sin(now * 5 + i), 0, rad(7) * cos(now * 5 + i)),
				V(wide, 0.22, wide), if live then 0.08 + 0.92 * math.max(0, k * 4 - 3) else 1)
		end
		ring:Set(self.origin * C(0, 2.5, self.depth) * A(0, now, 0), V(6.4, 0.34, 6.4) * (1 + 0.04 * sin(now * 3) + 0.25 * wind))
		if pet then
			pet.rig.model.Parent = if age >= BURST_AT then self.folder else nil
			if age >= BURST_AT then
				pet.posed = true
				stepPet(self, pet, age, now, dt, near, reduced, (self.origin * C(0, 2.9, self.depth)).Position,
					(self.origin * C(0, 2.4, self.depth)).Position)
			end
		end
	end
	return OfferStage.Add(stage)
end

local function sleep(stage)
	if not stage.awake then
		return
	end
	stage.awake = false
	stage.folder.Parent = nil
	dropPet(stage.pet)
	dropPet(stage.nextPet)
	stage.pet, stage.nextPet, stage.clock, stage.burst = nil, nil, 0, false
end

local function step(dt)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local now, reduced = os.clock(), Settings.Reduced() or quality() == 1
	for stage in stages do
		-- Between lives there is no body to measure from: hold each stage as it was.
		local distance = if root then (root.Position - stage.origin.Position).Magnitude else stage.lastDistance or math.huge
		stage.lastDistance = distance
		if distance > (if stage.awake then HIDE_RANGE else SHOW_RANGE) then
			sleep(stage)
			continue
		end
		if not stage.awake then
			stage.awake = true
			stage.folder.Parent = container()
		end
		local lip = stage.promptPoint
		if lip and root and distance < 40 then
			local v, half = stage.pedestal.CFrame:PointToObjectSpace(root.Position), stage.pedestal.Size / 2
			local far = math.max(math.abs(v.X) / half.X, math.abs(v.Z) / half.Z)
			if far > 0.2 then
				lip.Position = V(v.X / far, half.Y + 0.3, v.Z / far)
			end
		end
		local ok, err = pcall(stage.Step, stage, now, math.min(dt, 0.1), distance, reduced)
		if not ok and not stage.warned then
			stage.warned = true
			warn("OfferStage " .. stage.key .. ": " .. tostring(err))
		end
	end
end

function OfferStage.Add(stage)
	stages[stage] = true
	if not driver then
		driver = true
		RunService:BindToRenderStep("OfferStages", Enum.RenderPriority.Character.Value + 2, step)
	end
	function stage:Destroy()
		if self.dead then
			return
		end
		self.dead = true
		stages[self] = nil
		sleep(self)
		for _, root in self.roots do
			root:unmount()
		end
		self.folder:Destroy()
		if not next(stages) then
			driver = nil
			RunService:UnbindFromRenderStep("OfferStages")
		end
	end
	return stage
end

-- Runtime review only.
function OfferStage.Inspect()
	return stages
end

return OfferStage
