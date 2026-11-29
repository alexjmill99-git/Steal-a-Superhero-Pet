-- Server-drawn ground warnings for enemy casts. One footprint definition (shared/Enemies/Shapes)
-- drives both this art and server containment. Contract: build/phases/12-enemy-runtime-contract.md
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local Warnings = {}
-- Reference look (A 05:48.5, A 11:33.0, phases/11 frames): one flat warm red, about half transparent,
-- no dark rim, deepening toward impact. The tagged WarningFootprint plate is the whole footprint.
local WARN = Color3.fromRGB(255, 46, 58) -- plate and advance
local EDGE = Color3.fromRGB(255, 92, 102) -- slightly lighter, soft edge
local PLATE_START, PLATE_END = 0.68, 0.48 -- plate transparency at lock and at impact
local ADVANCE = 0.76 -- advance overlay transparency (doubles the red where it has reached)
local EDGE_T = 0.5
local EDGE_W = 0.32
local THIN = 0.035
local RING_SEGMENTS = 36

local function piece(parent, name, cframe, size, color, transparency, disc)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Transparency = transparency
	part.Shape = if disc then Enum.PartType.Cylinder else Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function deepen(part, duration)
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = PLATE_END,
	}):Play()
end

local function tag(border, footprint, meta, endsAt)
	local shape = if footprint.kind == "lane" then "Lane" elseif footprint.kind == "ring" then "Ring" else "Disc"
	border:SetAttribute("WarningShape", shape)
	border:SetAttribute("WarningEndsAt", endsAt)
	border:SetAttribute("WarningOrigin", footprint.origin)
	border:SetAttribute("WarningDirection", footprint.direction)
	border:SetAttribute("WarningWidth", footprint.width)
	border:SetAttribute("WarningLength", footprint.length)
	border:SetAttribute("WarningRadius", footprint.outer or footprint.radius)
	border:SetAttribute("WarningInner", footprint.inner)
	border:SetAttribute("WarningBeat", footprint.beat)
	border:SetAttribute("WarningIndex", footprint.index)
	border:SetAttribute("WarningEnemyId", meta.enemyId)
	border:SetAttribute("WarningGeneration", meta.generation)
	border:SetAttribute("WarningCastSeq", meta.seq)
	border:SetAttribute("WarningMove", meta.move)
	CollectionService:AddTag(border, "EchowingCombatWarning")
end

local function disc(folder, footprint, duration)
	local diameter = footprint.radius * 2
	local frame = CFrame.new(footprint.origin) * CFrame.Angles(0, 0, math.pi / 2)
	local border = piece(folder, "WarningFootprint", frame, Vector3.new(THIN, diameter, diameter), WARN, PLATE_START, true)
	deepen(border, duration)
	-- Soft lighter rim just inside the edge.
	local segments = math.clamp(math.floor(footprint.radius * 2.2), 16, RING_SEGMENTS)
	local step = math.pi * 2 / segments
	local rimRadius = footprint.radius - EDGE_W * 0.5
	for i = 0, segments - 1 do
		local radial = Vector3.new(math.sin((i + 0.5) * step), 0, math.cos((i + 0.5) * step))
		piece(
			folder,
			"Edge",
			CFrame.lookAlong(footprint.origin + radial * rimRadius + Vector3.yAxis * 0.02, radial),
			Vector3.new(2 * footprint.radius * math.tan(step * 0.5) + 0.04, THIN, EDGE_W),
			EDGE,
			EDGE_T
		)
	end
	local fill = piece(folder, "Advance", frame + Vector3.yAxis * 0.03, Vector3.new(THIN, 0.08, 0.08), WARN, ADVANCE, true)
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Size = Vector3.new(THIN, diameter - EDGE_W, diameter - EDGE_W),
	}):Play()
	return border
end

local function lane(folder, footprint, duration)
	local direction, width, length = footprint.direction, footprint.width, footprint.length
	local center = footprint.origin + direction * (length * 0.5)
	local frame = CFrame.lookAlong(center, direction)
	local border = piece(folder, "WarningFootprint", frame, Vector3.new(width, THIN, length), WARN, PLATE_START)
	deepen(border, duration)
	-- Soft lighter edge strips along both long sides and the far end.
	local right = frame.RightVector
	for _, side in { -1, 1 } do
		piece(folder, "Edge", frame + right * side * (width * 0.5 - EDGE_W * 0.5) + Vector3.yAxis * 0.02, Vector3.new(EDGE_W, THIN, length), EDGE, EDGE_T)
	end
	piece(folder, "Edge", frame + direction * (length * 0.5 - EDGE_W * 0.5) + Vector3.yAxis * 0.02, Vector3.new(math.max(0.1, width - EDGE_W * 2), THIN, EDGE_W), EDGE, EDGE_T)
	local inner = Vector3.new(math.max(0.1, width - EDGE_W * 2), THIN, math.max(0.1, length - EDGE_W))
	local fill = piece(
		folder,
		"Advance",
		CFrame.lookAlong(footprint.origin + Vector3.yAxis * 0.03 + direction * 0.04, direction),
		Vector3.new(inner.X, THIN, 0.08),
		WARN,
		ADVANCE
	)
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		Size = inner,
		CFrame = frame + Vector3.yAxis * 0.03 - direction * (EDGE_W * 0.5),
	}):Play()
	return border
end

-- An annulus built from segments so the safe centre stays visibly unfilled.
local function ring(folder, footprint, duration)
	local inner, outer = footprint.inner, footprint.outer
	local band = outer - inner
	local mid = (inner + outer) * 0.5
	local step = math.pi * 2 / RING_SEGMENTS
	local border
	for i = 0, RING_SEGMENTS - 1 do
		local angle = (i + 0.5) * step
		local radial = Vector3.new(math.sin(angle), 0, math.cos(angle))
		local frame = CFrame.lookAlong(footprint.origin + radial * mid, radial)
		local arcOuter = 2 * outer * math.tan(step * 0.5) + 0.05
		local arcInner = 2 * inner * math.tan(step * 0.5) + 0.05
		local area = piece(
			folder,
			if i == 0 then "WarningFootprint" else "Area",
			frame,
			Vector3.new((arcOuter + arcInner) * 0.5, THIN, band),
			WARN,
			PLATE_START
		)
		deepen(area, duration)
		piece(folder, "Edge", CFrame.lookAlong(footprint.origin + radial * (outer - EDGE_W * 0.5), radial) + Vector3.yAxis * 0.02, Vector3.new(arcOuter, THIN, EDGE_W), EDGE, EDGE_T)
		piece(folder, "InnerEdge", CFrame.lookAlong(footprint.origin + radial * (inner + EDGE_W * 0.5), radial) + Vector3.yAxis * 0.02, Vector3.new(arcInner, THIN, EDGE_W), EDGE, EDGE_T)
		if i == 0 then
			border = area
		end
	end
	return border
end

-- footprints: Shapes.Resolve output. impactAt: first beat's server time. meta: {enemyId, generation, seq, move}.
-- Returns {folder, byBeat = {[beat] = {Folder}}}.
function Warnings.Add(parent, footprints, now, impactAt, meta)
	local folder = Instance.new("Folder")
	folder.Name = ("%s#%d"):format(meta.enemyId, meta.seq)
	local byBeat = {}
	for _, footprint in footprints do
		local sub = Instance.new("Folder")
		sub.Name = ("%s.%d"):format(meta.move, footprint.index)
		local endsAt = impactAt + footprint.beat
		local duration = math.max(0.05, endsAt - now)
		local border
		if footprint.kind == "lane" then
			border = lane(sub, footprint, duration)
		elseif footprint.kind == "ring" then
			border = ring(sub, footprint, duration)
		else
			border = disc(sub, footprint, duration)
		end
		tag(border, footprint, meta, endsAt)
		sub.Parent = folder
		byBeat[footprint.beat] = byBeat[footprint.beat] or {}
		table.insert(byBeat[footprint.beat], sub)
	end
	folder.Parent = parent
	return { folder = folder, byBeat = byBeat }
end

return Warnings
