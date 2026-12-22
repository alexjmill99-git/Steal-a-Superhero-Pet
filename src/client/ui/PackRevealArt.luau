local React = require(game.ReplicatedStorage.Packages.React)
local Kit = require(script.Parent.HudKit)
local Collection = require(script.Parent.PetCollection)
local Card = require(script.Parent.PetCard)
local Holo = require(script.Parent.PetHolo)
local Foil = require(script.Parent.DispatchFoil)
local Print = require(script.Parent.PrintFallback)
local Fx = require(script.Parent.PackRevealFx)

local Art = {}
local e = React.createElement
local rgb = Color3.fromHex
local center = Vector2.new(0.5, 0.5)
local unit = UDim2.fromScale
local white = Color3.new(1, 1, 1)
local navy = rgb("101C37")
local mint = rgb("84FFEF")
local gold = rgb("FFDC85")

local function gradient(first, last, rotation)
	return e("UIGradient", { Color = ColorSequence.new(first, last), Rotation = rotation })
end

local function plate(x, y, w, h, color, z, children, props)
	local base = {
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}
	for k, v in props or {} do
		base[k] = v
	end
	return e("Frame", base, children)
end

local function label(value, x, y, w, h, color, maxSize, extra)
	local props = {
		Text = value,
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundTransparency = 1,
		TextColor3 = color,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		ZIndex = 5,
	}
	for k, v in extra or {} do
		props[k] = v
	end
	return e("TextLabel", props, {
		Limit = e("UITextSizeConstraint", { MaxTextSize = math.max(10, math.round(maxSize)), MinTextSize = 5 }),
		Ink = e("UIStroke", { Color = navy, Thickness = 1.35 }),
	})
end

local function texture(file, x, y, w, h, color, opacity, z)
	return e("ImageLabel", {
		AnchorPoint = center,
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundTransparency = 1,
		Image = "rbxasset://textures/" .. file,
		ImageColor3 = color,
		ImageTransparency = 1 - opacity,
		ZIndex = z,
	})
end

Art.observatory = "rbxassetid://71555218375632"
Art.sections = {
	"rbxassetid://135883329669745", "rbxassetid://83495239997087",
	"rbxassetid://130962540163806", "rbxassetid://131040588195144",
}

function Art.backdrop(w, h)
	-- Crop symmetrically. The two crystal mounts share the horizontal centreline.
	local aspect = (w / h) / (1672 / 940)
	local sections = {}
	for i, uri in Art.sections do
		sections["Tile" .. i] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = uri,
			Position = unit((i - 1) % 2 / 2, math.floor((i - 1) / 2) / 2),
			Size = unit(0.5, 0.5),
		})
	end
	local parts = {
		Sky = gradient(rgb("152E49"), rgb("0C1027"), 75),
		Observatory = e("ImageLabel", {
			AnchorPoint = center,
			Position = unit(0.5, 0.5),
			Size = unit(1.02, 1.02),
			BackgroundTransparency = 1,
			Image = Art.observatory,
			ScaleType = Enum.ScaleType.Crop,
			ClipsDescendants = true,
			ZIndex = 1,
		}, {
			FullResolution = e("Frame", {
				BackgroundTransparency = 1,
				AnchorPoint = center,
				Position = unit(0.5, 0.5),
				Size = unit(math.max(1, 1 / aspect), math.max(1, aspect)),
			}, sections),
		}),
		Light = texture("glow.png", 0.5, 0.52, h * 1.25 / w, 1.25, mint, 0.24, 2),
	}
	for side = 1, 2 do
		local x = 0.5 + (side * 2 - 3) * 0.416 * math.max(1, 1 / aspect) * 1.02
		parts["Gem" .. side] = texture("glow.png", x, 0.47, h * 0.48 / w, 0.48, mint, 0.22, 2)
	end
	return plate(0, 0, 1, 1, white, 1, parts)
end

-- Light the painted scenery from the same beats as the Niagara sheets above it.
function Art.illuminate(stage, clock, tension, pulse, focus, color, reduced)
	local breathe = if reduced then 0 else 0.06 * math.sin(clock * 1.7)
	local power = (0.28 * tension + pulse) * (if reduced then 0.35 else 1)
	local light = stage.Light
	light.Position = unit(focus, 0.52 - 0.19 * tension)
	light.ImageColor3 = color
	light.ImageTransparency = 1 - math.clamp(0.24 + breathe + power * 0.68, 0, 1)
	local alpha = 1 - math.clamp(0.18 + breathe + power * 0.78, 0, 1)
	stage.Gem1.ImageTransparency = alpha
	stage.Gem2.ImageTransparency = alpha
	stage.Gem1.ImageColor3 = color
	stage.Gem2.ImageColor3 = color
end

local function foil(image, height, z, visible)
	return e("ImageLabel", {
		Size = unit(1, height),
		BackgroundTransparency = 1,
		Image = image,
		BorderSizePixel = 0,
		ZIndex = z,
		Visible = visible,
	})
end

-- A soft drop shadow from three stacked plates.
function Art.shadow(radius)
	local function layer(grow, opacity)
		return e("Frame", {
			AnchorPoint = center,
			Position = unit(0.5, 0.5),
			Size = UDim2.new(1, grow, 1, grow),
			BackgroundColor3 = rgb("050912"),
			BackgroundTransparency = 1 - opacity,
			BorderSizePixel = 0,
		}, { Round = Kit.corner(radius + grow / 2) })
	end
	return e("Frame", {
		AnchorPoint = center,
		Position = unit(0.5, 0.5),
		Size = unit(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 1,
	}, { Core = layer(-6, 0.26), Mid = layer(6, 0.16), Soft = layer(20, 0.09) })
end

-- The rarity rim: three strokes that fall off outward. PackRevealMotion drives their opacity.
function Art.glow(color, ch)
	local function ring(thickness)
		return e("Frame", { Size = unit(1, 1), BackgroundTransparency = 1 }, {
			Round = Kit.corner(9),
			Edge = e("UIStroke", { Color = color, Thickness = thickness, Transparency = 1 }),
		})
	end
	return e("Frame", { Size = unit(1, 1), BackgroundTransparency = 1, ZIndex = 2, Visible = false }, {
		Near = ring(ch * 0.012),
		Mid = ring(ch * 0.03),
		Far = ring(ch * 0.058),
	})
end

-- Light escaping past a card that is edge-on to the viewer.
function Art.slit()
	return e("Frame", {
		AnchorPoint = center,
		Position = unit(0.5, 0.5),
		BackgroundColor3 = rgb("FFF7E2"),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 7,
	}, {
		Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Fade = e("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

function Art.wrapper(key)
	local parts = {
		Shadow = e("Frame", {
			AnchorPoint = center,
			Position = unit(0.53, 0.56),
			Size = unit(0.98, 0.9),
			BackgroundTransparency = 1,
			ZIndex = 1,
		}, { Cast = Art.shadow(10) }),
		Body = e(Print.Body, { pack = key, z = 3, fades = true }),
		Seal = e(Print.Seal, { pack = key, z = 4, fades = true }),
		Finish = e(require(script.Parent.PackAura).Layer, { pack = key, z = 5 }),
		SeamLight = Fx.seamSprite(),
		Leak = Fx.leakSprite(),
		Sparks = Fx.tipSprite(),
		-- Covers the printed face below the seal; the gradient band is the moving glint.
		Sheen = e("Frame", {
			Position = unit(0.012, 0.118),
			Size = unit(0.976, 0.822),
			BackgroundColor3 = white,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 6,
		}, {
			Spectrum = e("UIGradient", {
				Rotation = -24,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.36, 1),
					NumberSequenceKeypoint.new(0.5, 0.25),
					NumberSequenceKeypoint.new(0.64, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
		-- Whites the wrapper out for the hit-stop frames.
		Flash = e("Frame", {
			Position = unit(0.012, 0.03),
			Size = unit(0.976, 0.94),
			BackgroundColor3 = white,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 8,
		}),
	}
	for page, image in Foil.curls do
		parts["Curl" .. page] = foil(image, Foil.sealHeight, 5, false)
	end
	for i = 1, 2 do
		parts["Ghost" .. i] = foil(Foil.curls[Foil.lastPage], Foil.sealHeight, 4, false)
	end
	return parts
end

function Art.rays(color)
	local rays = {}
	for i = 1, 12 do
		local angle = i * math.pi / 6
		rays[i] = e("ImageLabel", {
			AnchorPoint = center,
			Position = unit(0.5 - math.sin(angle) * 0.25, 0.5 + math.cos(angle) * 0.25),
			Size = unit(0.15, 0.51),
			Rotation = math.deg(angle),
			BackgroundTransparency = 1,
			Image = "rbxasset://textures/triangle.png",
			ImageColor3 = color,
		}, { Fade = e("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.12, 1) }) })
	end
	return rays
end

-- A continuous word preserves the display face's kerning. The lower impression
-- stays dark even when the forward face catches the moving highlight.
local function headline(text, tint, height)
	local edge = math.clamp(height * 0.047, 1.5, 5)
	local function stamp(depth)
		return e("TextLabel", {
			Position = unit(0, if depth then 0.065 else 0),
			Size = unit(1, 1),
			Text = text,
			TextScaled = true,
			Font = Enum.Font.Bangers,
			TextColor3 = if depth then tint:Lerp(navy, 0.68) else white,
			BackgroundTransparency = 1,
			ZIndex = if depth then 1 else 2,
		}, {
			Ink = e("UIStroke", { Color = rgb("110F29"), Thickness = if depth then edge * 1.45 else edge * 0.76 }),
			Face = if depth then nil else e("UIGradient", {
				Rotation = 88,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, white),
					ColorSequenceKeypoint.new(0.43, white:Lerp(tint, 0.26)),
					ColorSequenceKeypoint.new(0.49, tint),
					ColorSequenceKeypoint.new(0.92, tint:Lerp(rgb("894076"), 0.18)),
					ColorSequenceKeypoint.new(1, white),
				}),
			}),
		})
	end
	return { Depth = stamp(true), Print = stamp(false), Punch = e("UIScale") }
end

function Art.heading(text, h, completed)
	local tint = if completed then gold else mint
	local parts = headline(text, tint, h)
	-- Gold diamond stops and tapered rules bracket the actual rendered word.
	for _, side in { -1, 1 } do
		local children = {}
		for j = 1, 2 do
			children["Rule" .. j] = plate(0.5, if j == 1 then 0.44 else 0.56, 1, 1, tint, 1, {
				Fade = e("UIGradient", {
					Rotation = if side == 1 then 0 else 180,
					Transparency = NumberSequence.new(0, 1),
				}),
			}, {
				AnchorPoint = Vector2.new(if side == 1 then 0 else 1, 0.5),
				Size = UDim2.fromOffset(h * (if j == 1 then 1.44 else 0.9), math.max(1, h * 0.043)),
			})
		end
		children.Jewel = plate(0.5, 0.5, 0.19, 0.19, gold, 2, {
			Gleam = gradient(white, rgb("FF9D28"), 45),
			Rim = Kit.stroke(navy, math.max(1, h * 0.023)),
		}, { AnchorPoint = center, Rotation = 45 })
		parts[if side == 1 then "Right" else "Left"] = plate(0.5, 0.5, 1, 1, navy, 1, children, {
			AnchorPoint = center, Size = UDim2.fromOffset(h, h), BackgroundTransparency = 1,
		})
	end
	return parts
end

function Art.rarityLetters(draw, ch)
	local tint = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	if draw.rarity == "Legendary" then tint = rgb("FFB325") end
	if draw.rarity == "Epic" then tint = rgb("C372FF") end
	return headline(string.upper(draw.rarity) .. "!", tint, ch * 0.21)
end

function Art.back(cw, ch)
	if Holo.hasBack() then
		return plate(0, 0, 1, 1, navy, 3, { Artwork = Holo.back() }, { BackgroundTransparency = 1 })
	end
	return plate(0, 0, 1, 1, white, 3, {
		Corner = Kit.corner(9),
		Edge = Kit.stroke(rgb("9BCCCD"), 2),
		Blue = gradient(rgb("205469"), rgb("17213D"), 67),
		Grain = e("ImageLabel", {
			Size = unit(1, 1),
			BackgroundTransparency = 1,
			Image = Kit.studs,
			ImageTransparency = 0.88,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(21, 21),
		}, { Corner = Kit.corner(9) }),
		Inset = plate(0.035, 0.027, 0.93, 0.946, navy, 2, {
			Round = Kit.corner(6),
			Line = Kit.stroke(rgb("4C929B"), 1.5),
		}, { BackgroundTransparency = 1 }),
		Crest = Kit.icon("Pets", 0, 0, cw * 0.52, ch * 0.40, {
			AnchorPoint = center,
			Position = unit(0.5, 0.48),
			Size = unit(0.76, 0.62),
			ImageColor3 = rgb("11192C"),
		}),
		Top = texture("sparkle.png", 0.5, 0.13, 0.14, 0.10, gold, 1, 3),
		Base = plate(0.49, 0.85, 0.022, 0.016, gold, 3, nil, { Rotation = 45 }),
		LeftLine = plate(0.28, 0.857, 0.16, 0.003, mint, 3),
		RightLine = plate(0.56, 0.857, 0.16, 0.003, mint, 3),
	})
end

function Art.front(draw, cw, ch)
	local pet = Collection.species[draw.id]
	local rarityColor = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	local stats =
		string.format("$%d/s  ·  ×%g", Collection.rate(draw.id, draw.level), Collection.power(draw.id, draw.level))
	return Card.face({
		id = draw.id,
		rarity = draw.rarity,
		level = draw.level,
		w = cw,
		h = ch,
		pack = true,
	}, {
		TextShadow = plate(0, 0, 1, 1, rgb("070D1D"), 4, {
			Corner = Kit.corner(7),
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.12),
					NumberSequenceKeypoint.new(0.16, 0.90),
					NumberSequenceKeypoint.new(0.24, 1),
					NumberSequenceKeypoint.new(0.68, 1),
					NumberSequenceKeypoint.new(0.84, 0.36),
					NumberSequenceKeypoint.new(1, 0.08),
				}),
			}),
		}),
		Name = label(pet.name, 0.05, 0.028, 0.90, 0.09, white, ch * 0.065),
		Level = if draw.level > 1 then label("Lv " .. draw.level, 0.08, 0.108, 0.84, 0.045, gold, ch * 0.037) else nil,
		Rarity = label(string.upper(draw.rarity), 0.07, 0.824, 0.86, 0.067, rarityColor, ch * 0.054),
		Stats = label(stats, 0.07, 0.894, 0.86, 0.065, white, ch * 0.045),
		New = if draw.new
			then plate(0.88, 0.0055, 0.24, 0.075, rgb("E44667"), 7, {
				Round = Kit.corner(4),
				Edge = Kit.stroke(navy, 2),
				Word = label("NEW", 0.04, 0.02, 0.92, 0.96, white, ch * 0.047),
			}, { Rotation = 10, AnchorPoint = center, Visible = false })
			else nil,
	})
end

function Art.burst(draw)
	local color = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	local sparks = {
		Ring = e("Frame", {
			AnchorPoint = center,
			Position = unit(0.5, 0.5),
			Size = unit(1, 1),
			BackgroundTransparency = 1,
		}, { Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }), Edge = Kit.stroke(color, 3) }),
	}
	if draw.rarity ~= "Common" then
		sparks.Halo = plate(0.5, 0.5, 1.9, 1.9, color, 1, Art.rays(color), {
			AnchorPoint = center,
			BackgroundTransparency = 1,
		})
	end
	for i = 1, 9 do
		local angle = math.rad(i * 40 + 12)
		local size = if i % 3 == 0 then 0.16 else 0.08
		sparks["Spark" .. i] = texture(
			"sparkle.png",
			0.5 + 0.55 * math.cos(angle),
			0.5 + 0.55 * math.sin(angle),
			size,
			size,
			if i % 2 == 0 then gold else color,
			1,
			2
		)
	end
	return sparks
end

-- Use the follower's source even for a first pull, before the player has equipped it.
local Pets = game.ReplicatedStorage.Shared.Pets
local BodyPlan = require(Pets.BodyPlanPose)
local Native = require(Pets.NativePetRig)
local Atlas = require(Pets.AtlasPetRig)

function Art.encore(view, key)
	local id = Collection.species[key].id
	local source = BodyPlan.RigFor(id)
	local templates = game.ReplicatedStorage:FindFirstChild("NextTenPets")
	if not source and templates then
		for _, model in templates:GetChildren() do
			if model:IsA("Model") and model:GetAttribute("SpeciesId") == id then
				source = model
				break
			end
		end
	end
	if not source and id == "L05" then
		source = game.ReplicatedStorage:FindFirstChild("DuskbellRig")
	end
	local model = if source then source:Clone() else Atlas.Build(id)
	if not model then
		return nil
	end
	for _, item in model:GetDescendants() do
		if item:IsA("LayerCollector") or item:IsA("LuaSourceContainer") or item:IsA("Sound") then
			item:Destroy()
		end
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	model.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.Parent = world
	view.CurrentCamera = camera
	local rig = Native.Bind(model)
	if rig then
		Native.Pose(rig, CFrame.identity, 0, world)
	else
		model:PivotTo(CFrame.identity)
	end
	local bounds, size = model:GetBoundingBox()
	local extent = math.max(size.X, size.Y, size.Z, 0.1)
	return {
		world = world, camera = camera, aim = bounds.Position, extent = extent, rig = rig,
		theme = Fx.theme(view.Parent, model, id, world),
	}
end

function Art.showcase(h)
	local diameter = h * 0.92
	local light, sparks = Fx.cardSprites("Legendary", 0, 0, diameter)
	local _, aura = Fx.heavySprites("Legendary", 0, 0, h * 0.65)
	return e("Frame", {
		BackgroundTransparency = 1, Size = unit(1, 1), Visible = false, Interactable = false, ZIndex = 8,
	}, {
		Shade = plate(0, 0, 1, 1, rgb("090622"), 1),
		Halo = texture("glow.png", 0.5, 0.5, 1, 1, gold, 0.8, 2),
		Corona = React.cloneElement(aura, { ZIndex = 2 }),
		Title = plate(0.5, 0.78, 0.7, 0.075, navy, 7, headline("", gold, h * 0.075), {
			BackgroundTransparency = 1, AnchorPoint = center,
		}),
		Rays = light,
		Stars = sparks,
		Pet = e("ViewportFrame", {
			AnchorPoint = center, BackgroundTransparency = 1, ZIndex = 4,
			Size = UDim2.fromOffset(diameter, diameter),
			Ambient = Color3.fromRGB(199, 197, 213),
			LightColor = Color3.fromRGB(255, 243, 206),
			LightDirection = Vector3.new(-0.5, -1, 0.7),
		}),
	})
end

return Art
