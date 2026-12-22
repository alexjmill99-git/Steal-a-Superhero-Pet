--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local Roles = require(script.Parent.PetRoleController)

local Kit = require(script.Parent.Parent.ui.HudKit)
local Shrine = {}
local TAG = "PetShrinePrompt"
local visuals: { [ProximityPrompt]: BillboardGui } = {}

local function hide(prompt: ProximityPrompt)
	local billboard = visuals[prompt]
	if billboard then
		billboard:Destroy()
		visuals[prompt] = nil
	end
end

local function show(prompt: ProximityPrompt)
	if not CollectionService:HasTag(prompt, TAG) then
		return
	end
	hide(prompt)
	local gui = Instance.new("BillboardGui")
	gui.Name = "ShrinePrompt"
	gui.Adornee = prompt.Parent
	gui.Size = UDim2.fromScale(5.4, 1.2)
	gui.MaxDistance = 36 -- proposal: world UI interaction-prompt camera cutoff.
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Active = true
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundColor3 = Color3.fromRGB(37, 47, 68)
	button.BackgroundTransparency = 0.1
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(246, 231, 199)
	button.TextScaled = true
	button.Text = Kit.promptLabel(prompt) .. "  ·  " .. prompt.ObjectText
	button.Selectable = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = button
	button.Activated:Connect(function()
		prompt:InputHoldBegin()
		prompt:InputHoldEnd()
	end)
	visuals[prompt] = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Shrine.Init() end

function Shrine.Start()
	ProximityPromptService.PromptShown:Connect(show)
	ProximityPromptService.PromptHidden:Connect(hide)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		for prompt, billboard in visuals do
			local button = billboard:FindFirstChildOfClass("TextButton")
			if button then
				button.Text = Kit.promptLabel(prompt) .. "  ·  " .. prompt.ObjectText
			end
		end
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		if instance:IsA("ProximityPrompt") then
			hide(instance)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if player == Players.LocalPlayer and CollectionService:HasTag(prompt, TAG) then
			Roles.Open("Pet Shrine")
		end
	end)
end

return Shrine
