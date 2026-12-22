--!nonstrict

-- Flights presenter (build/phases/15a §3, catalog L6 / P7 / P8 / P9 / P10). Routed by
-- FeedbackDirector for Banked, Placed and Evolved. The server has already applied every result;
-- this module only presents it.
--
--   L6  Banked   N pack sprites swoosh from the tracker to the Pets nav button (0.5 s each, 0.25–0.3 s
--               apart). Each arrival plays BankArrival (pitch climbs in Sound), fires
--               Store "flight" { phase = "arrive", target, index, total } and keeps a brass
--               "+N PACKS!" label beside the button for ~1 s with a bobbing side arrow for ~2 s.
--   P7/P8 Placed  PlacementLand VFX and PenPlace at each pen pad (0.06 s apart for AssignBest);
--               the pet rises onto its pedestal in PetController. The info toast is the server Notice.
--   P9/P10 Evolved  triple ascending FusionConfirm and an in-place tile update (Store "flight"
--               { phase = "evolve" }); EvolveBurst flag adds the burst VFX and a "banner" event.
--
-- Public: Flights.Present(receipt), Flights.ToControl(fromWorldPosition, controlName, opts),
-- Flights.ControlCenter(controlName) → Vector2? (viewport space), Flights.DebugState().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)
local Sound = require(script.Parent.Sound)
local Store = require(script.Parent.Store)

local Flights = {}

local POOL_CAP = 12
local FLIGHT_TIME = 0.5
local STAGGER = 0.28
local LABEL_HOLD = 1.0
local ARROW_HOLD = 2.0
local PLACE_STAGGER = 0.06
local PACK_SIZE = Vector2.new(30, 44)

local client = script.Parent.Parent
local colors = Contract.Colors

local gui, root
local sprites = {} -- free list of ImageLabels
local active = {} -- oldest first
local labels = {} -- [control] = { total, shownAt, visibleUntil, arrowUntil, frame, text, arrow }
local connection
local counts = { launched = 0, arrived = 0, snapped = 0, placed = 0, evolved = 0, banked = 0 }
local lastControl

local function safeRequire(container: Instance, name: string)
	local module = container:FindFirstChild(name)
	if not module then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok then result else nil
end

local function packImage(): string
	local foil = safeRequire(client:FindFirstChild("ui") or client, "DispatchFoil")
	return foil and foil.body or ""
end

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	gui = Instance.new("ScreenGui")
	gui.Name = "FeedbackFlights"
	gui.DisplayOrder = 7
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Active = false
	root.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	table.clear(sprites)
	table.clear(labels)
end

-- ── Control lookup ─────────────────────────────────────────────────────────────────────────────

local controlCache = {} -- [name] = GuiObject

-- The nav button is a descendant named after the route ("Pets") under ExpeditionHUD. Binder tabs
-- share the name, so prefer the one that carries the nav "Art" layer.
local function findControl(name: string): GuiObject?
	local cached = controlCache[name]
	if cached and cached:IsDescendantOf(game) and cached.AbsoluteSize.X > 0 then
		return cached
	end
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("ExpeditionHUD")
	if not hud then
		return nil
	end
	local best
	for _, object in hud:GetDescendants() do
		if object.Name == name and object:IsA("GuiButton") and object.AbsoluteSize.X > 0 then
			if object:FindFirstChild("Art") then
				best = object
				break
			end
			best = best or object
		end
	end
	controlCache[name] = best
	return best
end

-- Viewport-space centre of the control, or nil when the HUD is not up.
function Flights.ControlCenter(controlName: string): Vector2?
	local control = findControl(controlName)
	if not control then
		return nil
	end
	return control.AbsolutePosition + control.AbsoluteSize / 2
end

local function reduced(): boolean
	return Settings.Reduced()
end

local function viewport(): Vector2
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 720)
end

local function avatarPoint(): Vector2
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	if camera and part then
		local point, onScreen = camera:WorldToViewportPoint(part.Position)
		if onScreen and point.Z > 0 then
			return Vector2.new(point.X, point.Y)
		end
	end
	local size = viewport()
	return Vector2.new(size.X * 0.5, size.Y * 0.72)
end

local function worldPoint(position: Vector3?): Vector2
	local camera = workspace.CurrentCamera
	if camera and position then
		local point, onScreen = camera:WorldToViewportPoint(position)
		if onScreen and point.Z > 0 then
			return Vector2.new(point.X, point.Y)
		end
	end
	return avatarPoint()
end

-- ── Sprites ────────────────────────────────────────────────────────────────────────────────────

local function acquireSprite(image: string, offset: Vector2?, rect: Vector2?)
	local sprite = table.remove(sprites)
	if not sprite then
		sprite = Instance.new("ImageLabel")
		sprite.Name = "FlightPack"
		sprite.BackgroundTransparency = 1
		sprite.AnchorPoint = Vector2.new(0.5, 0.5)
		sprite.ZIndex = 5
	end
	sprite.Image = image
	sprite.ImageRectOffset = offset or Vector2.zero
	sprite.ImageRectSize = rect or Vector2.zero
	sprite.ImageTransparency = 0
	sprite.Rotation = 0
	sprite.Size = UDim2.fromOffset(PACK_SIZE.X, PACK_SIZE.Y)
	sprite.Parent = root
	return sprite
end

local function releaseSprite(sprite)
	sprite.Parent = nil
	table.insert(sprites, sprite)
end

-- ── Label and arrow ────────────────────────────────────────────────────────────────────────────

local function labelFor(control: string)
	local state = labels[control]
	if state and state.frame.Parent then
		return state
	end
	local frame = Instance.new("Frame")
	frame.Name = "Flag_" .. control
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(190, 40)
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Visible = false
	frame.ZIndex = 6
	frame.Parent = root
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromOffset(24, 40)
	arrow.Font = Enum.Font.GothamBlack
	arrow.Text = "◀"
	arrow.TextSize = 24
	arrow.TextColor3 = colors.Warning
	arrow.ZIndex = 6
	local arrowStroke = Instance.new("UIStroke")
	arrowStroke.Color = colors.Ink
	arrowStroke.Thickness = 2
	arrowStroke.Parent = arrow
	arrow.Parent = frame
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(28, 0)
	text.Size = UDim2.new(1, -28, 1, 0)
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 24
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextColor3 = colors.Brass
	text.ZIndex = 6
	local stroke = Instance.new("UIStroke")
	stroke.Color = colors.Ink
	stroke.Thickness = 3
	stroke.Parent = text
	text.Parent = frame
	state = {
		total = 0,
		shownAt = 0,
		visibleUntil = nil,
		arrowUntil = nil,
		frame = frame,
		text = text,
		arrow = arrow,
		stroke = stroke,
	}
	labels[control] = state
	return state
end

local function labelAlive(state, now: number): boolean
	return (state.visibleUntil ~= nil and now < state.visibleUntil)
		or (state.arrowUntil ~= nil and now < state.arrowUntil)
end

local function updateLabels(now: number, origin: Vector2)
	for control, state in labels do
		local button = if state.visibleUntil then findControl(control) else nil
		if not button or not labelAlive(state, now) then
			state.frame.Visible = false
			if state.visibleUntil and not labelAlive(state, now) then
				state.total = 0
				state.visibleUntil, state.arrowUntil = nil, nil
			end
		else
			local center = button.AbsolutePosition + button.AbsoluteSize / 2
			local edge = button.AbsolutePosition.X + button.AbsoluteSize.X
			-- Slide out from behind the button over 0.2 s, hold, then fade over the last 0.25 s.
			local age = now - state.shownAt
			local slide = 1 - (1 - math.clamp(age / 0.2, 0, 1)) ^ 3
			local textLive = now < state.visibleUntil
			local fade = math.clamp((now - (state.visibleUntil - 0.25)) / 0.25, 0, 1)
			local bob = if reduced() then 5 else 5 + 5 * math.sin(age * math.pi * 2)
			state.frame.Visible = true
			state.frame.Position = UDim2.fromOffset(edge - origin.X + 6 - 22 * (1 - slide), center.Y - origin.Y)
			state.arrow.Position = UDim2.fromOffset(bob, 0)
			state.arrow.Visible = now < state.arrowUntil
			state.text.Visible = textLive
			local alpha = math.max(1 - slide, fade)
			state.text.TextTransparency = alpha
			state.stroke.Transparency = alpha
		end
	end
end

-- ── Flight loop ────────────────────────────────────────────────────────────────────────────────

local function finish(flight, snapped: boolean?)
	local index = table.find(active, flight)
	if index then
		table.remove(active, index)
	end
	if flight.sprite then
		releaseSprite(flight.sprite)
		flight.sprite = nil
	end
	if flight.done then
		return
	end
	flight.done = true
	counts.arrived += 1
	if snapped then
		counts.snapped += 1
	end
	if flight.sound ~= false then
		Sound.Play("BankArrival")
	end
	Store.Fire("flight", { phase = "arrive", target = flight.control, index = flight.index, total = flight.total })
	local state = labels[flight.control]
	if state and flight.label then
		local now = os.clock()
		if not (state.visibleUntil and now < state.visibleUntil) then
			state.shownAt = now
		end
		state.visibleUntil = now + LABEL_HOLD + 0.25
		state.arrowUntil = now + ARROW_HOLD
		state.text.Text = flight.label(state.total)
	end
	if flight.onArrive then
		pcall(flight.onArrive, flight.index, flight.total)
	end
end

local function step()
	local now = os.clock()
	if #active == 0 then
		local anyLabel = false
		for _, state in labels do
			if state.visibleUntil then
				anyLabel = true
			end
		end
		if not anyLabel and connection then
			connection:Disconnect()
			connection = nil
		end
	end
	if not root then
		return
	end
	local origin = root.AbsolutePosition
	local calm = reduced()
	for _, flight in table.clone(active) do
		local t = (now - flight.startAt) / flight.duration
		if t >= 1 then
			finish(flight)
		elseif t < 0 then
			flight.sprite.Visible = false
		else
			local target = Flights.ControlCenter(flight.control) or flight.fallback
			local from = flight.from
			local mid = from:Lerp(target, 0.5) + Vector2.new(0, if calm then 0 else -70)
			local eased = t * t * (3 - 2 * t)
			local a = from:Lerp(mid, eased)
			local b = mid:Lerp(target, eased)
			local position = a:Lerp(b, eased) - origin
			local sprite = flight.sprite
			sprite.Visible = true
			sprite.Position = UDim2.fromOffset(position.X, position.Y)
			local size = if calm then 1 else 1.15 - 0.45 * eased
			if flight.control == "Wallet" then
				if not calm then
					local angle = flight.index * 2.4
					sprite.Position += UDim2.fromOffset(math.cos(angle) * math.sin(t * math.pi) * 74, math.sin(angle) * math.sin(t * math.pi) * 62)
				end
				sprite.Size = UDim2.fromOffset(34 * size, 34 * size)
			else
				sprite.Size = UDim2.fromOffset(PACK_SIZE.X * size, PACK_SIZE.Y * size)
			end
			sprite.Rotation = if calm then 0 else flight.spin * eased
			sprite.ImageTransparency = math.clamp((t - 0.85) / 0.15, 0, 1) * 0.6
		end
	end
	updateLabels(now, origin)
end

local function ensureLoop()
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

-- Launch `opts.count` sprites from a world position (or the avatar) to the named HUD control.
-- opts: count, image, duration, stagger, label (function(total) → text) , sound (false to mute),
-- onArrive(index, total). Returns the number launched.
function Flights.ToControl(fromWorldPosition: Vector3?, controlName: string, opts)
	opts = opts or {}
	ensureGui()
	local count = math.clamp(math.floor(tonumber(opts.count) or 1), 1, POOL_CAP)
	local duration = opts.duration or FLIGHT_TIME
	local stagger = opts.stagger
	if stagger == nil then
		stagger = if count > 1 then math.min(STAGGER, 1.2 / (count - 1)) else 0
	end
	local image = opts.image or packImage()
	local from = opts.from or worldPoint(fromWorldPosition)
	local size = viewport()
	local fallback = Vector2.new(size.X * 0.07, size.Y * 0.5)
	if opts.label then
		local state = labelFor(controlName)
		if not (state.visibleUntil and os.clock() < state.visibleUntil) then
			state.total = 0
		end
		state.total += tonumber(opts.total) or count
	end
	local now = os.clock()
	for index = 1, count do
		while #active >= POOL_CAP do
			finish(active[1], true) -- over the cap: the oldest snaps to its destination
		end
		local flight = {
			control = controlName,
			from = from + Vector2.new((index - (count + 1) / 2) * 6, 0),
			fallback = fallback,
			startAt = now + (index - 1) * stagger,
			duration = duration,
			index = index,
			total = count,
			spin = (if index % 2 == 0 then -1 else 1) * 160,
			label = opts.label,
			sound = opts.sound,
			onArrive = opts.onArrive,
			sprite = acquireSprite(image, opts.offset, opts.rect),
		}
		flight.sprite.Visible = false
		table.insert(active, flight)
		counts.launched += 1
	end
	lastControl = controlName
	ensureLoop()
	return count
end

-- ── Presenters ─────────────────────────────────────────────────────────────────────────────────

local function packsLabel(total: number): string
	return if total == 1 then "+1 PACK!" else ("+%d PACKS!"):format(total)
end

local function petController()
	return safeRequire(client:FindFirstChild("controllers") or client, "PetController")
end

local function vfxPlayer()
	return safeRequire(client:FindFirstChild("controllers") or client, "VfxPlayer")
end

local function padCFrame(slot: number): CFrame?
	local controller = petController()
	if controller and controller.PenSlotCFrame then
		local ok, result = pcall(controller.PenSlotCFrame, slot)
		if ok then
			return result
		end
	end
	return nil
end

local function playVfx(name: string, cframe: CFrame)
	local player = vfxPlayer()
	if player and player.Play then
		pcall(player.Play, name, cframe, { quality = Settings.Quality() })
	end
end

local function presentBanked(receipt)
	counts.banked += 1
	local count = math.max(1, math.floor(tonumber(receipt.count) or 1))
	local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("ExpeditionHUD")
	local tracker = hud and hud:FindFirstChild("PackTracker", true)
	local wrapper = tracker and tracker:FindFirstChild("Wrapper")
	local from = wrapper and wrapper.AbsolutePosition + wrapper.AbsoluteSize / 2
	Store.Fire("flight", { phase = "bankLaunch", target = "PackTracker", hold = 1 + math.min(1.2, (count - 1) * STAGGER) })
	Flights.ToControl(nil, "Pets", {
		from = from,
		count = count,
		total = count,
		label = packsLabel,
		onArrive = function(index, total)
			if index == total then
				Sound.Play("BankSeal")
			end
		end,
	})
end

local function presentPlaced(receipt)
	local places = receipt.places
	if type(places) ~= "table" then
		return
	end
	local best = receipt.best == true
	local ordered = table.clone(places)
	table.sort(ordered, function(a, b)
		return (a.place or 0) < (b.place or 0)
	end)
	local controller = petController()
	for index, entry in ordered do
		local delay = if best then (index - 1) * PLACE_STAGGER else 0
		task.delay(delay, function()
			counts.placed += 1
			if controller and controller.NoteRise and type(entry.species) == "string" then
				pcall(controller.NoteRise, entry.species)
			end
			local pad = padCFrame(tonumber(entry.place) or 0)
			if not pad then
				local character = Players.LocalPlayer.Character
				local part = character and character:FindFirstChild("HumanoidRootPart")
				pad = part and CFrame.new(part.Position - Vector3.new(0, 2.5, 0))
			end
			if index == 1 then
				-- One soft foundation per receipt, leaving the rising PenPlace streak intact.
				Sound.Play("PlacementThunk", { origin = pad and pad.Position, volume = 0.4 })
			end
			if pad then
				playVfx("FB_Collection_PlacementLand", pad)
				Sound.Play("PenPlace", { origin = pad.Position })
			else
				Sound.Play("PenPlace")
			end
		end)
	end
end

local function presentEvolved(receipt)
	counts.evolved += 1
	local species = receipt.species
	-- The server selects one featured row for the entire committed batch.
	Sound.Play("EvolveBurst")
	-- In-place tile update: the binder blinks the tile and refills it from the snapshot.
	Store.Fire("flight", {
		phase = "evolve",
		species = species,
		fromLevel = receipt.fromLevel,
		toLevel = receipt.toLevel,
		all = receipt.all,
	})
	if Flags.Get("EvolveBurst") then
		local cframe
		local slot = type(species) == "string" and Players.LocalPlayer:GetAttribute("PenSlot" .. species)
		if type(slot) == "number" and slot > 0 then
			local pad = padCFrame(slot)
			cframe = pad and pad + Vector3.new(0, 1.6, 0)
		end
		if not cframe then
			local character = Players.LocalPlayer.Character
			local part = character and character:FindFirstChild("HumanoidRootPart")
			cframe = part and part.CFrame
		end
		if cframe then
			playVfx("FB_Collection_EvolveBurst", cframe)
		end
		Store.Fire("banner", { kind = "EvolveBurst", species = species })
	end
end

function Flights.Present(receipt)
	local kind = receipt.kind
	if kind == "Banked" then
		-- The server banks just before the return teleport; give that Teleport receipt a moment
		-- to start the wash, then fly the packs once the frame has cleared.
		task.delay(0.12, function()
			local ok, ScreenFx = pcall(require, script.Parent:FindFirstChild("ScreenFx"))
			local wait = if ok and ScreenFx and ScreenFx.WashEndsAt then ScreenFx.WashEndsAt() - os.clock() else 0
			if wait > 0 then
				task.wait(wait)
			end
			presentBanked(receipt)
		end)
	elseif kind == "Placed" then
		presentPlaced(receipt)
	elseif kind == "Evolved" then
		presentEvolved(receipt)
	end
end

function Flights.DebugState()
	local labelState = {}
	for control, state in labels do
		labelState[control] = {
			total = state.total,
			text = state.text.Text,
			visible = state.frame.Visible,
			arrow = state.arrow.Visible,
		}
	end
	return {
		active = #active,
		pooled = #sprites,
		cap = POOL_CAP,
		counts = table.clone(counts),
		lastControl = lastControl,
		petsButtonFound = findControl("Pets") ~= nil,
		labels = labelState,
	}
end

return Flights
