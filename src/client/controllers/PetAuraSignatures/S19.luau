--!nonstrict
-- S19 Snowlens: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S19.md (rows arrive from PetAuraCatalog).
--
-- One focal spot on the floor ties the rows together. It drifts within 0.6R of a home point 0.75R ahead of the owl,
-- moving to a new point every 4 s (row 2's MV.Drift, kept on the floor and never under the body, where the frost and
-- hot spot would be hidden), and the rows that name it follow it:
--   row 1   the GP.Frost print grows from the focal spot
--   row 2   the moon-coloured hot spot sits on it
--   row 5   the snowfall is a cone: flakes start on a cap 1.1H above the spot and fall inward to it, so the fall
--           narrows as it drops (an inward sphere emitter centred on the spot, carried on the ground carrier)
--   row 6   the two lenses hover over the shoulders at 1.05H, outside the head, bob 0.03H over 3 s and tilt toward
--           the spot, at most 45 degrees below level so each still reads as a ring from the follow camera; each is an
--           AK.LensRing in dark with a second-colour glass disc inside it
--   row 7   a glint on each lens glass every 2 s (MV.Flash), the two lenses a second apart
--   row 8   the light sits on the spot
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [5] = true }

local UP = Vector3.yAxis
local DRIFT_EVERY = 4 -- seconds
local DRIFT_MOVE = 0.9 -- seconds of the glide to the next point
local GLINT_EVERY = 2
local SNOW_LIFE = 2.4 -- FB.Snow's baked life
local GLASS = 0.78 -- the glass disc's diameter as a fraction of the ring's
local HOME = 0.75 -- the drift's home, in R ahead of the pet
local MAX_TILT = math.rad(45)

local function hash(n: number): number
	local x = math.sin(n * 127.1 + 311.7) * 43758.5453
	return x - math.floor(x)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	-- The focal spot rides the ground carrier (which sits at the pet's feet and yaws with it).
	d.focal = ctx.attachment(ctx.ground, "AuraFocal", Vector3.new(0, 0.02, -HOME * R))
	d.focalFrom = d.focal.Position
	d.focalTo = d.focal.Position
	d.focalAt = -1
	d.cycle = -1
	ctx.sites[1] = { d.focal }
	ctx.sites[2] = { d.focal }
	ctx.sites[8] = { d.focal }
	-- Row 6: over each shoulder, outside the head's width. The row's 1.05H lift is added by the builder, so the
	-- sites sit at the floor under the lens.
	local half = math.max(0.42 * (hi.X - lo.X), 0.25 * H)
	d.lensSites = {
		Kit.pivotAttachment(ctx, "AuraLensL", Vector3.new(-half, 0, 0.05 * H)),
		Kit.pivotAttachment(ctx, "AuraLensR", Vector3.new(half, 0, 0.05 * H)),
	}
	ctx.sites[6] = d.lensSites
	-- Row 7: one glint point per lens, moved onto the lens glass every frame.
	d.glintSites = {
		Kit.pivotAttachment(ctx, "AuraGlintL", Vector3.new(-half, 1.05 * H, 0)),
		Kit.pivotAttachment(ctx, "AuraGlintR", Vector3.new(half, 1.05 * H, 0)),
	}
	ctx.sites[7] = d.glintSites
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 2: the spot is moved by this module, so its emitter stays on the focal attachment.
	for _, item in ctx.items(2) do
		item.mover = "MV.Lock"
	end
	-- Row 7: the glints are bursts on the 2 s clock.
	d.glints = ctx.items(7)
	for _, item in d.glints do
		item.mover = "MV.Lock"
		item.rate = 0
	end
	d.nextGlint = 0
	d.glintTurn = 1

	-- Row 5: the snow cone. A sphere 1.1H in radius centred on the focal spot emits from its top cap inward, so
	-- each flake travels from 1.1H above the spot straight down to it, and the cone narrows to the spot.
	local row = ctx.layers[5]
	local cone = Instance.new("Part")
	cone.Name = "AuraSnowCone"
	cone.Shape = Enum.PartType.Ball
	cone.Size = Vector3.one * (2 * 1.1 * H)
	cone.Transparency = 1
	cone.Anchored = true
	cone.CanCollide, cone.CanQuery, cone.CanTouch, cone.CastShadow = false, false, false, false
	ctx.own(cone, ctx.ground)
	d.cone = cone
	local e, opacity = ctx.emitter(5, nil, cone)
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	e.ShapePartial = 0.16
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.zero
	e.Lifetime = NumberRange.new(SNOW_LIFE * 0.95, SNOW_LIFE)
	local speed = 1.1 * H / SNOW_LIFE
	e.Speed = NumberRange.new(speed * 0.97, speed * 1.03)
	e.SpreadAngle = Vector2.zero
	e.RotSpeed = NumberRange.new(-40, 40)
	e.LockedToPart = true
	ctx.register(5, "emitter", e, { rate = row.rate or 14, opacity = opacity, mover = "MV.Lock" })
	d.snow = e

	-- Row 6: the lens glass inside each ring (second, glass).
	d.lenses = ctx.items(6)
	local colours, opacityL = ctx.colours(6)
	for _, item in d.lenses do
		local glass = Instance.new("Part")
		glass.Name = "Aura06_LensGlass"
		glass.Shape = Enum.PartType.Cylinder
		glass.Material = Enum.Material.Glass
		glass.Color = colours[2] or ctx.palette.second
		glass.Anchored = true
		glass.CanCollide, glass.CanQuery, glass.CanTouch, glass.CastShadow = false, false, false, false
		glass.Transparency = 1
		local dia = item.size.X * GLASS
		glass.Size = Vector3.new(0.04 * H, dia, dia)
		glass.Parent = ctx.folder
		item.glass = glass
		item.glassOpacity = opacityL * 0.55
	end
	d.R = R
end

local function smooth(p)
	p = math.clamp(p, 0, 1)
	return p * p * (3 - 2 * p)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- The focal spot: a new point every 4 s within 0.6R of its home ahead of the owl, kept clear of the body.
	local cycle = math.floor(now / DRIFT_EVERY)
	if cycle ~= d.cycle then
		d.cycle = cycle
		d.focalFrom = d.focal.Position
		local a = hash(cycle) * math.pi * 2
		local r = 0.6 * R * math.sqrt(hash(cycle + 17.3))
		local z = math.min(-HOME * R + math.sin(a) * r, -0.45 * R)
		d.focalTo = Vector3.new(math.cos(a) * r, 0.02, z)
		d.focalAt = now
	end
	local p = smooth((now - d.focalAt) / DRIFT_MOVE)
	d.focal.Position = d.focalFrom:Lerp(d.focalTo, p)
	local spot = d.focal.WorldPosition
	if d.cone then
		d.cone.CFrame = CFrame.new(spot)
	end

	-- Lenses face the spot; the glass disc sits in each ring; the glint point rides the glass.
	for i, item in d.lenses or {} do
		local site = d.lensSites[i]
		local ring = item.instance
		if ring then
			local at = ring.Position
			local look = spot - at
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 1e-3 then
				-- Cap the tilt below level, so the ring shows its face to the follow camera.
				local down = math.min(math.atan2(-look.Y, flat.Magnitude), MAX_TILT)
				look = flat.Unit * math.cos(down) - Vector3.yAxis * math.sin(down)
			end
			if look.Magnitude > 1e-3 then
				-- Orient the site so the next frame's ring faces the spot (applyItems uses the site's rotation).
				site.WorldCFrame = CFrame.lookAt(site.WorldPosition, site.WorldPosition + look)
			end
			local g = item.glass
			if g then
				g.CFrame = ring.CFrame * CFrame.Angles(0, math.rad(90), 0)
				g.Transparency = if ring.Transparency >= 0.99 then 1 else 1 - item.glassOpacity * f.strength
			end
			local gs = d.glintSites[i]
			if gs then
				gs.WorldPosition = at + ring.CFrame.LookVector * 0.02 * H
			end
		end
	end

	-- Row 7: a glint every 2 s, the lenses alternating a second apart (3/s over the two lenses).
	if d.glints and now >= d.nextGlint then
		d.nextGlint = now + GLINT_EVERY / 2
		local item = d.glints[d.glintTurn]
		d.glintTurn = d.glintTurn % math.max(1, #d.glints) + 1
		if item and item.instance.Enabled and f.visible then
			Kit.emit(ctx, item.instance, if f.reduced then 1 else 3)
		end
	end
end

function Sig.destroy(ctx)
	for _, item in ctx.data.lenses or {} do
		if item.glass then
			item.glass:Destroy()
		end
	end
	table.clear(ctx.data)
end

return Sig
