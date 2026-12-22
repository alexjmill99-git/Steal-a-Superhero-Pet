--!nonstrict
-- E02 Brickwright Beaver: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E02.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.HazardBorder (baked in second and ink with core edges, played white) round the GP.Grid print,
--           half the row's rate each
--   row 5   four TX.Dash beams sketch short outline strokes in the air within 0.8R, each drawing out from a
--           drifting start point, holding and fading
--   row 6   sawdust on the tail and the two forepaws
--   row 7   on the chest
--   row 8   the tail-tip sparkle flashes when a build completes
--   row 9   nine MK.Brick2x4 above the paddle tail build an arch, a tower and a stair in turn: assemble 1.5 s,
--           hold 2 s, part 0.5 s
-- The beat (8 s): a wireframe house (TX.Dash) draws itself round the beaver (0.8 s); it fills with brick courses
-- from the bottom up and BT.Flash makes it solid (1.5 s); it pops into 0.06H MK.Brick2x4 pieces that rain down
-- (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local ASSEMBLE, HOLD, PART = 1.5, 2, 0.5
local CYCLE = ASSEMBLE + HOLD + PART
local SKETCH = 2.4
local PIECES = 16
local COURSES = 5

Sig.skip = { [5] = true, [9] = true }

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function at(ctx, b, name, p: Vector3)
	if b then
		return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b))
	end
	return Kit.pivotAttachment(ctx, name, p)
end

local function meshItem(ctx, rowIndex, partId, sizeStuds, opacity, colour, material)
	local entry = ctx.mesh(partId)
	if not entry then
		return nil
	end
	local item = ctx.register(rowIndex, "mesh", nil, {
		site = ctx.bodyBox,
		size = entry.nativeSize * sizeStuds,
		opacity = opacity or 1,
		mover = "MV.Lock",
		state = {},
	})
	Kit.absolute(ctx, item)
	ctx.withMesh(partId:match("^%u+%.(.+)$"), entry.meshId, function(m)
		m.Name = ("Aura%02d_%s"):format(rowIndex, (partId:gsub("%.", "")))
		m.Size = item.size
		m.Color = colour
		m.Material = material or Enum.Material.SmoothPlastic
		m.Transparency = 1
		m.Anchored = true
		m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
		m.Massless = true
		m.Parent = ctx.folder
		item.instance = m
	end)
	return item
end

local function hash(i: number, k: number): number
	return (math.sin(i * 12.9898 + k * 78.233) * 43758.5453) % 1
end

-- The three builds, as brick slots in units (x across in brick lengths, y up in brick heights).
local BUILDS = {
	{ -- arch
		Vector2.new(-1, 0), Vector2.new(-1, 1), Vector2.new(-1, 2),
		Vector2.new(1, 0), Vector2.new(1, 1), Vector2.new(1, 2),
		Vector2.new(-1, 3), Vector2.new(0, 3), Vector2.new(1, 3),
	},
	{ -- tower (alternate bond)
		Vector2.new(0, 0), Vector2.new(0.25, 1), Vector2.new(0, 2), Vector2.new(0.25, 3), Vector2.new(0, 4),
		Vector2.new(0.25, 5), Vector2.new(0, 6), Vector2.new(0.25, 7), Vector2.new(0, 8),
	},
	{ -- stair
		Vector2.new(-1, 0), Vector2.new(-1, 1),
		Vector2.new(0, 0), Vector2.new(0, 1), Vector2.new(0, 2),
		Vector2.new(1, 0), Vector2.new(1, 1), Vector2.new(1, 2), Vector2.new(1, 3),
	},
}

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local body, tail = bone(ctx, "Body"), bone(ctx, "TailTip") or bone(ctx, "TailBase")
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.5 * H, 0)
	local limbs = {}
	if tail then
		table.insert(limbs, Kit.boneAttachment(ctx, tail, "AuraTailDust", Vector3.zero))
	end
	for _, name in { "FrontPawL", "FrontPawR" } do
		local bn = bone(ctx, name)
		if bn then
			table.insert(limbs, Kit.boneAttachment(ctx, bn, "AuraPawDust", Vector3.zero))
		end
	end
	ctx.sites[6] = limbs
	ctx.sites[7] = { at(ctx, body, "AuraChest", Vector3.new(0, 0.45 * H, lo.Z + 0.2 * L)) }
	-- The build plate above the paddle tail.
	local tr = if tail then Kit.rest(ctx, tail) else Vector3.new(0, 0.25 * H, hi.Z - 0.1 * L)
	d.plateRest = Vector3.new(tr.X, tr.Y + 0.1 * H, tr.Z)
	d.plate = at(ctx, tail, "AuraBuildPlate", d.plateRest)
	if tail then
		ctx.sites[8] = { Kit.boneAttachment(ctx, tail, "AuraTailTip", Vector3.new(0, 0.05 * H, 0.04 * L)) }
	end
	-- The house round the beaver (pivot space).
	d.house = {
		hx = 0.62 * W,
		z0 = lo.Z - 0.06 * L,
		z1 = hi.Z + 0.04 * L,
		wall = 0.85 * H,
		ridge = 1.25 * H,
	}
	d.centreZ = (lo.Z + hi.Z) * 0.5
end

local function houseEdges(hs)
	local x, z0, z1, y, r = hs.hx, hs.z0, hs.z1, hs.wall, hs.ridge
	local P = function(a, b, c)
		return Vector3.new(a, b, c)
	end
	return {
		{ P(-x, 0, z0), P(x, 0, z0) }, { P(x, 0, z0), P(x, 0, z1) }, { P(x, 0, z1), P(-x, 0, z1) }, { P(-x, 0, z1), P(-x, 0, z0) },
		{ P(-x, 0, z0), P(-x, y, z0) }, { P(x, 0, z0), P(x, y, z0) }, { P(x, 0, z1), P(x, y, z1) }, { P(-x, 0, z1), P(-x, y, z1) },
		{ P(-x, y, z0), P(x, y, z0) }, { P(x, y, z0), P(x, y, z1) }, { P(x, y, z1), P(-x, y, z1) }, { P(-x, y, z1), P(-x, y, z0) },
		{ P(-x, y, z0), P(0, r, z0) }, { P(x, y, z0), P(0, r, z0) }, { P(-x, y, z1), P(0, r, z1) }, { P(x, y, z1), P(0, r, z1) },
		{ P(0, r, z0), P(0, r, z1) },
	}
end

local function newBeam(ctx, rowIndex, name, width)
	local root = ctx.model.PrimaryPart
	local a0 = ctx.attachment(root, name .. "A", Vector3.zero)
	local a1 = ctx.attachment(root, name .. "B", Vector3.zero)
	local colours, opacity = ctx.colours(rowIndex)
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Texture = ctx.texture("TX.Dash")
	beam.TextureMode = Enum.TextureMode.Static
	beam.TextureLength = 0.6
	beam.TextureSpeed = 0
	beam.Color = ColorSequence.new(colours[1])
	beam.Width0, beam.Width1 = width, width
	beam.FaceCamera = true
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Segments = 1
	beam.Transparency = NumberSequence.new(1 - opacity)
	beam.Parent = ctx.folder
	local item = ctx.register(rowIndex, "beam", beam, { opacity = opacity })
	item.a0, item.a1 = a0, a1
	return item
end

local function part(ctx, name, colour)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = colour
	p.Transparency = 1
	p.Size = Vector3.one * 0.1
	p.Parent = ctx.folder
	return p
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette

	-- Row 1: the hazard border round the grid.
	local point = ctx.ground:FindFirstChild("AuraGroundPoint")
	local border, opacity = ctx.emitter(1, "CU.HazardBorder", point)
	border.Name = "Aura01_HazardBorder"
	border.Color = ColorSequence.new(Color3.new(1, 1, 1))
	border.Rotation = NumberRange.new(0, 360)
	border.ZOffset = 0.05
	border.LightEmission = 0.3
	local total = ctx.layers[1].rate or 2
	for _, item in ctx.items(1) do
		item.rate = total * 0.5
	end
	ctx.register(1, "emitter", border, { rate = total * 0.5, opacity = opacity })
	border:Emit(1)

	-- Row 5: four sketch strokes.
	d.sketch = {}
	for i = 1, 4 do
		local item = newBeam(ctx, 5, "Aura05_Sketch", 0.035 * H)
		item.i = i
		table.insert(d.sketch, item)
	end
	-- The beat's wireframe house.
	d.edges = houseEdges(d.house)
	d.wire = {}
	for k = 1, #d.edges do
		local item = newBeam(ctx, 5, "AuraBeatHouseEdge", 0.03 * H)
		item.beatAlpha = 0
		table.insert(d.wire, item)
	end
	-- The beat's brick courses (four walls, five courses each).
	d.courses = {}
	for c = 1, COURSES do
		for w = 1, 4 do
			table.insert(d.courses, { c = c, w = w, part = part(ctx, "AuraBeatCourse", pal.main) })
		end
	end
	-- The beat's falling pieces.
	d.pieces = {}
	local pieceSize = 0.06 * H
	for i = 1, PIECES do
		local item = meshItem(ctx, 9, "MK.Brick2x4", pieceSize, 1, if i % 3 == 0 then pal.second else pal.main)
		if item then
			item.i = i
			table.insert(d.pieces, item)
		end
	end

	-- Row 9: the nine build bricks.
	local size = ctx.length(ctx.layers[9].size.value, ctx.layers[9].size.unit)
	d.unit = Vector3.new(size, 0.35 * size, 0.5 * size) -- brick laid across: X = length, Y = height, Z = width
	local colours, bopacity = ctx.colours(9)
	d.bricks = {}
	for i = 1, 9 do
		local item = meshItem(ctx, 9, "MK.Brick2x4", size, bopacity, colours[1])
		if item then
			item.i = i
			table.insert(d.bricks, item)
		end
	end
	-- Row 8: the sparkle flashes from here.
	d.sparkle = ctx.items(8)
	for _, item in d.sparkle do
		item.mover = nil
		item.rate = 0
	end
	d.lastBuild = -1
	local light = ctx.items(10)[1]
	if light then
		light.brightness = 0.5
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, nil
		return
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local shown = f.visible and not f.penHeld

	-- Row 9: the builds above the tail.
	local cycle = math.floor(t / CYCLE)
	local q = t - cycle * CYCLE
	local build = BUILDS[cycle % #BUILDS + 1]
	local plate = CFrame.new(d.plate.WorldPosition) * pivot.Rotation
	local u = d.unit
	for _, item in d.bricks do
		local i = item.i
		local slot = build[i]
		local target = plate * CFrame.new(slot.X * u.X * 1.02, (slot.Y + 0.5) * u.Y * 1.02, 0) * CFrame.Angles(0, math.pi * 0.5, 0)
		local scatter = plate
			* CFrame.new((hash(i, cycle) - 0.5) * 1.2 * R * 0.5, (0.6 + hash(i, cycle + 7) * 0.6) * u.Y * 6, (hash(i, cycle + 3) - 0.5) * 0.4 * R)
			* CFrame.Angles(hash(i, 1) * 3, hash(i, 2) * 3, 0)
		local place, alpha = target, 1
		local start = (i - 1) / 9 * ASSEMBLE * 0.5
		if q < ASSEMBLE then
			local e = Kit.smooth(math.clamp((q - start) / (ASSEMBLE * 0.5), 0, 1))
			place = scatter:Lerp(target, e)
			alpha = math.min(1, e * 2.5)
		elseif q > ASSEMBLE + HOLD then
			local e = (q - ASSEMBLE - HOLD) / PART
			place = target:Lerp(scatter, e) + UP * (e * 0.1 * H)
			alpha = 1 - e
		end
		item.state.place = place
		item.state.k, item.state.a = 1, if shown then alpha else 0
	end
	-- Row 8: the tail-tip sparkle when a build completes.
	if q >= ASSEMBLE and d.lastBuild ~= cycle then
		d.lastBuild = cycle
		if shown and not f.quiet then
			for _, item in d.sparkle do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 3)
				end
			end
		end
	end

	-- Row 5: sketch strokes drawing out within 0.8R and fading.
	for _, item in d.sketch do
		local i = item.i
		local phase = i / 4 * SKETCH
		local k = math.floor((t + phase) / SKETCH)
		local s = ((t + phase) % SKETCH) / SKETCH
		local a = hash(i, k) * math.pi * 2
		local rr = math.sqrt(hash(i, k + 11)) * 0.8 * R
		local y = (0.3 + 0.8 * hash(i, k + 5)) * H
		local from = Vector3.new(math.cos(a) * rr, y, math.sin(a) * rr)
		local dir = Vector3.new(math.cos(a + 1.7), (hash(i, k + 9) - 0.5) * 0.8, math.sin(a + 1.7)).Unit
		local len = (0.25 + 0.2 * hash(i, k + 13)) * H
		local grow = math.min(1, s / 0.35)
		item.a0.WorldPosition = pivot:PointToWorldSpace(from)
		item.a1.WorldPosition = pivot:PointToWorldSpace(from + dir * len * grow)
		item.beatAlpha = math.min(1, s * 8, (1 - s) * 3)
	end

	-- The beat: the wireframe house, its brick courses and the rain of pieces.
	local hs = d.house
	for k, item in d.wire do
		local e = d.edges[k]
		local drawn, alpha = 0, 0
		if stage == 1 then
			drawn = math.clamp((p * #d.wire - (k - 1)) / 2, 0, 1)
			alpha = if drawn > 0 then 1 else 0
		elseif stage == 2 then
			drawn, alpha = 1, 1 - 0.4 * p
		elseif stage == 3 then
			drawn, alpha = 1, math.max(0, 0.6 - p * 2)
		end
		if f.reduced and stage then
			drawn = 1
		end
		item.a0.WorldPosition = pivot:PointToWorldSpace(e[1])
		item.a1.WorldPosition = pivot:PointToWorldSpace(e[1]:Lerp(e[2], drawn))
		item.beatAlpha = if shown then alpha else 0
	end
	local courseH = hs.wall / COURSES
	for _, c in d.courses do
		local filled = 0
		if stage == 2 then
			filled = math.clamp(p * (COURSES + 1) - (c.c - 1), 0, 1)
		end
		local y = (c.c - 0.5) * courseH
		local w = c.w
		local cf, size
		if w == 1 or w == 3 then
			local z = if w == 1 then hs.z0 else hs.z1
			cf = pivot * CFrame.new(0, y, z)
			size = Vector3.new(hs.hx * 2, courseH * 0.86 * math.max(filled, 0.05), 0.05 * H)
		else
			local x = if w == 2 then hs.hx else -hs.hx
			cf = pivot * CFrame.new(x, y, (hs.z0 + hs.z1) * 0.5)
			size = Vector3.new(0.05 * H, courseH * 0.86 * math.max(filled, 0.05), hs.z1 - hs.z0)
		end
		c.part.CFrame = cf
		c.part.Size = size
		local solid = if stage == 2 then 0.55 + 0.4 * Kit.smooth(math.clamp((p - 0.7) / 0.3, 0, 1)) else 0
		c.part.Transparency = if shown and filled > 0 then 1 - solid * f.strength else 1
		c.part.Color = pal.main:Lerp(pal.core, if stage == 2 and p > 0.75 and not f.reduced then 0.5 else 0)
	end
	for _, item in d.pieces do
		local i = item.i
		local w = (i - 1) % 4 + 1
		local along = hash(i, 21) * 2 - 1
		local startY = (0.2 + 0.8 * hash(i, 23)) * hs.wall
		local start
		if w == 1 or w == 3 then
			start = Vector3.new(along * hs.hx, startY, if w == 1 then hs.z0 else hs.z1)
		else
			start = Vector3.new(if w == 2 then hs.hx else -hs.hx, startY, d.centreZ + along * (hs.z1 - hs.z0) * 0.5)
		end
		local alpha = 0
		local pos = start
		if stage == 3 then
			local tt = p * 1.2
			local out = (start * Vector3.new(1, 0, 1) - Vector3.new(0, 0, d.centreZ)).Unit
			pos = start + out * (0.35 * H * tt) + Vector3.new(0, 0.6 * H * tt - 0.5 * 3.2 * H * tt * tt, 0)
			pos = Vector3.new(pos.X, math.max(pos.Y, 0.03 * H), pos.Z)
			alpha = 1 - Kit.smooth(math.clamp((p - 0.6) / 0.4, 0, 1))
		end
		item.state.place = pivot * CFrame.new(pos) * CFrame.Angles(i, i * 0.7 + (if stage == 3 then p * 6 else 0), 0)
		item.state.k, item.state.a = 1, if shown then alpha else 0
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
