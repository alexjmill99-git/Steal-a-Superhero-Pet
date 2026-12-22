--!nonstrict
-- L08 Dawnpyre: signature module for its tier VI aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L08.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.CloudTop is baked in its own core and second, so it plays white, turned so the sunrise arc lies
--           across the bird's rear half
--   row 4   the body plume, long, soft and smooth, rising from behind the body to about 1.8H
--   row 5   flame feathers: one plume on each wing (at the wrist) and two on the tail fan, streaming back in the
--           bird's own frame (locked to it, so nothing trails); moving, they stream back harder
--   row 6   low on the breast
--   row 7   the thin halo above the crest at 1.35H, level, bobbing gently and turning once in 12 s, second with a
--           core edge shell
--   row 8   seven rays (AK.Lance) fanned 70 degrees behind the mantle, roots at the base of the neck, 0.9H long,
--           second with a core tip
--   row 9   CU.AshFeather falls from a box round and above the body
--   row 10  embers lift off the whole cloud top
--   row 11  the light breathes slowly
-- The beat (10 s): BT.Dim, the flames gutter to ash colour (1 s); sunrise: the fan sweeps open to 180 degrees, the
-- halo flares, the wing flames spread to 1.8 times the span, a ring leaves the chest, BT.Flash (1.4 s); embers
-- drift down as the flames return (1.5 s).
-- States: lower health runs the flames toward core white; moving, the plumes stream back; entrance, the bird rises
-- out of a small ash pile (FB.DustFall in ash). Reduced Effects holds the peak pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local RAYS = 7
local IDLE_FAN = math.rad(70)
local OPEN_FAN = math.rad(180)
local HALO_TURN = 12
local BREATHE = 4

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

local function newPart(ctx, name, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Material = Enum.Material.Neon
	p.Parent = ctx.folder
	return p
end

local function carrier(ctx, name: string, centre: Vector3, size: Vector3)
	local skin = ctx.model.PrimaryPart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = false
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.CFrame = ctx.model:GetPivot() * CFrame.new(centre)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = p, skin
	weld.Parent = p
	p.Parent = ctx.folder
	return p
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local body, neck, crest = bone(ctx, "Body"), bone(ctx, "NeckMid"), bone(ctx, "Crest")
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.5 * H, 0)
	d.bodyRest = b

	-- Row 5: the two wrists and two plumes on the tail fan.
	local plumes = {}
	for _, s in { "L", "R" } do
		local wrist = bone(ctx, "Wrist" .. s)
		if wrist then
			local a = Kit.boneAttachment(ctx, wrist, "AuraWingFlame", Vector3.zero)
			a:SetAttribute("Wing", if s == "L" then -1 else 1)
			table.insert(plumes, a)
		end
	end
	local tail = bone(ctx, "TailFan")
	if tail then
		for _, side in { -1, 1 } do
			local a = Kit.boneAttachment(ctx, tail, "AuraTailFlame", Vector3.new(side * 0.06 * W, 0.04 * H, 0))
			table.insert(plumes, a)
		end
	end
	if #plumes > 0 then
		ctx.sites[5] = plumes
	end
	-- Row 6: low on the breast, in front of the body and below the beak.
	ctx.sites[6] = { at(ctx, body, "AuraBreast", Vector3.new(0, b.Y - 0.08 * H, lo.Z + 0.06 * L)) }
	-- Row 7: the halo's foot on the floor under the crest (the row's 1.35H lift raises it).
	local c = if crest then Kit.rest(ctx, crest) else Vector3.new(0, H, 0)
	d.crestRest = c
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraHalo", Vector3.new(c.X, 0, c.Z)) }
	-- Row 8: the fan's hub at the base of the neck, behind the mantle.
	local n = if neck then Kit.rest(ctx, neck) else Vector3.new(0, 0.65 * H, 0)
	d.hubRest = Vector3.new(0, n.Y + 0.02 * H, n.Z + 0.12 * L)
	d.hub = at(ctx, neck, "AuraFanHub", d.hubRest)
	ctx.sites[8] = { d.hub }
	-- Row 9: ash feathers fall from a box round and above the body.
	d.featherBox = carrier(ctx, "AuraCarrierFeathers", Vector3.new(b.X, 0.82 * H, (lo.Z + hi.Z) * 0.5), Vector3.new(1.1 * W, 0.2 * H, 1.0 * L))
	ctx.sites[9] = { d.featherBox }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: baked colour; the arc (+V in the bake) across the rear half.
	d.cloud = ctx.items(1)
	for _, item in d.cloud do
		item.instance.Color = ColorSequence.new(Color3.new(1, 1, 1))
		item.instance.Rotation = NumberRange.new(0)
		item.instance.RotSpeed = NumberRange.new(0)
	end

	-- Row 4: the body plume rises from behind the body to about 1.8H.
	d.plume = ctx.items(4)
	for _, item in d.plume do
		local e = item.instance
		e.Speed = NumberRange.new(0.45 * H, 0.7 * H)
		e.Acceleration = Vector3.new(0, 0.15 * H, 0)
		e.SpreadAngle = Vector2.new(6, 6)
		e.Rotation = NumberRange.new(-6, 6)
		e.RotSpeed = NumberRange.new(-8, 8)
		e.LightEmission = 0.5
		local s = math.min(9, ctx.length(ctx.layers[4].size.value, ctx.layers[4].size.unit))
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, s * 0.85, s * 0.08),
			NumberSequenceKeypoint.new(1, s, s * 0.08),
		})
	end

	-- Row 5: flame feathers stream back from the wings and tail.
	d.feathers = ctx.items(5)
	d.featherSize = ctx.length(ctx.layers[5].size.value, ctx.layers[5].size.unit)
	for _, item in d.feathers do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Back
		e.Speed = NumberRange.new(0.35 * H, 0.55 * H)
		e.Acceleration = Vector3.new(0, 0.2 * H, 0)
		e.SpreadAngle = Vector2.new(10, 10)
		e.LightEmission = 0.6
		item.wing = e.Parent:GetAttribute("Wing")
	end

	-- Row 7: the halo.
	d.halo = ctx.items(7)[1]
	if d.halo then
		d.haloState = Kit.absolute(ctx, d.halo)
	end
	d.haloEntry = ctx.mesh("MK.RingTorus")

	-- Row 8: the rays.
	d.rays = {}
	for i, item in ctx.items(8) do
		local state = Kit.absolute(ctx, item)
		local tip = newPart(ctx, "AuraRayTip", Enum.PartType.Ball)
		tip.Color = pal.core
		tip.Size = Vector3.one * 0.05 * H
		tip.Transparency = 1
		table.insert(d.rays, { item = item, state = state, i = i, tip = tip })
	end
	d.lanceEntry = ctx.mesh("AK.Lance")
	d.fan = IDLE_FAN

	-- Row 9: the ash feathers fall, one bake life each, from grey to ember.
	for _, item in ctx.items(9) do
		local e = item.instance
		e.Lifetime = NumberRange.new(2.2)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(0.12 * H, 0.2 * H)
		e.SpreadAngle = Vector2.new(10, 10)
		e.Acceleration = Vector3.zero
		e.Rotation = NumberRange.new(-25, 25)
		e.RotSpeed = NumberRange.new(-20, 20)
		e.LightEmission = 0.6
	end

	-- Row 10: embers lift off the whole cloud top (a flat carrier that rides the ground carrier).
	local disc = Instance.new("Part")
	disc.Name = "AuraCarrierCloudTop"
	disc.Size = Vector3.new(1.6 * R, 0.1, 1.6 * R)
	disc.Transparency = 1
	disc.Anchored = true
	disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = false, false, false, false
	ctx.own(disc, ctx.ground) -- under the ground carrier, so it goes with it
	d.disc = disc
	for _, item in ctx.items(10) do
		local e = item.instance
		e.Parent = disc
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.15 * H, 0.35 * H)
		e.SpreadAngle = Vector2.new(15, 15)
		e.Acceleration = Vector3.new(0, 0.05 * H, 0)
		e.LightEmission = 1
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.LockedToPart = true
	end

	-- Row 11: the breathing light.
	d.light = ctx.items(11)[1]
	if d.light then
		d.lightBase = d.light.brightness
	end

	-- The beat's ring from the chest and the decay's falling embers.
	local chest = at(ctx, bone(ctx, "Body"), "AuraChestRing", Vector3.new(0, d.bodyRest.Y, d.lo.Z + 0.15 * ctx.L))
	local ring = Instance.new("ParticleEmitter")
	ring.Name = "AuraBeatChestRing"
	ring.Texture = ctx.texture("FB.RingThin")
	ring.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	ring.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	ring.EmissionDirection = Enum.NormalId.Front
	ring.Speed = NumberRange.new(0.01)
	ring.Rate = 0
	ring.Lifetime = NumberRange.new(0.9)
	ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3 * H), NumberSequenceKeypoint.new(1, math.min(9, 1.4 * H)) })
	ring.Color = ColorSequence.new(pal.core, pal.second)
	ring.LightEmission, ring.LightInfluence = 1, 0
	ring.LockedToPart = true
	ring.Parent = chest
	d.ring = ring
	local fallAt = at(ctx, bone(ctx, "Body"), "AuraEmberFall", Vector3.new(0, 1.3 * H, (d.lo.Z + d.hi.Z) * 0.5))
	local fall = ctx.emitter(13, "FB.Ember", fallAt)
	fall.Name = "AuraBeatEmberFall"
	fall.Rate = 0
	fall.Color = ColorSequence.new(pal.ember, pal.main)
	fall.EmissionDirection = Enum.NormalId.Bottom
	fall.Speed = NumberRange.new(0.15 * H, 0.3 * H)
	fall.SpreadAngle = Vector2.new(70, 70)
	fall.Acceleration = Vector3.new(0, -0.1 * H, 0)
	fall.Lifetime = NumberRange.new(1.4, 1.8)
	fall.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05 * H), NumberSequenceKeypoint.new(1, 0.02 * H) })
	d.fall = fall
	-- Entrance: a small ash pile at the feet.
	local pileAt = ctx.attachment(ctx.ground, "AuraAshPile", Vector3.zero)
	local pile = ctx.emitter(2, "FB.DustFall", pileAt)
	pile.Name = "AuraEntranceAshPile"
	pile.Rate = 0
	pile.Color = ColorSequence.new(pal.ash)
	pile.EmissionDirection = Enum.NormalId.Top
	pile.Speed = NumberRange.new(0.05 * H, 0.15 * H)
	pile.SpreadAngle = Vector2.new(60, 60)
	pile.Acceleration = Vector3.new(0, -0.1 * H, 0)
	pile.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35 * R), NumberSequenceKeypoint.new(1, 0.5 * R) })
	pile.Lifetime = NumberRange.new(1.2, 1.6)
	d.pile = pile
	d.entered = false

	-- Plume colours, for the ash gutter and the health state.
	d.colours = {}
	for _, row in { 4, 5, 6, 12 } do
		local list = {}
		for _, c in ctx.layers[row].colours or {} do
			table.insert(list, pal[c.key])
		end
		d.colours[row] = list
	end
end

local function sequenceOf(list, toward: Color3?, k: number)
	local keys = {}
	for i, c in list do
		local col = if toward then c:Lerp(toward, k) else c
		table.insert(keys, ColorSequenceKeypoint.new(if #list == 1 then 0 else (i - 1) / (#list - 1), col))
	end
	if #keys == 1 then
		table.insert(keys, ColorSequenceKeypoint.new(1, keys[1].Value))
	end
	return ColorSequence.new(keys)
end

local function shell(ctx, item, entry, colour, key)
	local part = item.instance
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh(key, entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = key
		o.Color = colour
		o.Material = Enum.Material.Neon
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Massless = true
		o.Parent = ctx.folder
		item.edge = o
	end)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.rang, d.fell = nil, nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.rang then
		d.rang = true
		if d.ring and not f.penHeld then
			Kit.emit(ctx, d.ring, 1)
		end
	end
	if i == 3 and not d.fell then
		d.fell = true
		if d.fall and not f.penHeld then
			Kit.emit(ctx, d.fall, if f.reduced then 6 else 14)
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette
	local pivot = ctx.model:GetPivot()
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0

	-- Entrance: rises out of a small ash pile, once, the first time it is seen.
	if not d.entered and f.visible then
		d.entered = true
		if d.pile then
			Kit.emit(ctx, d.pile, 5)
		end
	end

	-- Row 10: the cloud-top carrier rides the ground carrier.
	if d.disc then
		d.disc.CFrame = ctx.ground.CFrame
	end
	-- Row 1: keep the arc over the rear half (the print turns with the ground carrier).
	-- (Rotation is fixed in build; the carrier yaws with the pet.)

	-- Colours: the ash gutter in the beat's first step, and the health state (toward core white).
	local ash = 0
	if stage == 1 then
		ash = math.sin(math.clamp(p, 0, 1) * math.pi * 0.5)
	elseif stage == 2 then
		ash = 1 - Kit.smooth(math.clamp(p / 0.2, 0, 1))
	end
	local hurt = math.clamp(1 - (f.healthFraction or 1), 0, 1) * 0.8
	local key = math.floor(ash * 10 + 0.5) * 100 + math.floor(hurt * 10 + 0.5)
	if key ~= d.colourKey then
		d.colourKey = key
		for _, row in { 4, 5, 6 } do
			local list = d.colours[row]
			local seqc = if ash > 0.01 then sequenceOf(list, pal.ash, ash) else sequenceOf(list, pal.core, hurt)
			for _, item in ctx.items(row) do
				if item.instance and item.instance:IsA("ParticleEmitter") then
					item.instance.Color = seqc
				end
			end
		end
	end

	-- Row 5: moving, the plumes stream back harder; at the sunrise the wing flames spread to 1.8 times the span.
	local spread = 1
	if stage == 2 then
		spread = 1 + 0.8 * (if f.reduced then 1 else math.sin(math.clamp(p, 0, 1) * math.pi))
	end
	local stream = if f.moving then 1.6 else 1
	local fkey = math.floor(spread * 20) * 10 + (if f.moving then 1 else 0)
	if fkey ~= d.featherKey then
		d.featherKey = fkey
		for _, item in d.feathers or {} do
			local e = item.instance
			if e and e.Parent then
				local s = math.min(9, d.featherSize * (if item.wing then spread else 1))
				e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.85, s * 0.08), NumberSequenceKeypoint.new(1, s, s * 0.08) })
				e.Speed = NumberRange.new(0.35 * H * stream, 0.55 * H * stream)
			end
		end
	end

	-- Row 7: the halo, level above the crest, bobbing and turning; it flares at the sunrise.
	if d.halo and d.haloEntry then
		local c = d.crestRest
		local bob = math.sin(now * math.pi * 2 / 3) * 0.03 * H
		local foot = pivot:PointToWorldSpace(Vector3.new(c.X, 0, c.Z))
		local floorY = f.groundY or pivot.Position.Y
		local centre = Vector3.new(foot.X, floorY + 1.35 * H + bob, foot.Z)
		local yaw = now * math.pi * 2 / HALO_TURN
		local flare = 1
		if stage == 2 then
			flare = 1 + 0.35 * (if f.reduced then 1 else math.sin(math.clamp(p, 0, 1) * math.pi))
		end
		d.haloState.place = CFrame.new(centre) * CFrame.Angles(0, yaw, 0)
		d.haloState.k, d.haloState.a = flare, 1
		local part = d.halo.instance
		if part then
			if not d.haloDressed then
				d.haloDressed = true
				part.Material = Enum.Material.Neon
				shell(ctx, d.halo, d.haloEntry, pal.core, "Aura07_HaloEdge")
			end
			local edge = d.halo.edge
			if edge then
				local k = part.Size.X / d.haloEntry.nativeSize.X
				edge.Size = (d.haloEntry.outlineNativeSize or d.haloEntry.nativeSize) * k
				edge.CFrame = d.haloState.place * CFrame.new((d.haloEntry.outlineOffset or Vector3.zero) * k)
				edge.Transparency = if part.Transparency > 0.25 then 1 else part.Transparency
			end
		end
	end

	-- Row 8: the ray fan in the bird's cross-section plane behind the mantle; it sweeps open at the sunrise.
	local want = IDLE_FAN
	if stage == 2 then
		local k = if f.reduced then 1 else Kit.smooth(math.clamp(p / 0.35, 0, 1))
		want = IDLE_FAN + (OPEN_FAN - IDLE_FAN) * k
	elseif stage == 3 then
		want = OPEN_FAN + (IDLE_FAN - OPEN_FAN) * Kit.smooth(p)
	end
	d.fan = want
	local entry = d.lanceEntry
	if d.hub and entry then
		local hub = pivot.Rotation + d.hub.WorldPosition
		local len = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
		local shown = (f.strength or 1) * (if f.visible == false then 0 else 1)
		for _, ray in d.rays do
			local u = if RAYS == 1 then 0.5 else (ray.i - 1) / (RAYS - 1)
			local a = -d.fan / 2 + d.fan * u + math.sin(now * 1.1 + ray.i) * math.rad(2)
			-- Rotate about the bird's forward axis: the rays stand up behind the mantle, spread left and right.
			local dir = CFrame.Angles(0, 0, a)
			local rootCf = hub * dir * CFrame.new(0, 0.04 * H, 0.02 * H * (ray.i % 2))
			ray.state.place = rootCf * CFrame.new(0, len * 0.5, 0)
			ray.state.k, ray.state.a = 1, 1
			local part = ray.item.instance
			if part and not ray.dressed then
				ray.dressed = true
				part.Material = Enum.Material.Neon
			end
			ray.tip.CFrame = rootCf * CFrame.new(0, len * 0.97, 0)
			ray.tip.Transparency = if part then math.max(part.Transparency, 0.15) else 1
			if shown <= 0 then
				ray.tip.Transparency = 1
			end
		end
	end

	-- Row 11: the light breathes slowly.
	if d.light and d.lightBase then
		d.light.brightness = d.lightBase * (0.75 + 0.25 * math.sin(now * math.pi * 2 / BREATHE))
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
