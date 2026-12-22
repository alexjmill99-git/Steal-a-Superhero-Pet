--!nonstrict
-- S20 Rainlope: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S20.md (rows arrive from PetAuraCatalog).
--
-- The rain falls on the gazelle's right flank only, so its face side stays dry.
--   row 1   GP.Ripple plus CU.RainRings on the ground, offset 0.3R to the rain side. The row's 4/s is shared:
--           the many small rain rings 3/s, the base ripple 1/s
--   row 2   one small monsoon cloud (SOFT.Cloud: the generic soft volume over its dark core) above the horns, riding
--           the head, 0.7R wide: the lobes are spaced for that width and drawn from a 4-stud sprite cell (the soft
--           system's own cells start at 16 studs, which made a cloud several times the pet's head and hid the face).
--           The lobes ride a locked body so the cloud moves rigidly with the pet.
--           Centred at 1.0H so its top is near 1.15H, bobbing 0.03H over 5 s
--   row 3   the bloom under the cloud
--   row 4   the curtain: droplets from the underside of the cloud's right half, slanted 20 degrees outward, falling
--           to the floor (second, splashing into core at the end of their life)
--   row 5   a gold flicker inside the cloud every 4 s (MV.Flash, 3 frames), no bolt
--   row 6   drips off the navy mane, three points along its lower edge
--   row 7   the light under the cloud
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [4] = true }

local UP = Vector3.yAxis
local RAIN_SIDE = 1 -- +X, the pet's right
local FLICKER_EVERY = 4
local FLICKER_LIFE = 3 / 60 * 3 -- three frames at 20 fps, long enough to read

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local head = bone(ctx, "Head")
	-- The cloud's centre: over the horns (which sweep back from the head), its base at the horn tips.
	local centreY = 1.0 * H -- the lobes reach about 1 stud above it: top near 1.12H
	local centreZ = if head then Kit.rest(ctx, head).Z + 0.45 * (hi.Z - lo.Z) * 0.15 else 0
	local centre = Vector3.new(0, centreY, centreZ)
	d.centre = centre
	local function at(name, p)
		if head then
			return Kit.boneAttachment(ctx, head, name, p - Kit.rest(ctx, head))
		end
		return Kit.pivotAttachment(ctx, name, p)
	end
	-- Row 2: the builder adds the row's 1.0H lift, so the site sits 1.0H below the cloud's centre.
	ctx.sites[2] = { at("AuraCloud", centre - UP * H) }
	ctx.sites[3] = { at("AuraUnderCloud", centre - UP * 0.1 * H) }
	ctx.sites[5] = { at("AuraInCloud", centre) }
	ctx.sites[7] = { at("AuraCloudLight", centre - UP * 0.12 * H) }
	d.rainAt = at("AuraRain", centre + Vector3.new(RAIN_SIDE * 0.3 * R, -0.07 * H, 0)) -- the right half of the cloud, so the slanted curtain clears the body
	-- Row 1: the ground prints sit 0.3R to the rain side.
	d.puddle = ctx.attachment(ctx.ground, "AuraPuddle", Vector3.new(RAIN_SIDE * 0.3 * R, 0, centreZ))
	ctx.sites[1] = { d.puddle }
	-- Row 6: the mane's lower edge, in front of and beside the neck.
	if head then
		local h = Kit.rest(ctx, head)
		local y = h.Y - 0.02 * H
		ctx.sites[6] = {
			at("AuraManeF", Vector3.new(0, y - 0.04 * H, h.Z - 0.05 * H)),
			at("AuraManeL", Vector3.new(-0.09 * H, y, h.Z + 0.03 * H)),
			at("AuraManeR", Vector3.new(0.09 * H, y, h.Z + 0.03 * H)),
		}
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 1: the base ripple takes 1/s of the row's 4/s; the rain rings (built here) take 3/s.
	local row1 = ctx.layers[1]
	for _, item in ctx.items(1) do
		item.rate = 1
	end
	do
		local e, opacity = ctx.emitter(1, "CU.RainRings", d.puddle)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- baked in the sheet's second and deep
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.LockedToPart = true
		e.Name = "Aura01_GroundRings"
		ctx.register(1, "emitter", e, { rate = (row1.rate or 4) - 1, opacity = opacity, mover = "MV.Ground" })
		e:Emit(1)
	end

	-- Row 2: one cloud 0.7R wide. The soft builder spaces its lobes 0.55 of its radius out and draws each 0.6 of it,
	-- so the cloud is about 2.3 radii across; the core dome shrinks with it.
	-- The lobes ride one travelling body (the soft system's locked mode), so the puffs move rigidly with the pet:
	-- free lobes are born in world space and were left strung out behind a running pet (nothing-trails rule).
	-- The field's ride cell is set to 4 studs, the size the cloud needs.
	for _, item in ctx.items(2) do
		local field = item.field
		if field then
			field.cfg.rideCell = { 4, 6 }
			field.cfg.rideFill = 6
			local body = { look = Vector3.zAxis, parts = {} }
			field.bodies[body] = true
			for _, tok in item.lobes or {} do
				tok.body = body
			end
		end
		local radius = 0.7 * R / 2.3
		local k = radius / (item.radius or radius)
		item.radius = radius
		if item.size then
			item.size *= k
		end
	end

	-- Row 4: the curtain, from a thin box under the cloud's right half, slanted 20 degrees outward.
	local row = ctx.layers[4]
	local slant = math.rad(row.numbers and row.numbers.degrees and row.numbers.degrees[1] or 20)
	local box = Instance.new("Part")
	box.Name = "AuraRainBox"
	box.Size = Vector3.new(0.22 * R, 0.05, 0.4 * R)
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	d.rainTilt = CFrame.Angles(0, 0, RAIN_SIDE * slant)
	box.CFrame = d.rainAt.WorldCFrame * d.rainTilt
	box.Parent = ctx.folder
	d.rainBox = box
	local e, opacity = ctx.emitter(4, nil, box)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(3, 3)
	local fall = 0.93 * H -- from the cloud's underside to the floor
	local life = 0.6
	e.Lifetime = NumberRange.new(life * 0.95, life * 1.05)
	e.Speed = NumberRange.new(fall / life * 0.95, fall / life * 1.05)
	e.Acceleration = Vector3.zero
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.LockedToPart = true
	local pal = ctx.palette
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, pal.second),
		ColorSequenceKeypoint.new(0.85, pal.second),
		ColorSequenceKeypoint.new(1, pal.core),
	})
	ctx.register(4, "emitter", e, { rate = row.rate or 16, opacity = opacity, mover = "MV.Lock" })
	d.curtain = e

	-- Row 5: the gold flicker is a burst on its 4 s clock.
	d.flicker = ctx.items(5)
	for _, item in d.flicker do
		item.mover = "MV.Lock"
		item.rate = 0
		item.instance.Lifetime = NumberRange.new(FLICKER_LIFE)
	end
	d.nextFlicker = 0
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- The core dome may load after build: keep it at the cloud's size.
	for _, item in ctx.items(2) do
		local m = item.instance
		if m and item.size and not item.coreSized then
			m.Size = item.size
			item.coreSized = true
		end
	end
	-- The curtain box follows the head attachment under the cloud.
	if d.rainBox then
		d.rainBox.CFrame = d.rainAt.WorldCFrame * d.rainTilt
	end
	if d.flicker and now >= d.nextFlicker then
		d.nextFlicker = now + FLICKER_EVERY
		for _, item in d.flicker do
			if item.instance.Enabled and f.visible then
				Kit.emit(ctx, item.instance, 1)
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
