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

local VendorController = {}
local player = Players.LocalPlayer

local COUNTERS = { TrailCounter = "Trails", AuraCounter = "Auras", SupplyCounter = "Potions" }
local PROMPT_RANGE = 12 -- proposal: reach from the counter's front step
local RING_HEIGHT = 8 -- proposal: feet within 8 studs above the ring count as standing on it

-- ── Counters ────────────────────────────────────────────────────────────────────────────────────

type Counter = { ring: BasePart, route: string, inside: boolean, prompt: ProximityPrompt }
local counters: { [Instance]: Counter } = {}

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
	prompt.Parent = if hull and hull:IsA("BasePart") then hull else ring
	counters[model] = { ring = ring, route = route, inside = false, prompt = prompt }
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			prompt:Destroy()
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
		return
	end
	for _, counter in counters do
		local inside = standingOn(counter.ring, root)
		if inside and not counter.inside and Roles.Snapshot().ready then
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
