local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local React = require(ReplicatedStorage.Packages.React)
local Sheets = require(ReplicatedStorage.Shared.Pets.StarterSheets)
local Holo = require(script.Parent.PetHolo)
local pages = require(script.Parent.PetCardAbilityTextures)
local Sparks = require(script.Parent.PackRevealTextures)
local Settings = require(script.Parent.Parent.feedback.Settings)

local Ability = {}
local e = React.createElement
local scale = UDim2.fromScale
local center = Vector2.new(0.5, 0.5)
local cell = Vector2.new(256, 256)
local stageSize = Vector2.new(124, 156)
local tallSize = Vector2.new(104, 156)
local starterLooks = {
	{ image = Sheets.Unstrung, frame = 11, x = 0.55, y = 0.69, rotation = 180 },
	{ image = Sheets.EchoFan, frame = 10, x = 0.51, y = 0.68, rotation = 0 },
	{ image = Sheets.VaultOfFacets, frame = 15, x = 0.64, y = 0.63, rotation = -9 },
}
-- A discrete light sits on each pass/edition portrait's power source. Its palette,
-- placement and resting pose belong to the illustration; its intensity follows level.
local function cardLight(sheet, frame, x, y, width, rotation, color)
	return {
		image = sheet,
		frame = frame,
		x = x,
		y = y,
		width = width,
		rotation = rotation,
		color = Color3.fromHex(color),
	}
end
local editionLooks = {
	P01 = cardLight(Sparks.RareLight, 8, 0.68, 0.67, 0.27, 0, "FFCA84"), -- star between paws
	P02 = cardLight(Sheets.NeedleNote, 6, 0.43, 0.25, 0.24, -42, "FFD97A"), -- descending spear
	E01 = cardLight(Sparks.LegendaryLight, 8, 0.81, 0.22, 0.23, 0, "AAFF65"), -- lantern
	E02 = cardLight(Sheets.FacetHinge, 6, 0.83, 0.16, 0.20, -18, "EC965C"), -- floating brick; kit palette.core mortar amber (12 Dec)
	E03 = cardLight(Sparks.RareLight, 8, 0.58, 0.12, 0.29, 0, "FFF889"), -- atomic charge
	E04 = cardLight(Sheets.PressureWave, 6, 0.67, 0.83, 0.23, -48, "FF5849"), -- fractured limb
	E05 = cardLight(Sparks.CommonSparks, 8, 0.66, 0.24, 0.16, 0, "E2F3FF"), -- pinlights
	E06 = cardLight(Sheets.EchoSweep, 6, 0.59, 0.85, 0.27, -35, "FF624B"), -- claw streak
}
local stillFrames = {}
for _, look in starterLooks do
	stillFrames[look.image] = look.frame
end

for _, look in editionLooks do
	stillFrames[look.image] = look.frame
end

local function frameOffset(index)
	return Vector2.new(index % 4 * cell.X, math.floor(index / 4) * cell.Y)
end

local function restTransparency(level)
	return math.clamp(0.50 - (level - 1) * 0.105, 0.08, 0.50)
end

local function atlasSprite(index, level, tall)
	local number = index - #starterLooks + (if level >= 5 then 74 else 0)
	local slot = number % 48
	local offset = Vector2.new(slot % 8 * 128 + 2 + (if tall then 10 else 0), math.floor(slot / 8) * 160 + 2)
	return pages[math.floor(number / 48) + 1], offset, if tall then tallSize else stageSize
end

function Ability.initialImages()
	local assets = { pages[1], pages[2] }
	for _, move in starterLooks do
		table.insert(assets, move.image)
	end
	return assets
end

function Ability.pose(layer, level, age, reduced)
	if not layer then
		return
	end
	-- React may unmount the children before the passive effect disconnects.
	local sprite = layer:FindFirstChild("Sprite")
	if not sprite then
		return
	end
	local duration = 0.72 + (level - 1) * 0.09
	local t = if age and not reduced and Settings.Quality() > 1 then math.clamp(age / duration, 0, 1) else 1
	local pulse = if t > 0 and t < 1 then math.sin(t * math.pi) else 0
	local rest = restTransparency(level)
	sprite.ImageTransparency = math.max(0, rest - pulse * 0.24)
	local restingFrame = stillFrames[sprite.Image]
	if restingFrame then
		sprite.ImageRectOffset = frameOffset(if t < 1 then math.floor(t * 16) else restingFrame)
		return
	end
	local accent = layer:FindFirstChild("Accent")
	if not accent then
		return
	end
	accent.Visible = pulse > 0
	if accent.Visible then
		accent.ImageRectOffset = frameOffset(math.floor(t * 16))
		accent.ImageTransparency = math.clamp(0.72 - pulse * (0.31 + level * 0.047), 0, 1)
	end
end

function Ability.View(p)
	local ref = React.useRef(nil)
	local level = p.level or 1
	local index = Holo.index(p.id)
	local look = editionLooks[p.id] or (if index ~= nil then starterLooks[index + 1] else nil)
	local image, offset, size
	if look then
		image, offset, size = look.image, frameOffset(look.frame), cell
	elseif index ~= nil then
		image, offset, size = atlasSprite(index, level, p.tall)
	end

	React.useEffect(function()
		local layer = ref.current
		if not layer or not p.animate or Settings.Quality() == 1 then
			return
		end
		local started = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			if not layer.Parent or ref.current ~= layer then
				connection:Disconnect()
				return
			end
			local age = os.clock() - started
			Ability.pose(layer, level, age, false)
			if age >= 1.1 then
				connection:Disconnect()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { p.id, level, p.animate })

	if not image then
		return nil
	end
	local aspect = if p.tall then Holo.packAspect else Holo.aspect
	local width = if look and look.width
		then look.width * (1 + 0.08 * math.clamp(level - 1, 0, 9))
		else 0.35 + 0.043 * (level - 1)
	local spotX = if look
			and p.tall
			and look.width
		then 0.5 + (look.x - 0.5) * Holo.aspect / Holo.packAspect
		elseif look then look.x
		else 0.5
	local sparkSheet = if level == 5
		then Sparks.LegendarySparks
		elseif level >= 3 then Sparks.RareSparks
		else Sparks.CommonSparks
	return e("Frame", {
		Size = scale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 4,
		ref = ref,
	}, {
		Sprite = e("ImageLabel", {
			Image = image,
			ImageColor3 = if look and look.color then look.color else Color3.new(1, 1, 1),
			ImageRectSize = size,
			ImageRectOffset = offset,
			ImageTransparency = restTransparency(level),
			BackgroundTransparency = 1,
			AnchorPoint = center,
			Size = if look then scale(width, width * aspect) else scale(1, 1),
			Position = scale(spotX, if look then look.y else 0.5),
			Rotation = if look then look.rotation else 0,
		}),
		Accent = if not look
			then e("ImageLabel", {
				Image = sparkSheet,
				ImageRectSize = cell,
				BackgroundTransparency = 1,
				AnchorPoint = center,
				Position = scale(0.5, 0.63),
				Size = scale(0.72, 0.72 * aspect),
				Visible = false,
				ZIndex = 2,
			})
			else nil,
	})
end

return Ability
