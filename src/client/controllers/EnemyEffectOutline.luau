--!nonstrict
-- Enemy effect outline: keeps a monster's shape readable while an ability effect covers it on screen.
--
-- Every ability cast this client sees (EchowingNet.CastFX "CastAccepted", pet or avatar, migrated kit
-- or legacy) opens an effect window from acceptance to the end of its tail. The window's world area is
-- sampled as spheres: the caster origin, the launch socket, the aim point and the published footprint
-- (lane, fan, disc, ring, points, parts). Several times a second those spheres and every nearby
-- monster are projected to the screen. A monster is covered when a sphere overlaps its screen disc and
-- part of that sphere sits in front of it. A covered monster gets a Highlight drawn on top of
-- everything: a faint dark fill that shows its body through bright glow and a light rim that shows its
-- edge against dark smoke. The effects themselves are never changed.
--
-- Budget: Roblox renders at most 31 enabled Highlights. Outlines take at most MAX_OUTLINES and leave
-- RESERVE free for hit flashes, attack tells and impact frames. Guardians come first, then the
-- monsters nearest the local avatar.
--
-- Roblox draws one Highlight per Adornee: the one most recently parented or pointed at it (measured in
-- Studio, 1 Dec 2026; toggling Enabled or re-setting the same Adornee does not change the order). The
-- hit flashes are depth-tested, so a flash that takes a covered monster over would vanish behind the
-- effect with the monster. While another Highlight on a covered monster is enabled, the outline copies
-- its fill and rim colours, keeps drawing on top, and re-points itself in the same frame whenever that
-- Highlight is newly pointed at the monster. The flash or tell stays visible through the effect.
--
-- Owner switch: ReplicatedStorage attribute EnemyEffectOutline (absent means on). Reduced Effects keeps
-- the outline because it is a readability aid.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EnemyEffectOutline = {}

local player = Players.LocalPlayer
local ENEMY_TAG = "BatEnemy"
local SWITCH = "EnemyEffectOutline"

local MAX_OUTLINES = 10
local ROBLOX_HIGHLIGHT_LIMIT = 31
local RESERVE = 4 -- left free for flashes and tells that start between scans
local SCAN_INTERVAL = 1 / 15
local LINGER = 0.3 -- seconds an outline stays after its last covered scan
local FADE_IN = 0.1
local FADE_OUT = 0.25
local MAX_CAMERA_DISTANCE = 220
local LEGACY_TAIL = 1.8 -- a cast with no published tail keeps its window this long after release
local MAX_WINDOW = 12 -- never trust a window longer than this
local MAX_SAMPLES = 28

local style = {
	depthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	fillColor = Color3.fromRGB(14, 16, 30),
	fillTransparency = 0.88,
	outlineColor = Color3.fromRGB(255, 255, 255),
	outlineTransparency = 0.05,
}

local casts = {} -- castId -> { from, untilAt, samples = { { center: Vector3, radius: number } } }
local records = {} -- model -> { coveredAt, alpha, highlight }
local pool = {}
local otherHighlights = {} -- Highlight -> { connections } (every Highlight in Workspace that is not ours)
local retaken = {} -- model -> true when another Highlight was newly pointed at it since the last frame
local folder
local lastScan = 0
local counters = { casts = 0, scans = 0, covered = 0, shown = 0, merged = 0, reasserted = 0, budgetDenied = 0 }

local heldAt = nil -- Studio review hold: effect windows stop expiring while CastDirector is frozen

local function serverNow()
	return heldAt or Workspace:GetServerTimeNow()
end

local function enabled()
	return ReplicatedStorage:GetAttribute(SWITCH) ~= false
end

local function outlineFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Instance.new("Folder")
	folder.Name = "EnemyEffectOutlineLocal"
	folder.Parent = Workspace
	return folder
end

local function acquireHighlight()
	local h = table.remove(pool)
	if not h then
		h = Instance.new("Highlight")
		h.Name = "EnemyEffectOutline"
		h.DepthMode = style.depthMode
		h.FillColor = style.fillColor
		h.OutlineColor = style.outlineColor
		h.Enabled = false
		h.Parent = outlineFolder()
	end
	return h
end

local function releaseHighlight(h)
	h.Enabled = false
	h.Adornee = nil
	table.insert(pool, h)
end

-- ── Effect areas ──────────────────────────────────────────────────────────────────────────────────

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function addSample(samples, center, radius)
	if #samples >= MAX_SAMPLES or typeof(center) ~= "Vector3" or type(radius) ~= "number" or radius <= 0 then
		return
	end
	-- Effects rise from the floor; centre the sphere a little above the footprint's plane.
	table.insert(samples, { center = center + Vector3.new(0, math.min(radius, 12) * 0.4, 0), radius = radius })
end

local function addFootprint(samples, fp, depth)
	if type(fp) ~= "table" or depth > 3 then
		return
	end
	local origin = fp.origin
	local dir = if typeof(fp.direction) == "Vector3" and flat(fp.direction).Magnitude > 1e-3
		then flat(fp.direction).Unit
		else nil
	local kind = fp.kind
	if kind == "lane" and typeof(origin) == "Vector3" and dir and fp.width and fp.length then
		local half = fp.width * 0.5
		local steps = math.clamp(math.ceil(fp.length / math.max(half, 4)), 1, 14)
		for i = 0, steps do
			addSample(samples, origin + dir * (fp.length * i / steps), half)
		end
	elseif kind == "fan" and typeof(origin) == "Vector3" and dir and fp.radius then
		local half = math.rad((fp.angle or 120) * 0.5)
		addSample(samples, origin, fp.radius * 0.3)
		for _, a in { -half * 0.7, 0, half * 0.7 } do
			local d = CFrame.fromAxisAngle(Vector3.yAxis, a):VectorToWorldSpace(dir)
			addSample(samples, origin + d * fp.radius * 0.6, fp.radius * 0.4)
		end
	elseif typeof(origin) == "Vector3" and (fp.radius or fp.outer) then
		addSample(samples, origin, fp.outer or fp.radius)
	elseif typeof(origin) == "Vector3" then
		addSample(samples, origin, math.max(fp.width or 0, fp.length or 0, 10) * 0.5)
	end
	if type(fp.points) == "table" then
		for _, p in fp.points do
			addSample(samples, p, 6)
		end
	end
	if type(fp.parts) == "table" then
		for _, part in fp.parts do
			addFootprint(samples, part, depth + 1)
		end
	end
end

local function onCastAccepted(payload)
	if type(payload) ~= "table" or payload.castId == nil then
		return
	end
	local now = serverNow()
	local kit = payload.abilityKit
	local samples = {}
	addSample(samples, payload.origin, 7)
	addSample(samples, payload.launchOrigin, 6)
	addSample(samples, payload.aim, 9)
	local untilAt
	if type(kit) == "table" then
		addFootprint(samples, kit.footprint, 0)
		untilAt = tonumber(kit.tailUntil)
	end
	if not untilAt then
		untilAt = (tonumber(payload.releaseAt) or now) + LEGACY_TAIL
	end
	untilAt = math.clamp(untilAt, now, now + MAX_WINDOW)
	casts[payload.castId] = { from = now, untilAt = untilAt, samples = samples }
	counters.casts += 1
end

-- ── Coverage scan ─────────────────────────────────────────────────────────────────────────────────

local function liveSamples(now)
	local list = {}
	for id, cast in casts do
		if now > cast.untilAt then
			casts[id] = nil
		else
			for _, s in cast.samples do
				table.insert(list, s)
			end
		end
	end
	return list
end

local function defeated(model)
	local state = model:GetAttribute("EnemyState")
	return model:GetAttribute("EnemyDefeated") == true or state == "KO" or state == "Dead"
end

-- Models that another enabled Highlight already marks, with the most visible one of them.
local function markedByOthers()
	local marked, live = {}, 0
	for h in otherHighlights do
		if h.Parent and h.Enabled then
			live += 1
			local target = h.Adornee or h.Parent
			local best = target and marked[target]
			if target and (not best or h.FillTransparency < best.FillTransparency) then
				marked[target] = h
			end
		end
	end
	return marked, live
end

local function scan(now)
	counters.scans += 1
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local samples = liveSamples(serverNow())
	if #samples == 0 then
		return
	end
	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
	local camPos = camera.CFrame.Position

	-- Project each effect sphere once.
	local discs = {}
	for _, s in samples do
		local p = camera:WorldToViewportPoint(s.center)
		local depth = p.Z
		if depth <= s.radius then
			-- The camera is inside or right at the sphere: it covers the whole picture in front of it.
			table.insert(discs, { full = true, near = depth - s.radius })
		else
			table.insert(discs, { x = p.X, y = p.Y, r = s.radius * focal / depth, near = depth - s.radius })
		end
	end

	for _, model in CollectionService:GetTagged(ENEMY_TAG) do
		if model:IsA("Model") and model:IsDescendantOf(Workspace) and not defeated(model) then
			local ok, cf, size = pcall(model.GetBoundingBox, model)
			if ok and (cf.Position - camPos).Magnitude <= MAX_CAMERA_DISTANCE then
				local p = camera:WorldToViewportPoint(cf.Position)
				local depth = p.Z
				if depth > 0.5 then
					local er = (size.Magnitude * 0.5) * focal / depth
					for _, d in discs do
						if d.near < depth then
							local hit = d.full
							if not hit then
								local dx, dy = d.x - p.X, d.y - p.Y
								local reach = er + d.r * 0.9
								hit = dx * dx + dy * dy <= reach * reach
							end
							if hit then
								local record = records[model]
								if not record then
									record = { alpha = 0 }
									records[model] = record
								end
								record.coveredAt = now
								counters.covered += 1
								break
							end
						end
					end
				end
			end
		end
	end
end

-- ── Outline state ─────────────────────────────────────────────────────────────────────────────────

local function update(dt)
	local now = os.clock()
	local on = enabled()
	if on and now - lastScan >= SCAN_INTERVAL then
		lastScan = now
		scan(now)
	end
	if next(records) == nil then
		return
	end

	local root = player.Character and player.Character.PrimaryPart
	local rootPos = root and root.Position
	local marked, othersLive = markedByOthers()
	local budget = math.clamp(ROBLOX_HIGHLIGHT_LIMIT - RESERVE - othersLive, 0, MAX_OUTLINES)

	-- Rank the monsters that want an outline: guardians first, then nearest the avatar.
	local wanting = {}
	for model, record in records do
		local want = on
			and model.Parent ~= nil
			and record.coveredAt ~= nil
			and now - record.coveredAt <= LINGER
			and not defeated(model)
		record.want = false
		if want then
			local d = 0
			if rootPos then
				local ok, pivot = pcall(model.GetPivot, model)
				d = if ok then (pivot.Position - rootPos).Magnitude else 1e6
			end
			table.insert(wanting, {
				model = model,
				record = record,
				rank = (if model:GetAttribute("EnemyGuardian") == true then 0 else 1e6) + d,
			})
		end
	end
	table.sort(wanting, function(a, b)
		return a.rank < b.rank
	end)
	for i, w in wanting do
		if i <= budget then
			w.record.want = true
		else
			counters.budgetDenied += 1
		end
	end

	local shown = 0
	for model, record in records do
		local target = if record.want then 1 else 0
		if record.alpha < target then
			record.alpha = math.min(target, record.alpha + dt / FADE_IN)
		elseif record.alpha > target then
			record.alpha = math.max(target, record.alpha - dt / FADE_OUT)
		end
		if record.alpha > 0 and model.Parent then
			local h = record.highlight
			if not h then
				h = acquireHighlight()
				record.highlight = h
				h.Adornee = model
			end
			local a = record.alpha
			local fillColor, fillT = style.fillColor, style.fillTransparency
			local rimColor, rimT = style.outlineColor, style.outlineTransparency
			local other = marked[model]
			if other then
				-- Carry the hit flash, tell or impact frame on top of the effect.
				counters.merged += 1
				if other.FillTransparency < 1 then
					fillColor, fillT = other.FillColor, math.min(fillT, other.FillTransparency)
				end
				if other.OutlineTransparency < 1 then
					rimColor, rimT = other.OutlineColor, math.min(rimT, other.OutlineTransparency)
				end
				a = 1
				if retaken[model] then
					h.Adornee = nil
					h.Adornee = model
					counters.reasserted += 1
				end
			end
			h.FillColor = fillColor
			h.OutlineColor = rimColor
			h.FillTransparency = 1 - (1 - fillT) * a
			h.OutlineTransparency = 1 - (1 - rimT) * a
			h.Enabled = true
			shown += 1
		else
			if record.highlight then
				releaseHighlight(record.highlight)
				record.highlight = nil
			end
			if not record.want and (not record.coveredAt or now - record.coveredAt > LINGER) then
				records[model] = nil
			end
		end
	end
	counters.shown = shown
	table.clear(retaken)
end

-- ── Lifecycle ─────────────────────────────────────────────────────────────────────────────────────

local function markRetaken(h)
	local target = h.Adornee or h.Parent
	if target then
		retaken[target] = true
	end
end

local function trackHighlight(inst)
	if inst:IsA("Highlight") and inst.Name ~= "EnemyEffectOutline" and not otherHighlights[inst] then
		otherHighlights[inst] = {
			inst:GetPropertyChangedSignal("Adornee"):Connect(function()
				markRetaken(inst)
			end),
			inst:GetPropertyChangedSignal("Enabled"):Connect(function()
				if inst.Enabled then
					markRetaken(inst) -- harmless when it did not take over; costs one re-point
				end
			end),
		}
		markRetaken(inst)
	end
end

local function untrackHighlight(inst)
	local connections = otherHighlights[inst]
	if connections then
		for _, c in connections do
			c:Disconnect()
		end
		otherHighlights[inst] = nil
	end
end

function EnemyEffectOutline.Init() end

function EnemyEffectOutline.Start()
	for _, inst in Workspace:GetDescendants() do
		trackHighlight(inst)
	end
	Workspace.DescendantAdded:Connect(trackHighlight)
	Workspace.DescendantRemoving:Connect(untrackHighlight)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(function(model)
		local record = records[model]
		if record and record.highlight then
			releaseHighlight(record.highlight)
		end
		records[model] = nil
	end)
	RunService.RenderStepped:Connect(update)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if remote then
			remote.OnClientEvent:Connect(function(kind, payload)
				if kind == "CastAccepted" then
					onCastAccepted(payload)
				end
			end)
		end
	end)
	if RunService:IsStudio() then
		-- Command-bar code gets a fresh copy of every ModuleScript; this reaches the running copy.
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "EnemyEffectOutlineStudio"
		bridge.OnInvoke = function(name, ...)
			if name == "state" then
				return EnemyEffectOutline.DebugState()
			elseif name == "cover" then
				return EnemyEffectOutline.TestCover(...)
			elseif name == "hold" then
				return EnemyEffectOutline.Hold(...)
			elseif name == "style" then
				return EnemyEffectOutline.Style(...)
			end
			return nil
		end
		bridge.Parent = player:WaitForChild("PlayerScripts")
	end
end

function EnemyEffectOutline.DebugState()
	local live = 0
	for _ in casts do
		live += 1
	end
	local tracked = 0
	for _ in records do
		tracked += 1
	end
	return {
		enabled = enabled(),
		liveCasts = live,
		tracked = tracked,
		shown = counters.shown,
		counters = table.clone(counters),
		pooled = #pool,
	}
end

-- Studio: open an effect window at a world position without casting, e.g. to compare before/after.
function EnemyEffectOutline.TestCover(position, radius, seconds)
	local now = serverNow()
	local samples = {}
	addSample(samples, position, radius or 16)
	local id = "studio:" .. tostring(now)
	casts[id] = { from = now, untilAt = now + (seconds or 3), samples = samples }
	return id
end

-- Studio: try a look without restarting Play. opts = { depthMode = "AlwaysOnTop" | "Occluded",
-- fillTransparency, outlineTransparency, fillColor = { r, g, b }, outlineColor = { r, g, b } }
function EnemyEffectOutline.Style(opts)
	assert(RunService:IsStudio(), "Studio only")
	opts = opts or {}
	if opts.depthMode then
		style.depthMode = Enum.HighlightDepthMode[opts.depthMode]
	end
	style.fillTransparency = opts.fillTransparency or style.fillTransparency
	style.outlineTransparency = opts.outlineTransparency or style.outlineTransparency
	if opts.fillColor then
		style.fillColor = Color3.fromRGB(table.unpack(opts.fillColor))
	end
	if opts.outlineColor then
		style.outlineColor = Color3.fromRGB(table.unpack(opts.outlineColor))
	end
	for _, h in outlineFolder():GetChildren() do
		if h:IsA("Highlight") then
			h.DepthMode = style.depthMode
			h.FillColor = style.fillColor
			h.OutlineColor = style.outlineColor
		end
	end
	return {
		depthMode = style.depthMode.Name,
		fillTransparency = style.fillTransparency,
		outlineTransparency = style.outlineTransparency,
	}
end

-- Studio: Hold(true) alongside CastDirector.Freeze() keeps every live effect window open for a still;
-- Hold(false) alongside Thaw() resumes them with the held time added.
function EnemyEffectOutline.Hold(on)
	assert(RunService:IsStudio(), "Studio only")
	if on and not heldAt then
		heldAt = Workspace:GetServerTimeNow()
	elseif not on and heldAt then
		local held = Workspace:GetServerTimeNow() - heldAt
		heldAt = nil
		for _, cast in casts do
			cast.untilAt += held
		end
	end
	return heldAt ~= nil
end

return EnemyEffectOutline
