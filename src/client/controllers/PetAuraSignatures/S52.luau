--!nonstrict
-- S52 Orbithorn: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S52.md (rows arrive from PetAuraCatalog).
--
-- The rework's narwhal has no tusk or chin bone: the tusk runs from the face (PortraitAim) to its tip (CastOrigin),
-- and the head bone sits at the body's centre. This module places what the generic builders cannot:
--   row 1   CU.Astrolabe over GP.Orbit on the floor: two prints at a time, each born at the engraving's current
--           turn and turning with it, so the engraving turns once in 24 s without a seam
--   row 2   the dark mist along the body: face, body and tail stock
--   rows 3, 11  the rim glow and the light at the face
--   row 4   star motes in a box laid along the curved body from tail stock to face
--   row 6   the chin motes under the face
--   row 7   three thin brass rims round the tusk's midpoint, an armillary: their planes hold the tusk and stand at 0,
--           60 and 120 degrees round it, each turning round the tusk in 5, 7 and 9 s
--   row 8   the jewel bead riding the outer rim
--   row 9   the crown above the blowhole, tall and narrow
--   row 10  sparkles at the tusk tip
-- and runs the 8 s beat: the rims slow (0.6 s), line up into one plane while a core Beam runs up the tusk and 20
-- star motes burst from the tip (1 s), then spin off to new tilts (1 s). Reduced Effects holds the lined-up pose.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local PERIODS = { 5, 7, 9 }
local TURN = 24 -- seconds per turn of the engraving
local PRINT_EVERY = 1.6 -- seconds between astrolabe prints (3.2 s life: two at a time)

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

-- An orthonormal pair spanning the plane perpendicular to axis.
local function basis(axis: Vector3)
	local u = axis:Cross(UP)
	if u.Magnitude < 1e-3 then
		u = axis:Cross(Vector3.xAxis)
	end
	u = u.Unit
	return u, axis:Cross(u).Unit
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local face = bone(ctx, "PortraitAim")
	local tip = bone(ctx, "CastOrigin")
	local blow = bone(ctx, "Blowhole")
	local stock = bone(ctx, "TailStock") or bone(ctx, "TailBase")
	local body = bone(ctx, "Body")
	d.face, d.tip = face, tip
	if face then
		ctx.sites[3] = { face }
		ctx.sites[11] = { face }
		ctx.sites[6] = { Kit.boneAttachment(ctx, face, "AuraChin", Vector3.new(0, -0.12 * H, -0.05 * H)) }
	end
	if tip then
		ctx.sites[10] = { tip }
	end
	ctx.sites[2] = { face or body, body, stock or body }
	-- Row 4: a box along the body from the tail stock to the face.
	if face and stock then
		local a, b = Kit.rest(ctx, stock), Kit.rest(ctx, face)
		local mid = (a + b) * 0.5
		local len = (b - a).Magnitude
		local box = Instance.new("Part")
		box.Name = "AuraBodyLength"
		box.Size = Vector3.new(ctx.W * 0.45, 0.22 * H, len)
		box.Transparency = 1
		box.Anchored = false
		box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
		box.Massless = true
		local pivot = Kit.frame(ctx)
		box.CFrame = CFrame.lookAt(pivot:PointToWorldSpace(mid), pivot:PointToWorldSpace(b))
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = box, Kit.skin(ctx)
		weld.Parent = box
		box.Parent = ctx.folder
		ctx.sites[4] = { box }
	end
	if blow then
		d.crown = Kit.boneAttachment(ctx, blow, "AuraCrown", Vector3.new(0, 0.01 * H, 0))
	end
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 1: the astrolabe prints, emitted by this module at the engraving's turn.
	local centre = ctx.attachment(ctx.ground, "AuraAstrolabe", Vector3.zero)
	local e, opacity = ctx.emitter(1, "CU.Astrolabe", centre)
	e.Color = ColorSequence.new(ctx.palette.main)
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(360 / TURN)
	e.Lifetime = NumberRange.new(3.2, 3.2)
	e.Rate = 0
	d.astro = ctx.register(1, "emitter", e, { rate = 0, opacity = opacity })
	-- The engraving shares the row's 2 /s with GP.Orbit.
	for _, item in ctx.items(1) do
		if item ~= d.astro then
			item.rate = math.max(0.5, (ctx.layers[1].rate or 2) - 1 / PRINT_EVERY)
		end
	end
	d.nextPrint = 0
	-- Row 2: the generic mist rises; along the body it rises slowly.
	-- Rows 7 and 8: placed every frame.
	d.rims = {}
	for i, item in ctx.items(7) do
		Kit.absolute(ctx, item)
		-- Armillary bands, not tubes: the kit torus's tube drawn at half its depth.
		item.size = item.size * Vector3.new(1, 0.5, 1)
		d.rims[i] = { item = item, angle = (i - 1) * math.pi / 3, clock = 0 }
	end
	d.gem = ctx.items(8)[1]
	if d.gem then
		Kit.absolute(ctx, d.gem)
	end
	d.crownItem = ctx.items(9)[1]
	if d.crownItem then
		Kit.absolute(ctx, d.crownItem)
		-- Tall and narrow, 0.32H high: the swimmer hovers, so its blowhole is already 1.23H off the floor and the
		-- sheet's 0.4H crown would cross the 1.6H cap. 0.32H is the tallest that stays under it with the bob.
		d.crownItem.size = Vector3.new(0.18 * ctx.H, 0.32 * ctx.H, 0.18 * ctx.H)
	end
	d.sparkle = ctx.items(10)[1]
	-- The beat's Beam up the tusk.
	if d.face and d.tip then
		local a0 = ctx.attachment(d.face, "AuraTusk0", Vector3.zero)
		local a1 = ctx.attachment(d.tip, "AuraTusk1", Vector3.zero)
		local beam = Instance.new("Beam")
		beam.Name = "Aura07_TuskBeam"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = ctx.texture("TX.Arc")
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 0.3 * ctx.H
		beam.TextureSpeed = 3
		beam.Color = ColorSequence.new(ctx.palette.core)
		beam.Width0, beam.Width1 = 0.08 * ctx.H, 0.02 * ctx.H
		beam.FaceCamera = true
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Transparency = NumberSequence.new(1)
		beam.Enabled = false
		beam.Parent = ctx.folder
		d.beam = beam
	end
	d.born = os.clock()
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		if d.stage then
			-- Spin off to new tilts: the rims keep their scattered angles from here.
			for k, rim in d.rims do
				rim.angle = rim.angle + (k * 0.9 + 0.4)
			end
		end
		d.stage, d.p, d.burst = nil, nil, nil
		return
	end
	if i == 2 and not d.burst then
		d.burst = true
		if d.sparkle and d.sparkle.instance and not f.reduced then
			-- 20 star motes at once from the tip (the body row's art at the tip).
			local e = ctx.emitter(4, "FB.StarMote", d.tip or d.sparkle.instance.Parent)
			e.Rate = 0
			e.Speed = NumberRange.new(0.3 * ctx.H, 0.7 * ctx.H)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Lifetime = NumberRange.new(0.6, 1.0)
			e.Name = "Aura07_TipBurst"
			Kit.emit(ctx, e, 20)
			task.delay(1.2, function()
				e:Destroy()
			end)
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.rims then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local H = ctx.H
	local pivot = Kit.frame(ctx)
	local entrance = Kit.smooth((t - d.born) / 1.2)

	-- Row 1: a print every 1.6 s, born at the engraving's current turn.
	if d.astro and t >= d.nextPrint and ctx.frame.visible and not ctx.frame.penHeld then
		d.nextPrint = t + PRINT_EVERY
		local e = d.astro.instance
		local turn = (t * 360 / TURN) % 360
		e.Rotation = NumberRange.new(turn)
		Kit.emit(ctx, e, 1)
	end

	-- The tusk axis, from the face to the tip.
	if not (d.face and d.tip) then
		return
	end
	local base, tipP = d.face.WorldPosition, d.tip.WorldPosition
	local axis = tipP - base
	axis = if axis.Magnitude > 1e-3 then axis.Unit else pivot.LookVector
	local mid = base:Lerp(tipP, 0.55)
	local u, v = basis(axis)
	local stage, p = d.stage, d.p or 0
	-- Rims: each plane holds the tusk axis; its normal turns round the tusk.
	local speed = 1
	if stage == 1 then
		speed = 1 - 0.85 * Kit.smooth(p)
	elseif stage == 2 then
		speed = 0.15
	elseif stage == 3 then
		speed = 0.15 + 0.85 * Kit.smooth(p) + 1.5 * math.sin(p * math.pi)
	end
	local lined = if stage == 2 then Kit.smooth(p / 0.35) elseif stage == 3 then 1 - Kit.smooth(p / 0.5) else 0
	for k, rim in d.rims do
		rim.clock += dt * speed
		local a = rim.angle + rim.clock * math.pi * 2 / PERIODS[k]
		-- Line up: every rim's angle eases to the first rim's.
		local first = d.rims[1]
		local a1 = first.angle + first.clock * math.pi * 2 / PERIODS[1]
		local aa = a + (a1 - a) * lined
		local n = u * math.cos(aa) + v * math.sin(aa) -- the rim's normal, perpendicular to the tusk
		-- The torus is about its Y: Y goes to the normal, X along the tusk.
		local cf = CFrame.fromMatrix(mid, axis, n)
		rim.cf, rim.normal = cf, n
		local item = rim.item
		item.state.place = cf
		item.state.k = math.max(0.001, entrance)
		item.state.a = entrance
		if item.instance and not rim.styled then
			rim.styled = true
			item.instance.Color = if k == 2 then ctx.palette.second else ctx.palette.main
			item.instance.Material = Enum.Material.Metal
			item.instance.Reflectance = 0.1
		end
	end
	-- Row 8: the bead rides the outer rim (rim 3).
	local outer = d.rims[3] or d.rims[#d.rims]
	if d.gem and outer and outer.cf then
		local radius = (outer.item.size.X * 0.5) * 0.93
		local g = t * math.pi * 2 / PERIODS[3]
		local inPlane = outer.cf.XVector * math.cos(g) + outer.cf.ZVector * math.sin(g)
		local pos = mid + inPlane * radius
		d.gem.state.place = CFrame.lookAt(pos, pos + outer.normal) * CFrame.Angles(math.rad(90), 0, 0)
		d.gem.state.k = math.max(0.001, entrance)
		d.gem.state.a = entrance
		if d.gem.instance and not d.gem.styled then
			d.gem.styled = true
			d.gem.instance.Color = ctx.palette.rim
			d.gem.instance.Material = Enum.Material.Glass
		end
	end
	-- The beat's Beam up the tusk.
	if d.beam then
		local on = stage == 2 and ctx.frame.visible
		d.beam.Enabled = on
		if on then
			local k = math.sin(math.clamp(p, 0, 1) * math.pi)
			local cap = if f.reduceFlashes or f.reduced then 0.5 else 1
			d.beam.Transparency = NumberSequence.new(1 - 0.9 * k * cap * f.strength)
		end
	end
	-- Row 9: the crown over the blowhole.
	local c = d.crownItem
	if c and d.crown then
		local bob = math.sin(t * math.pi * 2 / 4) * 0.02 * H
		c.state.place = (pivot.Rotation + d.crown.WorldPosition) * CFrame.new(0, bob + c.size.Y * 0.5, 0)
		c.state.k = math.max(0.001, entrance)
		c.state.a = entrance
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
