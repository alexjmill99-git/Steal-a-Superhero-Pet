--!nonstrict
-- L07 Reapjack: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L07.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   eighteen wheat stalks standing on the floor in a ring of 0.9R, fixed in the pet's frame; a bend runs
--           round the ring every 3 s (wind through the grain). Stalks in second; each ear is a main-colour head
--           on top of its stalk
--   row 6   chaff at the two hind heels
--   row 7   chaff before the chest
--   row 8   the thin red crescent behind the ears at 1.2H, facing forward, waxing and waning (thickening and
--           thinning) over 6 s, with a deep inner edge
--   row 9   the pale sickle circling the ring at waist height, edge outward, once every 4 s; where it passes, that
--           stalk's ear flies off as a burst of 8 chaff and grows back over 2 s
--   row 10  two red pinlights at the eyes
-- The beat (8 s): the moon waxes to full and the grain stands straight (0.6 s); the eyes flare, the blade makes
-- two fast circles and all the grain falls and bursts as main chaff (1 s); new shoots come up in second and ripen
-- to main (3 s). Reduced Effects holds the peak pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local STALKS = 18
local BEND_EVERY = 3 -- seconds for the wind to run once round the ring
local BEND = math.rad(28) -- the wind's lean
local SWEEP = 4 -- seconds per sickle circle
local REGROW = 2 -- seconds for a cut ear to grow back
local MOON = 6 -- seconds to wax and wane
local CHAFF = 8 -- chaff per cut ear

Sig.skip = {}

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
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = ctx.folder
	return p
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local lo, hi = Kit.bounds(ctx)
	d.centre = Vector3.new((lo.X + hi.X) * 0.5, 0, (lo.Z + hi.Z) * 0.5)
	local head = bone(ctx, "Head")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.5 * H, lo.Z * 0.5)
	d.headRest = h

	-- Row 6: the hind heels.
	local heels = {}
	for _, s in { "L", "R" } do
		local paw = bone(ctx, "HindPaw" .. s)
		if paw then
			table.insert(heels, Kit.boneAttachment(ctx, paw, "AuraHeel", Vector3.new(0, 0.02 * H, 0.04 * L)))
		end
	end
	if #heels > 0 then
		ctx.sites[6] = heels
	end
	-- Row 7: before the chest.
	local body = bone(ctx, "Body")
	ctx.sites[7] = { at(ctx, body, "AuraChest", Vector3.new(0, 0.36 * H, h.Z - 0.02 * L)) }
	-- Row 10: the eyes, either side of the skull.
	local eyes = {}
	for _, side in { -1, 1 } do
		table.insert(eyes, at(ctx, head, "AuraEye", Vector3.new(side * 0.13 * W, h.Y + 0.08 * H, h.Z - 0.08 * L)))
	end
	ctx.sites[10] = eyes
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: the stalks, placed here (static ring, wind bend).
	d.stalks = {}
	local stalkLen = ctx.length(ctx.layers[1].size.value, ctx.layers[1].size.unit)
	-- The ear of grain over the mesh's own ear (its top 40%), in main: an ellipsoid on a SpecialMesh.
	local earSize = Vector3.new(0.15, 0.42, 0.13) * stalkLen
	for i, item in ctx.items(1) do
		local state = Kit.absolute(ctx, item)
		local ear = newPart(ctx, "Aura01_Ear")
		ear.Color = pal.main
		ear.Size = earSize
		ear.Transparency = 1
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = ear
		table.insert(d.stalks, {
			item = item,
			state = state,
			angle = (i - 1) / STALKS * math.pi * 2,
			ear = ear,
			grow = 1, -- ear size 0..1
			cutAt = nil,
		})
	end
	d.earSize = earSize
	d.stalkLen = stalkLen
	d.ring = 0.9 * R

	-- Chaff for the cut ears: one burst emitter per stalk top, on the ground carrier, so each burst stays with its
	-- stalk (and the pet) instead of trailing.
	local chaffSize = 0.06 * H
	for _, s in d.stalks do
		local a = ctx.attachment(ctx.ground, "AuraStalkTop", Vector3.zero)
		local e = ctx.emitter(5, "FB.Chaff", a)
		e.Name = "AuraCutChaff"
		e.Rate = 0
		e.Color = ColorSequence.new(pal.main)
		e.Speed = NumberRange.new(0.12 * H, 0.3 * H)
		e.SpreadAngle = Vector2.new(50, 50)
		e.EmissionDirection = Enum.NormalId.Top
		e.Acceleration = Vector3.new(0, -0.12 * H, 0)
		e.Size = NumberSequence.new(chaffSize)
		e.LockedToPart = true
		s.burst, s.burstAt = e, a
	end

	-- Row 8: the moon.
	d.moon = ctx.items(8)[1]
	if d.moon then
		d.moonState = Kit.absolute(ctx, d.moon)
	end
	d.moonEntry = ctx.mesh("AK.Lune")
	-- The sheet's 1.2H centre puts the moon's edge shell 0.01H over the 1.6H cap; keep the shell's top under it.
	local entry = require(game:GetService("ReplicatedStorage").Shared.Pets.PetAuraCatalog).get(ctx.id)
	d.capTop = (entry and entry.heightCapH or 1.6) * H
	local full = newPart(ctx, "Aura08_FullMoon", Enum.PartType.Cylinder)
	full.Color = pal.accent
	full.Material = Enum.Material.SmoothPlastic
	full.Transparency = 1
	d.full = full

	-- Row 9: the sickle.
	d.blade = ctx.items(9)[1]
	if d.blade then
		d.bladeState = Kit.absolute(ctx, d.blade)
	end
	d.bladeEntry = ctx.mesh("MK.BladeSickle")
	d.bladeAngle = 0

	-- Row 10: the eyes' base size, for the flare.
	d.eyes = ctx.items(10)
	d.eyeSize = ctx.length(ctx.layers[10].size.value, ctx.layers[10].size.unit)
end

local function edgeShell(ctx, part, entry, colour, name)
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh(name, entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = name
		o.Color = colour
		o.Material = Enum.Material.Neon
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Massless = true
		o.Parent = ctx.folder
		ctx.data[name] = o
	end)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.fell = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.fell then
		d.fell = true
		d.fellAt = os.clock()
		-- All the grain falls and bursts as main chaff.
		if not f.penHeld and f.visible ~= false then
			for _, s in d.stalks do
				if s.burst then
					Kit.emit(ctx, s.burst, if f.reduced then 2 else 3)
				end
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette
	local pivot = ctx.model:GetPivot()
	local yaw = CFrame.fromOrientation(0, select(2, pivot:ToOrientation()), 0)
	local floorY = f.groundY or pivot.Position.Y
	local base = CFrame.new(pivot:PointToWorldSpace(d.centre).X, floorY, pivot:PointToWorldSpace(d.centre).Z) * yaw
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0

	-- Row 9: the sickle's angle (two fast circles in the peak).
	local speed = math.pi * 2 / SWEEP
	if stage == 2 then
		speed = math.pi * 2 / 0.5
	end
	if f.reduced and stage == 2 then
		speed = 0 -- hold the peak pose
	end
	local prev = d.bladeAngle
	d.bladeAngle = (d.bladeAngle + speed * dt) % (math.pi * 2)

	-- Row 1: the ring of grain.
	local fall = 0 -- 0 standing .. 1 lying flat
	local straight = 0
	local regrow = nil
	if stage == 1 then
		straight = Kit.smooth(p)
	elseif stage == 2 then
		straight = 1
		fall = Kit.smooth(math.clamp(p / 0.35, 0, 1))
	elseif stage == 3 then
		regrow = Kit.smooth(p)
	end
	local wave = (now / BEND_EVERY) % 1 * math.pi * 2
	for _, s in d.stalks or {} do
		local part = s.item.instance
		-- Ear cut by the sickle as it passes (not in a beat).
		if not stage then
			local a0, a1 = prev, d.bladeAngle
			local hit = if a1 >= a0 then (s.angle > a0 and s.angle <= a1) else (s.angle > a0 or s.angle <= a1)
			if hit and s.grow > 0.6 then
				s.cutAt = now
				s.grow = 0
				if s.burst and f.visible ~= false and not f.penHeld then
					Kit.emit(ctx, s.burst, CHAFF)
				end
			end
			if s.cutAt then
				s.grow = math.clamp((now - s.cutAt) / REGROW, 0, 1)
				if s.grow >= 1 then
					s.cutAt = nil
				end
			end
		end
		local out = Vector3.new(math.cos(s.angle), 0, math.sin(s.angle))
		-- Wind: a lean that travels round the ring.
		local dAng = math.atan2(math.sin(s.angle - wave), math.cos(s.angle - wave))
		local gust = math.exp(-(dAng * dAng) / 0.35) * BEND * (1 - straight)
		local lean = gust + fall * math.rad(84)
		local height = 1
		local colour = pal.second
		if regrow then
			height = math.max(0.05, regrow)
			colour = pal.second:Lerp(pal.main, math.clamp((p - 0.4) / 0.6, 0, 1))
		end
		-- A cut stalk stands without its top (0.6 of its length) and grows back with its ear.
		if s.cutAt and not stage then
			height *= 0.6 + 0.4 * s.grow
		end
		local foot = base * CFrame.new(out * d.ring) * CFrame.Angles(0, -s.angle - math.pi / 2, 0)
		local rot = CFrame.fromAxisAngle(Vector3.xAxis, -lean) -- lean outward (local -Z), away from the pet
		local len = d.stalkLen * height
		local cf = foot * rot * CFrame.new(0, len * 0.5, 0)
		s.state.place = cf
		s.state.k, s.state.a = height, 1
		if part then
			part.Color = colour
		end
		s.top = (foot * rot * CFrame.new(0, len, 0)).Position
		if s.burstAt then
			s.burstAt.WorldPosition = s.top
		end
		-- The ear: on top of the stalk, gone while cut and growing back; gone while fallen and regrowing.
		local earK = s.grow
		if stage == 2 then
			earK = 1 - fall
		elseif regrow then
			earK = math.clamp((regrow - 0.5) / 0.5, 0, 1)
		end
		s.ear.Size = d.earSize * height * math.max(earK, 0.02)
		s.ear.CFrame = cf * CFrame.new(Vector3.new(-0.009, 0.265, 0.015) * len)
		local shown = (f.strength or 1) * (if f.visible == false then 0 else 1)
		s.ear.Transparency = if earK < 0.05 then 1 else 1 - shown
	end

	-- Row 9: the blade at waist height, edge outward, tangent to its circle.
	if d.blade and d.bladeEntry then
		local a = d.bladeAngle
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		-- Waist height is the stalk tops' height, so the edge passes through the ears it cuts. Its centre runs a
		-- little outside the 0.9R ring so the blade's inner half crosses the stalks and stays clear of the body.
		local depth = if d.bladeEntry then d.bladeEntry.nativeSize.Z * (d.blade.instance and d.blade.instance.Size.X / d.bladeEntry.nativeSize.X or 0) else 0
		local pos = base * (out * (d.ring + 0.3 * depth) + UP * d.stalkLen * 1.02)
		local tangent = base:VectorToWorldSpace(Vector3.new(-math.sin(a), 0, math.cos(a)))
		local outward = base:VectorToWorldSpace(out)
		-- BladeSickle lies in its X-Z plane (Y is its thickness): X along the path, Z outward.
		d.bladeState.place = CFrame.fromMatrix(pos, tangent, UP, -outward)
		d.bladeState.k, d.bladeState.a = 1, 1
		local part = d.blade.instance
		if part and not d.bladeDressed then
			d.bladeDressed = true
			part.Material = Enum.Material.Neon
			edgeShell(ctx, part, d.bladeEntry, pal.second, "Aura09_BladeEdge")
		end
		local edge = d["Aura09_BladeEdge"]
		if edge and part then
			local k = part.Size.X / d.bladeEntry.nativeSize.X
			edge.Size = (d.bladeEntry.outlineNativeSize or d.bladeEntry.nativeSize) * k
			edge.CFrame = d.bladeState.place * CFrame.new((d.bladeEntry.outlineOffset or Vector3.zero) * k)
			edge.Transparency = if part.Transparency > 0.25 then 1 else part.Transparency
		end
	end

	-- Row 8: the moon behind the ears, facing forward, waxing and waning; full at the beat.
	if d.moon and d.moonEntry then
		local h = d.headRest
		local centre = pivot:PointToWorldSpace(Vector3.new(h.X, 0, h.Z + 0.42 * ctx.L)) * Vector3.new(1, 0, 1)
			+ UP * (floorY + math.min(1.2 * H, d.capTop - 0.52 * ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)))
		local wax = 0.5 - 0.5 * math.cos(now * math.pi * 2 / MOON) -- 0 thin .. 1 thick
		local toFull = 0
		if stage == 1 then
			toFull = Kit.smooth(p)
		elseif stage == 2 then
			toFull = 1
		elseif stage == 3 then
			toFull = 1 - Kit.smooth(math.clamp(p / 0.4, 0, 1))
		end
		local size = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
		-- Lune: Y is its height; X the crescent's breadth (horns to back); Z its thickness. Face it forward.
		local look = pivot.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 1e-3 then look.Unit else Vector3.zAxis
		local right = look:Cross(UP)
		-- Lune is upright in its XY plane facing -Z: X = the pet's right, -Z = forward.
		d.moonState.place = CFrame.fromMatrix(centre, right, UP, -look)
		d.moonState.k, d.moonState.a = 1, 1
		local part = d.moon.instance
		if part then
			if not d.moonDressed then
				d.moonDressed = true
				part.Material = Enum.Material.SmoothPlastic -- a dull red moon, not a glare
				edgeShell(ctx, part, d.moonEntry, pal.deep, "Aura08_MoonEdge")
			end
			local n = d.moonEntry.nativeSize * size
			-- Thin crescent: the breadth narrows to 45% of the mesh's (below that it reads as a lens) and waxes
			-- to 80%; full at the beat. The plate is 35% of the mesh's thickness, so it stays a thin disc edge-on.
			local breadth = 0.45 + 0.35 * wax
			breadth += (1 - breadth) * toFull
			part.Size = Vector3.new(n.X * breadth, n.Y, n.Z * 0.35)
			local edge = d["Aura08_MoonEdge"]
			if edge then
				local k = size
				local o = (d.moonEntry.outlineNativeSize or d.moonEntry.nativeSize) * k
				edge.Size = Vector3.new(o.X * breadth, o.Y, o.Z * 0.35)
				edge.Material = Enum.Material.SmoothPlastic
				edge.CFrame = d.moonState.place * CFrame.new((d.moonEntry.outlineOffset or Vector3.zero) * k)
				edge.Transparency = if part.Transparency > 0.25 then 1 else part.Transparency
			end
			-- The full disc behind the crescent at the beat.
			local shown = (f.strength or 1) * (if f.visible == false then 0 else 1)
			d.full.Size = Vector3.new(0.02 * H, size * 0.92, size * 0.92)
			d.full.CFrame = CFrame.fromMatrix(centre - look * 0.04 * H, -look, UP, right) -- cylinder axis is X
			d.full.Transparency = if toFull > 0.01 and shown > 0 then 1 - 0.55 * toFull * shown else 1
		end
	end

	-- Row 10: the eyes flare at the peak.
	local flare = 1
	if stage == 2 then
		flare = if f.reduced then 2 else 1 + 2 * math.sin(math.clamp(p, 0, 1) * math.pi)
	end
	for _, item in d.eyes or {} do
		local e = item.instance
		if e and e.Parent and item.flare ~= flare then
			item.flare = flare
			e.Size = NumberSequence.new(d.eyeSize * flare)
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
