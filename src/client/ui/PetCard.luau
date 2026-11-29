local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local TextService = game:GetService("TextService")
local React = require(ReplicatedStorage.Packages.React)
local Sheets = require(ReplicatedStorage.Shared.Pets.StarterSheets)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local K = require(script.Parent.HudKit)
local Collection = require(script.Parent.PetCollection)
local Ability = require(script.Parent.PetCardAbility)
local Holo = require(script.Parent.PetHolo)
local Textures = require(script.Parent.PackTextures)
local Portrait = require(script.Parent.PetPortrait)
local ShopCardFinish = require(script.Parent.ShopCardFinish)

local e = React.createElement
local scale = UDim2.fromScale
local white = Color3.new(1, 1, 1)
local Card = { aspect = Holo.aspect, packAspect = Holo.packAspect, unlockDuration = 1.15 }
local player = Players.LocalPlayer
local warming = false

function Card.fit(maxW, maxH, aspect)
	aspect = aspect or Card.aspect
	local h = math.max(1, math.min(maxW / aspect, maxH))
	return h * aspect, h
end

function Card.preloadUnlocks()
	if warming then
		return
	end
	warming = true
	task.spawn(function()
		local atlases = {}
		for _, pet in Starters.ById do
			for _, move in pet.Moves do
				local uri = Sheets[move.id]
				if move.level > 1 and uri then
					local atlas = Instance.new("ImageLabel")
					atlas.Image = uri
					table.insert(atlases, atlas)
				end
			end
		end
		local ok = pcall(ContentProvider.PreloadAsync, ContentProvider, atlases)
		for _, atlas in atlases do
			atlas:Destroy()
		end
		warming = ok
	end)
end

local function Unlock(p)
	local ref = React.useRef(nil)
	React.useEffect(function()
		local image = ref.current
		local connection
		local function update()
			local age = os.clock() - p.unlock.started
			local progress = math.clamp(age / Card.unlockDuration, 0, 1)
			if progress >= 1 then
				image.Visible = false
				if connection then
					connection:Disconnect()
				end
				return
			end
			local reduced = GuiService.ReducedMotionEnabled
				or player:GetAttribute("ReducedEffects") == true
				or player:GetAttribute("EffectsQuality") == "Low"
			local frame = if reduced then 6 else math.min(15, math.floor(progress * 16))
			image.ImageRectOffset = Vector2.new(frame % 4 * 256, math.floor(frame / 4) * 256)
			image.ImageTransparency = if reduced then 0.30 + 0.70 * progress else 0.16
			image.Visible = true
		end
		update()
		if image.Visible then
			connection = RunService.RenderStepped:Connect(update)
		end
		return function()
			if connection then
				connection:Disconnect()
			end
		end
	end, { p.unlock })

	return e("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = scale(0.5, 0.44),
		Size = scale(0.97, 0.97 * Card.aspect),
		BackgroundTransparency = 1,
		Image = Sheets[p.unlock.move.id],
		ImageRectSize = Vector2.new(256, 256),
		Visible = false,
		ZIndex = 4,
		ref = ref,
	})
end

function Card.face(p, labels)
	local pet = Collection.species[p.id]
	local rarity = p.rarity or (pet and pet.rarity)
	local rim = if p.selected then white else Color3.fromHex(Collection.rims[rarity] or "52657B")
	local hue = if pet and not p.locked then Color3.fromHex(pet.color) else K.colors.Deep
	local illustration, _, _, painted = Holo.front(p.id)
	local hasHolo = not p.locked and illustration ~= nil
	local finished = p.shopFinish and painted and not p.locked
	local silhouette, offset, rect
	if p.locked then
		local index = Holo.index(p.id)
		if index then
			silhouette, offset, rect = Textures.silhouette(index)
		end
	end
	local children = {
		Corner = K.corner(8),
		Aspect = if not p.pack then e("UIAspectRatioConstraint", { AspectRatio = Card.aspect }) else nil,
		Rim = K.stroke(rim, if p.selected then 3 else 2),
		Tint = e("UIGradient", { Rotation = 90, Color = ColorSequence.new(hue, K.ink) }),
		Artwork = if p.locked
			then e("ImageLabel", {
				Position = scale(0.05, 0.13), Size = scale(0.9, 0.76), BackgroundTransparency = 1,
				Image = silhouette, ImageRectOffset = offset, ImageRectSize = rect,
				ImageColor3 = Color3.fromRGB(109, 128, 151), ScaleType = Enum.ScaleType.Fit, ZIndex = 3,
			})
			else e(Portrait, {
				id = p.id,
				x = 0,
				y = 0,
				w = p.w,
				h = p.h,
				insideCard = true,
				shine = p.pack,
				tall = p.pack,
			}),
		Ability = if hasHolo
			then e(Ability.View, {
				id = p.id,
				level = p.level,
				tall = p.pack,
				animate = p.animateAbility and not p.unlock,
			})
			else nil,
		Unlock = if p.unlock and Sheets[p.unlock.move.id] then e(Unlock, { unlock = p.unlock }) else nil,
	}
	local stamped = finished and p.caption == "Limited"
	if finished then
		local layers = {
			Artwork = children.Artwork,
			Ability = children.Ability,
			Unlock = children.Unlock,
		}
		children = {
			Aspect = children.Aspect,
			Print = e(ShopCardFinish, {
				id = p.id, w = p.w, h = p.h, title = p.title,
				stamp = if stamped then p.caption else nil, layers = layers,
			}),
		}
	end
	for name, label in labels do
		if not ((finished and name == "Name") or (stamped and name == "Caption")) then
			children[name] = label
		end
	end
	local props = {
		Position = UDim2.fromOffset(p.x or 0, p.y or 0),
		BackgroundTransparency = if finished then 1 else 0,
		-- The reveal animates the correctly proportioned parent through its edge-on turn.
		Size = if p.pack then scale(1, 1) else UDim2.fromOffset(p.w, p.h),
		BorderSizePixel = 0,
		BackgroundColor3 = white,
		ZIndex = 3,
	}
	if p.onClick then
		props.Text = ""
		props.AutoButtonColor = false
		props[React.Event.Activated] = p.onClick
		return e("TextButton", props, children)
	end
	return e("Frame", props, children)
end

-- Shrink a title only when one of its words is wider than the label, so a long single-word name
-- ("Dronecrown" on an 88 px inventory tile) never breaks mid-word. Wrapping between words is unchanged.
local function fitTitle(text, size, width)
	local fitted = size
	for word in string.gmatch(text, "%S+") do
		while fitted > 9 and TextService:GetTextSize(word, fitted, Enum.Font.GothamBlack, Vector2.new(10000, 10000)).X > width do
			fitted -= 1
		end
	end
	return fitted
end

function Card.compact(p)
	local w, h = Card.fit(p.w, p.h)
	local face = table.clone(p)
	face.x, face.y = (p.x or 0) + (p.w - w) / 2, (p.y or 0) + (p.h - h) / 2
	face.w, face.h = w, h
	local titleSize = math.clamp(math.floor(h * 0.13), 9, 22)
	local footerSize = math.clamp(math.floor(h * 0.112), 9, 17)
	local left = Enum.TextXAlignment.Left
	local right = Enum.TextXAlignment.Right
	return Card.face(face, {
		Name = if p.title
			then K.label(p.title, 4, 2, w - 8, h * 0.28, fitTitle(p.title, titleSize, w - 11), { TextWrapped = true })
			else nil,
		Level = if p.left
			then K.label(p.left, 5, h * 0.81, w - 10, h * 0.18, footerSize, { TextXAlignment = left })
			else nil,
		Count = if p.right
			then K.label(p.right, 5, h * 0.81, w - 10, h * 0.18, footerSize, { TextXAlignment = right })
			else nil,
		Role = if p.role
			then K.label(p.role, 5, h * 0.67, w - 10, h * 0.15, footerSize, {
				TextXAlignment = right,
				TextColor3 = p.roleColor or K.colors.Sand,
			})
			else nil,
		Caption = if p.caption
			then K.label(p.caption, 4, h * 0.81, w - 8, h * 0.18, footerSize, {
				TextColor3 = p.captionColor or K.colors.Sand,
				TextWrapped = true,
			})
			else nil,
	})
end

return Card
