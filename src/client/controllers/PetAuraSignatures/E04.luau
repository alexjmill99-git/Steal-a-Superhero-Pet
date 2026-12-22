--!nonstrict
-- E04 Fracture Hound: signature module for its tier IV aura. The aura lives on one side only: the corrupted
-- foreleg leaks black and red shards, the rest of the dog stays clean (it still wears the light shroud the owner
-- rule of 10 Dec 2026 puts on every pet).
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E04.md (rows arrive from PetAuraCatalog).
--
-- Placed here (CORRUPT is the corrupted side: -1 the pet's left, +1 its right):
--   row 1   CU.HalfCrack (baked in colour, played white) turned so its faceted half lies under the corrupted side
--   row 2   smoke on the corrupted shoulder only
--   row 3   the bloom on the clean flank
--   row 4   CU.FacetLeak on the corrupted foreleg (baked in colour); every 3 s the leak jumps 0.1H sideways for
--           two frames
--   row 5   three seam glows down the corrupted foreleg, pulsing in 1.5 s
--   row 6   CU.FacetLeak before the corrupted paw
--   row 7   the corrupted eye
--   row 8   two shards orbit the corrupted foreleg
--   row 9   four AK.ClawHook phantom talons over the corrupted paw at 1.5 times its size, slowly clenching in 4 s,
--           dark with a main edge shell
--   row 10  five shards bob up to 0.2H on the corrupted half of the print
--   row 11  the light on the clean flank
-- The beat (8 s): the red seams creep up the shoulder toward the face (0.8 s); the corrupted half tears into three
-- offset colour copies for 0.3 s with MK.ShardCluster in main (0.5 s); the seams are pulled back to the wrist
-- (1.5 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local CORRUPT = -1
local CRACK_TURN = 0 -- degrees added to the print so its faceted half sits on the corrupted side (checked in Play)

Sig.skip = { [9] = true, [10] = true }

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
	item.entry = entry
	return item, entry
end

local function shell(ctx, item, colour)
	local entry = item.entry
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh(entry.outlineMeshId, entry.outlineMeshId, function(o)
		o.Name = "AuraEdge"
		o.Color = colour
		o.Material = Enum.Material.Neon
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Massless = true
		o.Transparency = 1
		o.Parent = ctx.folder
		item.edge = o
	end)
end

local function followShell(item)
	local part, edge, entry = item.instance, item.edge, item.entry
	if not (part and edge and entry) then
		return
	end
	local k = part.Size.Y / entry.nativeSize.Y
	edge.Size = (entry.outlineNativeSize or entry.nativeSize) * k
	edge.CFrame = part.CFrame * CFrame.new((entry.outlineOffset or Vector3.zero) * k)
	edge.Transparency = if part.Transparency > 0.8 then 1 else math.min(1, part.Transparency + 0.25)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L, R = ctx.H, ctx.W, ctx.L, ctx.R
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local s = CORRUPT
	local side = if s < 0 then "L" else "R"
	local shoulder = bone(ctx, "Front" .. side)
	local lower = bone(ctx, "FrontLower" .. side)
	local paw = bone(ctx, "FrontPaw" .. side)
	local foot = bone(ctx, "FrontFoot" .. side) or paw
	local body = bone(ctx, "Body")
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.5 * H, 0)
	d.shoulder, d.lower, d.paw, d.foot = shoulder, lower, paw, foot
	local sh = if shoulder then Kit.rest(ctx, shoulder) else Vector3.new(s * 0.2 * W, 0.58 * H, lo.Z + 0.25 * L)
	local lw = if lower then Kit.rest(ctx, lower) else sh:Lerp(Vector3.new(sh.X, 0, sh.Z), 0.5)
	local pw = if paw then Kit.rest(ctx, paw) else Vector3.new(sh.X, 0.12 * H, sh.Z)
	local ft = if foot then Kit.rest(ctx, foot) else Vector3.new(pw.X, 0, pw.Z - 0.08 * L)
	d.sh, d.lw, d.pw, d.ft = sh, lw, pw, ft

	ctx.sites[2] = { at(ctx, shoulder, "AuraCorruptShoulder", sh + Vector3.new(s * 0.05 * W, 0.04 * H, 0)) }
	local clean = Kit.pivotAttachment(ctx, "AuraCleanFlank", Vector3.new(-s * 0.32 * W, b.Y, b.Z + 0.1 * L))
	ctx.sites[3] = { clean }
	ctx.sites[11] = { clean }
	-- Row 4: the leak rides the lower foreleg; its glitch jumps it sideways.
	d.leakAt = at(ctx, lower, "AuraFacetLeak", lw + Vector3.new(s * 0.04 * W, 0, 0))
	d.leakRest = d.leakAt.Position
	ctx.sites[4] = { d.leakAt }
	-- Row 5: three seams down the leg (moved by the beat).
	d.seams = {}
	for k = 1, 3 do
		local u = (k - 0.5) / 3
		local p = sh:Lerp(pw, 0.25 + 0.6 * u) + Vector3.new(s * 0.06 * W, 0, -0.02 * L)
		d.seams[k] = Kit.pivotAttachment(ctx, "AuraSeam", p)
	end
	ctx.sites[5] = d.seams
	d.frontAt = Kit.pivotAttachment(ctx, "AuraBeforePaw", Vector3.new(ft.X, 0.08 * H, ft.Z - 0.08 * L))
	d.frontRest = d.frontAt.Position
	ctx.sites[6] = { d.frontAt }
	-- Row 7: the corrupted eye (the face is forward of the Head bone; PortraitAim marks it).
	local aim = bone(ctx, "PortraitAim")
	local face = if aim then Kit.rest(ctx, aim) else Vector3.new(0, 0.72 * H, lo.Z + 0.1 * L)
	d.eye = at(ctx, bone(ctx, "Head"), "AuraCorruptEye", Vector3.new(face.X + s * 0.1 * W, face.Y - 0.02 * H, face.Z - 0.02 * L))
	ctx.sites[7] = { d.eye }
	ctx.sites[8] = { at(ctx, lower, "AuraLegOrbit", lw) }
	-- Row 10: five spots on the corrupted half of the print.
	d.spots = {}
	for k = 1, 5 do
		local a = math.rad(-70 + (k - 1) * 35)
		local rr = R * (0.45 + 0.4 * ((k * 0.618034) % 1))
		d.spots[k] = Vector3.new(s * math.cos(a) * rr, 0, math.sin(a) * rr)
	end
	-- The beat's creep path: wrist -> shoulder -> neck.
	d.neck = Vector3.new(face.X + s * 0.05 * W, face.Y - 0.12 * H, face.Z + 0.12 * L)
	local _ = { R, hi }
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette

	-- Row 1: baked colour, faceted half to the corrupted side.
	for _, item in ctx.items(1) do
		local e = item.instance
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.Rotation = NumberRange.new(CRACK_TURN)
		e.RotSpeed = NumberRange.new(0)
		e.LightEmission = 0.4
	end
	-- Rows 4 and 6: baked colour.
	for _, row in { 4, 6 } do
		for _, item in ctx.items(row) do
			local e = item.instance
			e.Color = ColorSequence.new(Color3.new(1, 1, 1))
			e.LightEmission = 0.5
			e.Speed = NumberRange.new(0.05 * H, 0.12 * H)
			e.Rotation = NumberRange.new(-10, 10)
		end
	end
	d.seamItems = ctx.items(5)
	-- Row 9: the phantom talons.
	d.claws = {}
	local size = ctx.length(ctx.layers[9].size.value, ctx.layers[9].size.unit)
	for k = 1, 4 do
		local item = meshItem(ctx, 9, "AK.ClawHook", size, 0.9, pal.dark)
		if item then
			item.k = k
			shell(ctx, item, pal.main)
			table.insert(d.claws, item)
		end
	end
	-- Row 10: the floor shards.
	d.floorShards = {}
	local ssize = ctx.length(ctx.layers[10].size.value, ctx.layers[10].size.unit)
	for k = 1, 5 do
		local item = meshItem(ctx, 10, "MK.Shard", ssize, 1, pal.dark)
		if item then
			item.k = k
			table.insert(d.floorShards, item)
		end
	end
	-- The beat's torn copies: three shard clusters on the corrupted side in main, second and core.
	d.copies = {}
	for k, c in { pal.main, pal.second, pal.core } do
		local item = meshItem(ctx, 9, "MK.ShardCluster", 0.35 * H, 0.75, c, Enum.Material.Neon)
		if item then
			item.k = k
			table.insert(d.copies, item)
		end
	end
	local light = ctx.items(11)[1]
	if light then
		light.brightness = 0.4
	end
	d.nextGlitch = os.clock() + 3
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
	local H, W = ctx.H, ctx.W
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local s = CORRUPT
	local shown = f.visible and not f.penHeld

	-- Row 4 and 6: every 3 s the leak jumps 0.1H sideways for two frames.
	local jump = Vector3.zero
	if t >= d.nextGlitch then
		d.glitchUntil = t + 2 / 60
		d.nextGlitch = t + 3
	end
	if d.glitchUntil and t < d.glitchUntil then
		jump = Vector3.new(s * 0.1 * H, 0, 0)
	end
	d.leakAt.Position = d.leakRest + jump
	d.frontAt.Position = d.frontRest + jump

	-- Row 5: seams pulse in 1.5 s; in the beat they creep up to the neck and are pulled back down.
	local creep = 0
	if stage == 1 then
		creep = Kit.smooth(p)
	elseif stage == 2 then
		creep = 1
	elseif stage == 3 then
		creep = 1 - Kit.smooth(p)
	end
	for k, a in d.seams do
		local u = (k - 0.5) / 3
		local idle = d.sh:Lerp(d.pw, 0.25 + 0.6 * u) + Vector3.new(s * 0.06 * W, 0, -0.02 * ctx.L)
		local up = d.sh:Lerp(d.neck, u) + Vector3.new(s * 0.05 * W, 0, 0)
		a.WorldPosition = pivot:PointToWorldSpace(idle:Lerp(up, creep))
	end
	for k, item in d.seamItems do
		item.beatBright = 0.6 + 0.8 * (0.5 + 0.5 * math.sin(t * math.pi * 2 / 1.5 + k * 1.3)) + creep * 0.6
	end

	-- Row 9: four talons fanned over the paw, clenching slowly over 4 s and opening again.
	local paw = if d.paw then d.paw.WorldPosition else pivot:PointToWorldSpace(d.pw)
	local q = (t % 4) / 4
	local clench = Kit.smooth(if q < 0.7 then q / 0.7 else 1 - (q - 0.7) / 0.3)
	for _, item in d.claws do
		local k = item.k
		local spread = math.rad(-36 + (k - 1) * 24)
		local base = CFrame.new(paw + pivot:VectorToWorldSpace(Vector3.new(s * 0.02 * W, 0.12 * H, 0.04 * ctx.L)))
			* pivot.Rotation
			* CFrame.Angles(0, spread, 0)
			* CFrame.Angles(-math.rad(25) - clench * math.rad(55), 0, 0)
		item.state.place = base * CFrame.Angles(0, math.pi * 0.5, 0)
		item.state.k, item.state.a = 1, if shown then 1 else 0
		followShell(item)
	end

	-- Row 10: the floor shards bob up to 0.2H on the corrupted half.
	local g = ctx.ground.CFrame
	for _, item in d.floorShards do
		local k = item.k
		local spot = d.spots[k]
		local lift = (0.5 + 0.5 * math.sin(t * math.pi * 2 / 3.5 + k * 1.7)) * 0.2 * H
		item.state.place = g * CFrame.new(spot + Vector3.new(0, 0.04 * H + lift, 0)) * CFrame.Angles(math.rad(10 * k), k, math.rad(-8 * k))
		item.state.k, item.state.a = 1, if shown then 1 else 0
	end

	-- The tear: three offset colour copies of the corrupted half for 0.3 s.
	local tear = stage == 2 and p < 0.6
	for _, item in d.copies do
		local k = item.k
		local off = (k - 2) * 0.12 * H
		local centre = pivot:PointToWorldSpace(Vector3.new(d.sh.X + s * 0.1 * W + off, 0.45 * H, d.sh.Z))
		item.state.place = CFrame.new(centre) * pivot.Rotation * CFrame.Angles(0, k, 0)
		item.state.k, item.state.a = 1, if tear and shown then 0.8 else 0
	end
	if tear then
		local shake = Vector3.new(s * 0.08 * H * (if math.floor(t * 30) % 2 == 0 then 1 else -1), 0, 0)
		d.leakAt.Position = d.leakRest + shake
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
