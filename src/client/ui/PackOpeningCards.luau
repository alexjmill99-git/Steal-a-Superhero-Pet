-- Committed receipts only. The order below changes the presentation and
-- never touches the server request, lot, species, discovery or evolution level.
local ui = script.Parent
local RS = game:GetService("ReplicatedStorage")
local View = require(ui.PackOpeningView)
local V, U, H = Vector3.new, UDim2.fromScale, Color3.fromHex
local sin = math.sin
local A = View.A
local E = View.E
local ease = View.ease
local make = View.make
local part = View.part
local surface = View.surface
local cardstock = View.cardstock
local optical = View.optical
local lensFrame = View.lensFrame
local off = View.off
local React = require(RS.Packages.React)
local Card = require(ui.PetCard)
local Holo = require(ui.PetHolo)
local Textures = require(ui.PackTextures)

local Art = require(ui.PackOpeningArt)
local Collection = require(ui.PetCollection)
local Catalog = require(RS.Shared.Pets.PackCatalog)
local Foil = require(ui.RarityFoil)
local Cards = { Foil = Foil }
local e = React.createElement
local levels = {}
for i, band in Catalog.BandNames do
	levels[band] = i
end
function Cards.order(receipt, packKey)
	local ordered = {}
	-- Several exclusive labels share one rank. Use the pack's base chances
	-- only to break that tie. Equal chances keep the server's slot order.
	local chance = {}
	local pack = Catalog.Packs[packKey]
	if pack and #receipt > 1 then
		for _, result in pack.odds do
			chance[result.id] = result.chance
		end
	end
	for slot, reward in receipt do
		local tier = reward.wrapper
		local item = if tier then Catalog.Packs[tier] else Collection.species[reward.id]
		assert(item, "Unknown pack receipt")
		local tierRank = tier and table.find(Catalog.PackOrder, tier)
		local rarity = if tier then "Pack" else item.rarity
		local rank = if tier then assert(tierRank, "Invalid wrapper") else levels[rarity] or #Catalog.BandNames
		local id = if tier then tier else reward.id
		local sheet, tint
		if not tier then
			sheet, tint = Art.signature(item.id)
		end
		ordered[slot] = {
			id = id,
			species = if tier then nil else item.id,
			wrapper = tier,
			slot = slot,
			name = if tier then tier else item.name,
			rarity = rarity,
			rank = rank,
			new = reward.new == true,
			level = reward.level or 1,
			sheet = sheet,
			tint = tint or Collection.rims[if tier then Catalog.BandNames[rank] else rarity] or "FFDF84",
		}
	end
	table.sort(ordered, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		local rateA, rateB = chance[a.species] or 1, chance[b.species] or 1
		if rateA ~= rateB then
			return rateA > rateB
		end
		return a.slot < b.slot
	end)
	return ordered
end
function Cards.sequence(points)
	local keys = {}
	for _, key in points do
		table.insert(keys, NumberSequenceKeypoint.new(key[1], key[2]))
	end
	return NumberSequence.new(keys)
end
local sequence = Cards.sequence
local nameFace = Font.fromEnum(Enum.Font.GothamBlack)
nameFace.Style = Enum.FontStyle.Italic
local function stamp(value, x, ink)
	return e("TextLabel", {
		Size = U(0.255, 0.072),
		Position = U(x, 0.057),
		Text = value,
		Font = Enum.Font.GothamBlack,
		TextColor3 = H("FFFFFF"),
		TextScaled = true,
		BackgroundColor3 = H(ink),
		ZIndex = 16,
		Rotation = if x < 0.5 then -7 else 0,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.33, 0) }),
		Padding = e("UIPadding", { PaddingTop = UDim.new(0.075, 0), PaddingBottom = UDim.new(0.075, 0) }),
		Outline = e(
			"UIStroke",
			{ Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = H("FFFACF") }
		),
		Stroke = e("UIStroke", { Thickness = 3, Color = H("1E1832") }),
	})
end
function Cards.face(row, reduced)
	if row.wrapper then
		local path, offset, rect = Textures.wrapper(row.wrapper)
		return e("Frame", { Size = U(1, 1), BackgroundColor3 = H("141637") }, {
			Radius = e("UICorner", { CornerRadius = UDim.new(0, 32) }),
			Glow = e("UIGradient", { Color = ColorSequence.new(H(row.tint), H("282057")), Rotation = 65 }),
			Wrapper = e("ImageLabel", {
				BackgroundTransparency = 1,
				Size = U(0.88, 0.866),
				Position = U(0.06, 0.063),
				Image = path,
				ImageRectOffset = offset,
				ImageRectSize = rect,
			}, {
				Seal = e(require(ui.PrintFallback).Seal, { pack = row.wrapper, z = 2 }),
				Finish = e(require(ui.PackAura).Layer, { pack = row.wrapper, z = 3 }),
			}),
		})
	end
	local style = Foil.styles[row.rarity] or Foil.styles.Common
	return Card.face({
		id = row.id,
		level = row.level,
		rarity = row.rarity,
		w = 504,
		h = 756,
		pack = true,
		animateAbility = not reduced,
	}, {
		New = if row.new then stamp("NEW", 0.064, "E64656") else nil,
		-- The server level still drives the ability artwork. Keep the rarity on the print.
		Rarity = e("TextLabel", {
			Position = U(0.065, 0.898),
			Size = U(0.87, 0.064),
			ZIndex = 13,
			BackgroundTransparency = 1,
			Text = string.upper(row.rarity),
			TextScaled = true,
			FontFace = nameFace,
			TextColor3 = style.letter,
		}, {
			Stroke = e("UIStroke", { Thickness = 5, Color = H("090E23") }),
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 33) }),
		Rim = e("UIStroke", { Thickness = 2, Color = style.color }),
		Name = e("TextLabel", {
			Text = row.name,
			Size = U(0.87, 0.096),
			Position = U(0.065, 0.791),
			ZIndex = 12,
			TextScaled = true,
			BackgroundTransparency = 1,
			FontFace = nameFace,
			TextColor3 = H("FFFFFF"),
		}, {
			Stroke = e("UIStroke", { Thickness = 8, Color = H("11152D") }),
			Print = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, H("FFFFFF")),
					ColorSequenceKeypoint.new(0.49, H("FFFDE8")),
					ColorSequenceKeypoint.new(1, H("D3DBFE")),
				}),
			}),
		}),
	})
end
-- A ten-pack can have forty draws. Recycle a bounded number of physical
-- prints across the grip, the top-right pile and the browsable receipt.
function Cards.deck(world, screen, draws, reduced, mount)
	local spectrum = ColorSequence.new({
		ColorSequenceKeypoint.new(0, H("FFE0A0")),
		ColorSequenceKeypoint.new(0.09, H("FFF6E1")),
		ColorSequenceKeypoint.new(0.16, H("FF3B80")),
		ColorSequenceKeypoint.new(0.22, H("FF9A47")),
		ColorSequenceKeypoint.new(0.32, H("FFE14F")),
		ColorSequenceKeypoint.new(0.41, H("0BFCF1")),
		ColorSequenceKeypoint.new(0.49, H("578BFF")),
		ColorSequenceKeypoint.new(0.58, H("FA3BC8")),
		ColorSequenceKeypoint.new(0.65, H("FF9589")),
		ColorSequenceKeypoint.new(0.723, H("FFFFA0")),
		ColorSequenceKeypoint.new(0.78, H("52E4B0")),
		ColorSequenceKeypoint.new(0.866, H("478FFF")),
		ColorSequenceKeypoint.new(0.94, H("F058F0")),
		ColorSequenceKeypoint.new(1, H("FFF4E5")),
	})
	local gold = ColorSequence.new({
		ColorSequenceKeypoint.new(0, H("FFC65F")),
		ColorSequenceKeypoint.new(0.24, H("FFF9DD")),
		ColorSequenceKeypoint.new(0.41, H("FF9E39")),
		ColorSequenceKeypoint.new(0.52, H("FFF6DA")),
		ColorSequenceKeypoint.new(0.73, H("FFB752")),
		ColorSequenceKeypoint.new(1, H("FFEDCE")),
	})
	local function finish(front, i)
		local function layer(x, z, transparency)
			local plate = make("Frame", front, {
				Name = "Print finish",
				BackgroundColor3 = H("FFFFFF"),
				BorderSizePixel = 0,
				BackgroundTransparency = transparency,
				Position = UDim2.fromOffset(x, x),
				Size = UDim2.new(1, -2 * x, 1, -2 * x),
				ZIndex = z,
			})
			make("UICorner", plate, { CornerRadius = UDim.new(0, math.max(4, 31 - x)) })
			return plate
		end
		local function band(x, z, w, c)
			local p = layer(x, z, 1)
			local st =
				make("UIStroke", p, { Thickness = w, Color = H("FFFFFF"), LineJoinMode = Enum.LineJoinMode.Round })
			return make("UIGradient", st, { Rotation = 27, Color = c })
		end
		local backing = i == 0
		local frame =
			band(if backing then 7 else 6, 23, if backing then 4 else 9, if backing then gold else spectrum)
		local rim = band(2, 24, 3, gold)
		local key = band(if backing then 11 else 13, 24, 2, ColorSequence.new(H("FFF6CB"), H("CC7324")))
		local grating
		if not backing then
			grating = band(7, 24, 8, ColorSequence.new(H("FFFBCC"), H("E4FFF9")))
			local stops = {}
			for n = 0, 18 do
				table.insert(stops, { n / 18, if n % 2 == 0 then 1 else 0.58 })
			end
			grating.Transparency = sequence(stops)
		end
		local flash = band(
			if backing then 7 else 6,
			25,
			if backing then 5 else 9,
			ColorSequence.new(H("FFFFFF"), H("FFFFFF"))
		)
		flash.Transparency = sequence({
			{ 0, 1 },
			{ 0.347, 1 },
			{ 0.425, 0.83 },
			{ 0.486, 0 },
			{ 0.507, 0.15 },
			{ 0.565, 0.94 },
			{
				0.6,
				1,
			},
			{
				1,
				1,
			},
		})
		local glaze = layer(if backing then 6 else 13, 8, 0.04)
		local gloss = make("UIGradient", glaze, {
			Rotation = -29,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, H("6AB8F9")),
				ColorSequenceKeypoint.new(0.34, H("88E7FF")),
				ColorSequenceKeypoint.new(0.45, H("C4B9FF")),
				ColorSequenceKeypoint.new(0.487, H("FFF7FC")),
				ColorSequenceKeypoint.new(0.505, H("FEFBD1")),
				ColorSequenceKeypoint.new(0.57, H("FF9284")),
				ColorSequenceKeypoint.new(1, H("FCC875")),
			}),
			Transparency = sequence({
				{ 0, 1 },
				{ 0.264, 1 },
				{ 0.412, 0.925 },
				{ 0.452, 0.875 },
				{ 0.489, 0.738 },
				{ 0.497, 0.68 },
				{ 0.506, 0.839 },
				{ 0.57, 0.933 },
				{ 0.696, 1 },
				{ 1, 1 },
			}),
		})
		local prism = make("UIGradient", layer(14, 9, 0.62), {
			Rotation = 42,
			Color = spectrum,
			Transparency = sequence({
				{ 0, 1 },
				{ 0.24, 1 },
				{ 0.447, 0.925 },
				{ 0.466, 0.71 },
				{ 0.476, 0.99 },
				{ 0.49, 0.69 },
				{ 0.51, 0.957 },
				{ 0.62, 0.855 },
				{ 0.693, 1 },
				{ 1, 1 },
			}),
		})
		make("UIGradient", layer(11, 6, 0), {
			Rotation = 90,
			Color = ColorSequence.new(H("21143A"), H("0D0B2B")),
			Transparency = sequence({
				{ 0, 0.94 },
				{ 0.17, 1 },
				{ 0.608, 1 },
				{ 0.731, 0.92 },
				{ 0.91, if backing then 0.89 else 0.28 },
				{ 1, if backing then 0.84 else 0.12 },
			}),
		})
		local shade = layer(4, 21, 1)
		shade.BackgroundColor3 = H("100B27")
		local foil = if grating then Foil.mount(front, frame, rim, key, grating, flash, reduced) else nil
		return function(cf, now, face, larger, dim, style)
			shade.BackgroundTransparency = 1 - (dim or 0)
			local x, y, z = cf:ToOrientation()
			local theta = 27 + 35 * math.sin(1.43 * now + i * 0.5) - math.deg(y) * 2.7 + math.deg(z)
			if not style then
				frame.Rotation = theta
				rim.Rotation = theta + 107
				key.Rotation = theta - 23
			end
			if grating and not style then
				grating.Rotation = 31 + math.deg(z)
				grating.Offset = Vector2.new(0.063 * math.sin(0.68 * now + i * 0.541) - y * 0.209 + x * 0.081, 0)
			end
			local offset = if face
				then -0.96 + 1.911 * E(face, 0.399, 1.361)
				else 0.856 * math.sin(now * 0.987 + i * 0.352) + y * 1.22 + x * 0.64
			if larger then
				offset = 0.51 * sin(now * 1.639 - i * 0.601) + y * 1.857 + x * 0.984
			end
			if reduced then
				offset *= 0.581
			end
			gloss.Rotation = -26 + math.deg(z) * 1.06
			gloss.Offset = Vector2.new(offset, 0)
			prism.Offset = Vector2.new(-0.11 - offset * 0.67, 0.11 * sin(i + now))
			if not style then
				flash.Rotation = gloss.Rotation + 11
				flash.Offset = Vector2.new(offset * 0.81, 0)
			end
			if foil then
				foil(style, now, i * 0.173, math.deg(z) - math.deg(y) * 1.8, dim or 0)
			end
		end
	end
	local finishers = {}

	-- The receipt can show four prints. Two adjacent pages must never share a
	-- slot while React updates the incoming art and its badge layers offscreen.
	local capacity = math.min(#draws, 8)
	local bodies, roots, current, fronts = {}, {}, {}, {}
	for i = 1, capacity do
		local p = part(world, V(1.64, 2.46, 0.028), "182644")
		p.Transparency = 1
		local front = surface(p, Enum.NormalId.Front, 504, 756)
		fronts[i] = front
		roots[i] = mount(front)
		finishers[i] = finish(front, i)
		bodies[i] = p
	end
	local cover = part(world, V(1.64, 2.46, 0.027), "16223A")
	cover.Name = "Paw • blind cover"
	cover.Transparency = 1
	local coverFace = surface(cover, Enum.NormalId.Back, 504, 756)
	mount(coverFace, Holo.back())
	finishers[0] = finish(coverFace, 0)

	-- Covered cards share the same laminated rim. Each result adds a layer
	-- under the grip without keeping a separate animated print on every layer.
	local extra = math.max(0, #draws - 3)
	local edgeOK, edgeLayer = pcall(cardstock, world, capacity + extra)
	if not edgeOK then
		edgeLayer = function(_slot, _pose, _size, _thickness) end
	end
	screen:SetAttribute("Bevel", edgeOK)
	local function paint(slot, i)
		if current[slot] == i then
			return
		end
		local row = draws[i]
		current[slot] = i
		local p = bodies[slot]
		p.Name = row.name
		p:SetAttribute("Draw", i)
		p:SetAttribute("SpeciesId", row.species)
		p:SetAttribute("Level", row.level)
		p:SetAttribute("New", row.new)
		roots[slot]:render(Cards.face(row, reduced))
	end
	-- Only the top three prints ride in the hand. The next hidden print
	-- is mounted beneath them as the top card moves to the tray.
	for i = 1, math.min(3, capacity) do
		paint(i, i)
	end
	local function prepare(first, last)
		local ready = true
		for i = first, last do
			local slot = (i - 1) % capacity + 1
			paint(slot, i)
			local row = draws[i]
			local path, offset, rect
			if row.wrapper then
				path, offset, rect = Textures.wrapper(row.wrapper)
			else
				path, offset, rect = Holo.front(row.id, true)
			end
			local image = fronts[slot]:FindFirstChild(if row.wrapper then "Wrapper" else "Artwork", true)
			if
				not image
				or not image:IsA("ImageLabel")
				or image.Image ~= path
				or image.ImageRectOffset ~= offset
				or image.ImageRectSize ~= rect
				or not image.IsLoaded
			then
				ready = false
			end
		end
		return ready
	end
	local backs = {}
	for i = 1, extra do
		backs[i] = CFrame.new(0.0038 * i, 0.0024 * i, -0.008 - 0.014 * i)
	end
	local remaining = 0
	local function render(view, poses, sizes, now, phase, flipping, t, inspecting, amount, bottom, first, last)
		local cf = poses[0]
		local pos = view * cf
		edgeLayer(0, pos, 1)
		cover.CFrame = lensFrame(pos)
		if cf ~= off then
			finishers[0](cf, now)
		end
		local layers = if bottom then #draws - bottom else 0
		if layers > 0 then
			local tail = view * poses[bottom]
			for j = 1, layers do
				edgeLayer(capacity + j, tail * backs[j], 1, 0.56)
			end
		end
		for j = layers + 1, remaining do
			edgeLayer(capacity + j, view * off, 1, 0.56)
		end
		remaining = layers
		local used = {}
		for i, transform in poses do
			if i == 0 or transform == off then
				continue
			end
			local slot = (i - 1) % capacity + 1
			used[slot] = true
			paint(slot, i)
			local p = bodies[slot]
			local scale = sizes[i] or 1
			edgeLayer(slot, view * transform, scale)
			p.Size = V(1.64 * scale, 2.46 * scale, 0.028) * optical
			p.CFrame = lensFrame(view * transform * A(0, 180, 0))
			-- A prepared page and the unflipped stack share these print slots.
			-- Only expose the perimeter once the corresponding face is revealed.
			local shown = ((phase == "Receipt" or phase == "Exit") and i >= first and i <= last)
				or ((phase == "Flip" or phase == "Choose")
					and (i < flipping or (phase == "Flip" and i == flipping and t >= 0.488)))
			finishers[slot](
				transform,
				now,
				if phase == "Flip" and i == flipping then t else nil,
				phase == "Receipt",
				if inspecting and i ~= inspecting then 0.48 * ease(amount) else 0,
				if shown then Foil.styles[draws[i].rarity] else nil
			)
		end
		for slot, p in bodies do
			if not used[slot] then
				edgeLayer(slot, view * off, 1)
				p.CFrame = lensFrame(view * off)
			end
		end
	end
	return render, prepare
end
return Cards
