--!nonstrict
-- S43 Eclipsa: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S43.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 3   the Bloom behind the torso, on the far side from the camera, where the eclipse disc crosses it
--   row 4   four cloud bands wrapped round the torso at four heights: each band is a ring of four Beams carrying
--           one wrapping cell of the part's bake, on a flat ring carrier, and the ring turns about the torso's vertical
--           so the band slides sideways round the body; neighbours turn opposite ways (pale, main, second, main)
--   row 5   the neck and the tail arc
--   row 6   the chest
--   row 7   four moons in one flat plane round the torso (0.7R, 0.85R, 1.0R, 1.2R; 2, 3, 4.5 and 7 s), each in its
--           own colour (pale, second, core, deep), each dropping a 0.04H dark shadow dot that crosses the body
--   row 8   the storm eye on the left flank, turning slowly
-- and runs the 9 s beat: a dark AK.Disc 1.0H across slides in front of the Bloom (0.8 s); BT.Dim to about 25% while
-- a thin crescent of main shows at its rim (1.2 s); one bright core point flares on the rim as the disc moves off
-- (1 s, BT.Flash). Reduced Effects holds the covered pose with the crescent and no flare.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local BAND_PERIODS = { 9, -7, 8, -10 } -- seconds a turn; the sign is the direction
local BAND_LEVELS = { -0.55, -0.15, 0.25, 0.62 } -- of the torso's half height, bottom to top
local SHADOW = 0.04 -- H, the shadow dots

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

local function carrierPart(ctx, name, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Parent = ctx.folder
	return p
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local body = bone(ctx, "Body")
	local head = bone(ctx, "Head")
	local tailArc = bone(ctx, "TailArc") or bone(ctx, "TailBase")
	d.body = body
	-- The torso: from the shoulders to the hips, below the head.
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.5 * H, 0)
	d.torso = { centre = b, rx = 0.5 * W + 0.12 * H * 0.25, ry = 0.13 * H, rz = 0.36 * L }

	-- Row 5: the neck (between the body and the head) and the tail arc.
	local limbs = {}
	if body and head then
		local h = Kit.rest(ctx, head)
		table.insert(limbs, Kit.pivotAttachment(ctx, "AuraNeck", b:Lerp(h, 0.6)))
	end
	if tailArc then
		table.insert(limbs, tailArc)
	end
	if #limbs > 0 then
		ctx.sites[5] = limbs
	end
	-- Row 6: the chest, ahead of the body bone and a little low.
	if body then
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraChest", Vector3.new(0, -0.05 * H, -0.34 * L)) }
		-- Row 8: the storm eye on the left flank.
		ctx.sites[8] = { Kit.boneAttachment(ctx, body, "AuraStormEye", Vector3.new(-0.52 * W, 0.02 * H, 0.08 * L)) }
		-- Row 7: the moons orbit the torso centre in its horizontal plane (a pivot-frame attachment, so the plane
		-- stays flat while the body bone sways).
		d.moonCentre = Kit.pivotAttachment(ctx, "AuraMoonPlane", b)
		ctx.sites[7] = { d.moonCentre }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local t = d.torso

	-- Row 4: one flat ring carrier per band, and the band itself as four curved Beams round it. FB.CloudBand's cells
	-- are strips cut square at both ends (they tile left to right), so emitted one by one they stacked into hard
	-- slabs; one wrapping cell (CU.CloudStrip, cut from the part's own bake) laid along the ring makes an unbroken
	-- band. The cell is the row's size long, so the beam is half that wide (the crop keeps the cell's middle half)
	-- and repeats every cell. The row's emitter stays, silent, as the row's registered item.
	d.bands = {}
	local cell = ctx.length(ctx.layers[4].size.value, ctx.layers[4].size.unit)
	for i, item in ctx.items(4) do
		local ring = carrierPart(ctx, "AuraCloudRing", Vector3.new(t.rx * 2, 0.05, t.rz * 2))
		local rx, rz = t.rx * 1.12, t.rz * 1.12 -- just clear of the fur, so the near half is not buried
		item.rate = 0
		local key = ctx.layers[4].colours[i] and ctx.layers[4].colours[i].key
		local colour = (key and ctx.palette[key]) or ctx.palette.main
		-- Four points round the ellipse, each attachment's X axis along the ring's tangent and its Z axis up (an
		-- unfaced Beam spreads its width along Z, so the band stands like a drum's side); a cubic Bezier quarter of
		-- an ellipse puts its handles 0.5523 of the tangent's length out.
		local points = {}
		for k = 0, 3 do
			local a = k * math.pi / 2
			local pos = Vector3.new(rx * math.cos(a), 0, rz * math.sin(a))
			local tangent = Vector3.new(-rx * math.sin(a), 0, rz * math.cos(a))
			local at = ctx.attachment(ring, ("AuraBand%d_%d"):format(i, k), Vector3.zero)
			at.CFrame = CFrame.fromMatrix(pos, tangent.Unit, UP:Cross(tangent.Unit))
			points[k] = { at = at, handle = 0.5523 * tangent.Magnitude }
		end
		local beams = {}
		for k = 0, 3 do
			local a0, a1 = points[k], points[(k + 1) % 4]
			local beam = Instance.new("Beam")
			beam.Name = "Aura04_CloudBand"
			beam.Attachment0, beam.Attachment1 = a0.at, a1.at
			beam.CurveSize0, beam.CurveSize1 = a0.handle, a1.handle
			beam.Segments = 10
			beam.FaceCamera = false -- upright round the torso, a band on a drum
			beam.Width0, beam.Width1 = 0.5 * cell, 0.5 * cell
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = cell
			beam.TextureSpeed = 0
			beam.LightEmission = 0
			beam.LightInfluence = 0
			beam.Color = ColorSequence.new(colour)
			beam.Transparency = NumberSequence.new(1)
			beam.Parent = ring
			table.insert(beams, beam)
		end
		d.bands[i] = { ring = ring, item = item, beams = beams, opacity = 0.95,
			level = BAND_LEVELS[i] or 0, period = BAND_PERIODS[i] or 8 }
	end

	-- Row 7: four moons, each on its own radius and period, each in its own colour.
	local row = ctx.layers[7]
	local lengths = row.numbers.lengths or {}
	local seconds = row.numbers.seconds or {}
	d.moons = {}
	for i, item in ctx.items(7) do
		local l = lengths[i] or lengths[1]
		item.state.radius = l and ctx.length(l.value, l.unit) or ctx.R
		item.state.period = seconds[i] or seconds[1] or 4
		item.state.tilt = 0
		local key = row.colours[i] and row.colours[i].key
		d.moons[i] = { item = item, colour = key and ctx.palette[key] }
	end
	-- Their shadow dots: small dark discs on the torso's surface under each moon.
	local disc = ctx.mesh("AK.Disc")
	if disc then
		for _, m in d.moons do
			ctx.withMesh("Disc", disc.meshId, function(p)
				p.Name = "Aura07_MoonShadow"
				p.Size = disc.nativeSize * SHADOW * H
				p.Color = ctx.palette.dark
				p.Material = Enum.Material.SmoothPlastic
				p.Anchored = true
				p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
				p.Transparency = 1
				p.Parent = ctx.folder
				m.shadow = p
			end)
		end
		-- The beat's eclipse disc (dark, 1.0H across) and the crescent behind it (main, a little larger).
		for _, spec in { { "AuraEclipseCrescent", ctx.palette.main, Enum.Material.Neon, 1.06 }, { "AuraEclipseDisc", ctx.palette.dark, Enum.Material.SmoothPlastic, 1.0 } } do
			ctx.withMesh("Disc", disc.meshId, function(p)
				p.Name = spec[1]
				p.Size = disc.nativeSize * spec[4] * H
				p.Color = spec[2]
				p.Material = spec[3]
				p.Anchored = true
				p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
				p.Transparency = 1
				p.Parent = ctx.folder
				d[spec[1]] = p
			end)
		end
	end
	-- The flare on the rim (decay): a core glow burst.
	local flareAt = ctx.attachment(ctx.bodyBox, "AuraEclipseFlare", Vector3.zero)
	local fe = ctx.emitter(3, "FB.Glow", flareAt)
	fe.Rate = 0
	fe.Color = ColorSequence.new(ctx.palette.core)
	fe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05 * H), NumberSequenceKeypoint.new(0.3, 0.3 * H), NumberSequenceKeypoint.new(1, 0.1 * H) })
	fe.Lifetime = NumberRange.new(0.7, 0.8)
	fe.ZOffset = 1
	fe.LightEmission = 1
	d.flare, d.flareAt = fe, flareAt
	-- The storm eye turns slowly.
	for _, item in ctx.items(8) do
		item.instance.RotSpeed = NumberRange.new(-25, -25)
		item.instance.Speed = NumberRange.new(0)
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.flared = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
end

-- A point on the torso's ellipsoid toward a direction (pivot frame).
local function surface(t, dir)
	local k = 1 / math.sqrt((dir.X / t.rx) ^ 2 + (dir.Y / t.ry) ^ 2 + (dir.Z / t.rz) ^ 2)
	return t.centre + dir * k
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pivot = ctx.model:GetPivot()
	local t = d.torso
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	-- Bands: each ring turns about the torso's vertical at its own speed and direction.
	local c = if d.body then pivot:PointToObjectSpace(d.body.WorldPosition) else t.centre
	for _, b in d.bands or {} do
		local y = c.Y + b.level * t.ry * 2.2
		b.ring.CFrame = pivot * CFrame.new(c.X, y, c.Z) * CFrame.Angles(0, now * math.pi * 2 / b.period, 0)
		local strip = ctx.texture("CU.CloudStrip")
		for _, beam in b.beams do
			if strip and beam.Texture ~= strip then
				beam.Texture = strip
			end
			beam.Transparency = NumberSequence.new(if strip and f.visible ~= false then 1 - b.opacity * f.strength else 1)
		end
	end
	-- Moons: their colours once loaded, and each shadow dot on the torso under its moon.
	local camera = workspace.CurrentCamera
	for _, m in d.moons or {} do
		local inst = m.item.instance
		if inst and not m.dressed then
			m.dressed = true
			inst.Color = m.colour or inst.Color
			inst.Material = Enum.Material.Neon
		end
		if m.shadow and inst then
			local mp = pivot:PointToObjectSpace(inst.Position)
			local dir = mp - c
			dir = Vector3.new(dir.X, dir.Y * 0.3, dir.Z)
			if dir.Magnitude > 1e-3 then
				dir = dir.Unit
				local at = pivot:PointToWorldSpace(surface({ centre = c, rx = t.rx * 0.82, ry = t.ry * 1.4, rz = t.rz * 0.78 }, dir))
				local out = pivot:VectorToWorldSpace(dir)
				m.shadow.CFrame = CFrame.lookAt(at, at + out) * CFrame.Angles(math.rad(90), 0, 0)
				-- Shown on the camera's side of the body, where a transit reads.
				local facing = if camera then out:Dot((camera.CFrame.Position - at).Unit) else 1
				local a = math.clamp(facing * 3, 0, 1) * f.strength * 0.85
				m.shadow.Transparency = 1 - a
			end
		end
	end
	-- The eclipse beat: the disc sits behind the torso on the camera's far side, facing the camera.
	local disc, crescent = d.AuraEclipseDisc, d.AuraEclipseCrescent
	if disc and crescent and camera then
		local centre = pivot:PointToWorldSpace(c + Vector3.new(0, 0.12 * H, 0))
		local toCam = (camera.CFrame.Position - centre)
		toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else -pivot.LookVector
		local right = camera.CFrame.RightVector
		local behind = centre - toCam * (t.rx + 0.35 * H)
		local slide, show, crescentShow = 0, 0, 0
		local stage, p = d.stage, d.p or 0
		if stage == 1 then
			slide, show = (1 - Kit.smooth(p)) * -1.1 * H, Kit.smooth(math.min(1, p * 2))
		elseif stage == 2 then
			slide, show, crescentShow = 0, 1, Kit.smooth(math.min(1, p * 3))
		elseif stage == 3 then
			slide, show, crescentShow = Kit.smooth(p) * 1.1 * H, 1 - Kit.smooth(math.max(0, p * 2 - 1)), 1 - Kit.smooth(p)
			if not d.flared and p > 0.05 and not f.reduced then
				-- The diamond-ring point on the trailing rim.
				d.flared = true
				d.flareAt.WorldPosition = behind + right * (slide - 0.5 * H) + toCam * 0.2
				Kit.emit(ctx, d.flare, 1)
			end
		end
		if f.reduced and stage then
			slide, show, crescentShow = 0, 1, 1
		end
		local face = CFrame.lookAt(behind + right * slide, behind + right * slide + toCam) * CFrame.Angles(math.rad(90), 0, 0)
		disc.CFrame = face + toCam * 0.06
		-- The crescent sits just off-centre so a thin rim of main shows on the leading side.
		crescent.CFrame = face + right * 0.05 * H * (if stage == 3 then 1 else -1)
		disc.Transparency = 1 - show * f.strength
		crescent.Transparency = 1 - crescentShow * show * f.strength
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
