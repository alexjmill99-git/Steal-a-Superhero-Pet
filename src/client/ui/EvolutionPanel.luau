local RS = game:GetService("ReplicatedStorage")
local React = require(RS.Packages.React)
local RunService = game:GetService("RunService")
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Card = require(script.Parent.PetCard)
local Catalog = require(RS.Shared.Pets.PackCatalog)
local E = require(RS.Shared.Pets.Evolution)
local Starters = require(RS.Shared.Pets.Starters)
local Pose = require(RS.Shared.Pets.BodyPlanPose)
local Atlas = require(RS.Shared.Pets.AtlasPetRig)
local e, c = React.createElement, K.colors

local function modelFor(id)
	local pet = Starters.ById[id]
	if not pet then
		return nil
	end
	local source = Pose.RigFor(id) or (if id == "L05" then RS:FindFirstChild("DuskbellRig") else nil)
	if not source and RS:FindFirstChild("NextTenPets") then
		for _, item in RS.NextTenPets:GetChildren() do
			if item:IsA("Model") and item:GetAttribute("SpeciesId") == id then
				source = item
				break
			end
		end
	end
	source = source or RS:FindFirstChild(if id == "S02" then "EchowingRig" else pet.Rig)
	return if source and source:IsA("Model") then source:Clone() else Atlas.Build(id)
end

-- Fit the destination once. Each view uses the same camera for both stages. Scale from the authored rest model
-- and ground its bounds each frame so the camera never cancels out the growth.
local function Growth(p)
	local ref = React.useRef(nil)
	local skip = React.useRef(p.skip)
	skip.current = p.skip
	local visible, show = React.useState(false)
	React.useEffect(function()
		local viewport = ref.current
		local ok, model = pcall(modelFor, p.id)
		if not ok or not model then
			return nil
		end
		if not model.PrimaryPart then
			model:Destroy()
			return nil
		end
		local camera = Instance.new("Camera")
		camera.FieldOfView = 34
		camera.Parent = viewport
		viewport.CurrentCamera = camera
		local base = model:GetScale()
		local _, size = model:GetBoundingBox()
		local aspect = p.w / math.max(1, p.h)
		local width = math.max(size.X, size.Z * 0.8)
		local diameter = math.max(size.Y, width / aspect) * p.finish
		local target = Vector3.yAxis * size.Y * p.finish * 0.5
		camera.CFrame = CFrame.lookAt(target + Vector3.new(0.65, 0.26, -1.88) * diameter, target)
		model.Parent = viewport
		local function pose(k)
			model:ScaleTo(base * k)
			local box, extents = model:GetBoundingBox()
			model:PivotTo(model:GetPivot() + Vector3.yAxis * (extents.Y / 2) - box.Position)
		end
		pose(p.start)
		local connection
		local disposed = false
		-- Keep the shared portrait on screen until the mesh is available, including on a cold join.
		task.spawn(function()
			local failed = false
			local loaded = pcall(function()
				game:GetService("ContentProvider"):PreloadAsync({ model }, function(_, status)
					if status ~= Enum.AssetFetchStatus.Success then
						failed = true
					end
				end)
			end)
			if disposed or failed or not loaded then
				return
			end
			show(true)
			local start = os.clock()
			if p.start == p.finish then
				return
			end
			connection = RunService.RenderStepped:Connect(function()
				local t = if skip.current then 1 else math.clamp((os.clock() - start) / 1.05, 0, 1)
				pose(p.start + (p.finish - p.start) * t * t * (3 - 2 * t))
				if t == 1 then
					connection:Disconnect()
				end
			end)
		end)
		return function()
			disposed = true
			if connection then
				connection:Disconnect()
			end
			model:Destroy()
			camera:Destroy()
		end
	end, { p.id, p.start, p.finish })
	return K.frame(0, 0, p.w, p.h, {
		Preview = e("ViewportFrame", {
			ref = ref,
			Visible = visible,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			LightDirection = Vector3.new(-1, -1, 1),
			Ambient = Color3.fromRGB(229, 224, 255),
		}),
		Fallback = if visible
			then nil
			else Card.compact({ id = Catalog.ViewKey(p.id), w = p.w, h = p.h, level = p.level }),
	})
end

local rgb = Color3.fromHex
local Art = require(script.Parent.PackRevealArt)
local Icons = require(script.Parent.PetAbilityIcons)
local short = require(script.Parent.HudFixtures).short
local PenIncome = require(script.Parent.PenIncome)
local gold, mint, lilac = rgb("FFDC58"), rgb("69FFBC"), rgb("CFB4FF")
local white, muted = rgb("FFFFFF"), rgb("BBD0F3")
local left = Enum.TextXAlignment.Left

local function panel(x, y, w, h, top, bottom, children, studded)
	if studded then
		children.Studs = e("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = K.studs,
			ImageTransparency = 0.68,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(30, 30),
			ZIndex = 0,
		}, { Round = K.corner(13) })
	end
	children.Corner = K.corner(13)
	children.Edge = K.stroke(rgb("0D1535"), 2)
	children.Shade = e("UIGradient", { Color = ColorSequence.new(rgb(top), rgb(bottom)), Rotation = 85 })
	return K.frame(x, y, w, h, children, { BackgroundTransparency = 0, BackgroundColor3 = white, ZIndex = 3 })
end

local function text(value, x, y, w, h, size, color, align)
	return K.label(
		value,
		x,
		y,
		w,
		h,
		size,
		{ TextColor3 = color or white, TextXAlignment = align or Enum.TextXAlignment.Center, TextWrapped = true }
	)
end

local function starRow(level, w, y)
	local stars = {}
	local width = math.min(29, w / 6)
	for i = 1, E.MaxLevel do
		stars[i] = text(
			"★",
			(w - width * E.MaxLevel) / 2 + (i - 1) * width,
			y,
			width,
			31,
			25,
			if i <= level then gold else rgb("53618B")
		)
	end
	return K.frame(0, 0, w, 0, stars, { ZIndex = 5 })
end

local function walletPanel(p)
	local w, h, g = p.w, p.h, E.Grants
	local wallet = p.wallet
	local wins = if workspace:GetServerTimeNow() >= wallet.reset then 0 else wallet.wins
	local list = {
		{ "Packs", "Open earned packs", wallet.intro, g.goal, g.intro },
		{ "Pets", "Guardian wins", wins, g.goal, g.repeatWin },
		{ "Rewards", "Daily reward", nil, nil, g.daily },
		{ "Power", "Guardian", nil, nil, g.guardian },
		{ "Worlds", "First region clear", nil, nil, g.region },
	}
	local body = {}
	for i, entry in list do
		local count = entry[3]
		local complete = count and count == entry[4]
		body[i] = panel(2, 3 + (i - 1) * 49, w - 41, 43, "334C85", "26386A", {
			Icon = K.icon(if i == 1 then "Shop" else entry[1], 9, 5, 33, 33),
			Label = text(entry[2], 48, 0, w - 217, 43, 16, white, left),
			Progress = if count then text(count .. "/" .. entry[4], w - 168, 0, 52, 43, 16, muted) else nil,
			Amount = text(
				if complete then "✓" else "+" .. entry[5] .. " ◆",
				w - 114,
				0,
				67,
				43,
				18,
				if complete then mint else gold
			),
		})
	end
	return panel(0, 0, w, h, "483984", "142044", {
		Title = text("Evolution Shards", 18, 5, w - 164, 44, 21, white, left),
		Balance = text("◆ " .. short(wallet.balance), w - 151, 5, 93, 44, 19, lilac),
		Close = M.button("×", w - 45, 7, 37, 36, c.Health, p.close, 26),
		List = M.scroll(16, 52, w - 28, h - 95, 250, body),
		Hint = text("Wins reset at 00:00 UTC   ·   Recycle max-level spares", 8, h - 42, w - 16, 38, 13, muted),
	}, true)
end

local function stat(icon, label, value, nextValue, y, w, h)
	local compact = h < 38
	local size = if compact then 15 else 18
	local iconSize = math.min(32, h - 4, w * 0.104)
	return K.frame(0, y, w, h, {
		Art = K.icon(icon, 0, (h - iconSize) / 2, iconSize, iconSize),
		Label = text(label, iconSize + 3, 0, w * 0.38 - iconSize - 2, h, size, white, left),
		Before = text(tostring(value), w * 0.375, 0, w * 0.24, h, size - 1, muted),
		Arrow = text("→", w * 0.61, 0, w * 0.105, h, size + 4, white),
		After = text(tostring(nextValue), w * 0.71, 0, w * 0.29, h, size + 1, mint),
		Rule = K.frame(4, h - 1, w - 8, 1, {}, { BackgroundColor3 = white, BackgroundTransparency = 0.87 }),
	})
end

local function Review(p)
	local w, h = p.w, p.h
	local skipped, skip = React.useState(p.reduced)
	React.useEffect(function()
		if not p.done or p.reduced then
			return nil
		end
		local timer = task.delay(1.1, function()
			skip(true)
		end)
		return function()
			if coroutine.status(timer) ~= "dead" then
				task.cancel(timer)
			end
		end
	end, { p.done })
	local q = p.preview.rows[1]
	local pet = Catalog.Pets[q.species]
	local recycle = q.action == "Recycle"
	local compact = h < 330
	local margin = if compact then 9 else 13
	local width = math.floor(w * 0.43)
	local x = width + margin * 2
	local right = w - x - margin
	local foot = if compact then 46 else 59
	local stageH = h - margin * 2 - foot
	local head = if compact then 36 else 46
	local before, after = q.beforeStats, q.stats
	local level = if recycle
		then "Max"
		elseif p.done then "Lv " .. q.nextLevel
		else "Lv " .. q.level .. "  →  " .. q.nextLevel
	local title = if recycle
		then (if p.done then "Recycled!" else "Recycle")
		elseif p.done then "Evolved!"
		else "Evolve"
	local stage = {
		Sky = e("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Art.observatory,
			ImageColor3 = rgb("B19BED"),
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 1,
		}, { Corner = K.corner(12) }),
		Glow = K.frame(0, 0, width, stageH, {
			Light = e("ImageLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Image = "rbxasset://textures/particles/glow.png",
				ImageColor3 = rgb("87F9FF"),
				ImageTransparency = 0.23,
			}),
		}, { ZIndex = 2 }),
		Name = text(pet.name, 6, 2, width - 12, head, if #pet.name > 15 then 17 elseif compact then 19 else 23),
		Stars = starRow(q.nextLevel, width, stageH - 37),
	}
	local artH = stageH - head - 34
	stage.Model = K.frame(3, head, width - 6, artH, {
		Body = if recycle
			then Card.compact({ id = Catalog.ViewKey(q.species), w = width - 6, h = artH, level = q.level })
			else e(Growth, {
				key = q.species,
				id = q.species,
				level = q.nextLevel,
				w = width - 6,
				h = artH,
				start = if p.reduced then after.scale else before.scale,
				finish = after.scale,
				skip = skipped,
			}),
	}, { ZIndex = 4 })
	local content = {
		Stage = panel(margin, margin, width, stageH, "373473", "132543", stage),
		Title = text(title, x + 4, margin - 3, right * 0.5, head, if compact then 19 else 24, gold, left),
		Level = text(level, x + right * 0.43, margin - 3, right * 0.56 - 38, head, if compact then 16 else 20, white),
		Close = M.button("×", w - margin - 34, margin, 34, 33, c.Health, if p.waiting then nil else p.close, 26),
	}
	if recycle then
		local mid = margin + head + math.max(0, (stageH - head - 164) / 2)
		content.Yield = text(
			if q.reason then q.reason else "+" .. q.gain .. (if q.gain == 1 then " shard" else " shards"),
			x,
			mid,
			right,
			36,
			20,
			mint
		)
		content.Quantity = text(
			q.used .. " / " .. q.spares .. (if q.spares == 1 then " spare" else " spares"),
			x,
			mid + 37,
			right,
			28,
			17
		)
		if not p.done and q.spares > 0 and Catalog.Policies[q.species].refund > 0 then
			for i, delta in { -1, 1, q.spares } do
				local amount = math.clamp(q.used + delta, 1, q.spares)
				content["Qty" .. i] = M.button(
					({ "−1", "+1", "Max" })[i],
					x + (i - 1) * right / 3,
					mid + 74,
					right / 3 - 5,
					40,
					c.Worlds,
					if amount ~= q.used and not p.waiting
						then function()
							p.quantity(amount)
						end
						else nil
				)
			end
		end
		content.Left = text(q.remaining .. " kept", x, mid + (if p.done then 72 else 119), right, 28, 15, muted)
	else
		local bar = if compact then 29 else 44
		local rowH = (stageH - head - bar - 6) / 4
		local function rate(stats)
			return "$" .. PenIncome.format(stats.income * (if p.pen then p.multiplier else 1))
		end
		local stats = {
			stat("Power", "Damage", "×" .. before.damage, "×" .. after.damage, 0, right, rowH),
			stat("Health", "HP", before.hp, after.hp, rowH, right, rowH),
			stat("Cash", "Pen/s", rate(before), rate(after), rowH * 2, right, rowH),
			stat("Pets", "Size", "×" .. before.scale, "×" .. after.scale, rowH * 3, right, rowH),
		}
		content.Stats = K.frame(x, margin + head, right, rowH * 4, stats, { ZIndex = 4 })
		local move = q.moves[1]
		local slot = table.find(E.Unlocks, q.nextLevel)
		local icon = slot and Icons.BySpecies[q.species] and Icons.BySpecies[q.species][slot]
		local score = Starters.Score(q.species, q.nextLevel)
		local note = if move
			then move
			elseif score and Catalog.Rules.rating then ("Est. rating   %.1f  →  %.1f"):format(
				Starters.Score(q.species, q.level),
				score
			)
			else "Lv " .. q.nextLevel
		content.Note = panel(
			x,
			margin + stageH - bar,
			right,
			bar,
			if move then "914DEF" else "314C80",
			if move then "512EB3" else "27365C",
			{
				Icon = if icon
					then e("ImageLabel", {
						BackgroundTransparency = 1,
						Image = icon.image,
						ImageRectOffset = icon.offset,
						ImageRectSize = icon.rectSize,
						Position = UDim2.fromOffset(6, 1),
						Size = UDim2.fromOffset(bar - 2, bar - 2),
						ZIndex = 4,
					})
					else nil,
				Text = text(
					note,
					if move then bar + 8 else 2,
					0,
					right - (if move then bar + 12 else 4),
					bar,
					if compact then 13 else 16,
					if move then gold else muted
				),
			}
		)
	end
	local cost = if recycle then "◆ " .. short(q.balance) .. "  →  " .. short(q.after)
		elseif q.spend > 0 and q.used == 0 then "◆ " .. q.spend
		elseif q.spend > 0 then ("%d spare%s  +  ◆ %d"):format(q.used, if q.used == 1 then "" else "s", q.spend)
		else ("%d spare%s"):format(q.used, if q.used == 1 then "" else "s")
	local sub = if recycle then "Shard balance"
		elseif q.reason then q.reason
		elseif q.spend > 0 then ("◆ %s → %s   ·   %d kept"):format(q.balance, q.after, q.remaining)
		else q.remaining .. " kept   ·   0 shards"
	local y = h - foot
	content.Price = text(
		cost,
		margin,
		y - 5,
		width,
		foot * 0.52,
		if compact then 15 else 18,
		if q.spend > 0 or recycle then lilac else white
	)
	content.Kept = text(
		sub,
		margin,
		y + foot * 0.43 - 5,
		width,
		foot * 0.44,
		if compact then 13 else 15,
		if q.reason then c.Health else muted
	)
	local action = if p.done
		then (if p.equip then "Make primary" else "Continue")
		elseif not p.enabled then "Paused"
		elseif recycle then "Recycle " .. q.used
		elseif q.reason then "Get shards"
		else "Spend " .. q.spend .. " shards"
	local callback = if p.done
		then p.equip or p.close
		elseif not p.enabled then nil
		elseif q.reason then (if recycle then nil else p.earn)
		else p.confirm
	content.Accept = M.button(
		if p.waiting then "Saving…" else action,
		x,
		y,
		right,
		foot - margin,
		if q.spend > 0 and not p.done then c.Pets else c.Upgrades,
		if p.waiting then nil else callback,
		if compact then 17 else 21
	)
	if p.done and p.equip then
		content.Continue = M.button("Continue", margin, y, width, foot - margin, c.Worlds, p.close, 17)
		content.Price, content.Kept = nil, nil
	end
	if p.done and not skipped and not recycle then
		content.Skip = M.button("Skip", margin + width - 61, margin + head, 54, 29, c.Deep, function()
			skip(true)
		end, 13)
	end
	return panel(0, 0, w, h, "405995", "17274F", content, true)
end

return function(p)
	return if p.walletOnly then walletPanel(p) else e(Review, p)
end
