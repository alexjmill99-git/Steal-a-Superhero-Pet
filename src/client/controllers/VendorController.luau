--!strict
-- Hub vendor counters.
--
-- Counters: stepping onto a counter's floor ring opens its shop once per visit, and a proximity
-- prompt reopens it (W1 stop 2: "step onto the bright ring at each open counter"). Trails, Auras and
-- the Supply counter open their HUD panels.
--
-- The equipped trail and aura on every avatar live in GearFx (layered Niagara elements).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GearFx = require(script.Parent.GearFx)
local Roles = require(script.Parent.PetRoleController)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local VfxPlayer = require(script.Parent.VfxPlayer)
local VfxTemplates = require(script.Parent.Parent.feedback.VfxTemplates)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)

local VendorController = {}
local player = Players.LocalPlayer

local COUNTERS = { TrailCounter = "Trails", AuraCounter = "Auras", SupplyCounter = "Potions" }
local PROMPT_RANGE = 12 -- proposal: reach from the counter's front step
local RING_HEIGHT = 8 -- proposal: feet within 8 studs above the ring count as standing on it

-- ── Counters ────────────────────────────────────────────────────────────────────────────────────

type Counter = {
	ring: BasePart,
	route: string,
	inside: boolean,
	prompt: ProximityPrompt,
	stock: TextLabel?,
	loop: any,
	quality: number?,
}
local counters: { [Instance]: Counter } = {}

local function stopRing(counter: Counter)
	if counter.loop then
		VfxTemplates.SetLooping(counter.loop, false)
		counter.loop:Stop()
		counter.loop = nil
	end
end

local function showRing(counter: Counter, root: BasePart)
	local ring = counter.ring
	local quality = Settings.Quality()
	if (root.Position - ring.Position).Magnitude > 55 then
		stopRing(counter)
		return
	end
	if counter.loop and counter.quality == quality then
		return
	end
	stopRing(counter)
	local handle = VfxPlayer.Play("FB_World_VendorRing", CFrame.new(ring.Position + Vector3.yAxis * 0.15), {
		manual = true,
		quality = quality,
		scale = math.max(ring.Size.X, ring.Size.Z) / 7,
	})
	if handle then
		for _, emitter in handle:Model():GetDescendants() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Color = ColorSequence.new(ring.Color)
			end
		end
		VfxTemplates.SetLooping(handle, true, quality)
		counter.loop, counter.quality = handle, quality
	end
end

local function stockSign(anchor: BasePart): TextLabel
	local sign = Instance.new("BillboardGui")
	sign.Name = "SupplyStock"
	sign.Size = UDim2.fromScale(7.5, 1.25)
	-- Hang the stock strip between the keeper's hair and the awning.
	sign.StudsOffsetWorldSpace = Vector3.new(0, anchor.Size.Y * 0.5 + 4.42, 0)
	sign.MaxDistance = 55
	sign.AlwaysOnTop = false
	sign.Adornee = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Availability"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(41, 24, 61)
	label.BackgroundTransparency = 0.1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 215, 100)
	label.TextStrokeTransparency = 0.25
	label.Text = ""
	label.Visible = false
	label.Parent = sign
	sign.Parent = anchor
	return label
end

local function updateStock(label: TextLabel)
	local view = Roles.Snapshot()
	if not view.ready then
		return
	end
	local remaining, total = 0, 0
	local now = math.floor(workspace:GetServerTimeNow())
	for _, tonic in Progression.Potions do
		remaining += Progression.PotionStock(view.potions, tonic.id, now)
		total += tonic.stock
	end
	local message = if remaining == 0 then "Sold out!" else ("LIMITED! %d/%d LEFT"):format(remaining, total)
	if label.Text ~= message then
		label.Text = message
	end
	label.Visible = true
end

local function bindCounter(model: Instance)
	local route = COUNTERS[model.Name]
	local ring = model:FindFirstChild("InteractionRing")
	if not route or counters[model] or not ring or not ring:IsA("BasePart") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VendorPrompt"
	prompt.ObjectText = route
	prompt.ActionText = "Browse"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.Triggered:Connect(function()
		Roles.Open(route)
	end)
	local hull = model:FindFirstChild("CounterHull")
	local anchor = if hull and hull:IsA("BasePart") then hull else ring
	prompt.Parent = anchor
	local stock = if route == "Potions" then stockSign(anchor) else nil
	local counter: Counter =
		{ ring = ring, route = route, inside = false, prompt = prompt, stock = stock, loop = nil, quality = nil }
	counters[model] = counter
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			prompt:Destroy()
			stopRing(counter)
			if stock and stock.Parent then
				stock.Parent:Destroy()
			end
			counters[model] = nil
		end
	end)
end

local function scanCounters()
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	local court = hub and hub:FindFirstChild("VendorCourt")
	if court then
		for _, model in court:GetChildren() do
			bindCounter(model)
		end
	end
end

local function standingOn(ring: BasePart, root: BasePart): boolean
	local p = ring.CFrame:PointToObjectSpace(root.Position)
	local radius = math.max(ring.Size.X, ring.Size.Z) / 2
	return Vector2.new(p.X, p.Z).Magnitude <= radius and p.Y > -2 and p.Y < RING_HEIGHT
end

local function stepCounters()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		for _, counter in counters do
			stopRing(counter)
		end
		return
	end
	for _, counter in counters do
		showRing(counter, root)
		if counter.stock then
			updateStock(counter.stock)
		end
		local inside = standingOn(counter.ring, root)
		if inside and not counter.inside and Roles.Snapshot().ready and game:GetService("ProximityPromptService").Enabled then
			Sound.Play("VendorEnter", { origin = counter.ring.Position })
			Roles.Open(counter.route)
		end
		counter.inside = inside
	end
end

function VendorController.Init() end

function VendorController.Start()
	scanCounters()
	workspace.DescendantAdded:Connect(function(instance)
		if COUNTERS[instance.Name] then
			task.defer(bindCounter, instance)
		elseif instance.Name == "InteractionRing" and instance.Parent then
			task.defer(bindCounter, instance.Parent)
		end
	end)
	GearFx.Start()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.15 then
			elapsed = 0
			stepCounters()
		end
	end)
end

return VendorController
