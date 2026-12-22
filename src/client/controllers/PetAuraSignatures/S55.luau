--!nonstrict
-- S55 Lodestar: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S55.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places the set pieces they cannot:
--   row 1   the GP.Field print sits under the fists, its two poles along the fist line, and turns with the pet
--   row 2   the ground filings stand at the two poles
--   row 3   five metal scraps scattered round the pet on the ground
--   row 9   the two iron masses get Metal and their main-colour edge shell
--   row 10  a curved field line (TX.Arc) from each mass to the chest star
--   row 11  the crown sits 0.1H above the top of the skull, not inside it
--   row 12  filings orbit each mass
-- and runs the 8 s beat: the masses rise overhead and strain toward each other (0.7 s), slam together with a core
-- flash while the ground filings spike to 0.4H and the scraps jump (0.5 s), then repel and drift back to the fists
-- (1.5 s). Reduced Effects holds the slam pose without the flash.
local Sig = {}

local UP = Vector3.yAxis

-- Built here once the masses have loaded: their beams and orbiting filings ride the masses.
Sig.skip = { [10] = true, [12] = true }

local SPIKE = 0.4 / 0.12 -- ground filings grow from 0.12H to 0.4H at the slam
local SCRAP_JUMP = 0.3 -- H
local JUMP_TIME = 0.8 -- seconds of a scrap's hop, from the slam
local TOUCH = 0.175 -- H: mass centres this far from the middle touch (each mass is 0.35H across)

local function smooth(p)
	p = math.clamp(p, 0, 1)
	return p * p * (3 - 2 * p)
end

local function restOf(ctx, bone)
	return ctx.model:GetPivot():PointToObjectSpace(bone.WorldPosition)
end

-- A CFrame at p whose X axis (the Beam curve axis) points along x.
local function axisFrame(p: Vector3, x: Vector3): CFrame
	x = if x.Magnitude > 1e-4 then x.Unit else Vector3.xAxis
	local z = x:Cross(UP)
	if z.Magnitude < 1e-3 then
		z = x:Cross(Vector3.zAxis)
	end
	z = z.Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix(p, x, y, z)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local hands = ctx.site("hands")
	table.sort(hands, function(a, b)
		return restOf(ctx, a).X < restOf(ctx, b).X
	end)
	d.hands = hands
	local mid = Vector3.zero
	for _, h in hands do
		mid += restOf(ctx, h)
	end
	mid = if #hands > 0 then mid / #hands else Vector3.zero

	-- Rows 1 and 2: the ground carrier sits at the pivot and yaws with the pet, so pivot-space XZ offsets turn with it.
	local centre = ctx.attachment(ctx.ground, "AuraFieldCentre", Vector3.new(mid.X, 0, mid.Z))
	ctx.sites[1] = { centre }
	local poles = {}
	for i, h in hands do
		local p = restOf(ctx, h)
		poles[i] = ctx.attachment(ctx.ground, "AuraFieldPole", Vector3.new(p.X, 0, p.Z))
	end
	ctx.sites[2] = if #poles > 0 then poles else { centre }

	-- Row 3: five scraps round the pet, each resting at its own yaw and tilt.
	local scraps = {}
	for i = 1, 5 do
		local a = (i - 1) / 5 * math.pi * 2 + 0.55 * math.sin(i * 2.3)
		local radius = ctx.R * (0.8 + 0.3 * ((i * 0.618034) % 1))
		local s = ctx.attachment(
			ctx.ground,
			"AuraScrap",
			Vector3.new(math.cos(a) * radius, ctx.H * 0.025, math.sin(a) * radius)
		)
		s.Orientation = Vector3.new(18 * math.sin(i * 1.7), (i * 73) % 360, 22 * math.cos(i * 2.1))
		scraps[i] = s
	end
	ctx.sites[3] = scraps

	-- Row 11: the head bone sits at the base of the skull. Hang the crown's anchor under it at the top of the rig
	-- plus half the crown's height, so the row's 0.1H lift leaves a 0.1H gap above the head.
	local head = ctx.site("head")[1]
	local crown = ctx.mesh("AK.Crown5")
	if head and crown then
		local pivot = ctx.model:GetPivot()
		local h = restOf(ctx, head)
		local half = crown.nativeSize.Y * 0.3 * ctx.H * 0.5
		local a = ctx.attachment(head, "AuraCrown", Vector3.zero)
		a.WorldCFrame = pivot.Rotation + pivot:PointToWorldSpace(Vector3.new(h.X, ctx.H + half, h.Z))
		ctx.sites[11] = { a }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	d.scraps = ctx.items(3)
	d.masses = {}
	for _, item in ctx.items(9) do
		local side = if d.hands[1] and item.site == d.hands[1] then -1 else 1
		table.insert(d.masses, { item = item, side = side })
	end
	d.chest = ctx.site("chest")[1]
	d.light = ctx.items(13)[1]
	d.bloom = ctx.items(5)[1]
	d.filings = ctx.items(2)
	-- Row 1: the print's poles lie along its texture's X; the carrier's X is the fist line.
	for _, item in ctx.items(1) do
		item.instance.Rotation = NumberRange.new(0)
		item.instance.RotSpeed = NumberRange.new(0)
	end
end

-- Once a mass has loaded: Metal, its edge shell, its field line and its orbiting filings.
local function dressMass(ctx, m)
	local d = ctx.data
	local part = m.item.instance
	part.Material = Enum.Material.Metal
	part.Reflectance = 0.05
	m.dressed = true
	local entry = ctx.mesh("AK.Icosa")
	local main = ctx.palette.main
	if entry and entry.outlineMeshId then
		ctx.withMesh("IcosaOutline", entry.outlineMeshId, function(o)
			if not part.Parent then
				o:Destroy()
				return
			end
			o.Name = "Aura09_IcosaEdges"
			o.Size = entry.outlineNativeSize * 0.35 * ctx.H
			o.Color = main
			o.Material = Enum.Material.SmoothPlastic
			o.Anchored, o.Massless = false, true
			o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
			o.CFrame = part.CFrame * CFrame.new(entry.outlineOffset * 0.35 * ctx.H)
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = part, o
			weld.Parent = o
			o.Parent = ctx.folder
			m.edges = o
		end)
	end
	-- Row 10: a curved field line from the mass to the chest star, core at 50%.
	if d.chest then
		local colours, opacity = ctx.colours(10)
		local a0 = Instance.new("Attachment")
		a0.Name = "AuraFieldLine0"
		a0.Parent = part
		local a1 = ctx.attachment(d.chest, "AuraFieldLine1", Vector3.zero)
		local beam = Instance.new("Beam")
		beam.Name = "Aura10_FieldLine"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = ctx.texture("TX.Arc")
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 0.6 * ctx.H * 0.5
		beam.TextureSpeed = 0.6
		beam.Color = ColorSequence.new(colours[1])
		beam.Width0, beam.Width1 = 0.06 * ctx.H, 0.035 * ctx.H
		beam.Segments = 16
		beam.FaceCamera = true
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.ZOffset = 0
		beam.Transparency = NumberSequence.new(1 - opacity)
		beam.Parent = ctx.folder
		ctx.register(10, "beam", beam, { opacity = opacity })
		m.a0, m.a1, m.beam = a0, a1, beam
	end
	-- Row 12: filings circle each mass at 0.25H every 2 s (the row's 10/s shared between the two masses).
	local row = ctx.layers[12]
	local centre = Instance.new("Attachment")
	centre.Name = "AuraOrbitCentre"
	centre.Parent = part
	local moving = Instance.new("Attachment")
	moving.Name = "AuraOrbit"
	moving.Parent = part
	local e, opacity = ctx.emitter(12, nil, moving)
	e.Speed = NumberRange.new(0)
	local n = #d.masses
	local i = table.find(d.masses, m) or 1
	ctx.register(12, "emitter", e, {
		rate = (row.rate or 10) / math.max(1, n),
		opacity = opacity,
		mover = row.mover,
		state = ctx.state(row, i, n),
		attach = moving,
		site = centre,
	})
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		-- Beat over: the scraps settle, the light returns to its own colour.
		d.stage, d.p, d.slamAt = nil, nil, nil
		for _, item in d.scraps or {} do
			item.lift = 0
		end
		if d.light and d.light.instance then
			d.light.instance.Color = ctx.palette.second
		end
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.slamAt then
		d.slamAt = os.clock()
	end
	if f.reduced then
		-- Reduced Effects: hold the slam pose without the flash.
		for _, item in { d.light, d.bloom } do
			if item then
				item.beatBright = nil
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	for _, m in d.masses or {} do
		if not m.dressed and m.item.instance then
			dressMass(ctx, m)
		end
	end
	for _, item in d.scraps or {} do
		if not item.styled and item.instance then
			item.instance.Material = Enum.Material.Metal
			item.styled = true
		end
	end
	if d.stage and not ctx.beating() then
		-- A cast, a warning or the pen limiter cut the beat short.
		Sig.beat(ctx, 0, 1, f)
	end
	local pivot = ctx.model:GetPivot()
	local right = (pivot.RightVector * Vector3.new(1, 0, 1))
	right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis

	-- The beat.
	local H = ctx.H
	local stage, p = d.stage, d.p or 0
	if stage then
		local head = ctx.site("head")[1]
		local over = (if head then head.WorldPosition else pivot.Position) * Vector3.new(1, 0, 1)
			+ UP * (pivot.Position.Y + 1.3 * H)
		for _, m in d.masses do
			local item = m.item
			local sep, pull
			if stage == 1 then
				-- Rise overhead and strain toward each other.
				sep = H * (0.55 - 0.12 * p) - math.sin(now * 37 + m.side) * 0.012 * H * p
				pull = smooth(p)
			elseif stage == 2 then
				-- Slam: close the gap in the first fifth of the peak, then hold, touching.
				local k = math.clamp(p / 0.2, 0, 1)
				sep = H * (0.43 + (TOUCH - 0.43) * k * k)
				pull = 1
			else
				-- Repel apart, then drift back to the fists.
				sep = H * (TOUCH + 0.75 * (1 - (1 - p) ^ 3))
				pull = 1 - smooth(p)
			end
			item.pullTo = CFrame.new(over + right * m.side * sep)
			item.beatPull = pull
		end
		if stage == 2 then
			-- Core flash, ground filings spike to 0.4H.
			if d.light and d.light.instance and not f.reduced then
				d.light.instance.Color = ctx.palette.core
			end
			local k = math.sin(math.clamp(p * 1.3, 0, 1) * math.pi)
			for _, item in d.filings do
				item.beatSize = 1 + (SPIKE - 1) * k
				item.beatRate = 3
			end
		elseif d.light and d.light.instance then
			d.light.instance.Color = ctx.palette.second
		end
		-- Scraps hop from the slam and drop.
		local t = if d.slamAt
			then (if f.reduced and stage == 2 then JUMP_TIME * 0.5 else os.clock() - d.slamAt)
			else nil
		for _, item in d.scraps do
			if t and t < JUMP_TIME then
				local u = t / JUMP_TIME
				item.lift = SCRAP_JUMP * H * 4 * u * (1 - u)
			else
				item.lift = 0
			end
		end
	end

	-- Field lines: bow out to the side of each mass and come into the chest star from that side.
	for _, m in d.masses or {} do
		if m.beam and m.item.instance then
			local from = m.item.instance.Position
			local to = m.a1.WorldPosition
			local gap = (to - from).Magnitude
			local outward = right * m.side
			m.a0.WorldCFrame = axisFrame(from, outward * 0.7 - UP * 0.7)
			m.a1.WorldCFrame = axisFrame(to, -outward)
			m.beam.CurveSize0 = gap * 0.35
			m.beam.CurveSize1 = gap * 0.3
		end
		if m.edges and m.item.instance then
			m.edges.Transparency = m.item.instance.Transparency
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
