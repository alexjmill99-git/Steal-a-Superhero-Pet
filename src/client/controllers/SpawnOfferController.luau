--!strict
-- Hub offer displays: the limited pack showcases and the featured pet stand (tools/world_offers.py).
--
-- The authored model carries geometry, prices and empty art faces tagged "SpawnOffer". This
-- controller draws the giant wrapper and the sample cards through the shared pack and card
-- renderers, adds one purchase prompt per display, and swaps the featured headline to the live
-- count once the server publishes FeaturedCopiesLeft / FeaturedCopiesTotal on workspace.
--
-- The plate and prompt both request the exact displayed SKU. The server
-- checks eligibility, price band, current odds, ownership and stock.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local OfferStage = require(script.Parent.OfferStage)
local Roles = require(script.Parent.PetRoleController)
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Offers = require(ReplicatedStorage.Shared.Products).Shop
local Toasts = require(script.Parent.Parent.feedback.Toasts)

local SpawnOfferController = {}
local player = Players.LocalPlayer

local TAG = "SpawnOffer"
local PROMPT_RANGE = 10 -- from the nearest edge of the stand
local PLATE_REACH = 200 -- live only while the prompt shows, see bindPlate
local PROMPT_HOLD = 0

type Display = { stage: any, prompt: ProximityPrompt?, connections: { RBXScriptConnection }, plateClick: ClickDetector? }
local displays: { [Instance]: Display } = {}

-- Physical pack boards, sample cards and card stands that the floating stage replaces (owner, 22 Dec 2026).
-- The base, price plate, title and live stock headline stay.
local REPLACED = {
	"PackBoard", "CrimpTop", "CrimpBottom", "PackRays", "CardFan", "Riser", "RiserCap",
	"FeaturedCard", "CardBack", "CardRail", "CardRays",
}
local function clearStand(model: Instance)
	for _, name in REPLACED do
		local piece = model:FindFirstChild(name)
		if piece then
			piece:Destroy()
		end
	end
end

local function raise(model: Instance, name: string, height: number)
	local sign, pedestal = model:FindFirstChild(name), model:FindFirstChild("Pedestal")
	if sign and sign:IsA("BasePart") and pedestal and pedestal:IsA("BasePart") then
		sign.CFrame = pedestal.CFrame * CFrame.new(0, height, 2.2)
	end
end

-- Match the storefront lettering beside the stalls: heavy, outlined and readable on snow.
local function restyle(model: Instance, name: string, tones: { [string]: string })
	local sign = model:FindFirstChild(name)
	for textName, tone in tones do
		local text = sign and sign:FindFirstChild(textName, true)
		if text and text:IsA("TextLabel") then
			text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
			text.TextColor3 = Color3.fromHex(tone)
			text.TextStrokeTransparency = 1
			local stroke = text:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
			stroke.Color, stroke.Thickness = Color3.fromHex("101426"), 3
			stroke.LineJoinMode = Enum.LineJoinMode.Round
			stroke.Parent = text
			local gui = text:FindFirstAncestorOfClass("BillboardGui")
			if gui then
				gui.Brightness = 1.7
				-- In front of the pet's aura, never behind its smoke.
				gui.StudsOffset = Vector3.new(0, 0, 5)
			end
		end
	end
end

local function stockText(): string?
	local left, total = workspace:GetAttribute("FeaturedCopiesLeft"), workspace:GetAttribute("FeaturedCopiesTotal")
	if type(left) ~= "number" or type(total) ~= "number" then
		return nil
	end
	return string.format("%d / %d LEFT", math.max(0, math.floor(left)), math.floor(total))
end

-- Paint the proximity hint on the physical price plate. The entire face is the
-- mouse/touch target; keyboard and gamepad still run through the same prompt.
local function bindPlate(model: Model, display: Display, prompt: ProximityPrompt)
	local folder = model:FindFirstChild("BuyCapsule")
	local face = folder and folder:FindFirstChild("BuyPlate")
	if not (face and face:IsA("BasePart")) then
		return
	end

	local inRange = false
	local click = Instance.new("ClickDetector")
	click.Name = "BuyPrice"
	-- The prompt shows from every side of the stand, farther from the plate than a front-only range reached.
	-- The prompt's own range decides who may tap: the plate is live exactly while the prompt shows.
	click.MaxActivationDistance = 0
	click.Parent = face
	display.plateClick = click
	table.insert(display.connections, click.MouseClick:Connect(function()
		if inRange and game:GetService("ProximityPromptService").Enabled then
			prompt:InputHoldBegin()
			prompt:InputHoldEnd()
		end
	end))
	-- The prompt uses the standard pop-up, so the key or tap button shows as soon as a player walks up.
	table.insert(display.connections, prompt.PromptShown:Connect(function()
		inRange = true
		click.MaxActivationDistance = PLATE_REACH
	end))
	table.insert(display.connections, prompt.PromptHidden:Connect(function()
		inRange = false
		click.MaxActivationDistance = 0
	end))
end

local function bind(model: Instance)
	if displays[model] or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	local kind, key = model:GetAttribute("OfferKind"), model:GetAttribute("OfferKey")
	if type(kind) ~= "string" or type(key) ~= "string" then
		return
	end
	local display: Display = { stage = nil, prompt = nil, connections = {} }
	displays[model] = display

	if kind == "limitedPack" then
		clearStand(model)
		raise(model, "PackTitle", 18)
		restyle(model, "PackTitle", { Title = "FFE27A" })
		-- Follow the live odds table, common pull first, so the teaser builds to the rarest pet.
		local pack = Catalog.Packs[key]
		if not pack then
			return
		end
		local pulls = table.clone(pack.odds)
		table.sort(pulls, function(a, b)
			return if a.chance == b.chance then a.id < b.id else a.chance > b.chance
		end)
		local ids = {}
		for _, pull in pulls do
			table.insert(ids, pull.id)
		end
		display.stage = OfferStage.Pack(model, key, ids)
	elseif kind == "featured" then
		clearStand(model)
		raise(model, "Headline", 13.2)
		restyle(model, "Headline", { Limited = "FFD53D", Stock = "FFFFFF" })
		display.stage = OfferStage.Solo(model, key, key, function()
			return stockText() or "Limited"
		end)
		local headline = model:FindFirstChild("Headline")
		local gui = headline and headline:FindFirstChildOfClass("BillboardGui")
		local stock = gui and gui:FindFirstChild("Stock")
		if stock and stock:IsA("TextLabel") then
			local fallback = stock.Text
			local function refresh()
				stock.Text = stockText() or fallback
				display.stage:Refresh()
			end
			refresh()
			table.insert(
				display.connections,
				workspace:GetAttributeChangedSignal("FeaturedCopiesLeft"):Connect(refresh)
			)
			table.insert(
				display.connections,
				workspace:GetAttributeChangedSignal("FeaturedCopiesTotal"):Connect(refresh)
			)
		end
	end

	local pedestal = model:FindFirstChild("Pedestal")
	if pedestal and pedestal:IsA("BasePart") then
		local title = model:GetAttribute("OfferTitle")
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "OfferPrompt"
		prompt.ObjectText = if type(title) == "string" then title else key
		local sku = if kind == "limitedPack" then "pack/" .. key .. "/1" else "edition/" .. key
		local offer = Offers[sku]
		prompt.ActionText = if offer then "Buy · R$ " .. offer.price else "Unavailable"
		prompt.HoldDuration = PROMPT_HOLD
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = PROMPT_RANGE
		prompt.UIOffset = Vector2.new(0, -58) -- under the plate, so the pop-up never covers the price
		prompt.Triggered:Connect(function()
			if not game:GetService("ProximityPromptService").Enabled then
				return
			end
			if not offer or offer.offSale or offer.blocked or offer.price ~= model:GetAttribute("OfferPrice") then
				Toasts.Push("warning", "This display is unavailable.")
				return
			end
			Roles.Checkout({ kind = "shop", key = sku, luck = Catalog.Luck(player) })
		end)
		bindPlate(model, display, prompt)
		-- Pop up on the rim nearest the player (OfferStage slides this point), so it shows from any side.
		local lip = Instance.new("Attachment")
		lip.Name = "OfferPromptPoint"
		lip.Position = Vector3.new(0, 0.6, -pedestal.Size.Z / 2)
		lip.Parent = pedestal
		if display.stage then
			display.stage.promptPoint = lip
		end
		prompt.Parent = lip
		display.prompt = prompt
	end
end

local function unbind(model: Instance)
	local display = displays[model]
	if not display then
		return
	end
	displays[model] = nil
	if display.stage then
		display.stage:Destroy()
	end
	for _, connection in display.connections do
		connection:Disconnect()
	end
	if display.plateClick then
		-- Price input is independent of the sample cards.
		display.plateClick:Destroy()
	end
	if display.prompt then
		display.prompt.Parent:Destroy() -- the rim point carries the prompt
	end
end

function SpawnOfferController.Init() end

function SpawnOfferController.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unbind)
	for _, model in CollectionService:GetTagged(TAG) do
		task.spawn(bind, model)
	end
end

return SpawnOfferController
