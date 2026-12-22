-- Client Play only. The actual pack flow is verified separately, without this harness.
assert(game.PlaceId == 0 and game.RunService:IsStudio() and game.RunService:IsClient(), "Private Client only")
local player = game.Players.LocalPlayer
local gui = player.PlayerGui
local client = player.PlayerScripts.Client
local rs = game.ReplicatedStorage
local React = require(rs.Packages.React)
local Renderer = require(rs.Packages.ReactRoblox)
local Reveal = require(client.ui.PackReveal)
local Collection = require(client.ui.PetCollection)
local Catalog = require(rs.Shared.Pets.PackCatalog)
local pet = require(client.controllers.PetController)
local prior = {}
for _, m in workspace:GetChildren() do
	prior[m] = true
end
pet.Init()
for _, m in workspace:GetChildren() do
	if m.Name == "EchowingCompanions" and not prior[m] then
		m:Destroy()
	end
end
local command = Instance.new("BindableFunction")
command.Name = "TierQA"
assert(not gui:FindFirstChild(command.Name), "Only install TierQA once")
local host = Instance.new("ScreenGui")
host.Name = "TierStageQA"
host.DisplayOrder = 4500
host.ResetOnSpawn = false
host.ClipToDeviceSafeArea = true
host.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
host.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
host.Parent = gui
local root = Renderer.createRoot(host)
local key = 0
local back = { current = nil }
local original = player:GetAttribute("ReducedEffects")
local clock = {}
host.DescendantAdded:Connect(function(node)
	if node.Name == "Hero" and not clock.start then
		clock.start = DateTime.now().UnixTimestampMillis
	elseif node.Name == "Inspect" then
		clock.done = DateTime.now().UnixTimestampMillis
	end
end)
local function row(id, from, to)
	local function stats(l)
		return { damage = Catalog.Coefficient(id, l), hp = Catalog.Health(l), income = Catalog.Rate(id, l) }
	end
	local steps, moves = {}, {}
	for i = from + 1, to do
		table.insert(steps, i)
		if i == 3 then
			table.insert(moves, "R")
		elseif i == 5 then
			table.insert(moves, "Q")
		end
	end
	return {
		species = id,
		fromLevel = from,
		toLevel = to,
		steps = steps,
		moves = moves,
		before = stats(from),
		after = stats(to),
	}
end
local function render(specs, reduced, restore)
	key += 1
	clock = { requested = DateTime.now().UnixTimestampMillis }
	player:SetAttribute("ReducedEffects", reduced == true)
	local b = host.AbsoluteSize
	local phone = game.UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or b.X < 700
		or (b.Y < 560 and b.X < 950)
	local scale = if phone
		then math.min(b.X / 1200, b.Y / 660)
		else math.min(b.X / 960, math.clamp(b.Y / 720, 0.67, 2.8))
	local w, h = b.X / scale, b.Y / scale
	local draws, rows = {}, {}
	for _, spec in specs do
		local r = row(table.unpack(spec))
		table.insert(rows, r)
		for _ = 1, 3 do
			local id = Catalog.ViewKey(r.species)
			table.insert(draws, { id = id, rarity = Collection.species[id].rarity, level = r.toLevel, new = false })
		end
	end
	-- Single-pet visual fixtures also use the same combined deal before the evolution.
	if #draws == 3 then
		for i = 1, 3 do
			table.insert(draws, draws[i])
		end
	end
	local function dismiss()
		root:render(React.createElement("Folder"))
	end
	root:render(React.createElement("Frame", { Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, {
		Scale = React.createElement("UIScale", { Scale = scale }),
		Receipt = React.createElement(Reveal, {
			key = key,
			quantity = #draws / 3,
			draws = draws,
			evolutions = rows,
			receiptOnly = restore == true,
			pack = "Apprentice",
			width = w,
			height = h,
			compact = false,
			collection = Collection.new({}),
			backHandler = back,
			dismiss = dismiss,
			remaining = 0,
		}),
	}))
	return game.HttpService:JSONEncode({
		input = tostring(game.UserInputService.PreferredInput),
		viewport = tostring(workspace.CurrentCamera.ViewportSize),
		scale = scale,
		safe = tostring(b),
		rows = rows,
	})
end
local function inspect()
	local out = {
		stars = {},
		moves = {},
		models = {},
		worlds = 0,
		themes = 0,
		clip = host.ClipToDeviceSafeArea,
		errors = {},
		sheets = {},
		hud = {},
	}
	for _, x in gui:GetChildren() do
		if x:IsA("ScreenGui") and x.Enabled then
			table.insert(out.hud, x.Name)
		end
	end
	for _, x in workspace.CurrentCamera:GetChildren() do
		if x.Name == "EvolutionFocus" then
			out.blur = x.Size
		elseif x.Name == "EvolutionExposure" then
			out.lens = x.Brightness
		end
	end
	for _, x in host:GetDescendants() do
		if x:IsA("WorldModel") then
			out.worlds += 1
		end
		if x.Name:find("^Theme_") then
			out.themes += 1
		end
		if x:IsA("ViewportFrame") and x.Name == "Pet" and x.Visible then
			out.models[x.Parent.Parent.Name] = x:FindFirstChildOfClass("WorldModel") ~= nil
		end
		if x:IsA("TextLabel") and x.Visible then
			if x.Name:find("^Rank") then
				local id = x.Parent.Parent.Parent.Name
				out.stars[id] = (out.stars[id] or 0) + 1
			end
			if x.Name == "Move" and x.Parent.Visible then
				table.insert(out.moves, x.Text)
			end
			if not x.TextFits and (x.Name == "Stats" or x.Name == "Move" or x.Name == "Level") then
				table.insert(out.errors, x.Name .. x.Text)
			end
		end
		if x.Name == "Advance" then
			out.advance = x:IsA("TextButton") and x.Text or x.ClassName
		end
		if x:IsA("ImageLabel") and x.Name:find("^Take") then
			out.sheets[x.Image] = x.IsLoaded or tostring(game.ContentProvider:GetAssetFetchStatus(x.Image))
		end
	end
	out.clock = clock
	return game.HttpService:JSONEncode(out)
end
command.OnInvoke = function(cmd, ...)
	if cmd == "back" then
		if back.current then
			back.current()
			return "ok"
		end
		return "inactive"
	end
	if cmd == "inspect" then
		return inspect()
	end
	if cmd == "close" then
		root:unmount()
		host:Destroy()
		player:SetAttribute("ReducedEffects", original)
		command:Destroy()
		return "closed"
	end
	return render(cmd, ...)
end
command.Parent = gui
return "ready"
