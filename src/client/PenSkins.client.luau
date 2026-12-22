-- Dresses every home pen in the skin its owner has earned. The server names the skin; this script
-- builds it locally, hides the plain pen underneath and plays the change on the shared clock.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local client = script.Parent
local PenSkins = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PenSkins"))
local kits = client:WaitForChild("penskins")
local Kit = require(kits:WaitForChild("Kit"))
local Common = require(kits:WaitForChild("Common"))
local feedback = client:WaitForChild("feedback")
local Settings = require(feedback:WaitForChild("Settings"))
local Sound = require(feedback:WaitForChild("Sound"))
local Toasts = require(feedback:WaitForChild("Toasts"))

local C, V = CFrame.new, Vector3.new
local GROUND = Common.GROUND
local ease, back = Common.ease, Common.back
local FAR = 330 -- standing effects freeze past this distance from the camera
local Beats = PenSkins.Beats

local home = Instance.new("Folder")
home.Name = "PenSkinVisuals"
home.Parent = workspace

local NEAR = 240 -- moving parts rest past this distance
local loaded = {} -- [kit] = { spec, models, sheets, fence } | "loading"
local dressed = {} -- [plot] = view
local surges = {}
local active = {} -- every view still on show, including a skin that is about to be replaced

local sheets = {}
local function flipbook(name)
	while sheets[name] == "loading" do
		task.wait(0.1)
	end
	if not sheets[name] then
		sheets[name] = "loading"
		local module = kits:WaitForChild("Sheets"):FindFirstChild(name)
		local ok, sheet = pcall(Kit.Sheet, module)
		sheets[name] = if ok then sheet else nil
		if not ok then
			warn("Pen effect sheet unavailable:", name, sheet)
		end
	end
	return sheets[name]
end

local function load(name)
	while loaded[name] == "loading" do
		task.wait(0.1)
	end
	if loaded[name] then
		return loaded[name]
	end
	loaded[name] = "loading"
	local ok, result = pcall(function()
		local folder = kits:WaitForChild(name)
		if name == "Shared" then
			return { models = Kit.Meshes(folder) }
		end
		local shared = load("Shared")
		assert(shared, "win badges are not ready")
		local spec = require(folder:WaitForChild("Layout"))
		local models = Kit.Meshes(folder)
		for key, model in shared.models do
			models[key] = model
		end
		for _, list in { spec.Flames, spec.Panels, { { sheet = spec.Reveal.surge } } } do
			for _, item in list do
				if item.sheet then
					flipbook(item.sheet)
				end
			end
		end
		return { spec = spec, models = models, sheets = sheets, fence = Common.Fence(models) }
	end)
	if not ok then
		-- The plain pen stays visible until a skin can be built. Mesh memory frees up as players
		-- move between floors, so callers may try again.
		warn("Pen skin unavailable:", name, result)
	end
	loaded[name] = if ok then result else nil
	home:SetAttribute(name, if ok then (if Kit.Fallback then "ready, editable: " .. Kit.Fallback else "ready") else tostring(result))
	return if ok then result else nil
end

-- One flipbook image. Slow, soft sheets blend between neighbouring frames.
-- Solid looks overlap their two frames at full strength, so a cloud never turns see-through between them.
local DENSE = { Cloud = true, Cloudbank = true, Galaxy = true, Pour = true, Vapour = true }
local function film(parent, sheet, soft, alpha, color, name)
	local view = { cell = sheet.cell, alpha = alpha or 0, labels = {}, dense = DENSE[name] }
	for i = 1, if soft then 2 else 1 do
		local label = Instance.new("ImageLabel")
		label.Name = "Sheet"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.ImageContent = sheet.content
		label.ImageRectSize = Vector2.one * sheet.cell
		label.ImageTransparency = view.alpha
		label.ImageColor3 = color or Color3.new(1, 1, 1)
		label.Parent = parent
		view.labels[i] = label
	end
	return view
end
local function show(view, position, fade)
	local index = math.floor(position) % 16
	local mix = position % 1
	for i, label in view.labels do
		local k = (index + i - 1) % 16
		label.ImageRectOffset = Vector2.new(k % 4, math.floor(k / 4)) * view.cell
		local weight = if #view.labels == 1 then 1 elseif i == 1 then 1 - mix else mix
		if view.dense then
			weight = math.min(1, weight * 2)
		end
		label.ImageTransparency = 1 - (1 - view.alpha) * weight * (fade or 1)
	end
end

local function board(sheet, parent, soft, spot)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NiagaraFilm"
	gui.LightInfluence = 0
	gui.Brightness = if spot then spot.glow else 1
	gui.MaxDistance = FAR + 200
	gui.ClipsDescendants = false
	local pivot = Instance.new("Attachment")
	pivot.Name = "FilmPivot"
	pivot.Parent = workspace.Terrain
	gui.Adornee = pivot
	gui.Parent = parent
	return { gui = gui, film = film(gui, sheet, soft, 0, spot and spot.color, spot and spot.sheet), pivot = pivot }
end
local function place(b, base, w, h)
	b.gui.Size = UDim2.fromScale(w, h)
	b.pivot.WorldPosition = base + V(0, h / 2, 0)
end
local function drop(b)
	b.gui:Destroy()
	b.pivot:Destroy()
end

-- A flipbook on a fixed plane, seen from both sides: aurora, light shafts, arcs, falling water.
local function screen(sheet, parent, spot)
	local plane = Instance.new("Part")
	plane.Name = "NiagaraPlane"
	plane.Anchored, plane.CanCollide, plane.CanTouch, plane.CanQuery, plane.CastShadow = true, false, false, false, false
	plane.Transparency = 1
	plane.Size = V(spot.w, spot.h, 0.05)
	local films = {}
	for i, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "NiagaraFilm"
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.Brightness = spot.glow
		gui.Active = false
		gui.MaxDistance = FAR + 200
		gui.Parent = plane
		films[i] = film(gui, sheet, spot.soft, spot.alpha, spot.color, spot.sheet)
	end
	plane.Parent = parent
	return { plane = plane, films = films }
end

local function surge(view, at, w, h, start, length)
	local sheet = view.kit.sheets[view.kit.spec.Reveal.surge]
	if type(sheet) ~= "table" then
		return
	end
	local b = board(sheet, view.folder)
	b.gui.Enabled = false
	place(b, at, w, h)
	table.insert(surges, { b = b, start = start, length = length, view = view })
end

local function clone(view, key, at, stretch, parent)
	local model = view.kit.models[key]:Clone()
	if stretch and stretch ~= 1 then
		for _, p in model:GetChildren() do
			p.Size *= V(stretch, 1, 1)
		end
	end
	model:PivotTo(at)
	model.Parent = parent or view.folder
	return model
end
local function shadows(model)
	for _, name in { "Paint", "Pale" } do
		local paint = model:FindFirstChild(name)
		if paint then
			paint.CastShadow = true
		end
	end
end

-- Plain pen parts keep every server-owned property. Only local transparency and colour change.
local function conceal(view, part)
	if view.hidden[part] ~= nil then
		return
	end
	view.hidden[part] = true
	part.LocalTransparencyModifier = 1
	-- A lift that began before the change puts its platform back when it ends.
	table.insert(view.connections, part:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
		if part.LocalTransparencyModifier < 1 and not view.dead then
			part.LocalTransparencyModifier = 1
		end
	end))
	part:SetAttribute("SkinHidden", true)
	local gui = part:FindFirstChildWhichIsA("SurfaceGui")
	if gui then
		gui.Enabled = false
	end
end
local function waveAt(view, position)
	if not view.at then
		return 0
	end
	local p = view.frame:PointToObjectSpace(position)
	return Beats.slam + Common.Order[view.kit.spec.Reveal.order](p, Beats.wave)
end
-- The lift game repaints its plates bronze, silver and gold as the lift levels up. Those
-- earned metals stay readable on every skin, so only plates without one take the skin's glow.
local PLAIN_PLATE = { [2] = Color3.fromHex("566E73"), [3] = Color3.fromHex("88B5AD") }
local function same(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
end
local function glowPlate(view, part, tint)
	local real = view.tinted[part]
	local plain = PLAIN_PLATE[tonumber(part.Name:match("^Tier(%d)"))]
	local writing = false
	local function paint()
		if writing or view.dead then
			return
		end
		real[1] = part.Color
		writing = true
		if plain and same(part.Color, plain) then
			part.Color, part.Material = tint, Enum.Material.Neon
		else
			part.Material = real[2]
		end
		writing = false
	end
	table.insert(view.connections, part:GetPropertyChangedSignal("Color"):Connect(function()
		if not same(part.Color, tint) then
			paint()
		end
	end))
	paint()
end
local function adopt(view, part)
	if not part:IsA("BasePart") or part:IsDescendantOf(view.folder) then
		return
	end
	local spec, name = view.kit.spec, part.Name
	local tint = if part.Parent and part.Parent.Name == "PenDispatch" then nil else spec.Tint[name]
	if not Common.Hidden[name] and not tint and part.Parent ~= view.plot:FindFirstChild("BasePalette") then
		return
	end
	local function apply()
		if view.dead then
			return
		end
		if tint then
			if not view.tinted[part] then
				view.tinted[part] = { part.Color, part.Material }
				if name:match("^Tier") then
					glowPlate(view, part, tint)
				else
					part.Color = tint
				end
			end
		else
			conceal(view, part)
		end
	end
	if view.at then
		table.insert(view.events, { at = if Common.Lodge[name] then Beats.erupt else waveAt(view, part.Position), run = apply })
	else
		apply()
	end
end

local clear
function clear(view)
	if view.dead then
		return
	end
	view.dead = true
	active[view] = nil
	if view.old then
		clear(view.old)
		view.old = nil
	end
	for _, connection in view.connections do
		connection:Disconnect()
	end
	for part in view.hidden do
		part.LocalTransparencyModifier = 0
		part:SetAttribute("SkinHidden", nil)
		local gui = part:FindFirstChildWhichIsA("SurfaceGui")
		if gui then
			gui.Enabled = true
		end
	end
	for part, value in view.tinted do
		part.Color, part.Material = value[1], value[2]
	end
	for _, flame in view.flames do
		drop(flame.b)
	end
	for _, item in view.rising do
		item.model:Destroy()
	end
	for _, light in view.lights do
		light.point:Destroy()
	end
	for _, model in view.station do
		model:Destroy()
	end
	view.folder:Destroy()
end

-- Pieces wait out of sight, then arrive on their beat in the skin's own way.
local function pose(item, u)
	local offset, turn, size = item.enter[2](u, item.depth, item.away)
	item.model:ScaleTo(math.max(0.01, size))
	item.model:PivotTo((item.to + item.up:VectorToWorldSpace(offset)) * turn)
end
local function rise(view, model, frameTo, at, depth, enter)
	if not view.at then
		return
	end
	local kind = Common.Enter[enter or view.kit.spec.Reveal.fence]
	local away = view.frame:PointToObjectSpace(frameTo.Position) - Common.Heart
	local item = { model = model, to = frameTo, at = at, depth = depth, enter = kind, away = V(away.X, 0, away.Z), up = view.frame }
	pose(item, 0)
	model.Parent = nil
	table.insert(view.rising, item)
	return item
end

local function dressStation(view)
	local station = view.plot:FindFirstChild("TrainingPoint")
	local deck = station and station:FindFirstChild("TrainingDeckHull")
	local stand = station and station:FindFirstChild("UpgradeStand")
	local case = stand and stand:FindFirstChild("Case")
	local function own(key, name, at, depth)
		local model = clone(view, key, at, 1, station)
		model.Name = name
		view.station[name] = model
		shadows(model)
		local item = rise(view, model, at, waveAt(view, at.Position), depth, "rise")
		if item then
			item.home = station
			model.Parent = station -- a lift may start mid-change and needs its bar here
		end
		model.Destroying:Once(function()
			view.station[name] = nil
		end)
	end
	if deck and not view.station.PenSkinBar then
		local floor = deck.CFrame * C(0, -deck.Size.Y / 2, 0)
		own("LiftDeck", "PenSkinDeck", floor, 2)
		own("LiftBar", "PenSkinBar", floor * C(Common.Bar), 5)
	end
	if case and not view.station.PenSkinMonitor then
		own("Monitor", "PenSkinMonitor", case.CFrame * C(0, -3.41, 0), 7)
	end
end

local function showBadge(view, index, celebrate)
	if view.badges[index] or not view.kit.models[string.format("Badge%02d", index)] then
		return
	end
	local at = view.frame * Common.Badge(index)
	local model = clone(view, string.format("Badge%02d", index), at)
	view.badges[index] = model
	if celebrate then
		model:PivotTo(at * C(0, 0, -6))
		model:ScaleTo(0.01)
		table.insert(view.pops, { model = model, to = at, start = celebrate })
	elseif view.at then
		rise(view, model, at, waveAt(view, at.Position), 6)
	end
end

local function dress(plot)
	local name = plot:GetAttribute("PenSkin")
	local current = dressed[plot]
	if current and current.name == name and not current.dead then
		return
	end
	local floor = plot:FindFirstChild("PenFloor")
	if not name or not floor then
		if current then
			clear(current)
			dressed[plot] = nil
		end
		return
	end
	local kit = load(name)
	for _ = 1, 20 do
		if kit or plot:GetAttribute("PenSkin") ~= name then
			break
		end
		task.wait(3)
		kit = load(name)
	end
	if not kit or plot:GetAttribute("PenSkin") ~= name or dressed[plot] ~= current or not floor:IsDescendantOf(workspace) then
		return
	end
	local spec = kit.spec
	local at = plot:GetAttribute("PenSkinAt")
	local late = if type(at) == "number" then workspace:GetServerTimeNow() - at else 1e9
	if late > 30 then
		at = nil
	elseif late > 0.9 then
		at = workspace:GetServerTimeNow() -- the kit finished late, so start the change now
	end
	local view = {
		name = name, plot = plot, kit = kit, frame = floor.CFrame * C(0, 6.515, -7), folder = Instance.new("Folder"),
		hidden = {}, tinted = {}, connections = {}, flames = {}, lights = {}, rising = {}, screens = {}, movers = {}, riders = {}, events = {}, pops = {}, station = {}, badges = {},
		at = at, mask = plot:GetAttribute("PenClears") or 0,
	}
	view.folder.Name = plot.Name
	view.folder.Parent = home
	dressed[plot], active[view] = view, true
	if current and not current.dead then
		if at then
			if current.old then
				clear(current.old)
				current.old = nil
			end
			for _, model in table.clone(current.station) do
				model:Destroy()
			end
			view.old = current
			table.insert(view.events, { at = Beats.erupt - 0.05, run = function()
				if view.old then
					clear(view.old)
					view.old = nil
				end
			end })
		else
			clear(current)
		end
	end
	local base = view.frame

	local reveal = spec.Reveal
	local lodge = clone(view, "Lodge", base)
	shadows(lodge)
	rise(view, lodge, base, Beats.erupt, 25, reveal.lodge or "rise")
	view.trophy = clone(view, "Trophy", base)
	shadows(view.trophy)
	rise(view, clone(view, "Trough", base), base, waveAt(view, (base * C(-11.75, 0, 23)).Position), 3, "rise")
	for i, item in kit.fence do
		if i % 30 == 0 and not at then
			task.wait()
		end
		local to = base * item[2]
		local model = clone(view, item[1], to, item[3])
		if item[1]:match("^Post") or item[1]:match("^GatePost") then
			shadows(model)
		end
		local flat = item[1] == "Grate" or item[1] == "GrateCorner"
		rise(view, model, to, waveAt(view, to.Position), if flat then 0.8 else 6.5, if flat then (reveal.edge or "rise") else nil)
	end
	if view.dead then
		return
	end
	local boardAt = base * Common.Board
	rise(view, clone(view, "BadgeBoard", boardAt), boardAt, waveAt(view, boardAt.Position), 6)
	local plate = plot:FindFirstChild("PenGatePlate", true)
	local plateAt = if plate then plate.CFrame else base * C(13.48, GROUND + 2.33, -23.42)
	rise(view, clone(view, "NameFrame", plateAt), plateAt, waveAt(view, plateAt.Position), 6)

	-- Parts with their own motion. Trophy parts ride with the trophy until it lands.
	for i, spot in spec.Pieces do
		local to = base * spot.at
		local model = clone(view, spot.key, to)
		if spot.owner ~= "Aura" then
			shadows(model)
		end
		local mover = { model = model, spot = spot, to = to, phase = i * 0.61, ready = not at }
		table.insert(view.movers, mover)
		if at then
			if spot.owner == "Trophy" and not spot.start then
				mover.rides = true
			else
				local start = spot.start
					or (if spot.owner == "Lodge" then Beats.erupt + 0.35 elseif spot.owner == "Aura" then Beats.badge - 0.7 else waveAt(view, to.Position))
				local item = rise(view, model, to, start, 6, spot.enter or (if spot.owner == "Fence" then nil else "grow"))
				item.mover = mover
			end
		end
	end

	for _, wall in spec.Walls do
		local p = Instance.new("Part")
		p.Name = "Wall"
		p.Anchored, p.CanTouch, p.CanQuery, p.CastShadow, p.Transparency = true, false, false, false, 1
		p.Size, p.CFrame = wall[2], base * wall[1]
		p.Parent = view.folder
	end
	local function startOf(owner, world)
		if not at then
			return 0
		end
		return if owner == "Trophy" then Beats.slam + (reveal.settle or 0)
			elseif owner == "Lodge" then Beats.erupt + 0.4
			elseif owner == "Aura" then Beats.badge - 0.7
			else waveAt(view, world) + 0.18
	end
	for _, spot in spec.Flames do
		local sheet = kit.sheets[spot.sheet]
		if type(sheet) == "table" then
			local b = board(sheet, view.folder, spot.soft, spot)
			local world = base * spot.at
			place(b, world, spot.w, spot.h)
			b.gui.Enabled = not at
			table.insert(view.flames, { b = b, spot = spot, world = world, start = startOf(spot.owner, world), live = not at })
		end
	end
	for _, spot in spec.Panels do
		local sheet = kit.sheets[spot.sheet]
		if type(sheet) == "table" then
			local b = screen(sheet, view.folder, spot)
			local world = base * spot.at
			b.plane.CFrame = world
			for _, f in b.films do
				show(f, 0, if at then 0 else 1)
			end
			table.insert(view.screens, { b = b, spot = spot, world = world, start = startOf(spot.owner, world.Position), live = not at })
		end
	end
	for _, item in spec.Lights do
		local point = Instance.new("Attachment")
		point.Name = "PenSkinLight"
		point.Parent = workspace.Terrain
		point.WorldPosition = base * item.at
		local light = Instance.new("PointLight")
		light.Range, light.Color, light.Shadows, light.Brightness = item.range, item.color, false, if at then 0 else item.power
		light.Parent = point
		table.insert(view.lights, { point = point, light = light, power = item.power, start = if not at or item.owner == "Lodge" then Beats.erupt else Beats.slam })
	end

	table.insert(view.connections, plot.DescendantAdded:Connect(function(part)
		if view.dead then
			return
		end
		adopt(view, part)
		if part.Name == "TrainingDeckHull" or part.Name == "Case" then
			dressStation(view)
		end
	end))
	for _, part in plot:GetDescendants() do
		adopt(view, part)
	end
	dressStation(view)
	local newest = 0
	for index in PenSkins.Order do
		if PenSkins.Earned(view.mask, index) then
			newest = index
		end
	end
	for index in PenSkins.Order do
		if PenSkins.Earned(view.mask, index) then
			showBadge(view, index, if at and index == newest then Beats.badge else nil)
		end
	end

	if at then
		local owner = Players:GetPlayerByUserId(plot:GetAttribute("OwnerUserId") or 0)
		local head = owner and owner.Character and owner.Character:FindFirstChild("Head")
		view.from = if head then head.Position + V(0, 4, 0) else (base * C(0, 0, -30)).Position
		view.mine = owner == Players.LocalPlayer
		view.trophy:PivotTo(C(0, -500, 0))
		local seat = base * C(spec.Trophy.head)
		local function cue(when, list, origin)
			table.insert(view.events, { at = when, run = function()
				local layers = {}
				for i, layer in list do
					layers[i] = table.clone(layer)
					layers[i].origin = origin
				end
				Sound.PlayLayers(layers)
			end })
		end
		cue(0, spec.Sounds.lift, view.from)
		cue(Beats.erupt, spec.Sounds.erupt, seat.Position)
		cue(Beats.slam, spec.Sounds.slam, seat.Position)
		cue(Beats.badge + 0.42, spec.Sounds.badge or { { cue = "BankSeal" } }, (base * Common.Board).Position)
		local full = not Settings.Reduced()
		for _, x in if full then { -14, -5, 5, 14 } else { -8, 8 } do
			surge(view, base * V(x, GROUND, 25.5), 17, 19, Beats.erupt - 0.36, 1.15)
		end
		for _, item in if full then { { 0, 1, 22, 34, 32 }, { -17, 8, 26, 22, 24 }, { 17, 8, 26, 22, 24 } } else { { 0, 1, 22, 30, 28 } } do
			surge(view, base * V(item[1], GROUND + item[2] - 1, item[3]), item[4], item[5], Beats.slam - 0.16, 1.25)
		end
		for _, item in kit.fence do
			if item[1]:match("^Post") or item[1]:match("^GatePost") then
				local world = (base * item[2]).Position
				surge(view, world, 7, 8.5, waveAt(view, world) - 0.05, 0.8)
			end
		end
		if view.mine then
			table.insert(view.events, { at = Beats.slam + 0.35, run = function()
				Toasts.Push("milestone", "Pen upgraded: " .. spec.Title, { key = "PenSkin" .. name, hold = 4 })
			end })
		end
		table.sort(view.events, function(a, b)
			return a.at < b.at
		end)
	end
end

local function badges(plot)
	local view = dressed[plot]
	local mask = plot:GetAttribute("PenClears") or 0
	if not view or view.dead or view.mask == mask then
		return
	end
	for index in PenSkins.Order do
		if PenSkins.Earned(mask, index) and not PenSkins.Earned(view.mask, index) then
			if not view.at then
				view.at, view.small = workspace:GetServerTimeNow(), true
			end
			showBadge(view, index, workspace:GetServerTimeNow() - view.at + 0.2)
		end
	end
	view.mask = mask
end

-- The change itself, sampled from server time so every onlooker sees the same beat.
local function perform(view, now)
	local t = now - view.at
	while view.events[1] and t >= view.events[1].at do
		table.remove(view.events, 1).run()
	end
	local spec, base = view.kit.spec, view.frame
	if view.trophy and t < Beats.slam + 1.05 and view.from then
		local middle = spec.Trophy.seat
		local seat = base * C(middle)
		local hover = seat + V(0, 17, 0)
		local size, pose = 1, nil
		if t < Beats.hover then
			local u = ease(t / Beats.hover)
			local start = view.from
			local p = start:Lerp(hover.Position, u) + V(0, math.sin(u * math.pi) * 9, 0)
			size = 0.13 + 0.87 * u * u
			pose = C(p) * base.Rotation * CFrame.Angles(0, if Settings.Reduced() then 0 else (1 - u) * math.pi * 2, 0)
		else
			local frame, k = Common.Trophy[spec.Reveal.style](t, Beats, middle.Y - GROUND)
			pose, size = seat * frame, k
		end
		view.trophy:ScaleTo(math.max(size, 0.05))
		local at = pose * C(-middle * size)
		view.trophy:PivotTo(at)
		for _, mover in view.movers do
			if mover.rides then
				local spot = mover.spot.at
				mover.model:ScaleTo(math.max(size, 0.05))
				mover.model:PivotTo(at * (C(spot.Position * size) * spot.Rotation))
			end
		end
	elseif view.trophy and view.from then
		view.trophy:ScaleTo(1)
		view.trophy:PivotTo(base)
		for _, mover in view.movers do
			if mover.rides then
				mover.rides, mover.ready = nil, true
				mover.model:ScaleTo(1)
				mover.model:PivotTo(mover.to)
			end
		end
		view.from = nil
	end
	for i = #view.rising, 1, -1 do
		local item = view.rising[i]
		local u = (t - item.at) / item.enter[1]
		if u >= 0 then
			if not item.model.Parent then
				item.model.Parent = item.home or view.folder
			end
			pose(item, math.min(u, 1))
			if u >= 1 then
				item.model:ScaleTo(1)
				item.model:PivotTo(item.to)
				if item.mover then
					item.mover.ready = true
				end
				table.remove(view.rising, i)
			end
		end
	end
	for i = #view.pops, 1, -1 do
		local item = view.pops[i]
		local u = (t - item.start) / 0.45
		if u >= 0 then
			item.model:ScaleTo(math.max(0.01, 1 + 2.4 * math.sin(math.clamp(u, 0, 1) * math.pi)) * math.clamp(u * 4, 0.02, 1))
			item.model:PivotTo(item.to * C(0, 0, -6 * (1 - ease(u))))
			if u >= 1 then
				item.model:ScaleTo(1)
				item.model:PivotTo(item.to)
				table.remove(view.pops, i)
			end
		end
	end
	local flash = if Settings.ReduceFlashes() then 0 else math.exp(-math.max(0, t - Beats.slam) * 4) * (if t >= Beats.slam then 5 else 0)
	for _, item in if view.small then {} else view.lights do
		item.light.Brightness = item.power * math.clamp((t - item.start) / 0.3, 0, 1) + flash * (if item.power > 1.5 then 1 else 0.3)
	end
	if t > Beats.done and not next(view.events) and not next(view.rising) and not next(view.pops) then
		view.at, view.small = nil, nil
	end
end

-- Idle motion: turning, bobbing, swaying and orbiting parts.
local function move(view, clock)
	local still = Settings.Reduced()
	for _, mover in view.movers do
		if mover.ready then
			local spot, to = mover.spot, mover.to
			if spot.orbit and not still then
				local o = spot.orbit
				local pivot = view.frame * C(o.centre)
				to = pivot * CFrame.fromAxisAngle(o.axis.Unit, clock * o.rate * 2 * math.pi) * pivot:ToObjectSpace(to)
			end
			if spot.bob then
				to += V(0, math.sin((clock / spot.bob[2] + mover.phase) * 2 * math.pi) * spot.bob[1] * (if still then 0.5 else 1), 0)
			end
			if spot.sway then
				to *= CFrame.fromAxisAngle(spot.sway.axis.Unit, math.sin((clock / spot.sway.time + mover.phase) * 2 * math.pi) * spot.sway.angle * (if still then 0.4 else 1))
			end
			if spot.spin and not still then
				to *= CFrame.fromAxisAngle(spot.spin.axis.Unit, clock * spot.spin.rate * 2 * math.pi)
			end
			mover.model:PivotTo(to)
		end
	end
end

local tick = 0
RunService.PreRender:Connect(function()
	local now = workspace:GetServerTimeNow()
	for _, view in dressed do
		if view.at and not view.dead then
			perform(view, now)
		end
	end
	for i = #surges, 1, -1 do
		local item = surges[i]
		local u = (now - (item.view.at or -1e9) - item.start) / item.length
		if u >= 1 or item.view.dead then
			drop(item.b)
			table.remove(surges, i)
		elseif u >= 0 then
			item.b.gui.Enabled = true
			show(item.b.film, math.min(15, math.floor(u * 16)))
		end
	end
	local clock = os.clock()
	local lens = workspace.CurrentCamera
	for view in active do
		if not view.dead and lens and next(view.movers) and (view.frame.Position - lens.CFrame.Position).Magnitude < NEAR then
			move(view, workspace:GetServerTimeNow() % 86400)
		end
	end
	if clock - tick < 1 / 24 then
		return
	end
	tick = clock
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	for view in active do
		if (view.frame.Position - eye).Magnitude < FAR and not view.dead then
			local reduced = Settings.Reduced()
			for _, flame in view.flames do
				local spot = flame.spot
				if not flame.live then
					local u = if view.at then (now - view.at - flame.start) / 0.35 else 1
					if u >= 0 then
						local grow = math.max(0.05, back(u))
						flame.b.gui.Enabled = true
						place(flame.b, flame.world, spot.w * grow, spot.h * grow)
						flame.live = u >= 1
					end
				elseif not spot.always then
					flame.b.gui.Enabled = not reduced
				end
				if flame.b.gui.Enabled then
					show(flame.b.film, (clock * spot.rate + spot.phase) % 1 * 16)
				end
			end
			for _, item in view.screens do
				local spot = item.spot
				local fade = 1
				if not item.live then
					fade = if view.at then math.clamp((now - view.at - item.start) / 0.6, 0, 1) else 1
					item.live = fade >= 1
				end
				if reduced and not spot.always then
					fade = 0
				end
				for _, f in item.b.films do
					show(f, (clock * spot.rate + spot.phase) % 1 * 16, fade)
				end
				if spot.bob then -- in step with the first moving part (the hood it hangs in)
					item.b.plane.CFrame = item.world + V(0, math.sin((workspace:GetServerTimeNow() % 86400 / spot.bob[2] + 0.61) * 2 * math.pi) * spot.bob[1] * (if reduced then 0.5 else 1), 0)
				end
				if spot.spin ~= 0 and not reduced then
					item.b.plane.CFrame = item.world * CFrame.Angles(0, 0, clock * spot.spin * 2 * math.pi)
				end
			end
		end
	end
end)

local function watch(plot)
	if not plot:IsA("Model") or not plot.Name:match("^Plot%d+$") then
		return
	end
	plot:GetAttributeChangedSignal("PenSkin"):Connect(function()
		dress(plot)
	end)
	plot:GetAttributeChangedSignal("PenSkinNext"):Connect(function()
		local name = plot:GetAttribute("PenSkinNext")
		if name then
			load(name)
		end
	end)
	plot:GetAttributeChangedSignal("PenClears"):Connect(function()
		badges(plot)
	end)
	plot.ChildAdded:Connect(function(child)
		if child.Name == "PenFloor" then
			dress(plot)
		end
	end)
	plot.ChildRemoved:Connect(function(child)
		if child.Name == "PenFloor" and dressed[plot] then
			clear(dressed[plot])
			dressed[plot] = nil
		end
	end)
	plot.AncestryChanged:Connect(function()
		if not plot:IsDescendantOf(workspace) and dressed[plot] then
			clear(dressed[plot])
			dressed[plot] = nil
		end
	end)
	task.spawn(dress, plot)
end

local plots = workspace:WaitForChild("WorldReview"):WaitForChild("Hub"):WaitForChild("Plots")
plots.ChildAdded:Connect(watch)
for _, plot in plots:GetChildren() do
	watch(plot)
end
