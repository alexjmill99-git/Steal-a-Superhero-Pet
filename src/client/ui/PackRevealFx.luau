local React = require(game.ReplicatedStorage.Packages.React)
local ContentProvider = game:GetService("ContentProvider")
local textures = require(script.Parent.PackRevealTextures)
local Contract = require(game.ReplicatedStorage.Shared.Net.FeedbackContract)

local Fx = {}
local CELL = 256
local GRID = 4
local BAKED_SCALE = CELL / (CELL - 6)
local FLIP_CURVE = 1 / 1.65
local center = Vector2.new(0.5, 0.5)
local looks = {
	Common = { light = "CommonLight", sparks = "CommonSparks", duration = 0.64, lead = 0.03 },
	Uncommon = {
		light = "CommonLight",
		sparks = "CommonSparks",
		duration = 0.64,
		lead = 0.03,
		tint = Color3.fromRGB(149, 255, 179),
	},
	Rare = { light = "RareLight", sparks = "RareSparks", duration = 0.86, lead = 0.055 },
	Legendary = { light = "LegendaryLight", sparks = "LegendarySparks", duration = 1.12, lead = 0.18 },
}
-- P4: Epic, Mythic and Secret reuse the approved Niagara sheets with their ring colour (a lighter
-- tone of the contract's rarity colour so the multiplied sheet stays bright). Legendary keeps its own.
local function tinted(base, rarity)
	local look = table.clone(base)
	look.tint = Contract.RarityColors[rarity]:Lerp(Color3.new(1, 1, 1), 0.45)
	return look
end
looks.Epic = tinted({ light = "RareLight", sparks = "RareSparks", duration = 0.98, lead = 0.09 }, "Epic")
looks.Mythic = tinted(looks.Legendary, "Mythic")
looks.Secret = tinted(looks.Legendary, "Secret")

local function sprite(name, position, size, z, tint)
	return React.createElement("ImageLabel", {
		AnchorPoint = center,
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		Image = textures[name] or "",
		ImageColor3 = tint,
		ImageRectSize = Vector2.new(CELL, CELL),
		Visible = false,
		ZIndex = z,
	})
end

local function show(label, progress, power, alpha, mirrored)
	local active = progress ~= nil and progress >= 0 and progress < 1
	local assigned = label.Image ~= ""
	-- Studio can defer ImageLabel loading until the label first enters the draw list.
	label.Visible = active and assigned
	if label.Visible then
		local frame = math.min(GRID * GRID - 1, math.floor(progress ^ power * GRID * GRID))
		local column = frame % GRID
		label.ImageTransparency = alpha
		label.ImageRectOffset =
			Vector2.new((column + (if mirrored then 1 else 0)) * CELL, math.floor(frame / GRID) * CELL)
		label.ImageRectSize = Vector2.new(if mirrored then -CELL else CELL, CELL)
	end
	if label.Visible and not label.IsLoaded then
		local status = ContentProvider:GetAssetFetchStatus(label.Image)
		return status ~= Enum.AssetFetchStatus.Failure and status ~= Enum.AssetFetchStatus.TimedOut
	end
	return assigned
end

-- Every sheet the reveal can show, for warming behind the opening curtain.
function Fx.images()
	local list = {}
	for _, image in textures do
		table.insert(list, image)
	end
	return list
end

function Fx.seamSprite()
	local width = 201 / 184 * BAKED_SCALE
	return sprite("FoilTension", UDim2.fromScale(0.5, 0.115), UDim2.fromScale(width, width * 640 / 944), 7)
end

function Fx.seam(label, progress, direction, reduced)
	local pose = if progress > 0.015 and progress < 1 then progress else nil
	return show(label, pose, 1, if reduced then 0.65 else 0, direction < 0)
end

-- v2 layers (tools/niagara/pack_opening_shaders.py). Loops repeat over their baked duration.
local SNAP, TIP_LOOP, AURA_LOOP, TELL_LOOP = 0.55, 0.5, 2, 1

-- Light spilling from the torn length of the seam; scrubbed by the peel like FoilTension.
function Fx.leakSprite()
	local width = 201 / 184 * BAKED_SCALE
	return sprite("SeamLeak", UDim2.fromScale(0.5, 0.115), UDim2.fromScale(width, width * 640 / 944), 6)
end

-- Sparks and a hot glint that ride the crack tip.
function Fx.tipSprite()
	local width = 150 / 184 * BAKED_SCALE
	return sprite("TearSparks", UDim2.fromScale(0, 0.115), UDim2.fromScale(width, width * 640 / 944), 7)
end

-- `velocity` is the peel rate per second; `tau` seconds since the hit-stop once the seal has gone.
function Fx.tear(leak, sparks, fraction, direction, velocity, clock, tau, reduced)
	local peeling = fraction > 0.015 and not tau
	local fade = if tau then math.clamp(tau / 0.15, 0, 1) else 0
	show(leak, if peeling then math.min(fraction, 0.999) elseif tau and fade < 1 then 0.999 else nil, 1,
		if reduced then 0.5 else fade, direction < 0)
	local strength = math.clamp(0.3 + math.abs(velocity) * 1.4, 0, 1)
	show(sparks, if peeling and not reduced then (clock / TIP_LOOP) % 1 else nil, 1, 1 - strength, direction < 0)
	sparks.Position = UDim2.fromScale(if direction < 0 then 1 - fraction else fraction, 0.115)
end

-- The shock front that leaves the mouth when the last corner lets go.
function Fx.snapSprite(x, y, width)
	local diameter = width * 560 / 184 * BAKED_SCALE
	return sprite("SnapRing", UDim2.fromOffset(x, y), UDim2.fromOffset(diameter, diameter), 2)
end

function Fx.snap(label, age, reduced)
	show(label, if age and not reduced then age / SNAP else nil, 1, 0, false)
end

-- Legendary and better: motes drawn in while the card charges, turning rays behind the
-- revealed face, and sparkles round the face-down card under the pointer.
function Fx.heavySprites(rarity, x, y, height)
	local look = looks[rarity] or looks.Legendary
	local diameter = height * 435 / 252 * BAKED_SCALE
	local position, size = UDim2.fromOffset(x, y), UDim2.fromOffset(diameter, diameter)
	return sprite("LegendaryCharge", position, size, 6, look.tint),
		sprite("LegendaryAura", position, size, 6, look.tint),
		sprite("LegendaryTell", position, size, 5, look.tint)
end

function Fx.corona(label, age, strength, reduced)
	show(label, if reduced then 0 else (age / AURA_LOOP) % 1, 1, 1 - strength * 0.8, false)
end

function Fx.heavy(charge, aura, tell, flipAge, impactAge, lift, clock, reduced)
	show(charge, if flipAge and not reduced then flipAge / (flipAge - impactAge) else nil, 1, 0, false)
	local shown = impactAge ~= nil and impactAge >= 0
	local settle = if shown then math.clamp((impactAge - 1.2) / 1, 0, 1) else 0
	local opacity = if shown then math.clamp(impactAge / 0.15, 0, 1) * (0.9 - 0.45 * settle) else 0
	show(aura, if shown then (if reduced then 0 else (clock / AURA_LOOP) % 1) else nil, 1, 1 - opacity, false)
	show(tell, if lift > 0.01 and not flipAge then (if reduced then 0.3 else (clock / TELL_LOOP) % 1) else nil, 1, 1 - lift, false)
end

function Fx.mouthSprites(x, y, width, height)
	local diameter = math.min(height * 0.92, width * 450 / 184 * BAKED_SCALE)
	local position = UDim2.fromOffset(x, y)
	local size = UDim2.fromOffset(diameter, diameter)
	return sprite("FoilFlash", position, size, 2), sprite("FoilFlecks", position, size, 5)
end

function Fx.mouth(light, sparks, age, direction, reduced)
	local progress = if age then age / 0.94 else nil
	local loaded
	if reduced then
		local still = if age and age >= 0 and age < 0.2 then 0.16 else nil
		loaded = show(light, still, FLIP_CURVE, if still then 0.6 + 0.4 * age / 0.2 else 1, false)
	else
		loaded = show(light, progress, FLIP_CURVE, 0, false)
	end
	show(sparks, if reduced then nil else progress, FLIP_CURVE, 0, direction < 0)
	return loaded
end

function Fx.cardSprites(rarity, x, y, height)
	local look = looks[rarity] or looks.Common
	local diameter = height * 435 / 252 * BAKED_SCALE
	local position = UDim2.fromOffset(x, y)
	local size = UDim2.fromOffset(diameter, diameter)
	return sprite(look.light, position, size, 3, look.tint), sprite(look.sparks, position, size, 5, look.tint)
end

function Fx.card(light, sparks, rarity, impactAge, reduced)
	local look = looks[rarity] or looks.Common
	local progress = if impactAge then (impactAge + look.lead) / look.duration else nil
	local loaded
	if reduced then
		local still = if impactAge
				and impactAge >= 0
				and impactAge < 0.24
			then (look.lead + 0.14) / look.duration
			else nil
		loaded = show(light, still, FLIP_CURVE, if still then 0.62 + 0.38 * impactAge / 0.24 else 1, false)
	else
		loaded = show(light, progress, FLIP_CURVE, 0, false)
	end
	show(sparks, if reduced then nil else progress, FLIP_CURVE, 0, false)
	return loaded
end

-- ViewportFrames omit particles. Reuse the species' baked Niagara sheets on the
-- stage, and let PetAura own its fitted 3D pieces inside the WorldModel.
local shared = game.ReplicatedStorage.Shared
local Catalog = require(shared.Pets.PetAuraCatalog)
local Art = require(shared.PetAuraArt)
local PetAura = require(script.Parent.Parent.controllers.PetAura)
local player = game:GetService("Players").LocalPlayer
local cell = Vector2.new(128, 128)

local function layer(parent, name, texture, tint, z)
	local item = Instance.new("ImageLabel")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Image = texture
	item.ImageColor3 = tint
	item.ImageRectSize = cell
	item.Visible = false
	item.AnchorPoint = center
	item.ZIndex = z
	item.Parent = parent
	return item
end

local function frameAt(item, phase)
	local frame = math.floor((phase % 1) * 64)
	item.ImageRectOffset = Vector2.new(frame % 8 * 128, math.floor(frame / 8) * 128)
end

function Fx.theme(stage, model, id, world)
	local sheet = Catalog.sheet(id)
	local palette = sheet and sheet.palette or {}
	local main = Color3.fromHex(palette.main or "FFCA52")
	local second = Color3.fromHex(palette.second or "FFF1B2")
	local groups = { FB = Art.Flipbook, GP = Art.Ground, CU = Art.Custom[id] }
	local ground, motif, mist
	for _, row in (sheet and sheet.layers or {}) do
		if row.unlocked or row.movingOnly then continue end
		local part = row.parts[1]
		if not part then continue end
		local family, name = part.id:match("^(%u+)%.(.+)$")
		local image = groups[family] and groups[family][name]
		if not image or image == "" then continue end
		if row.kind == "ground" then
			ground = ground or image
		elseif row.slot == "Under" then
			mist = mist or image
		elseif row.kind == "emitter" and name ~= "Glow" and name ~= "RingThin" then
			motif = motif or image
		end
	end
	local root = Instance.new("Folder")
	root.Name, root.Parent = "Theme_" .. id, stage
	local theme = {
		root = root, main = main, second = second,
		aura = PetAura.bind(model, id, 0, world),
		floor = layer(root, "Footprint", ground or Art.Flipbook.RingThin, second, 3),
		motes = {}, haze = {},
	}
	for i = 1, 2 do
		theme.haze[i] = layer(root, "Mist", mist or Art.Flipbook.MistRise, main, 3)
	end
	for i = 1, 14 do
		local tint = if i % 3 == 0 then second else main:Lerp(Color3.new(1, 1, 1), 0.28)
		theme.motes[i] = layer(root, "Motif", motif or Art.Flipbook.Sparkle, tint, if i % 4 == 0 then 6 else 3)
	end
	return theme
end

function Fx.showTheme(stage, actor, age, dt, h, strength, reduced)
	local theme = actor.theme
	if theme.aura then
		PetAura.step(theme.aura, CFrame.identity, false, "Preview", 0, false, false, player,
			age, dt, { camera = actor.camera, preview = true, groundY = 0 })
	end
	local origin = stage.Pet.Position
	local time = if reduced then 0.72 else age
	local power = strength * math.clamp((age - 0.08) / 0.42, 0, 1)
	local radius = h * (if reduced then 0.37 else 0.18 + 0.2 * power)
	local floor = theme.floor
	floor.Visible = power > 0
	floor.Position = origin + UDim2.fromOffset(0, h * 0.235)
	floor.Size = UDim2.fromOffset(radius * 2.15, radius * 0.52)
	floor.ImageTransparency = 1 - power * 0.94
	frameAt(floor, 0.18 + time / 2.6)
	for i, item in theme.haze do
		item.Visible = not reduced
		item.Position = origin + UDim2.fromOffset((i * 2 - 3) * radius * 0.49, h * 0.065)
		item.Size = UDim2.fromOffset(radius * 1.65, radius * 1.65)
		item.ImageTransparency = 1 - power * 0.69
		frameAt(item, time / 1.85 + i * 0.5)
	end
	-- Two banks of motes flank the silhouette, leaving its face and name unobstructed.
	for i, item in theme.motes do
		item.Visible = not reduced or i <= 4
		if item.Visible then
			local side = if i % 2 == 0 then 1 else -1
			local phase = (time * (0.41 + 0.05 * (i % 3)) + i * 0.381966) % 1
			local dx = 0.82 + 0.19 * math.sin(i * 8.1 + time * 2)
			local size = h * (0.105 + 0.036 * (i % 4))
			item.Position = origin + UDim2.fromOffset(side * radius * dx, h * (0.24 - 0.54 * phase))
			item.Size = UDim2.fromOffset(size, size)
			item.ImageTransparency = 1 - power * math.min(1, 5 * phase, 5 * (1 - phase))
			frameAt(item, phase)
		end
	end
end

function Fx.clearTheme(theme)
	PetAura.destroy(theme.aura)
	theme.root:Destroy()
end

return Fx
