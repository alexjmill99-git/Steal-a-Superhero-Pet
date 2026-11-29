--!strict
-- Hub offer displays: the limited pack showcases and the featured pet stand (tools/world_offers.py).
--
-- The authored model carries geometry, prices and empty art faces tagged "SpawnOffer". This
-- controller draws the giant wrapper and the sample cards through the shared pack and card
-- renderers, adds one inspect prompt per display, and swaps the featured headline to the live
-- count once the server publishes FeaturedCopiesLeft / FeaturedCopiesTotal on workspace.
--
-- Inspecting opens the Shop with player attribute ShopFocus = the display's OfferKey, so the shop
-- can bring that offer forward. Purchases, odds Details and stock reservation stay with the shop
-- and CommerceManager; a display never prompts a payment itself.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Card = require(script.Parent.Parent.ui.PetCard)
local Collection = require(script.Parent.Parent.ui.PetCollection)
local Portrait = require(script.Parent.Parent.ui.PetPortrait)
local Fixtures = require(script.Parent.Parent.ui.HudFixtures)
local Roles = require(script.Parent.PetRoleController)

local SpawnOfferController = {}
local player = Players.LocalPlayer

local TAG = "SpawnOffer"
local PROMPT_RANGE = 11 -- proposal: reach from the ramp in front of a display
local PROMPT_HOLD = 0
local LIMITED_INK = Color3.fromRGB(255, 225, 90) -- the featured card's "Limited" stamp (A 07:42)

type Display = { roots: { any }, prompt: ProximityPrompt?, connections: { RBXScriptConnection } }
local displays: { [Instance]: Display } = {}

local function canvas(gui: SurfaceGui): (number, number)
	local carrier = gui.Parent :: BasePart
	return carrier.Size.X * gui.PixelsPerStud, carrier.Size.Y * gui.PixelsPerStud
end

local function mount(display: Display, gui: Instance?, element: (number, number) -> any)
	if not gui or not gui:IsA("SurfaceGui") or not (gui.Parent :: Instance):IsA("BasePart") then
		return
	end
	local root = ReactRoblox.createRoot(gui)
	root:render(element(canvas(gui)))
	table.insert(display.roots, root)
end

-- Card.compact clamps its type to inventory sizes, which reads tiny on a giant world card. Lay the
-- card out at inventory height and scale it up, so the name and stats carry the reference's
-- proportions while text still rasterizes at the face's full density.
local CARD_LAYOUT_HEIGHT = 190

local function cardElement(id: string, extra: { [string]: any }?)
	local species = Collection.species[id]
	return function(w: number, h: number)
		local scale = math.max(1, h / CARD_LAYOUT_HEIGHT)
		local props = {
			id = id,
			x = 0,
			y = 0,
			w = w / scale,
			h = h / scale,
			level = 1,
			title = if species then species.name else id,
			left = if species then "$" .. Fixtures.short(species.rate) .. "/s" else nil,
			right = if species then "×" .. Fixtures.short(species.power) else nil,
		}
		for key, value in extra or {} do
			props[key] = value
		end
		return React.createElement("Frame", {
			Size = UDim2.fromOffset(w / scale, h / scale),
			BackgroundTransparency = 1,
		}, {
			Scale = React.createElement("UIScale", { Scale = scale }),
			Card = Card.compact(props),
		})
	end
end

local function stockText(): string?
	local left, total = workspace:GetAttribute("FeaturedCopiesLeft"), workspace:GetAttribute("FeaturedCopiesTotal")
	if type(left) ~= "number" or type(total) ~= "number" then
		return nil
	end
	return string.format("%d / %d LEFT", math.max(0, math.floor(left)), math.floor(total))
end

local function bind(model: Instance)
	if displays[model] or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	local kind, key = model:GetAttribute("OfferKind"), model:GetAttribute("OfferKey")
	if type(kind) ~= "string" or type(key) ~= "string" then
		return
	end
	local display: Display = { roots = {}, prompt = nil, connections = {} }
	displays[model] = display

	if kind == "limitedPack" then
		local board = model:FindFirstChild("PackBoard")
		mount(display, board and board:FindFirstChild("PackFace"), function(w, h)
			return React.createElement(Portrait, { id = "Pack", pack = key, x = 0, y = 0, w = w, h = h })
		end)
		local fan = model:FindFirstChild("CardFan")
		for _, sample in if fan then fan:GetChildren() else {} do
			local id = sample:GetAttribute("CardId")
			if type(id) == "string" then
				mount(display, sample:FindFirstChild("CardFace"), cardElement(id))
			end
		end
	elseif kind == "featured" then
		local face = model:FindFirstChild("FeaturedCard")
		local id = face and face:GetAttribute("CardId")
		if type(id) == "string" then
			mount(
				display,
				face:FindFirstChild("CardFace"),
				cardElement(id, { role = "Limited", roleColor = LIMITED_INK })
			)
		end
		local headline = model:FindFirstChild("Headline")
		local gui = headline and headline:FindFirstChildOfClass("BillboardGui")
		local stock = gui and gui:FindFirstChild("Stock")
		if stock and stock:IsA("TextLabel") then
			local fallback = stock.Text
			local function refresh()
				stock.Text = stockText() or fallback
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
		prompt.ActionText = "View offer"
		prompt.HoldDuration = PROMPT_HOLD
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = PROMPT_RANGE
		prompt.Triggered:Connect(function()
			player:SetAttribute("ShopFocus", key)
			Roles.Open("Shop")
		end)
		prompt.Parent = pedestal
		display.prompt = prompt
	end
end

local function unbind(model: Instance)
	local display = displays[model]
	if not display then
		return
	end
	displays[model] = nil
	for _, root in display.roots do
		root:unmount()
	end
	for _, connection in display.connections do
		connection:Disconnect()
	end
	if display.prompt then
		display.prompt:Destroy()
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
