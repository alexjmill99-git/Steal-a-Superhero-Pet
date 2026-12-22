-- The hub ranks current pen earnings and current rebirth-cycle Power. Both can decrease.
local Boards = {}
Boards.__index = Boards
Boards.Limit = 10
Boards.Interval = 60
Boards.Metrics = { "PenIncome", "TotalPower" }

-- OrderedDataStore accepts only integers. Preserve four fractional places in the opening
-- range. Above it assign thirteen significant decimal digits per decade. Even at 1e308
-- every resulting key is an exactly representable Luau integer and stays below 2^53.
local decimalPlaces = 10000
local decadeStart = 1e9
local decadeBase = 1e13
local decadeSpan = 9e12
function Boards.Score(value)
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return nil
	end
	if value < decadeStart then
		return math.round(value * decimalPlaces)
	end
	local mantissa, exponent = string.match(string.format("%.12e", value), "^([%d%.]+)e([%+%-]%d+)$")
	local digits = math.round(tonumber(mantissa) * 1e12)
	return decadeBase + (tonumber(exponent) - 9) * decadeSpan + digits - 1e12
end

function Boards.Value(score)
	if score < decadeBase then
		return score / decimalPlaces
	end
	local packed = score - decadeBase
	local exponent = 9 + math.floor(packed / decadeSpan)
	return (1e12 + packed % decadeSpan) * 10 ^ (exponent - 12)
end

function Boards.Format(value)
	local suffixes = { "", "K", "M", "B", "T", "Qa", "Qn", "Sx", "Sp", "Oc", "No", "Dc" }
	local group = if value >= 1000 then math.floor(math.log10(value) / 3) else 0
	local suffix = suffixes[group + 1]
	if not suffix then
		return string.format("%.3g", value)
	end
	local digits = string.format("%.2f", value / 1000 ^ group):gsub("0+$", ""):gsub("%.$", "")
	return digits .. suffix
end

function Boards.new(storage)
	return setmetatable({ storage = storage, players = {}, lists = {}, nextRead = 0 }, Boards)
end

function Boards:Observe(userId, income, power)
	local rate, total = Boards.Score(income), Boards.Score(power)
	if rate == nil or total == nil then
		return
	end
	local row = self.players[userId]
	if not row then
		row = { sent = {}, nextWrite = 0 }
		self.players[userId] = row
	end
	row.PenIncome, row.TotalPower = rate, total
end

function Boards:Flush(userId, now, closing)
	local row = self.players[userId]
	if not row or row.busy or (not closing and now < row.nextWrite) then
		return
	end
	row.busy = true
	row.nextWrite = now + Boards.Interval
	for _, metric in Boards.Metrics do
		local score = row[metric]
		if row == self.players[userId] and row.sent[metric] ~= score and self.storage.canWrite() then
			-- A leaving server only replaces the snapshot it last observed. A later
			-- server's accepted score must survive an old exit callback.
			local last = row.sent[metric]
			local ok, wrote = pcall(self.storage.write, metric, userId, score, last, closing == true)
			if ok and wrote then
				row.sent[metric] = score
			end
		end
	end
	row.busy = false
end

function Boards:Forget(userId)
	self.players[userId] = nil
end

function Boards:Refresh(now)
	if now < self.nextRead then
		return
	end
	self.nextRead = now + Boards.Interval
	for _, metric in Boards.Metrics do
		local ok, rows = pcall(self.storage.list, metric)
		if ok then
			table.sort(rows, function(a, b)
				return if a.value == b.value then tonumber(a.key) < tonumber(b.key) else a.value > b.value
			end)
			self.lists[metric] = rows
		end
	end
end

local sources = { PenIncome = "PenincomeBoard", TotalPower = "TotalpowerBoard" }

local rgb = Color3.fromRGB
local white = rgb(249, 252, 255)
local navy = rgb(19, 25, 52)
local medals = { rgb(255, 210, 69), rgb(208, 231, 255), rgb(255, 160, 101) }

local function box(parent, name, x, y, w, h, color)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = UDim2.fromScale(x, y)
	frame.Size = UDim2.fromScale(w, h)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0.16, 0)
	frame.Parent = parent
	return frame
end

local function label(parent, name, x, w, color, words, align)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromScale(x, 0.13)
	t.Size = UDim2.fromScale(w, 0.74)
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.Text = words
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end

function Boards.Mount(court)
	local ui = {}
	-- ZoneLife adds non-queryable trees on the client out to Z 71.7.
	-- Project past their canopy and keep the bottom rows above the shrine sightline.
	local wallZ = 80
	for metric, modelName in sources do
		local model = court:WaitForChild(modelName)
		model:ClearAllChildren()
		local cash = metric == "PenIncome"
		local accent = if cash then rgb(71, 248, 185) else rgb(197, 151, 255)
		local origin = CFrame.new(if cash then 12 else -12, 38, wallZ - 0.5) * CFrame.Angles(0, math.pi, 0)
		local function panel(name, y, z, w, h, depth, color)
			local part = Instance.new("Part")
			part.Name = name
			part.Anchored = true
			part.CanCollide = false
			part.Size = Vector3.new(w, h, depth)
			part.CFrame = origin * CFrame.new(0, y, z)
			part.Color = color
			part.Material = Enum.Material.SmoothPlastic
			part.Parent = model
			return part
		end
		local recess = wallZ - 65
		if recess > 1 then
			panel("Backing", 0, recess / 2, 21.8, 23.8, recess, navy)
		end
		panel("Case", 0, 0, 22, 24, 1.4, navy)
		panel("Trim", 0, -0.75, 21.6, 23.6, 0.3, accent)
		local face = Instance.new("SurfaceGui")
		face.Name = "Standings"
		face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		face.PixelsPerStud = 48
		face.MaxDistance = 145
		face.LightInfluence = 0
		face.Parent = panel("Display", 0, -1, 21.1, 23.1, 0.3, navy)
		local title = box(face, "Header", 0.016, 0.013, 0.968, 0.106, accent)
		label(title, "Title", 0.02, 0.96, navy, if cash then "PEN INCOME" else "TOTAL POWER")
		local sub = box(face, "Scope", 0, 0.12, 1, 0.049, navy)
		label(
			sub,
			"Subtitle",
			0.03,
			0.94,
			accent,
			if cash then "GLOBAL TOP 10   •   CASH PER SECOND" else "GLOBAL TOP 10   •   CURRENT REBIRTH"
		)
		local rows = {}
		for rank = 1, Boards.Limit do
			local medal = medals[rank]
			local row = box(
				face,
				"Row" .. rank,
				0.016,
				0.176 + (rank - 1) * 0.081,
				0.968,
				0.074,
				if medal then navy:Lerp(medal, 0.18) elseif rank % 2 == 0 then rgb(42, 53, 84) else rgb(33, 42, 72)
			)
			local badge = box(row, "Badge", 0.01, 0.1, 0.095, 0.8, medal or rgb(61, 75, 110))
			label(badge, "Rank", 0, 1, if medal then navy else white, tostring(rank))
			local portrait = Instance.new("ImageLabel")
			portrait.Name = "Avatar"
			portrait.BackgroundTransparency = 1
			portrait.Position = UDim2.fromScale(0.116, 0.035)
			portrait.Size = UDim2.fromScale(0.078, 0.93)
			portrait.Parent = row
			rows[rank] = {
				avatar = portrait,
				name = label(row, "Player", 0.21, 0.45, medal or white, "", Enum.TextXAlignment.Left),
				value = label(row, "Score", 0.675, 0.31, accent, "", Enum.TextXAlignment.Right),
			}
		end
		ui[metric] = rows
	end
	return ui
end

function Boards:Render(ui, names)
	for metric, rows in ui do
		local list = self.lists[metric]
		for rank, row in rows do
			local entry = list and list[rank]
			if entry then
				local value = Boards.Format(Boards.Value(entry.value))
				row.avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. entry.key .. "&w=150&h=150"
				row.name.Text = names[tonumber(entry.key)] or "User " .. entry.key
				row.value.Text = if metric == "PenIncome" then "$" .. value .. "/s" else value
			else
				row.avatar.Image = ""
				row.name.Text = if rank > 1 then "" elseif list then "No records yet" else "Loading…"
				row.value.Text = "—"
			end
		end
	end
end

return Boards
