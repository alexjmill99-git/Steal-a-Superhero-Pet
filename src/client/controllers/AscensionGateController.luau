--!strict
-- The Ascension Gate's two physical states (tools/world_zones/seal.py, World 1 zone 10).
--
-- ForwardGate in Regions.SealSpire.Court carries model AscensionSeal (the golden seal that closes
-- the arch) and model AscensionOpen (a radiant departure plane behind it, authored fully
-- transparent and non-colliding; each part's OpenTransparency attribute is its shown value).
-- When the local player's WorldComplete attribute is true (EncounterRewards: 10/10 distinct
-- guardian clears), this hides the seal and shows the departure plane for that player only. Plain
-- transparency changes: no collision, particles or server state change here. The gate keeps its
-- Reserved attribute, ReservedSeal and clearance barrier, so World 2 travel stays reserved.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Sound = require(script.Parent.Parent.feedback.Sound)
local AscensionGateController = {}

local player = Players.LocalPlayer
local pending = false

local function findGate(): Instance?
	local world = Workspace:FindFirstChild("WorldReview")
	local regions = world and world:FindFirstChild("Regions")
	local region = regions and regions:FindFirstChild("SealSpire")
	local court = region and region:FindFirstChild("Court")
	return court and court:FindFirstChild("ForwardGate")
end

local function apply()
	local gate = findGate()
	if not gate then
		return
	end
	local open = player:GetAttribute("WorldComplete") == true
	local sealed = gate:FindFirstChild("AscensionSeal")
	if sealed then
		for _, item in sealed:GetDescendants() do
			if item:IsA("BasePart") then
				-- The modifier leaves the authored Transparency untouched for the sealed state.
				item.LocalTransparencyModifier = if open then 1 else 0
			end
		end
	end
	local opened = gate:FindFirstChild("AscensionOpen")
	if opened then
		for _, item in opened:GetDescendants() do
			if item:IsA("BasePart") then
				local shown = item:GetAttribute("OpenTransparency")
				item.Transparency = if open and type(shown) == "number" then shown else 1
			end
		end
	end
end

local function schedule()
	if pending then
		return
	end
	pending = true
	task.defer(function()
		pending = false
		apply()
	end)
end

-- The court streams in and out as one atomic model; reapply whenever it (re)appears.
local function watchRegion(region: Instance)
	local function watchCourt(court: Instance)
		if court.Name == "Court" then
			court.DescendantAdded:Connect(schedule)
			schedule()
		end
	end
	region.ChildAdded:Connect(watchCourt)
	for _, child in region:GetChildren() do
		watchCourt(child)
	end
end

function AscensionGateController.Init() end

function AscensionGateController.Start()
	-- Profile load and streaming refreshes are silent. Only the local 9/10 → 10/10 edge rings.
	local prior = player:GetAttribute("WorldComplete")
	player:GetAttributeChangedSignal("WorldComplete"):Connect(function()
		local complete = player:GetAttribute("WorldComplete")
		if prior == false and complete == true then
			local gate = findGate()
			local origin = if gate and gate:IsA("Model") then gate:GetPivot().Position else nil
			Sound.Play("AscensionGate", { origin = origin })
		end
		prior = complete
		schedule()
	end)
	task.spawn(function()
		local world = Workspace:WaitForChild("WorldReview")
		local regions = world:WaitForChild("Regions")
		watchRegion(regions:WaitForChild("SealSpire"))
	end)
end

return AscensionGateController
