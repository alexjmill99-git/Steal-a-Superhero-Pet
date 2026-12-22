--!nonstrict
-- P02 Spearwing Gyrfalcon: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/P02.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.WingedShield centre art inside the GP.Sigil print (half the row's rate each)
--   row 4   feathers of light fall onto the print from a flat box 1.4H up (riding the ground carrier)
--   row 6   on the breast
--   row 7   eight spears (AK.Lance) fanned 140 degrees from a hub behind the wings like a second pair, roots at
--           the hub, tips outward, the fan tilting slowly; main with a core edge shell
--   row 8   two small wings of light (MK.FeatherBlade) on the helm sides, swept back and up
--   row 9   a sparkle circling the spear fan's hub
--   row 10  the crest glow pulses in 3 s
-- The beat (8 s): the spears rise 0.3H and tilt tip-down (0.6 s); they drop into the ground print one after
-- another 0.12 s apart and stand glowing (1.2 s); they dissolve into sparkles and BT.Reform in the fan (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local SPEARS = 8
local FAN = math.rad(140)
local DROP_GAP = 0.12

Sig.skip = { [7] = true, [8] = true }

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
	return item, entry
end

-- A core-coloured edge shell around a mesh item (its outline mesh), following it each frame.
local function shell(ctx, item, entry, colour)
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
	item.entry = entry
end

local function followShell(item)
	local part, edge, entry = item.instance, item.edge, item.entry
	if not (part and edge and entry) then
		return
	end
	local k = part.Size.Y / entry.nativeSize.Y
	edge.Size = (entry.outlineNativeSize or entry.nativeSize) * k
	edge.CFrame = part.CFrame * CFrame.new((entry.outlineOffset or Vector3.zero) * k)
	edge.Transparency = if part.Transparency > 0.6 then 1 else math.min(1, part.Transparency + 0.35)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.65 * H, 0)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.5 * H, 0)
	d.headRest = h
	ctx.sites[6] = { at(ctx, body, "AuraBreast", Vector3.new(0, b.Y - 0.02 * H, lo.Z + 0.2 * L)) }
	-- The spear hub: behind the wing roots, on the back.
	local wl = bone(ctx, "WingL")
	local wy = if wl then Kit.rest(ctx, wl).Y else b.Y + 0.15 * H
	d.hubRest = Vector3.new(0, wy - 0.12 * H, b.Z + 0.22 * L) -- tips stay under the 1.6H cap (Play: 1.61H at -0.05H)
	d.hub = at(ctx, body, "AuraSpearHub", d.hubRest)
	ctx.sites[9] = { d.hub }
	-- Helm sides and crest.
	d.helm = {}
	for i, s in { -1, 1 } do
		d.helm[i] = at(ctx, head, "AuraHelm", h + Vector3.new(s * 0.07 * W, 0.06 * H, 0.04 * L))
		d.helm[i]:SetAttribute("Side", s)
	end
	ctx.sites[10] = { at(ctx, head, "AuraCrest", h + Vector3.new(0, 0.12 * H, 0.02 * L)) }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: the shield art over the sigil; half the rate each.
	local point = ctx.ground:FindFirstChild("AuraGroundPoint")
	local art, opacity = ctx.emitter(1, "CU.WingedShield", point)
	art.Name = "Aura01_WingedShield"
	art.Color = ColorSequence.new(pal.main)
	art.Rotation = NumberRange.new(0)
	art.RotSpeed = NumberRange.new(0)
	art.ZOffset = 0.05
	local total = ctx.layers[1].rate or 2
	for _, item in ctx.items(1) do
		item.rate = total * 0.5
	end
	ctx.register(1, "emitter", art, { rate = total * 0.5, opacity = opacity })
	art:Emit(1)
	-- The shield points along the pet's heading: the print yaws with the carrier, so fix its rotation once.
	d.art = art

	-- Row 4: feathers fall from a flat box 1.4H up, over the print.
	local box = Instance.new("Part")
	box.Name = "AuraCarrierFeatherFall"
	box.Size = Vector3.new(1.4 * R, 0.1, 1.4 * R)
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	ctx.own(box, ctx.ground)
	d.fallBox = box
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Parent = box
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(0.5 * H, 0.65 * H)
		e.SpreadAngle = Vector2.new(8, 8)
		e.Acceleration = Vector3.zero
		e.Rotation = NumberRange.new(-30, 30)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.Lifetime = NumberRange.new(2.1, 2.3)
		e.LockedToPart = true
	end

	-- Row 7: the spears.
	d.spears = {}
	local len = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit)
	d.len = len
	for i = 1, SPEARS do
		local item, entry = meshItem(ctx, 7, "AK.Lance", len, 1, pal.main, Enum.Material.Neon)
		if item then
			item.i = i
			shell(ctx, item, entry, pal.core)
			table.insert(d.spears, item)
		end
	end
	-- Row 8: the helm's small wings.
	d.blades = {}
	local bsize = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	for i = 1, 2 do
		local item = meshItem(ctx, 8, "MK.FeatherBlade", bsize, 1, pal.second, Enum.Material.Neon)
		if item then
			item.side = d.helm[i]:GetAttribute("Side")
			item.at = d.helm[i]
			table.insert(d.blades, item)
		end
	end
	-- Row 10: the crest glow pulses.
	d.crest = ctx.items(10)[1]
	-- Row 11.
	local light = ctx.items(11)[1]
	if light then
		light.brightness = 0.6
	end
	-- The spears' dissolve: sparkles at each standing spear.
	local spark = ctx.emitter(9, "FB.Sparkle", point)
	spark.Name = "AuraBeatSpearSparks"
	spark.Rate = 0
	spark.Color = ColorSequence.new(pal.core, pal.main)
	spark.Speed = NumberRange.new(0.1 * H, 0.3 * H)
	spark.SpreadAngle = Vector2.new(30, 30)
	spark.EmissionDirection = Enum.NormalId.Top
	spark.Size = NumberSequence.new(0.06 * H)
	spark.LockedToPart = true
	d.spark = spark
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.sparked = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 3 and not d.sparked then
		d.sparked = true
		if d.spark and not f.penHeld then
			Kit.emit(ctx, d.spark, if f.reduced then 6 else 16)
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)

	if d.fallBox then
		d.fallBox.CFrame = ctx.ground.CFrame * CFrame.new(0, 1.4 * H, 0)
	end

	-- Row 7: the fan in the bird's cross-section plane behind the wings; tilting slowly.
	local hubPos = d.hub.WorldPosition
	local tiltBack = math.rad(18) + math.sin(t * 0.6) * math.rad(6)
	local fanFrame = CFrame.new(hubPos) * pivot.Rotation * CFrame.Angles(-tiltBack, 0, 0)
	local len = d.len
	local g = ctx.ground.CFrame
	for _, item in d.spears do
		local u = (item.i - 1) / (SPEARS - 1)
		local a = -FAN / 2 + FAN * u + math.sin(t * 1.1 + item.i) * math.rad(2)
		local root = fanFrame * CFrame.Angles(0, 0, a) * CFrame.new(0, 0.05 * H, 0)
		local fanPlace = root * CFrame.new(0, len * 0.5, 0)
		local place = fanPlace
		local k, alpha = 1, 1
		if stage == 1 then
			-- Rise 0.3H and tip down: turn each spear about its centre toward pointing down.
			local e = Kit.smooth(p)
			local centre = fanPlace.Position + UP * 0.3 * H * e
			local downRot = pivot.Rotation * CFrame.Angles(math.pi, 0, 0)
			place = CFrame.new(centre) * fanPlace.Rotation:Lerp(downRot, e)
		elseif stage == 2 or stage == 3 then
			-- Into the print one after another, standing tip-down in a ring at 0.75R.
			local ang = (item.i - 1) / SPEARS * math.pi * 2
			local stand = g * CFrame.new(math.cos(ang) * 0.75 * R, len * 0.5 - 0.15 * len, math.sin(ang) * 0.75 * R)
				* CFrame.Angles(math.pi, 0, 0)
			local risen = CFrame.new(fanPlace.Position + UP * 0.3 * H) * pivot.Rotation * CFrame.Angles(math.pi, 0, 0)
			local dropP = if stage == 2 and not f.reduced then math.clamp((p * 1.2 - (item.i - 1) * DROP_GAP) / 0.3, 0, 1) else 1
			place = risen:Lerp(stand, dropP * dropP)
			if stage == 3 then
				-- Dissolve where they stand (BT.Reform brings them back in the fan at the end).
				local gone = Kit.smooth(math.clamp(p / 0.4, 0, 1))
				alpha = 1 - gone
				if p > 0.4 then
					place = fanPlace
					alpha = Kit.smooth((p - 0.4) / 0.6)
				end
			end
		end
		item.state.place = place
		item.state.k, item.state.a = k, alpha
		followShell(item)
	end
	-- Row 8: the helm blades sweep back and up from each side of the head.
	for _, item in d.blades do
		local s = item.side
		local base = CFrame.new(item.at.WorldPosition) * pivot.Rotation
		item.state.place = base * CFrame.Angles(math.rad(55), 0, -s * math.rad(35)) * CFrame.new(0, 0, 0)
		item.state.k, item.state.a = 1, 1
	end

	-- Row 10: the crest pulse.
	if d.crest then
		d.crest.beatBright = 0.7 + 0.6 * (0.5 + 0.5 * math.sin(t * math.pi * 2 / 3))
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
