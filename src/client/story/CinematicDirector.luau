--!nonstrict
-- Runs every story scene, one at a time. The Director borrows the camera, HUD, controls and sound mix,
-- and gives each of them back however the scene ends.
--
--   local result = Director.Play({
--       name = "MeetRook",
--       prepare = function(scene) ... end,   optional; loads while the player is still playing
--       run = function(scene) ... end,       the scene, start to finish
--   })                                       yields
--
--   "finished"      run returned
--   "skipped"       the player pressed Skip
--   "interrupted"   the character died or left
--   "failed"        prepare missed its limit, run faulted, or the scene overran
--   "busy"          another scene is playing
--
-- Options: skipAt (1), prepareLimit (1), limit (60), letterbox, hideOthers, holdPlayer (all true),
-- hidePet (false, the player's own pet), returnTime (0.7, the glide back to the player's own camera;
-- 0 cuts through black).
--
-- Inside run and prepare:
--   scene:own(item)            Instance, connection, function, or anything with Destroy; released at the end
--   scene:spawn(fn, ...)       a thread that dies with the scene
--   scene:wait(seconds)
--   scene:shot(keys, opts)     keys = { { t, from, look, fov? }, ... }; from and look are Vector3s, or
--                              functions for moving subjects. One key holds still. Returns the length.
--                              opts.flowIn / flowOut start or end the move already at speed.
--   scene:cover(alpha, time)   black, 0 clear to 1 solid; yields
--   scene:say(line, opts)      a DialogueBox line; opts.box holds the box options for the first one
--   scene.reduced              cuts and fades replace camera moves (handled inside shot)

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Dialogue = require(script.Parent.DialogueBox)
local Focus = require(script.Parent.Parent.ui.PackOpeningFocus)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)

local Director = {}
local player = Players.LocalPlayer

local BAR = 0.11 -- letterbox bars, share of the screen height
local HOLD, SKIP, STEP = "StoryCinematicHold", "StoryCinematicSkip", "StoryCinematicCamera"
local HOLD_PRIORITY, SKIP_PRIORITY = 5000, 6500
local MIN_ASPECT = 1.5 -- narrower screens widen the lens so both characters stay in frame
local DIP = 0.15
local INK = Color3.fromHex("152239")
local CORE = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.Chat,
	Enum.CoreGuiType.EmotesMenu,
}
-- Movement, camera and the combat keys; the dialogue and Skip bind above these.
local HELD: { any } = Enum.PlayerActions:GetEnumItems()
for _, name in
	{
		"E",
		"F",
		"R",
		"Q",
		"One",
		"Two",
		"Three",
		"Four",
		"Five",
		"Space",
		"Return",
		"ButtonA",
		"ButtonB",
		"ButtonX",
		"ButtonY",
		"ButtonL1",
		"ButtonR1",
		"ButtonL2",
		"ButtonR2",
		"ButtonL3",
		"ButtonR3",
		"DPadLeft",
		"DPadRight",
		"DPadUp",
		"DPadDown",
		"Thumbstick1",
		"Thumbstick2",
	}
do
	table.insert(HELD, (Enum.KeyCode :: any)[name])
end

local current = nil
local changed = Instance.new("BindableEvent")
Director.Changed = changed.Event -- fires (name or nil) as a scene takes and returns control

function Director.Active()
	return current and current.name
end

-- Ends the current scene as if the player had skipped it.
function Director.Skip()
	if current then
		current:_finish("skipped")
	end
end

-- ── Camera path ───────────────────────────────────────────────────────────────────────────────

local function value(source)
	return if type(source) == "function" then source() else source
end

-- Time-weighted Hermite path: speed stays continuous through a key, and a component that reverses
-- there comes to rest, so a low move can never dip below its own keys.
local function slope(points, times, i, flow)
	local a, b, c = points[i - 1], points[i], points[i + 1]
	if not a or not c then
		if not flow then
			return Vector3.zero
		elseif c then
			return (c - b) / (times[i + 1] - times[i])
		end
		return (b - a) / (times[i] - times[i - 1])
	end
	local left, right = (b - a) / (times[i] - times[i - 1]), (c - b) / (times[i + 1] - times[i])
	local function mean(l, r)
		return if l * r <= 0 then 0 else 2 * l * r / (l + r)
	end
	return Vector3.new(mean(left.X, right.X), mean(left.Y, right.Y), mean(left.Z, right.Z))
end

local function along(points, times, i, u, flowIn, flowOut)
	local a, b = points[i], points[i + 1]
	local span = times[i + 1] - times[i]
	local last = #points
	local from = slope(points, times, i, i == 1 and flowIn)
	local to = slope(points, times, i + 1, i + 1 == last and flowOut)
	return a:Lerp(b, u * u * (3 - 2 * u)) + span * u * (1 - u) * ((1 - u) * from - u * to)
end

local function frameOf(shot, t)
	local keys = shot.keys
	if #keys == 1 then
		return value(keys[1][2]), value(keys[1][3]), keys[1][4] or 50
	end
	local from, look, times = {}, {}, {}
	for i, key in keys do
		times[i], from[i], look[i] = key[1], value(key[2]), value(key[3])
	end
	local i = 1
	while i < #keys - 1 and t >= times[i + 1] do
		i += 1
	end
	local u = math.clamp((t - times[i]) / (times[i + 1] - times[i]), 0, 1)
	local a, b = keys[i][4] or 50, keys[i + 1][4] or keys[i][4] or 50
	return along(from, times, i, u, shot.flowIn, shot.flowOut),
		along(look, times, i, u, shot.flowIn, shot.flowOut),
		a + (b - a) * u * u * (3 - 2 * u)
end

local function lens(fov)
	local view = workspace.CurrentCamera.ViewportSize
	local aspect = view.X / math.max(view.Y, 1)
	if aspect >= MIN_ASPECT then
		return fov
	end
	return math.min(100, math.deg(2 * math.atan(math.tan(math.rad(fov / 2)) * MIN_ASPECT / aspect)))
end

-- ── Scene ─────────────────────────────────────────────────────────────────────────────────────

local Scene = {}
Scene.__index = Scene

function Scene:own(item)
	table.insert(self.owned, item)
	return item
end

function Scene:spawn(fn, ...)
	local thread
	thread = task.spawn(function(...)
		local ok, problem = pcall(fn, ...)
		self.threads[thread or coroutine.running()] = nil
		if not ok then
			self.problem = problem
			self:_finish("failed")
		end
	end, ...)
	if coroutine.status(thread) ~= "dead" then
		self.threads[thread] = true
	end
	return thread
end

function Scene:wait(seconds)
	return task.wait(seconds)
end

function Scene:shot(keys, options)
	options = options or {}
	local length = keys[#keys][1]
	local shot =
		{ keys = keys, flowIn = options.flowIn, flowOut = options.flowOut, started = os.clock(), length = length }
	if self.reduced and #keys > 1 then
		-- Reduced Effects: cut to where the move would have ended, through a short dip.
		local still = keys[options.still or #keys]
		shot.keys = { { 0, still[2], still[3], still[4] } }
		if self.view then
			self:cover(1, 0.12)
			self.view = shot
			self:cover(0, 0.12)
			return length
		end
	end
	self.view = shot
	return length
end

function Scene:cover(alpha, seconds)
	local black = self.black
	if not black then
		return
	end
	if seconds and seconds > 0 then
		TweenService
			:Create(black, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { BackgroundTransparency = 1 - alpha })
			:Play()
		task.wait(seconds)
	end
	black.BackgroundTransparency = 1 - alpha
end

function Scene:say(line, options)
	if not self.box then
		self.box = self:own(Dialogue.new(options and options.box))
	end
	return self.box:Say(line, options)
end

function Scene:hush()
	local box = self.box
	self.box = nil
	if box then
		box:Close()
	end
end

function Scene:_finish(result)
	if not self.result then
		self.result = result
	end
end

-- ── Borrowed state ────────────────────────────────────────────────────────────────────────────

local function bar(gui, anchor)
	local frame = Instance.new("Frame")
	frame.Name = if anchor == 0 then "LetterboxTop" else "LetterboxBottom"
	frame.AnchorPoint = Vector2.new(0, anchor)
	frame.Position = UDim2.fromScale(0, anchor)
	frame.Size = UDim2.fromScale(1, 0)
	frame.BackgroundColor3 = Color3.new()
	frame.BorderSizePixel = 0
	frame.ZIndex = 2
	frame.Parent = gui
	return frame
end

local function buildSkip(scene)
	local gui = Instance.new("ScreenGui")
	gui.Name = "StorySkip"
	gui.DisplayOrder = 6002 -- above the dialogue's full-screen tap area
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ResetOnSpawn = false
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.AutoButtonColor = false
	skip.BackgroundColor3 = Color3.fromHex("55D578")
	skip.Font = Enum.Font.FredokaOne
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.Visible = false
	skip.Selectable = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.34, 0)
	corner.Parent = skip
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color, rim.Thickness = INK, 3
	rim.Parent = skip
	local edge = Instance.new("UIStroke")
	edge.Color, edge.Thickness = Color3.fromHex("1C5A33"), 2
	edge.Parent = skip
	skip.Parent = gui
	local function layout()
		local s = math.clamp(math.min(gui.AbsoluteSize.X / 1280, gui.AbsoluteSize.Y / 680), 0.62, 1.7)
		local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		skip.Text = if pad then "B  Skip" else "Skip  ›"
		skip.TextSize = math.round(math.max(26 * s, 17))
		-- Never smaller than a comfortable thumb target.
		skip.Size = UDim2.fromOffset(math.max(132 * s, 92), math.max(50 * s, 44))
		skip.Position = UDim2.new(1, -math.round(20 * s), 0, math.round(12 * s))
	end
	scene:own(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	scene:own(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout))
	scene:own(skip.Activated:Connect(function()
		Sound.Play("UIClick")
		scene:_finish("skipped")
	end))
	gui.Parent = player.PlayerGui
	layout()
	return gui, skip
end

local function hideOthers(scene, focus, ownPet)
	-- Other players, their pets and every floating label leave the shot. The mask follows later
	-- writes, so a nameplate that updates mid-scene stays hidden and comes back correct.
	local function mask(item)
		if
			item:IsA("BasePart")
			or item:IsA("Decal")
			or item:IsA("ParticleEmitter")
			or item:IsA("Beam")
			or item:IsA("Trail")
		then
			focus:mask(item, "LocalTransparencyModifier", 1)
		elseif item:IsA("BillboardGui") or item:IsA("SurfaceGui") or item:IsA("Light") or item:IsA("Highlight") then
			focus:mask(item, "Enabled", false)
		end
	end
	local function hide(root)
		for _, item in root:GetDescendants() do
			mask(item)
		end
		scene:own(root.DescendantAdded:Connect(mask))
	end
	local function watch(other)
		if other == player then
			return
		end
		if other.Character then
			hide(other.Character)
		end
		scene:own(other.CharacterAdded:Connect(hide))
	end
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	scene:own(Players.PlayerAdded:Connect(watch))
	local companions = workspace:FindFirstChild("EchowingCompanions")
	if companions then
		local function pet(model)
			local owner = model:GetAttribute("OwnerUserId")
			if owner and (ownPet or owner ~= player.UserId) then
				hide(model)
			end
		end
		for _, model in companions:GetChildren() do
			pet(model)
		end
		scene:own(companions.ChildAdded:Connect(pet))
	end
	local function label(item)
		if item:IsA("BillboardGui") then
			focus:mask(item, "Enabled", false)
		end
	end
	for _, item in workspace:QueryDescendants("BillboardGui") do
		label(item)
	end
	scene:own(workspace.DescendantAdded:Connect(label))
end

local function hideHud(scene, focus)
	local function hide(item)
		if (item:IsA("ScreenGui") or item:IsA("BillboardGui")) and not item.Name:match("^Story") then
			focus:mask(item, "Enabled", false)
		end
	end
	for _, item in player.PlayerGui:GetChildren() do
		hide(item)
	end
	scene:own(player.PlayerGui.ChildAdded:Connect(hide))
	for _, item in Lighting:GetChildren() do
		if item:IsA("BlurEffect") or item:IsA("DepthOfFieldEffect") then
			focus:mask(item, "Enabled", false)
		end
	end
	focus:mask(ProximityPromptService, "Enabled", false)
	-- Phones switch the built-in health bar off themselves, so each piece returns to how it was.
	local shown = {}
	for _, kind in CORE do
		local ok, on = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, kind)
		if ok and on then
			table.insert(shown, kind)
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false)
		end
	end
	scene:own(function()
		for _, kind in shown do
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, true)
		end
	end)
	local selected = GuiService.SelectedObject
	if selected then
		GuiService.SelectedObject = nil
		scene:own(function()
			if selected:IsDescendantOf(player.PlayerGui) then
				GuiService.SelectedObject = selected
			end
		end)
	end
end

local function holdPlayer(scene, character)
	ContextActionService:BindActionAtPriority(HOLD, function()
		return Enum.ContextActionResult.Sink
	end, false, HOLD_PRIORITY, table.unpack(HELD))
	scene:own(function()
		ContextActionService:UnbindAction(HOLD)
	end)
	-- The control module is never waited for: Studio Play in the main place does not have one.
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	local ok, controls = pcall(function()
		return module and require(module):GetControls()
	end)
	if ok and controls then
		-- Disabling also drops a direction key held down as the scene began.
		controls:Disable()
		scene:own(function()
			controls:Enable()
		end)
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and not root.Anchored then
		-- Let a jump land before pinning, but never leave the player free for long.
		scene:spawn(function()
			local limit = os.clock() + 1.2
			while humanoid.FloorMaterial == Enum.Material.Air and os.clock() < limit do
				task.wait()
			end
			if not scene.result and root.Parent then
				root.Anchored = true
				scene:own(function()
					root.Anchored = false
				end)
			end
		end)
	end
end

local function take(scene, options, character)
	local camera = workspace.CurrentCamera
	local gui = Instance.new("ScreenGui")
	gui.Name = "StoryCinematic"
	gui.DisplayOrder = 6000
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ClipToDeviceSafeArea = false
	gui.ResetOnSpawn = false
	-- Swallows taps and clicks so nothing behind the scene can be pressed or cast.
	local shield = Instance.new("TextButton")
	shield.Name = "Shield"
	shield.Size = UDim2.fromScale(1, 1)
	shield.BackgroundTransparency, shield.Text, shield.AutoButtonColor = 1, "", false
	shield.Modal, shield.Selectable = true, false
	shield.Parent = gui
	local black = Instance.new("Frame")
	black.Name = "Black"
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new()
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.ZIndex = 5
	black.Parent = gui
	scene.gui, scene.black = gui, black
	gui.Parent = player.PlayerGui
	if options.letterbox ~= false then
		scene.bars = { bar(gui, 0), bar(gui, 1) }
		for _, item in scene.bars do
			if scene.reduced then
				item.Size = UDim2.fromScale(1, BAR)
			else
				TweenService
					:Create(item, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(1, BAR) })
					:Play()
			end
		end
	end

	local focus = Focus.new()
	scene:own(function()
		focus:restore()
	end)
	hideHud(scene, focus)
	if options.hideOthers ~= false then
		hideOthers(scene, focus, options.hidePet)
	end
	if options.holdPlayer ~= false then
		holdPlayer(scene, character)
	end
	for bus, depth in { Music = 0.45, WorldSFX = 0.6, Ambience = 0.7 } do
		local release = Sound.HoldDuck(bus, depth, 0.3)
		scene:own(function()
			release(0.5)
		end)
	end

	-- The camera is last in and, because owned items release newest first, first out.
	scene.saved = {
		frame = camera.CFrame,
		focus = camera.Focus,
		fov = camera.FieldOfView,
		type = camera.CameraType,
		subject = camera.CameraSubject,
		character = character,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value, function()
		local live = workspace.CurrentCamera
		if not live or not scene.view then
			return
		end
		live.CameraType = Enum.CameraType.Scriptable
		local ok, from, look, fov = pcall(frameOf, scene.view, os.clock() - scene.view.started)
		if not ok then
			scene.problem = from
			scene:_finish("failed")
		elseif (look - from).Magnitude > 0.01 then
			live.CFrame = CFrame.lookAt(from, look)
			live.Focus = CFrame.new(look)
			live.FieldOfView = lens(fov)
		end
	end)
	scene:own(function()
		RunService:UnbindFromRenderStep(STEP)
		local saved, live = scene.saved, workspace.CurrentCamera
		live.FieldOfView = saved.fov
		if saved.character and player.Character == saved.character and saved.character.Parent then
			live.CFrame, live.Focus = saved.frame, saved.focus
			if saved.subject and saved.subject.Parent then
				live.CameraSubject = saved.subject
			end
			live.CameraType = saved.type
		else
			-- A new life gets a fresh camera, not the view from where the last one ended.
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				live.CameraSubject = humanoid
			end
			live.CameraType = Enum.CameraType.Custom
		end
	end)
end

local function release(item)
	if type(item) == "function" then
		item()
	elseif typeof(item) == "RBXScriptConnection" then
		item:Disconnect()
	elseif typeof(item) == "thread" then
		pcall(task.cancel, item)
	else
		item:Destroy()
	end
end

-- Newest first. One fault never keeps the rest of the player's screen.
local function releaseAll(scene)
	for i = #scene.owned, 1, -1 do
		local ok, problem = pcall(release, scene.owned[i])
		if not ok then
			warn(string.format("[Cinematic] %s cleanup: %s", scene.name, tostring(problem)))
		end
	end
	table.clear(scene.owned)
end

local function cancelThreads(scene)
	for thread in scene.threads do
		pcall(task.cancel, thread)
	end
	table.clear(scene.threads)
end

-- Glide home when the scene ended close by; otherwise a short dip hides the cut.
local function returnView(scene, options)
	local saved = scene.saved
	local seconds = options.returnTime or 0.7
	local camera = workspace.CurrentCamera
	local near = (camera.CFrame.Position - saved.frame.Position).Magnitude < 90
	if
		scene.result == "finished"
		and not scene.reduced
		and seconds > 0
		and near
		and scene.black.BackgroundTransparency > 0.99
	then
		local from, fov, started = camera.CFrame, camera.FieldOfView, os.clock()
		RunService:UnbindFromRenderStep(STEP)
		repeat
			local u = math.min((os.clock() - started) / seconds, 1)
			u = u * u * (3 - 2 * u)
			camera.CFrame = from:Lerp(saved.frame, u)
			camera.FieldOfView = fov + (saved.fov - fov) * u
			RunService.PreRender:Wait()
		until u >= 1 or player.Character ~= saved.character
	else
		scene:cover(1, DIP)
	end
end

local function supervise(options)
	local scene = setmetatable({
		name = options.name or "Scene",
		owned = {},
		threads = {},
		reduced = if options.reduced ~= nil then options.reduced else Settings.Reduced(),
	}, Scene)
	current = scene

	-- Load first, with the player still in control, so a slow asset costs nothing on screen.
	if options.prepare then
		local ready = false
		scene:spawn(function()
			options.prepare(scene)
			ready = true
		end)
		local limit = os.clock() + (options.prepareLimit or 1)
		while not ready and not scene.result and os.clock() < limit do
			task.wait()
		end
		if not ready then
			scene.problem = scene.problem or "not ready in time"
			scene:_finish("failed")
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not scene.result and (not humanoid or humanoid.Health <= 0) then
		scene:_finish("interrupted")
	end
	if not scene.result then
		local ok, problem = pcall(function()
			scene:own(humanoid.Died:Connect(function()
				scene:_finish("interrupted")
			end))
			scene:own(player.CharacterRemoving:Connect(function()
				scene:_finish("interrupted")
			end))
			take(scene, options, character)
			changed:Fire(scene.name)
			scene:spawn(function()
				options.run(scene)
				scene:_finish("finished")
			end)
		end)
		if not ok then
			scene.problem = problem
			scene:_finish("failed")
		end

		local skipAt, limit = os.clock() + (options.skipAt or 1), os.clock() + (options.limit or 60)
		local skip
		while not scene.result do
			local now = os.clock()
			if not skip and now >= skipAt then
				local gui
				gui, skip = buildSkip(scene)
				scene:own(gui)
				skip.Visible = true
				ContextActionService:BindActionAtPriority(SKIP, function(_, state)
					if state == Enum.UserInputState.Begin and not GuiService.MenuIsOpen then
						scene:_finish("skipped")
					end
					return Enum.ContextActionResult.Sink
				end, false, SKIP_PRIORITY, Enum.KeyCode.ButtonB)
				scene:own(function()
					ContextActionService:UnbindAction(SKIP)
				end)
			end
			if now > limit then
				scene.problem = "overran its limit"
				scene:_finish("failed")
			end
			RunService.PreRender:Wait()
		end
	end

	cancelThreads(scene)
	if scene.saved then
		pcall(returnView, scene, options)
	end
	releaseAll(scene)
	local result = scene.result
	if result == "failed" then
		warn(string.format("[Cinematic] %s failed: %s", scene.name, tostring(scene.problem)))
	end
	local gui = scene.gui
	if gui then
		-- Control is already back; only the bars and any black are left to clear.
		local quick = TweenInfo.new(0.22, Enum.EasingStyle.Quad)
		TweenService:Create(scene.black, quick, { BackgroundTransparency = 1 }):Play()
		for _, item in scene.bars or {} do
			TweenService:Create(item, quick, { Size = UDim2.fromScale(1, 0) }):Play()
		end
		gui.Shield:Destroy()
		task.delay(0.25, gui.Destroy, gui)
		changed:Fire(nil)
	end
	current = nil
	return result, scene.problem
end

function Director.Play(options)
	if current then
		return "busy"
	end
	-- Supervised on its own thread: a caller that is cancelled mid-scene cannot strand the player.
	local done, result, problem = false, nil, nil
	task.spawn(function()
		local ok, a, b = pcall(supervise, options)
		if not ok then
			warn("[Cinematic] " .. tostring(a))
			local scene = current
			current = nil
			if scene then
				cancelThreads(scene)
				releaseAll(scene)
				if scene.gui then
					scene.gui:Destroy()
				end
			end
			a, b = "failed", a
		end
		result, problem, done = a, b, true
	end)
	while not done do
		task.wait()
	end
	return result, problem
end

return Director
