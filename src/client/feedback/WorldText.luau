--!nonstrict

-- Fixed-size world floaters (build/phases/15a §5, §6).
--
-- WorldText.Spawn(role, target, segments, opts) → handle
--   role      FeedbackContract.WorldRoles key: Pickup, Training, KillReward, Streak, Carry,
--             LevelGhost, PenChip. Sets the layout dimensions and character range.
--   target    BasePart | Attachment (follows it) or Vector3 (fixed point).
--   segments  { { text, color?, icon?, line?, weight? } }. Each segment is its own TextLabel
--             (or ImageLabel for icon) so values can tween. line (default 1) stacks rows; the
--             root grows by one role height per row. weight overrides the width share.
--   opts      { rise = studs (1.4), life = s (0.9), pop = bool (true), replaceKey = string?,
--               offset = Vector3 (StudsOffsetWorldSpace base), drift = Vector3 (extra travel
--               over life), fadeFrom = 0..1 fraction of life when the fade starts (0.6),
--               hold = bool (stay until Release; no rise or fade) }
--   A spawn with a replaceKey replaces the live floater with that key (F2 replace, coalescing).
--
-- handle: :Update(segments, opts?) rewrites the labels in place and re-pops (restarts life);
--         :Label(i) → TextLabel|ImageLabel; :Release(); :Alive(); :Age(); .key
--
-- WorldUI resolves layout units to pixels.
-- Pool cap 24. The oldest floater is recycled past it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Pools = require(script.Parent.Pools)

local WorldText = {}

WorldText.Cap = 24
WorldText.Font = Enum.Font.GothamBlack -- HudKit display face
WorldText.Stroke = Contract.Colors.Ink

local POP_TIME = 0.2
local POP_SCALE = 1.3
local DEFAULTS = { rise = 1.4, life = 0.9, pop = true, fadeFrom = 0.6 }

local world -- workspace.FeedbackWorld
local pool
local keyed = {} -- [replaceKey] = handle
local liveHandles = {} -- [floater] = handle
local loop

WorldText.OverheadOffset = Vector3.new(0, 3.6, 0)

local function container()
	if not world or not world.Parent then
		world = workspace:FindFirstChild("FeedbackWorld")
		if not world then
			world = Instance.new("Folder")
			world.Name = "FeedbackWorld"
			world.Parent = workspace
		end
	end
	return world
end

local function createFloater()
	local gui = Instance.new("BillboardGui")
	gui.Name = "FeedbackFloater"
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.ClipsDescendants = false
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Size = UDim2.fromScale(4, 1)
	gui.MaxDistance = 36
	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.fromScale(1, 1)
	rows.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = rows
	-- Fixed-point anchor for Vector3 targets.
	local anchor = Instance.new("Attachment")
	anchor.Name = "FeedbackFloaterAnchor"
	anchor.Parent = workspace.Terrain
	gui.Parent = container()
	return { gui = gui, rows = rows, anchor = anchor, labels = {}, strokes = {} }
end

local function clearRows(floater)
	for _, child in floater.rows:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	table.clear(floater.labels)
	table.clear(floater.strokes)
end

local function resetFloater(floater)
	floater.gui.Enabled = false
	floater.gui.Adornee = nil
	local handle = liveHandles[floater]
	if handle then
		handle.dead = true
		liveHandles[floater] = nil
		if handle.key and keyed[handle.key] == handle then
			keyed[handle.key] = nil
		end
	end
	clearRows(floater)
end

local function ensurePool()
	if not pool then
		pool = Pools.new({ cap = WorldText.Cap, create = createFloater, reset = resetFloater })
	end
	return pool
end

local function build(floater, segments)
	clearRows(floater)
	local lines = {}
	local lineCount = 1
	for _, segment in segments do
		local line = math.max(1, math.floor(segment.line or 1))
		lineCount = math.max(lineCount, line)
		lines[line] = lines[line] or {}
		table.insert(lines[line], segment)
	end
	for line = 1, lineCount do
		local row = Instance.new("Frame")
		row.Name = "Row" .. line
		row.BackgroundTransparency = 1
		row.LayoutOrder = line
		row.Size = UDim2.fromScale(1, 1 / lineCount)
		row.Parent = floater.rows
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = row
		local items = lines[line] or {}
		-- Width share by character count keeps the scaled text the same height across segments.
		local total, weights = 0, {}
		for index, segment in items do
			weights[index] = segment.weight
				or (if segment.icon then 1.1 else math.max(1, utf8.len(segment.text or "") or 1))
			total += weights[index]
		end
		for order, segment in items do
			local share = weights[order] / math.max(total, 1)
			local label
			if segment.icon then
				label = Instance.new("ImageLabel")
				label.Image = segment.icon
				label.ImageColor3 = segment.color or Color3.new(1, 1, 1)
				label.ScaleType = Enum.ScaleType.Fit
			else
				label = Instance.new("TextLabel")
				label.Text = segment.text or ""
				label.Font = WorldText.Font
				label.TextScaled = true
				label.TextColor3 = segment.color or Contract.Colors.Info
				local stroke = Instance.new("UIStroke")
				stroke.Color = segment.stroke or WorldText.Stroke
				stroke.LineJoinMode = Enum.LineJoinMode.Round
				stroke.Thickness = 2
				stroke.Parent = label
				table.insert(floater.strokes, stroke)
			end
			label.Name = "Segment" .. (#floater.labels + 1)
			label.BackgroundTransparency = 1
			label.LayoutOrder = order
			label.Size = UDim2.fromScale(share, 1)
			label.Parent = row
			table.insert(floater.labels, label)
		end
	end
	return lineCount
end

local Handle = {}
Handle.__index = Handle

function Handle:Alive(): boolean
	return not self.dead
end

function Handle:Age(): number
	return os.clock() - self.born
end

function Handle:Label(index: number)
	return if self.dead then nil else self.floater.labels[index]
end

function Handle:Release()
	if not self.dead then
		ensurePool():Release(self.floater)
	end
end

local overheadSizes = { Streak = Vector2.new(94, 84), Carry = Vector2.new(48, 20) }

local function size(handle, scale)
	local bounds = overheadSizes[handle.roleName]
	if bounds then
		handle.floater.gui.Size = UDim2.fromOffset(bounds.X * scale, bounds.Y * scale)
		return
	end
	local role = handle.role
	handle.floater.gui.Size = UDim2.fromScale(role.width * scale, role.height * handle.lines * scale)
end

function Handle:Update(segments, opts)
	if self.dead then
		return
	end
	if opts then
		for key, value in opts do
			self.opts[key] = value
		end
	end
	self.lines = build(self.floater, segments)
	self.born = os.clock()
	size(self, if self.opts.pop then POP_SCALE else 1)
end

local function step()
	local clock = os.clock()
	local carry = keyed.LootCarry
	for floater, handle in liveHandles do
		local opts = handle.opts
		local age = clock - handle.born
		if not opts.hold and age >= opts.life then
			handle:Release()
			continue
		end
		local t = if opts.hold then 0 else age / opts.life
		local eased = 1 - (1 - t) ^ 2
		local offset = opts.offset + Vector3.new(0, opts.rise * eased, 0)
		if opts.drift then
			offset += opts.drift * eased
		end
		floater.gui.StudsOffsetWorldSpace = offset
		if opts.pop and age < POP_TIME then
			local p = age / POP_TIME
			handle.popping = true
			size(handle, POP_SCALE + (1 - POP_SCALE) * (1 - (1 - p) ^ 3))
		elseif handle.popping then
			handle.popping = false
			size(handle, 1)
		end
		-- Pin the bottom of each billboard above the avatar. Leave room for
		-- the live carry count even during its pop animation.
		if handle.roleName == "Streak" then
			local gap = if carry then carry.floater.gui.Size.Y.Offset + 4 else 0
			floater.gui.SizeOffset = Vector2.new(0, 0.5 + gap / floater.gui.Size.Y.Offset)
		end
		local fade = if opts.hold or t < opts.fadeFrom
			then 0
			else math.min(1, (t - opts.fadeFrom) / math.max(1 - opts.fadeFrom, 0.01))
		-- opts.opacity (0..1) dims a whole floater, e.g. the trailing LEVEL UP ghosts.
		local alpha = (1 - fade) * (opts.opacity or 1)
		for _, label in floater.labels do
			if label:IsA("TextLabel") then
				label.TextTransparency = 1 - alpha
			else
				label.ImageTransparency = 1 - alpha
			end
		end
		-- UIStroke is in pixels; follow the label's on-screen height so it stays thick, not bloated.
		for _, stroke in floater.strokes do
			local parent = stroke.Parent
			local height = if parent then parent.AbsoluteSize.Y else 20
			stroke.Thickness = math.clamp(height * 0.08, 1, 4)
			stroke.Transparency = 1 - alpha
		end
	end
end

function WorldText.Spawn(role: string, target, segments, opts)
	local spec = Contract.WorldRoles[role]
	if not spec then
		warn(("[WorldText] unknown role %s"):format(tostring(role)))
		return nil
	end
	opts = opts or {}
	local merged = table.clone(DEFAULTS)
	for key, value in opts do
		merged[key] = value
	end
	merged.offset = if typeof(opts.offset) == "Vector3" then opts.offset else Vector3.zero
	local key = opts.replaceKey
	if key and keyed[key] then
		keyed[key]:Release()
	end
	local floater = ensurePool():Acquire()
	local gui = floater.gui
	if typeof(target) == "Vector3" then
		floater.anchor.WorldPosition = target
		gui.Adornee = floater.anchor
	elseif typeof(target) == "Instance" and (target:IsA("BasePart") or target:IsA("Attachment")) then
		gui.Adornee = target
	else
		ensurePool():Release(floater)
		return nil
	end
	gui.MaxDistance = spec.maxDistance
	gui.StudsOffsetWorldSpace = merged.offset
	gui.StudsOffset = Vector3.zero
	gui.SizeOffset = if overheadSizes[role] then Vector2.new(0, 0.5) else Vector2.zero
	local handle = setmetatable({
		floater = floater,
		role = spec,
		roleName = role,
		opts = merged,
		born = os.clock(),
		key = key,
		lines = 1,
	}, Handle)
	handle.lines = build(floater, segments or {})
	size(handle, if merged.pop then POP_SCALE else 1)
	liveHandles[floater] = handle
	if key then
		keyed[key] = handle
	end
	gui.Enabled = true
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	return handle
end

-- Live floater with this replaceKey, for coalescing within a window.
function WorldText.Get(replaceKey: string)
	local handle = keyed[replaceKey]
	return if handle and not handle.dead then handle else nil
end

function WorldText.Count(): number
	return if pool then pool:Count() else 0
end

-- Live floaters of one role (oldest first), e.g. to cap F1 training ticks at 10.
function WorldText.Live(role: string?)
	local result = {}
	if pool then
		for _, floater in pool:Live() do
			local handle = liveHandles[floater]
			if handle and (role == nil or handle.roleName == role) then
				table.insert(result, handle)
			end
		end
	end
	return result
end

function WorldText.State()
	return if pool then pool:Stats() else { live = 0, free = 0, cap = WorldText.Cap, evictions = 0 }
end

return WorldText
