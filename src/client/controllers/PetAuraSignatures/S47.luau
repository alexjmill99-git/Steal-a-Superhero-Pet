--!nonstrict
-- S47 Sunorbit: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S47.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the orbit print, the hump smoke, the light and the shroud. This module places what they
-- cannot:
--   rows 3, 10  the bloom and the light sit at the mane (the rig has no mane bone: between the withers and the head)
--   row 4   the heat dust rises from the hump and the mane, one emitter each
--   row 5   dust kicks up at all four hooves (the generic "feet" family finds only the front feet on this rig); the
--           hind hooves hang under the HindPaw (hock) bones on the floor
--   row 6   the chest embers sit before the chest, under the neck
--   row 7   the three solar seeds: each runs its own collar ring round the mane (radius 0.6R; 5 s, 6.5 s and 8 s;
--           the rings tilted like a gyroscope's) with a rider loop of 0.15R every 1.2 s on top. While the bison
--           moves they run at full pace; when it stops they keep full pace for 1.5 s, then settle to a slow drift
--   row 8   a snort: a puff of steam from the nostrils every 3.5 s
--   row 9   sparkles along the three seed paths, from eight fixed points on each ring
-- The rings are fixed in the pet's frame, so the gyroscope moves rigidly with the bison: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [9] = true }

local PERIODS = { 5, 6.5, 8 }
local RIDER = 1.2
local COAST = 1.5 -- seconds the seeds keep full pace after the bison stops
local SETTLED = 0.35 -- pace while standing, after the coast
local SNORT_EVERY = 3.5
-- Ring planes: each ring is the collar circle (in the pivot's XY plane, around the neck axis) turned by these
-- angles: pitch about X (top toward the head), then roll about Z.
local TILTS = { { 0, 0 }, { 32, 52 }, { -28, -58 } }

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx = (lo.X + hi.X) * 0.5
	local body = bone(ctx, "Body")
	local head = bone(ctx, "Head")
	local bp = if body then Kit.rest(ctx, body) else Vector3.new(cx, 0.72 * H, 0)
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.78 * H, lo.Z + 0.3 * ctx.L)
	-- The mane: between the withers (Body) and the head, a little below the line.
	d.maneP = Vector3.new(cx, bp.Y * 0.55 + hp.Y * 0.45 - 0.03 * H, bp.Z * 0.4 + hp.Z * 0.6)
	d.mane = Kit.pivotAttachment(ctx, "AuraMane", d.maneP)
	ctx.sites[3] = { d.mane }
	ctx.sites[10] = { d.mane }
	ctx.sites[4] = { body or ctx.bodyBox, d.mane }
	-- Row 5: four hooves on the floor.
	local hooves = {}
	for _, n in { "FrontFootL", "FrontFootR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(hooves, b)
		end
	end
	for _, n in { "HindPawL", "HindPawR" } do
		local b = bone(ctx, n)
		if b then
			local p = Kit.rest(ctx, b)
			table.insert(hooves, Kit.boneAttachment(ctx, b, "AuraHoof", Vector3.new(0, -p.Y + 0.02 * H, 0.05 * H)))
		end
	end
	if #hooves > 0 then
		ctx.sites[5] = hooves
	end
	-- Row 6: before the chest, under the neck.
	ctx.sites[6] = { Kit.pivotAttachment(ctx, "AuraChest", Vector3.new(cx, 0.5 * H, lo.Z + 0.28 * ctx.L)) }
	-- Row 8: the nostrils, at the muzzle (CastOrigin sits on it).
	local muzzle = bone(ctx, "CastOrigin")
	local mp = if muzzle then Kit.rest(ctx, muzzle) else Vector3.new(cx, 0.45 * H, lo.Z)
	local nose = if head
		then Kit.boneAttachment(ctx, head, "AuraNostrils", mp + Vector3.new(0, 0.04 * H, 0.05 * H) - hp)
		else Kit.pivotAttachment(ctx, "AuraNostrils", mp)
	nose.WorldCFrame =
		CFrame.lookAt(nose.WorldPosition, nose.WorldPosition + ctx.model:GetPivot().LookVector - Vector3.yAxis * 0.6)
	ctx.sites[8] = { nose }
	d.nose = nose
	-- Rings: frames in the pivot space.
	d.rings = {}
	for i, t in TILTS do
		d.rings[i] = CFrame.new(d.maneP) * CFrame.Angles(math.rad(t[1]), 0, 0) * CFrame.Angles(0, 0, math.rad(t[2]))
	end
	d.radius, d.rider = 0.6 * R, 0.15 * R
	-- Row 9: eight fixed sparkle points round each ring.
	d.ringPoints = {}
	for i, ring in d.rings do
		for k = 1, 8 do
			local a = (k - 1) / 8 * math.pi * 2 + i * 0.4
			local p = ring * Vector3.new(math.cos(a) * d.radius, math.sin(a) * d.radius, 0)
			table.insert(d.ringPoints, Kit.pivotAttachment(ctx, "AuraSeedPath", p))
		end
	end
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 7: the seeds, placed each frame.
	d.seeds = ctx.items(7)
	for i, item in d.seeds do
		Kit.absolute(ctx, item)
		item.ring = i
		item.angle = (i - 1) / 3 * math.pi * 2
		item.riderAngle = i * 1.7
	end
	d.pace, d.coast = 1, 0
	-- Row 5: dust kicks up off the floor at the hooves.
	for _, item in ctx.items(5) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.08 * ctx.H, 0.16 * ctx.H)
		e.Acceleration = Vector3.new(0, -0.15 * ctx.H, 0)
		e.SpreadAngle = Vector2.new(50, 50)
	end
	-- Row 8: the snort is a burst; the emitter runs only by bursts.
	d.snort = ctx.items(8)[1]
	if d.snort then
		local e = d.snort.instance
		e.EmissionDirection = Enum.NormalId.Front
		e.Speed = NumberRange.new(0.25 * ctx.H, 0.4 * ctx.H)
		e.SpreadAngle = Vector2.new(18, 18)
		e.Drag = 2
		d.snortRate = d.snort.rate
		d.snort.rate = 0
	end
	d.snortDue = SNORT_EVERY * 0.5
	-- Row 9: one sparkle emitter per ring point, sharing the row's rate.
	local row = ctx.layers[9]
	local share = (row.rate or 6) / #d.ringPoints
	for i, a in d.ringPoints do
		local e, opacity = ctx.emitter(9, nil, a)
		e.Speed = NumberRange.new(0.02 * ctx.H)
		e.SpreadAngle = Vector2.new(180, 180)
		ctx.register(
			9,
			"emitter",
			e,
			{ rate = share, opacity = opacity, mover = "MV.Lock", state = ctx.state(row, i, #d.ringPoints) }
		)
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.seeds then
		return
	end
	-- Pace: full while moving and for 1.5 s after stopping, then settle.
	if f.moving then
		d.coast = COAST
	else
		d.coast = math.max(0, d.coast - dt)
	end
	local want = if d.coast > 0 then 1 else SETTLED
	d.pace += (want - d.pace) * math.min(1, dt * (if want > d.pace then 4 else 1.2))
	local pivot = ctx.model:GetPivot()
	for _, item in d.seeds do
		if item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Neon
			end
			local period = PERIODS[item.ring] or 6
			item.angle += dt * math.pi * 2 / period * d.pace
			item.riderAngle += dt * math.pi * 2 / RIDER * d.pace
			local main = Vector3.new(math.cos(item.angle), math.sin(item.angle), 0) * d.radius
			local rider = Vector3.new(math.cos(item.riderAngle), math.sin(item.riderAngle), 0) * d.rider
			local ring = d.rings[item.ring]
			item.state.place = pivot * ring * CFrame.new(main + rider) * CFrame.Angles(0, item.angle, 0)
		end
	end
	-- Row 8: a snort every 3.5 s.
	if d.snort and f.visible ~= false and not f.penHeld then
		d.snortDue -= dt
		if d.snortDue <= 0 then
			d.snortDue += SNORT_EVERY
			local n = math.max(1, math.floor(d.snortRate * SNORT_EVERY * (f.strength or 1) * (f.density or 1) + 0.5))
			Kit.emit(ctx, d.snort.instance, n)
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
