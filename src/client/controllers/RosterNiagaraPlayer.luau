local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Sheets = require(ReplicatedStorage.Shared.Pets.RosterNiagaraSheets)

local Player = {}
local active, pool, warming, sourceByCast = {}, {}, {}, {}
local VIEW_DISTANCE = 132
local RELEASE_HANDOFF = 0.25

local stages = {
	source = { 0, 3, 0.08 },
	release = { 3, 6, 0.04 },
	travel = { 4, 9, 0.08 },
	contact = { 10, 13, 0.03 },
	decay = { 13, 15, 0.18 },
}

local function image(gui)
	local label = Instance.new("ImageLabel")
	label.Name = "NiagaraFrame"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.ScaleType = Enum.ScaleType.Stretch
	label.Parent = gui
	return label
end

local function holder(texture)
	local match
	for i = #pool, 1, -1 do
		local label = pool[i].images[1]
		if label.Image == texture then
			match = match or i
			if label.IsLoaded then
				match = i
				break
			end
		end
	end
	if #pool > 0 then
		return table.remove(pool, match or #pool)
	end
	local part = Instance.new("Part")
	part.Name = "NiagaraBake"
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	local upright = Instance.new("BillboardGui")
	upright.Name = "Volume"
	upright.MaxDistance = VIEW_DISTANCE
	upright.LightInfluence = 0
	upright.AlwaysOnTop = false
	upright.Parent = part
	local ground = Instance.new("SurfaceGui")
	ground.Name = "FloorReflection"
	ground.Face = Enum.NormalId.Top
	ground.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	ground.PixelsPerStud = 48
	ground.MaxDistance = VIEW_DISTANCE
	ground.LightInfluence = 0
	ground.AlwaysOnTop = false
	ground.Parent = part
	return { part = part, upright = upright, ground = ground, images = { image(upright), image(ground) } }
end

local function removeActive(state)
	if not active[state] then
		return false
	end
	active[state] = nil
	if sourceByCast[state.cue.folder] == state then
		sourceByCast[state.cue.folder] = nil
	end
	return true
end

local function finish(state)
	if not removeActive(state) then
		return
	end
	local used = state.holder
	if used.part.Parent then
		used.upright.Enabled, used.ground.Enabled = false, false
		used.part.Parent = nil
		if #pool < 30 then
			table.insert(pool, used)
			return
		end
	end
	used.part:Destroy()
end

local function sourceForRelease(cue, texture, now)
	if cue.stage ~= "release" then
		return nil
	end
	local source = sourceByCast[cue.folder]
	if not source or now >= source.reserveUntil or source.holder.images[1].Image ~= texture then
		return nil
	end
	local used = source.holder
	if used.part.Parent == cue.folder and removeActive(source) then
		return used
	end
	return nil
end

local function opacity(label, transparency)
	if label.ImageTransparency ~= transparency then
		label.ImageTransparency = transparency
	end
end

local function hideImages(used)
	for _, label in used.images do
		opacity(label, 1)
	end
end

local function endStage(state, now)
	-- Keep the decoded texture on the mounted source while the accepted
	-- release packet crosses the network. Hiding the images ends the visible
	-- source window without taking the warmed BillboardGui out of the renderer.
	if state.reserveUntil and now < state.reserveUntil then
		hideImages(state.holder)
	else
		finish(state)
	end
end

local function draw(state, now)
	local cue, used = state.cue, state.holder
	if not used.part.Parent or not cue.folder.Parent then
		finish(state)
		return
	end
	local progress = (now - state.at) / state.duration
	if progress < 0 then
		return
	end
	if progress >= 1 then
		endStage(state, now)
		return
	end
	local frame = state.frame
	if cue.follow then
		frame = cue.follow()
		if not frame then
			endStage(state, now)
			return
		end
	end
	local cell = state.first + math.floor((state.last - state.first + 0.999) * progress)
	local size = state.cellSize
	local offset = state.baseOffset + Vector2.new(cell % state.columns * size.X, math.floor(cell / state.columns) * size.Y)
	local fade = math.clamp((progress - 0.68) / 0.32, 0, 1)
	if cue.stage == "decay" then
		fade = progress
	end
	local scale = state.scale * (0.82 + progress * (if cue.stage == "source" then 0.18 else 0.32))
	used.part.CFrame = CFrame.new(frame.Position + Vector3.yAxis * 0.09) * frame.Rotation
	used.part.Size = Vector3.new(scale * 1.25, 0.025, scale * 1.25)
	used.upright.Size = UDim2.fromScale(scale, scale)
	used.upright.StudsOffsetWorldSpace = Vector3.yAxis * state.height
	if not used.upright.Enabled then
		used.upright.Enabled = true
	end
	if used.ground.Enabled ~= state.hasFloor then
		used.ground.Enabled = state.hasFloor
	end
	for _, label in used.images do
		if label.ImageRectOffset ~= offset then
			label.ImageRectOffset = offset
		end
	end
	opacity(used.images[1], state.baseAlpha + (1 - state.baseAlpha) * fade)
	opacity(used.images[2], 0.55 + 0.45 * fade)
end

function Player.Play(cue)
	local sheet = Sheets[cue.action]
	local phase = sheet and ((sheet.phases and sheet.phases[cue.stage]) or stages[cue.stage])
	if not phase or not cue.frame or not cue.folder or not cue.folder.Parent then
		return nil
	end
	local duration = math.max(0.04, cue.duration)
	local now = workspace:GetServerTimeNow()
	local at = cue.at or now
	if at + duration <= now then
		return nil
	end
	local sourceHolder = sourceForRelease(cue, sheet.texture, now)
	local used = sourceHolder or holder(sheet.texture)
	local state = {
		holder = used,
		cue = cue,
		at = at,
		duration = duration,
		first = phase[1],
		last = phase[2],
		baseAlpha = phase[3] or stages[cue.stage][3],
		frame = cue.frame,
		columns = sheet.columns,
		cellSize = Vector2.new(sheet.cellWidth, sheet.cellHeight),
		baseOffset = Vector2.new(sheet.offsetX or 0, sheet.offsetY or 0),
		scale = cue.scale * (sheet.scale or 1) * (if cue.slot == 5 and cue.stage ~= "source" then 1.24 else 1),
		height = if cue.stage == "contact" or cue.stage == "decay" then 0.55 else 0,
		hasFloor = not cue.reduced and (cue.stage == "contact" or cue.stage == "decay"),
		reserveUntil = if cue.stage == "source" then at + duration + RELEASE_HANDOFF else nil,
	}
	used.part:SetAttribute("Action", cue.action)
	used.part:SetAttribute("BakedStage", cue.stage)
	used.part:SetAttribute("NiagaraSystem", sheet.system)
	if not sourceHolder then
		used.upright.Enabled, used.ground.Enabled = false, false
	elseif now < at then
		hideImages(used)
	end
	for _, label in used.images do
		if label.Image ~= sheet.texture then
			label.Image = sheet.texture
		end
		if label.ImageRectSize ~= state.cellSize then
			label.ImageRectSize = state.cellSize
		end
	end
	if used.part.Parent ~= cue.folder then
		used.part.Parent = cue.folder
	end
	active[state] = true
	if state.reserveUntil then
		sourceByCast[cue.folder] = state
	end
	draw(state, now)
	return function()
		finish(state)
	end
end

function Player.Warm(species)
	if not species or warming[species] then
		return
	end
	warming[species] = true
	task.spawn(function()
		local labels = {}
		local seen = {}
		for _, sheet in Sheets do
			if sheet.species == species and not seen[sheet.texture] then
				seen[sheet.texture] = true
				local carrier = Instance.new("ImageLabel")
				carrier.Image = sheet.texture
				table.insert(labels, carrier)
			end
		end
		if #labels > 0 then
			pcall(ContentProvider.PreloadAsync, ContentProvider, labels)
		end
		for _, label in labels do
			label:Destroy()
		end
	end)
end

RunService:BindToRenderStep("RosterPetNiagara", Enum.RenderPriority.Character.Value + 4, function()
	local now = workspace:GetServerTimeNow()
	for state in active do
		draw(state, now)
	end
end)

return Player
