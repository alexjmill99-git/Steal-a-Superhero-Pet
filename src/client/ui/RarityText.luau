-- The shop and world nameplates use identical rank, fill, stroke and motion.
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local ink = Color3.fromHex("152239")
local RarityText = {}

function RarityText.create(view, rarity, hex)
	local rank = table.find(Catalog.BandNames, rarity) or #Catalog.BandNames
	local color = Color3.fromHex(hex)
	local white = Color3.new(1, 1, 1)
	local label = Instance.new("TextLabel")
	label.Name = "Rarity"
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = string.upper(rarity)
	label.TextColor3 = color
	view.rarity = label
	local rim = Instance.new("UIStroke")
	rim.Color = ink
	rim.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	rim.Thickness = 0.085
	rim.Parent = label
	if rank == 1 then
		return
	end
	local h = color:ToHSV()
	local accent = Color3.fromHSV((h + (rank - 2) * 0.042) % 1, 0.49, 1)
	local fill = Instance.new("UIGradient")
	label.TextColor3 = white
	fill.Rotation = if rank == 2 then 90 else 20
	fill.Color = if rank == 2 then ColorSequence.new(white, color) else ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.32, color),
		ColorSequenceKeypoint.new(0.5, white),
		ColorSequenceKeypoint.new(0.68, accent),
		ColorSequenceKeypoint.new(1, color),
	})
	fill.Parent = label
	if rank >= 4 then
		view.sweep = fill
		view.speed = 1.2 + rank * 0.17
	end
	if rank >= 6 then
		rim.Color = white
		rim.Thickness = 0.105
		local edge = Instance.new("UIGradient")
		edge.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, ink),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV(h, 0.86, 0.48)),
			ColorSequenceKeypoint.new(1, ink),
		})
		edge.Parent = rim
		view.edge = edge
		view.spin = rank >= 8
	end
end

function RarityText.update(view, now, reduced)
	local t = if reduced then 0 else now * view.speed
	view.sweep.Offset = Vector2.new(0.39 * math.sin(t), 0)
	if view.edge then
		view.edge.Offset = Vector2.new(-0.32 * math.sin(t), 0)
		if view.spin then
			view.edge.Rotation = math.deg(t * 0.46) % 360
		end
	end
end

return RarityText
