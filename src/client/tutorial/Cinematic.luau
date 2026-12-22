--!nonstrict
-- Opening cinematic "Your pets were stolen" (tutorial-build-handoff.md §4). Client only. The scene is
-- built under workspace.CurrentCamera far above the map, the camera is scripted, and every shot is
-- driven from one clock: the camera and poses share exact release and hit samples.
--
--   Cinematic.Preload()            warm the assets while the loading screen is still up
--   Cinematic.Play(): string       yields; "finished", "skipped" or "failed" (never leaves a black screen)
--   Cinematic.Debug()              timings for the acceptance report
--
-- Order on screen: letterboxed duel 0–23.6 s with the Skip pill from 1.1 s, the two-line text card
-- to 30.4 s, a short black gap, then the caller shows the starter pack.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Lighting = game:GetService("Lighting")

local Shots = require(script.Parent.CinematicShots)
local Actors = require(script.Parent.CinematicActors)
local Fx = require(script.Parent.CinematicFx)

local Cinematic = {}
local player = Players.LocalPlayer

local ORIGIN = Vector3.new(0, 12000, 0) -- the stage, far above the map
local BAR = 0.11 -- letterbox bars, share of viewport height (Fresh 00:03.4–00:31.0)
-- The shots were framed on a 3.22:1 scene band (the reference's ultrawide capture). A 16:9 screen
-- crops the sides and keeps both fighters in frame; a band narrower than this widens the view
-- instead, so a tall window or a phone never loses the hero or the Sealkeeper off the edge.
local MIN_BAND_ASPECT = 2.2
local SKIP_AT = 1.1
local SKIP_W, SKIP_H, SKIP_TOP = 18.3, 6.5, 81.8 -- vh (250 × 89 px in a 1366 px viewport)
local SKIP_CUT = 0.15 -- to black on skip
local OPEN_FADE = 0.15 -- let the first moving view emerge from the loading cover
local LOAD_LIMIT = 6 -- failure safety: go to the pack screen if assets are not in by then
local CARD_START = 0.2 -- text card times after the duel ends
local CARD_FADE = 0.3
local CARD_SWAP = 1.5
local CARD_OUT = 2.5
local CARD_END = 2.8
local GAP = 0.2
local CARD_CAP = 3.3 -- vh cap height of the card text
local LINES = { "The boss took your pet cards.", "Steal the packs. Bring them home." }
local FilmCast = require(script.Parent.CinematicCast)
local PETS = FilmCast.Roles
local rigNames = { "SealkeeperStage" }
for _, pet in PETS do
	table.insert(rigNames, pet.rig)
end
-- A built-in black image for the scene's skybox.
local BLACK_SKY = "rbxasset://textures/blackBkg_square.png"
local COVER_HOLD = 0.25 -- black stays this long after Play returns, while the pack screen mounts

local state = { playing = false, result = nil, marks = {}, cutErrors = {} }

-- ── Key sampling ───────────────────────────────────────────────────────────────────────────────

local function ease(mode: number, u: number): number
	if mode == 2 then
		return 0
	elseif mode == 1 then
		return -(math.cos(math.pi * u) - 1) / 2
	end
	return u
end

-- Returns the two keys around t, the blend between them and the index of the first.
local function around(keys, t: number, hint: number?)
	local i = hint or 1
	if keys[i][1] > t then
		i = 1
	end
	while i < #keys and keys[i + 1][1] <= t do
		i += 1
	end
	local a = keys[i]
	local b = keys[i + 1]
	if not b then
		return a, a, 0, i
	end
	local span = b[1] - a[1]
	local u = if span <= 0 then 1 else math.clamp((t - a[1]) / span, 0, 1)
	return a, b, if #a == 7 then u else ease(a[#a], u), i
end

local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end

-- Time-weighted Hermite tangents keep speed continuous across keys. Clamp at
-- direction changes so low sweeps cannot overshoot through the water.
local function actorFrame(keys, i, u)
	local a, b = keys[i], keys[i + 1] or keys[i]
	local function slope(j, k)
		local p, q, r = keys[j - 1], keys[j], keys[j + 1]
		if not p or not r then
			return 0
		end
		local left = (q[k] - p[k]) / (q[1] - p[1])
		local right = (r[k] - q[k]) / (r[1] - q[1])
		return if left * right <= 0 then 0 else 2 * left * right / (left + right)
	end
	local function value(k)
		return lerp(a[k], b[k], u * u * (3 - 2 * u))
			+ (b[1] - a[1]) * u * (1 - u) * ((1 - u) * slope(i, k) - u * slope(i + 1, k))
	end
	local position = ORIGIN + Vector3.new(value(2), value(3), value(4))
	local yaw = math.rad(value(5))
	return CFrame.lookAt(position, position + Vector3.new(math.cos(yaw), 0, -math.sin(yaw)))
		* CFrame.Angles(math.rad(value(6)), 0, math.rad(value(7)))
end

-- ── Furniture: letterbox, Skip, text card, fades ───────────────────────────────────────────────

local function buildGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TutorialCinematic"
	gui.DisplayOrder = 30
	-- The bars and blackout cover the whole rendered scene, including the sides of a notched phone.
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ClipToDeviceSafeArea = false
	gui.ResetOnSpawn = false
	local function bar(name, anchorY)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = Vector2.new(0, anchorY)
		frame.Position = UDim2.fromScale(0, anchorY)
		frame.Size = UDim2.fromScale(1, BAR)
		frame.BackgroundColor3 = Color3.new(0, 0, 0)
		frame.BorderSizePixel = 0
		frame.ZIndex = 5
		frame.Parent = gui
		return frame
	end
	local top, bottom = bar("LetterboxTop", 0), bar("LetterboxBottom", 1)
	local function wash(name, color, z)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.ZIndex = z
		frame.Parent = gui
		return frame
	end
	local white = wash("WhiteOut", Color3.new(1, 1, 1), 3)
	local black = wash("Black", Color3.new(0, 0, 0), 6)
	local text = Instance.new("TextLabel")
	text.Name = "Card"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromScale(0.9, 0.2)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextTransparency = 1
	text.Text = ""
	text.TextWrapped = true
	text.ZIndex = 7
	local glow = Instance.new("UIStroke")
	glow.Color = Color3.fromHex("C8C4FF")
	glow.Transparency = 1
	glow.Thickness = 1.5
	glow.Parent = text
	text.Parent = gui

	-- Our green button style at the reference's box and position.
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(0.5, 0)
	skip.AutoButtonColor = false
	skip.BackgroundColor3 = Color3.fromHex("55D578")
	skip.Text = "Skip  ›"
	skip.Font = Enum.Font.GothamBlack
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.Visible = false
	skip.ZIndex = 8
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = skip
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = Color3.fromHex("152239")
	rim.Thickness = 3
	rim.Parent = skip
	local textRim = Instance.new("UIStroke")
	textRim.Color = Color3.fromHex("1C5A33")
	textRim.Thickness = 2
	textRim.Parent = skip
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 222, 204))
	shade.Parent = skip
	skip.Parent = gui

	gui.Parent = player:WaitForChild("PlayerGui")
	return {
		gui = gui,
		top = top,
		bottom = bottom,
		white = white,
		black = black,
		text = text,
		glow = glow,
		skip = skip,
		rim = rim,
	}
end

local function layoutGui(ui)
	local unit = ui.gui.AbsoluteSize.Y / 100
	ui.skip.Size = UDim2.fromOffset(math.round(SKIP_W * unit), math.round(SKIP_H * unit))
	ui.skip.Position = UDim2.new(0.5, 0, 0, math.round(SKIP_TOP * unit))
	ui.skip.TextSize = math.round(SKIP_H * unit * 0.5)
	ui.text.TextSize = math.round(CARD_CAP / 0.7 * unit)
end

-- ── World state the cinematic borrows and gives back ───────────────────────────────────────────

local function takeWorld(own: ScreenGui)
	local saved = { guis = {}, skies = {} }
	-- Nothing of the HUD or the core UI shows over the scene.
	for _, gui in player.PlayerGui:GetChildren() do
		if gui:IsA("ScreenGui") and gui ~= own and gui.Enabled then
			saved.guis[gui] = true
			gui.Enabled = false
		end
	end
	saved.core = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
	local camera = workspace.CurrentCamera
	saved.cameraType, saved.fov, saved.subject = camera.CameraType, camera.FieldOfView, camera.CameraSubject
	saved.frame, saved.focus = camera.CFrame, camera.Focus
	camera.CameraType = Enum.CameraType.Scriptable
	saved.prompts = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
	-- Keep daylight haze off the night set. The dark backdrop is the
	-- sky itself, swapped in for the scene: a skybox draws at every graphics quality, where a shell
	-- of parts around the stage is not drawn at the lowest (parts stop about 500 studs out).
	for _, item in Lighting:GetChildren() do
		if item:IsA("Atmosphere") or item:IsA("Sky") then
			table.insert(saved.skies, item)
			item.Parent = nil
		end
	end
	local sky = Instance.new("Sky")
	sky.Name = "CinematicSky"
	for _, face in { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" } do
		(sky :: any)[face] = BLACK_SKY
	end
	sky.CelestialBodiesShown = false
	sky.StarCount = 0
	sky.Parent = Lighting
	saved.sky = sky
	saved.fogColor, saved.fogStart, saved.fogEnd = Lighting.FogColor, Lighting.FogStart, Lighting.FogEnd
	Lighting.FogColor, Lighting.FogStart, Lighting.FogEnd = Color3.fromRGB(43, 50, 99), 42, 319
	saved.hour, saved.ambient, saved.outdoor = Lighting.ClockTime, Lighting.Ambient, Lighting.OutdoorAmbient
	Lighting.ClockTime = 18.7
	Lighting.Ambient, Lighting.OutdoorAmbient = Color3.fromRGB(94, 94, 138), Color3.fromRGB(145, 161, 202)
	-- The default control module is optional and never waited for: in the main place's Studio Play
	-- PlayerScripts never receives PlayerModule, and waiting for it held the scene on black for good.
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module then
		local ok, controls = pcall(function()
			return require(module):GetControls()
		end)
		if ok and controls then
			saved.controls = controls
			controls:Disable()
		end
	end
	-- With or without it, the hidden character stays where it stands.
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not root.Anchored then
		root.Anchored = true
		saved.root = root
	end
	return saved
end

local function giveBack(saved)
	Lighting.ClockTime, Lighting.Ambient, Lighting.OutdoorAmbient = saved.hour, saved.ambient, saved.outdoor
	for gui in saved.guis do
		if gui.Parent then
			gui.Enabled = true
		end
	end
	if saved.core then
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, true)
	end
	local camera = workspace.CurrentCamera
	camera.CFrame, camera.Focus = saved.frame, saved.focus
	camera.FieldOfView = saved.fov
	if saved.subject and saved.subject.Parent then
		camera.CameraSubject = saved.subject
	end
	camera.CameraType = saved.cameraType
	ProximityPromptService.Enabled = saved.prompts
	Lighting.FogColor, Lighting.FogStart, Lighting.FogEnd = saved.fogColor, saved.fogStart, saved.fogEnd
	saved.sky:Destroy()
	for _, item in saved.skies do
		item.Parent = Lighting
	end
	if saved.controls then
		saved.controls:Enable()
	end
	if saved.root and saved.root.Parent then
		saved.root.Anchored = false
	end
end

-- ── Play ───────────────────────────────────────────────────────────────────────────────────────

local preloaded = false

function Cinematic.Preload()
	if preloaded then
		return
	end
	preloaded = true
	task.spawn(function()
		Fx.Warm()
		state.marks.MeshesReady = true
	end)
	task.spawn(function()
		local list = {}
		for _, name in rigNames do
			local rig = game:GetService("ReplicatedStorage"):FindFirstChild(name)
			if rig then
				table.insert(list, rig)
			end
		end
		Fx.Preload(list)
		state.marks.Preloaded = os.clock()
	end)
end

-- options.at and options.rate are for review in Studio: start the clock at a scene time and run it
-- at a rate (0 holds the frame for options.hold seconds).
function Cinematic.Play(options: { reduced: boolean?, at: number?, rate: number?, hold: number? }?): string
	if state.playing then
		return "failed"
	end
	state.playing = true
	state.result, state.problem, state.sceneTime = nil, nil, nil
	table.clear(state.cutErrors)
	state.marks.Requested = os.clock()
	Cinematic.Preload()

	local camera = workspace.CurrentCamera
	local stage = Instance.new("Folder")
	stage.Name = "CinematicStage"
	stage.Parent = camera

	local ui = buildGui()
	layoutGui(ui)
	ui.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layoutGui(ui)
	end)
	ui.black.BackgroundTransparency = 0 -- black until the first frame is ready

	-- Cast. Any actor that cannot be built within the limit sends the player to the pack screen.
	local cast = {}
	local built = false
	local deadline = os.clock() + LOAD_LIMIT
	local castTask = task.spawn(function()
		local replicated = game:GetService("ReplicatedStorage")
		for _, name in rigNames do
			local socket = if name == "SealkeeperStage" then "SealShieldBoss" else "CastOrigin"
			local rig = replicated:WaitForChild(name, math.max(0, deadline - os.clock()))
			while rig and not (rig.PrimaryPart and rig:FindFirstChild(socket, true)) and os.clock() < deadline do
				task.wait()
			end
		end
		FilmCast.Build(stage, ORIGIN)
		for name, pet in PETS do
			cast[name] = Actors.Pet(pet.id, stage, pet)
		end
		cast.Sealkeeper = Actors.Sealkeeper(stage)
		built = true
	end)
	while not (built and state.marks.Preloaded and state.marks.MeshesReady) and os.clock() < deadline do
		task.wait()
	end
	local complete = built and cast.Stillwind and cast.Rapierfin and cast.Sealkeeper
	if not complete then
		if coroutine.status(castTask) == "suspended" then
			task.cancel(castTask)
		end
		for _, actor in cast do
			actor.Destroy()
		end
		stage:Destroy()
		ui.gui:Destroy()
		state.playing = false
		state.result = "failed"
		return "failed"
	end

	-- The stage and its opaque cover are ready. Start the camera, sound and
	-- skip clocks only after the join screen has finished its fade to black.
	local splash = player.PlayerGui:FindFirstChild("PrismJoin")
	if splash then
		splash:SetAttribute("Destination", "Cinematic")
		local limit = os.clock() + 4
		while splash.Parent and os.clock() < limit do
			RunService.PreRender:Wait()
		end
	end
	local restoreWater = FilmCast.Flood(ORIGIN)
	local saved = takeWorld(ui.gui)
	local reduced = if options and options.reduced ~= nil then options.reduced else Fx.Reduced()
	local clockAt = math.clamp((options and options.at) or 0, 0, Shots.length)
	local clockRate = math.max(0, (options and options.rate) or 1)
	local ready, failure = pcall(function()
		Fx.Begin(stage, ORIGIN, cast, ui, reduced, clockAt)
		Fx.BeginAudio(clockRate)
	end)
	if not ready then
		Fx.End()
		for _, actor in cast do
			actor.Destroy()
		end
		stage:Destroy()
		ui.gui:Destroy()
		giveBack(saved)
		restoreWater()
		state.playing, state.problem, state.result = false, tostring(failure), "failed"
		warn("Cinematic setup failed: " .. tostring(failure))
		return "failed"
	end

	local skipped = false
	local function skip()
		if not skipped and ui.skip.Visible then
			skipped = true
		end
	end
	ui.skip.Activated:Connect(skip)
	ContextActionService:BindAction("TutorialCinematicSkip", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			skip()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonB)

	local startedAt = os.clock()
	state.marks.Started = startedAt
	local hints = { camera = 1 }
	local playbackStart = Shots.playback(clockAt)
	local cutIndex = 0
	local total = Shots.length + CARD_END + GAP
	local finished = false
	local broke = false

	local holdUntil = if options and options.hold then startedAt + options.hold else nil

	local markers = {}
	local previous = clockAt
	for _, strike in Shots.openingStrikes do
		for _, at in { strike.windup, strike.release, strike.hit } do
			table.insert(markers, at)
		end
		if clockAt <= strike.hit + 1 then
			previous = math.min(previous, strike.windup)
		end
	end
	table.sort(markers)
	local markerIndex = 1
	while markers[markerIndex] and markers[markerIndex] < previous do
		markerIndex += 1
	end
	local function sampleStage(scene)
		local dt = math.clamp(scene - previous, 0, 0.1)
		previous = scene
		for name, actor in cast do
			local keys = Shots.actors[name]
			local _, _, u, i = around(keys, scene, hints[name])
			hints[name] = i
			local gone = name ~= "Sealkeeper" and scene > 16.37
			actor.Hide(gone)
			if not gone then
				actor.Step(actorFrame(keys, i, u), scene, dt, scene)
			end
		end
		Fx.Step(scene, dt)
	end

	local function advance()
		local now = os.clock()
		local t = playbackStart + (now - startedAt) * clockRate
		if holdUntil and now >= holdUntil then
			t = total
		end
		if skipped or t >= total then
			finished = true
			return
		end
		local scene = Shots.scene(math.min(t, Shots.length))

		-- Cuts, for the timing report.
		while Shots.cuts[cutIndex + 1] and Shots.cuts[cutIndex + 1][2] <= scene do
			cutIndex += 1
			state.cutErrors[cutIndex] = t - Shots.playback(Shots.cuts[cutIndex][2])
		end

		-- Camera: the keys carry the scene band's field of view; widen it for the full viewport.
		local a, b, u, index = around(Shots.camera, scene, hints.camera)
		hints.camera = index
		local position = ORIGIN + Vector3.new(lerp(a[2], b[2], u), lerp(a[3], b[3], u), lerp(a[4], b[4], u))
		local look = ORIGIN + Vector3.new(lerp(a[5], b[5], u), lerp(a[6], b[6], u), lerp(a[7], b[7], u))
		camera.Focus = CFrame.new(look)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(position, look) * CFrame.Angles(0, 0, math.rad(lerp(a[9], b[9], u)))
		local band = math.rad(lerp(a[8], b[8], u))
		local view = ui.gui.AbsoluteSize
		local bandAspect = view.X / math.max(1, view.Y * (1 - 2 * BAR))
		local widen = math.max(1, MIN_BAND_ASPECT / bandAspect)
		camera.FieldOfView = math.clamp(math.deg(2 * math.atan(math.tan(band / 2) * widen / (1 - 2 * BAR))), 1, 120)

		-- If a strike falls between two display frames, sample its posed socket exactly
		-- at release and contact before drawing the visible follow-through.
		while markers[markerIndex] and markers[markerIndex] <= scene do
			local at = markers[markerIndex]
			repeat
				markerIndex += 1
			until markers[markerIndex] ~= at
			if state.sceneTime ~= at then
				sampleStage(at)
				state.sceneTime = at
			end
		end
		if scene ~= state.sceneTime then
			sampleStage(scene)
			state.sceneTime = scene
		end
		camera.CFrame *= Fx.Shake(scene)

		-- Furniture.
		ui.top.Visible, ui.bottom.Visible = t < Shots.length, t < Shots.length
		ui.skip.Visible = t >= SKIP_AT and t < Shots.length + CARD_END
		ui.white.BackgroundTransparency = 1 - Fx.White(scene)
		local dark = math.max(Fx.Black(scene), 1 - math.clamp(scene / OPEN_FADE, 0, 1))
		local card = t - Shots.length
		if card >= 0 then
			Fx.EndAudio()
			dark = 1
			local line = if card < CARD_SWAP then 1 else 2
			local alpha = 0
			if card >= CARD_START and card < CARD_SWAP then
				alpha = math.clamp((card - CARD_START) / CARD_FADE, 0, 1)
			elseif card >= CARD_SWAP and card < CARD_END then
				alpha = 1 - math.clamp((card - CARD_OUT) / (CARD_END - CARD_OUT), 0, 1)
			end
			ui.text.Text = LINES[line]
			ui.text.TextTransparency = 1 - alpha
			ui.glow.Transparency = 1 - 0.4 * alpha
		end
		ui.black.BackgroundTransparency = 1 - dark
	end

	-- A fault in any shot ends the scene instead of leaving it frozen on screen.
	local function step()
		if finished then
			return
		end
		local ok, problem = pcall(advance)
		if not ok then
			warn("Cinematic stopped: " .. tostring(problem))
			state.problem = tostring(problem)
			broke, finished = true, true
		end
	end

	RunService:BindToRenderStep("TutorialCinematic", Enum.RenderPriority.Camera.Value + 2, step)
	while not finished do
		task.wait()
	end
	RunService:UnbindFromRenderStep("TutorialCinematic")
	ContextActionService:UnbindAction("TutorialCinematicSkip")
	local elapsed = os.clock() - startedAt
	state.marks.Ended = os.clock()
	state.marks.Length = elapsed

	Fx.EndAudio()
	-- Cut to black (a skip reaches the pack screen within 0.2 s), then hand the world back.
	ui.skip.Visible = false
	ui.text.Visible = false
	local fadeStart = os.clock()
	local from = ui.black.BackgroundTransparency
	while os.clock() - fadeStart < SKIP_CUT do
		ui.black.BackgroundTransparency = from * (1 - (os.clock() - fadeStart) / SKIP_CUT)
		task.wait()
	end
	ui.black.BackgroundTransparency = 0
	Fx.End()
	for _, actor in cast do
		actor.Destroy()
	end
	stage:Destroy()
	giveBack(saved)
	restoreWater()
	state.marks.Returned = os.clock()
	-- The caller mounts the pack screen behind this black frame; drop it a moment later.
	task.delay(COVER_HOLD, function()
		ui.gui:Destroy()
	end)
	state.playing = false
	state.result = if broke then "failed" elseif skipped then "skipped" else "finished"
	return state.result
end

function Cinematic.Debug()
	local worst = 0
	for _, e in state.cutErrors do
		worst = math.max(worst, math.abs(e))
	end
	return {
		playing = state.playing,
		result = state.result,
		sceneTime = state.sceneTime,
		problem = state.problem,
		length = state.marks.Length,
		cuts = #state.cutErrors,
		worstCutError = worst,
		loadSeconds = state.marks.Started and state.marks.Requested and state.marks.Started - state.marks.Requested,
		skipToBlack = state.marks.Returned and state.marks.Ended and state.marks.Returned - state.marks.Ended,
	}
end

return Cinematic
