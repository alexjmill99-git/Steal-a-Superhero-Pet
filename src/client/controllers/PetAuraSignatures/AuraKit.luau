--!nonstrict
-- Shared helpers for PetAura signature modules (not a signature itself: no pet id is "AuraKit").
--
--   Kit.absolute(item)        hand a registered mesh item to the signature: each frame the signature sets
--                             item.place (a world CFrame), item.k (scale) and item.a (alpha); PetAura's applyItems
--                             then draws it there (the sheet's height cap still applies outside a beat).
--   Kit.frame(ctx)            the pet's pivot frame: X right, Y up, -Z forward (rig inventory basis).
--   Kit.rest(ctx, inst)       a bone or attachment's position in the pivot frame.
--   Kit.pivotAttachment(...)  an attachment under the skin at a pivot-space position and orientation, so a set
--                             piece follows the body but not a deforming bone.
--   Kit.card(ctx, spec)       a flipbook card from an 8x8 1024 sheet: a stud-sized BillboardGui (or a two-sided
--                             SurfaceGui on a thin part) whose ImageLabel steps through the sheet's cells. Finite
--                             MaxDistance, no distance enlargement, LightInfluence 0 (world UI rule).
local Kit = {}

local UP = Vector3.yAxis
Kit.MAX_DISTANCE = 160 -- studs; pets' auras are off for others beyond 92 studs, the owner's view keeps a margin

-- ── Placement ───────────────────────────────────────────────────────────────────────────────────

local registered = false
local function ensureMover(ctx)
	if registered then
		return
	end
	registered = true
	ctx.movers["Sig.Absolute"] = function(s)
		if s.place then
			s.absolute = s.place
		end
		return CFrame.identity, s.k or 1, s.a or 1
	end
end

function Kit.absolute(ctx, item)
	ensureMover(ctx)
	item.mover = "Sig.Absolute"
	item.state = item.state or {}
	return item.state
end

function Kit.frame(ctx): CFrame
	return ctx.model:GetPivot()
end

function Kit.rest(ctx, inst): Vector3
	local p = if inst:IsA("Attachment") then inst.WorldPosition else inst.Position
	return ctx.model:GetPivot():PointToObjectSpace(p)
end

function Kit.skin(ctx)
	return ctx.model.PrimaryPart
end

-- An attachment under the skin at pivot-space position p with pivot-space rotation rot (default: pivot axes).
function Kit.pivotAttachment(ctx, name: string, p: Vector3, rot: CFrame?)
	local skin = ctx.model.PrimaryPart
	local a = ctx.attachment(skin, name, Vector3.zero)
	local pivot = ctx.model:GetPivot()
	a.WorldCFrame = pivot * CFrame.new(p) * (rot or CFrame.identity)
	return a
end

-- An attachment under a bone, offset in pivot axes from the bone's current position.
function Kit.boneAttachment(ctx, bone, name: string, offset: Vector3, rot: CFrame?)
	local a = ctx.attachment(bone, name, Vector3.zero)
	local pivot = ctx.model:GetPivot()
	local at = bone.WorldPosition + pivot:VectorToWorldSpace(offset)
	a.WorldCFrame = pivot.Rotation * (rot or CFrame.identity) + at
	return a
end

-- The skin's bounds in the pivot frame (from the bind-time measurement the context carries).
function Kit.bounds(ctx)
	local model = ctx.model
	local pivot = model:GetPivot()
	local skin = model.PrimaryPart
	local c = pivot:ToObjectSpace(skin.CFrame)
	local h = skin.Size * 0.5
	local a, b, d = c.XVector, c.YVector, c.ZVector
	local e = Vector3.new(
		math.abs(a.X) * h.X + math.abs(b.X) * h.Y + math.abs(d.X) * h.Z,
		math.abs(a.Y) * h.X + math.abs(b.Y) * h.Y + math.abs(d.Y) * h.Z,
		math.abs(a.Z) * h.X + math.abs(b.Z) * h.Y + math.abs(d.Z) * h.Z
	)
	return c.Position - e, c.Position + e
end

function Kit.smooth(p: number): number
	p = math.clamp(p, 0, 1)
	return p * p * (3 - 2 * p)
end

-- ── Cards ───────────────────────────────────────────────────────────────────────────────────────

local CELL, PAD = 128, 2

local function cellRect(index: number, flip: boolean?)
	index = math.clamp(math.floor(index), 0, 63)
	local col, row = index % 8, index // 8
	local x, y = col * CELL + PAD, row * CELL + PAD
	local s = CELL - 2 * PAD
	if flip then
		return Vector2.new(x + s, y), Vector2.new(-s, s)
	end
	return Vector2.new(x, y), Vector2.new(s, s)
end
Kit.cellRect = cellRect

-- spec: name, texture, size (studs, square card), adornee (Attachment or BasePart), colour (Color3),
--       opacity (0..1), surface (true for a two-sided SurfaceGui on a thin part facing pivot +-X), parent
function Kit.card(ctx, spec)
	local card = { spec = spec, frame = 0, flip = false, shown = nil }
	local image = Instance.new("ImageLabel")
	image.Name = "Cell"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = spec.texture or ""
	image.ImageColor3 = spec.colour or Color3.new(1, 1, 1)
	image.ScaleType = Enum.ScaleType.Stretch
	image.ResampleMode = Enum.ResamplerMode.Default
	local offset, size = cellRect(0)
	image.ImageRectOffset, image.ImageRectSize = offset, size
	card.images = {}
	if spec.surface then
		-- A thin invisible plate; the card is drawn on both broad faces.
		local plate = Instance.new("Part")
		plate.Name = (spec.name or "Card") .. "Plate"
		plate.Size = Vector3.new(0.05, spec.size, spec.size)
		plate.Transparency = 1
		plate.Anchored = true
		plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.CastShadow = false, false, false, false
		plate.Massless = true
		plate.Parent = ctx.folder
		card.plate = plate
		for _, face in { Enum.NormalId.Right, Enum.NormalId.Left } do
			local gui = Instance.new("SurfaceGui")
			gui.Name = (spec.name or "Card") .. face.Name
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.LightInfluence = 0
			gui.Brightness = spec.brightness or 1.4
			gui.MaxDistance = Kit.MAX_DISTANCE
			gui.AlwaysOnTop = false
			gui.ClipsDescendants = true
			gui.ResetOnSpawn = false
			gui.Adornee = plate
			local img = image:Clone()
			img.Parent = gui
			gui.Parent = plate
			table.insert(card.images, img)
		end
		image:Destroy()
	else
		local gui = Instance.new("BillboardGui")
		gui.Name = spec.name or "Card"
		gui.Size = UDim2.fromScale(spec.size, spec.size) -- studs, zero pixel offset
		gui.LightInfluence = 0
		gui.Brightness = spec.brightness or 1.4
		gui.MaxDistance = Kit.MAX_DISTANCE
		gui.AlwaysOnTop = false
		gui.ResetOnSpawn = false
		gui.ClipsDescendants = false
		gui.Adornee = spec.adornee
		image.Parent = gui
		gui.Parent = ctx.folder
		card.gui = gui
		table.insert(card.images, image)
	end

	function card.set(frame: number, flip: boolean?)
		frame = math.floor(frame) % 64
		flip = flip == true
		if frame == card.frame and flip == card.flip and card.shown then
			return
		end
		card.frame, card.flip, card.shown = frame, flip, true
		local o, s = cellRect(frame, flip)
		for _, img in card.images do
			img.ImageRectOffset, img.ImageRectSize = o, s
		end
	end
	function card.alpha(a: number)
		local t = math.clamp(1 - a, 0, 1)
		if card.lastT and math.abs(card.lastT - t) < 0.02 then
			return
		end
		card.lastT = t
		for _, img in card.images do
			img.ImageTransparency = t
		end
		if card.gui then
			card.gui.Enabled = t < 0.995
		end
	end
	function card.colour(c: Color3)
		for _, img in card.images do
			img.ImageColor3 = c
		end
	end
	function card.resize(studs: number)
		if card.gui then
			card.gui.Size = UDim2.fromScale(studs, studs)
		elseif card.plate then
			card.plate.Size = Vector3.new(0.05, studs, studs)
		end
	end
	function card.place(cf: CFrame)
		if card.plate then
			card.plate.CFrame = cf
		end
	end
	function card.destroy()
		if card.gui then
			card.gui:Destroy()
		end
		if card.plate then
			card.plate:Destroy()
		end
	end
	card.set(0)
	return card
end

-- Which way a profile card should face: true when the pet's forward points left on screen, for a card whose
-- source image faces right.
function Kit.facingLeft(ctx): boolean
	local cam = workspace.CurrentCamera
	if not cam then
		return false
	end
	local fwd = ctx.model:GetPivot().LookVector
	return fwd:Dot(cam.CFrame.RightVector) < 0
end

-- Emit a burst and count it on the aura folder (attribute AuraBursts), so Play measurements include bursts.
function Kit.emit(ctx, emitter, n: number)
	emitter:Emit(n)
	local folder = ctx.folder
	folder:SetAttribute("AuraBursts", (folder:GetAttribute("AuraBursts") or 0) + n)
end

Kit.UP = UP
return Kit
