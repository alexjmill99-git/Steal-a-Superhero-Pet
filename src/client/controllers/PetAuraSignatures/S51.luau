--!nonstrict
-- S51 Crownfang: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S51.md (rows arrive from PetAuraCatalog).
--
-- The rework's cobra rears on a coil; it has no hood or eye bones. The hood is placed from the Head bone, which
-- sits at the back of the head where the hood spreads, and the coil from the lower spine. This module places:
--   row 1   CU.CoiledSerpent over GP.Sigil, two prints at a time, the serpent's head pointing the pet's way
--   row 2   the smoke-arm spiral flat on the print, turning once in 10 s
--   row 3   the dark smoke at the coils
--   rows 4, 14  the glow and the light at the hood; the light sways with it
--   row 5   four smoke emitters on the floor round the coils, riding the spiral's arms and drifting out along
--           them, never above 0.5H
--   row 6   gold bolts on the two hood ribs, alternating every 0.6 s
--   row 7   the front smoke low before the coils
--   row 8   a spiral in each half of the hood, upright, turning in 3 s opposite ways, with the hood glow inlay
--           between them in core. They slow almost to a stop after 8 s idle and snap fast when anything comes
--           within 12 studs
--   row 9   the crown 0.15H over the head, upright and tall
--   row 10  two gold arch ribs and CU.ThroneBack between them, a tall pointed throne back behind the hood
--   row 11  two gems orbiting the hood at 1.0R in 4 s, opposite ways
--   row 12  sparkles at the eyes
--   row 13  three small floor spirals that spin up and fade on the beat
-- and runs the 9 s beat: the hood flares and every layer sways in one slow rhythm, 1.2 s per sway (0.8 s); the
-- spirals speed up and leave the hood as three expanding spiral rings to 1.5R while the eyes flash (1.2 s); small
-- floor spirals drift away and the sway dies down (1.5 s). Entrance: it rises from the coiled sigil.
local Players = game:GetService("Players")
local Kit = require(script.Parent.AuraKit)
local RIB_NATIVE = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Vfx.MeshKit).Get("ArchRib")

local Sig = {}

local UP = Vector3.yAxis
local SPIN = 3 -- seconds per hood spiral turn
local GROUND_TURN = 10
local NEAR = 12 -- studs
local PRINT_EVERY = 1.6
local ENTRANCE = 1.5

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

-- A Bone under parent at a pivot-space offset from it: a site that generic movers can hang attachments under.
local function siteBone(ctx, parent, name, offset)
	local b = Instance.new("Bone")
	b.Name = name
	local pivot = Kit.frame(ctx)
	b.Parent = parent
	b.WorldCFrame = pivot.Rotation + (parent.WorldPosition + pivot:VectorToWorldSpace(offset))
	ctx.own(b, parent)
	return b
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head = bone(ctx, "Head")
	local coil = bone(ctx, "Spine3") or bone(ctx, "Body")
	d.head = head
	local hw = (hi.X - lo.X) * 0.5 -- hood half-width
	d.hoodHalf = hw
	if head then
		-- The hood's centre: a little below the head bone, where the hood is widest.
		d.hood = Kit.boneAttachment(ctx, head, "AuraHood", Vector3.new(0, -0.06 * H, 0))
		ctx.sites[4] = { d.hood }
		ctx.sites[14] = { d.hood }
		ctx.sites[6] = {
			siteBone(ctx, head, "AuraHoodRibL", Vector3.new(-0.7 * hw, -0.08 * H, 0.02 * H)),
			siteBone(ctx, head, "AuraHoodRibR", Vector3.new(0.7 * hw, -0.08 * H, 0.02 * H)),
		}
		-- Eyes: either side of the face, forward of the head bone.
		local face = bone(ctx, "CastOrigin")
		local fz = if face then (Kit.rest(ctx, face).Z - Kit.rest(ctx, head).Z) * 0.55 else -0.12 * H
		ctx.sites[12] = {
			Kit.boneAttachment(ctx, head, "AuraEyeL", Vector3.new(-0.05 * H, 0.04 * H, fz)),
			Kit.boneAttachment(ctx, head, "AuraEyeR", Vector3.new(0.05 * H, 0.04 * H, fz)),
		}
		d.crown = Kit.boneAttachment(ctx, head, "AuraCrown", Vector3.new(0, hi.Y - Kit.rest(ctx, head).Y + 0.15 * H, 0))
	end
	if coil then
		ctx.sites[3] = { coil }
	end
	-- Row 5: four floor emitters round the coils, on the ground carrier (they ride the spiral in step).
	d.floor = {}
	for i = 1, 4 do
		local a = ctx.attachment(ctx.ground, "AuraSmokeArm", Vector3.zero)
		d.floor[i] = { attach = a, phase = (i - 1) * math.pi / 2 }
	end
	local arms = {}
	for i, f in d.floor do
		arms[i] = f.attach
	end
	ctx.sites[5] = arms
	-- Row 7: before the coils, low.
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraCoilFront", Vector3.new(0, 0.12 * H, lo.Z - 0.05 * H)) }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 1: the coiled serpent prints, emitted here, head forward.
	local centre = ctx.attachment(ctx.ground, "AuraCoiled", Vector3.zero)
	local e, opacity = ctx.emitter(1, "CU.CoiledSerpent", centre)
	e.Color = ColorSequence.new(ctx.palette.gold)
	e.RotSpeed = NumberRange.new(0)
	e.Lifetime = NumberRange.new(3.2, 3.2)
	e.Rate = 0
	d.coiled = ctx.register(1, "emitter", e, { rate = 0, opacity = opacity })
	for _, item in ctx.items(1) do
		if item ~= d.coiled then
			d.sigil = item
			item.rate = math.max(0.5, (ctx.layers[1].rate or 2) - 1 / PRINT_EVERY)
		end
	end
	d.nextPrint = 0
	-- Row 2: the ground spiral.
	d.groundSpiral = ctx.items(2)[1]
	if d.groundSpiral then
		Kit.absolute(ctx, d.groundSpiral)
	end
	-- Row 5: crawling smoke, out along the arms, kept low.
	for _, item in ctx.items(5) do
		local s = item.instance
		s.EmissionDirection = Enum.NormalId.Right
		s.SpreadAngle = Vector2.new(12, 4)
		s.Speed = NumberRange.new(0.25 * R, 0.45 * R)
		s.Acceleration = Vector3.zero
		s.Lifetime = NumberRange.new(1.4, 1.9)
		s.LockedToPart = true
	end
	-- Row 6: bolts lie along the ribs.
	for _, item in ctx.items(6) do
		item.instance.Rotation = NumberRange.new(-12, 12)
	end
	-- Rows 8 to 13: placed every frame.
	d.spirals, d.hoodGlow = {}, nil
	for _, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		if item.size.Z < item.size.X * 0.5 and item.size.Y > item.size.X * 0.9 then
			d.hoodGlow = item -- CobraHoodGlow is tall and thin; the spirals are flat discs
		end
	end
	for _, item in ctx.items(8) do
		if item ~= d.hoodGlow then
			table.insert(d.spirals, { item = item, clock = 0 })
		end
	end
	d.crownItem = ctx.items(9)[1]
	if d.crownItem then
		Kit.absolute(ctx, d.crownItem)
		d.crownItem.size = d.crownItem.size * Vector3.new(0.7, 1.75, 0.7) -- upright and tallest: its height is the sheet size
	end
	d.ribs = ctx.items(10)
	for _, item in d.ribs do
		Kit.absolute(ctx, item)
	end
	d.gems = ctx.items(11)
	for _, item in d.gems do
		Kit.absolute(ctx, item)
	end
	d.floorSpirals = ctx.items(13)
	for _, item in d.floorSpirals do
		Kit.absolute(ctx, item)
	end
	d.eyes = ctx.items(12)
	d.light = ctx.items(14)[1]
	-- Row 10: the throne panel between the ribs (main at 35%).
	local _, op = ctx.colours(10)
	d.throneOpacity = op
	d.throneHeight = 1.86 * H -- the sprawler cap is 1.87H: the throne stands just under it
	d.throne = Kit.card(ctx, {
		name = "Aura10_ThroneBack",
		texture = ctx.texture("CU.ThroneBack"),
		size = d.throneHeight / 0.885, -- the bake's arch runs from -0.96 to 0.81 of the cell's half
		surface = true,
		colour = ctx.palette.main,
		brightness = 1.3,
	})
	d.throneFrame = 0
	-- The beat's three expanding spiral rings: copies of the hood spiral, hidden until the peak.
	d.rings = {}
	local entry = ctx.mesh("MK.SpiralDisc")
	if entry then
		for k = 1, 3 do
			ctx.withMesh("SpiralDisc", entry.meshId, function(m)
				m.Name = "Aura08_SpiralRing"
				m.Size = entry.nativeSize * 0.55 * H
				m.Color = ctx.palette.second
				m.Material = Enum.Material.Neon
				m.Transparency = 1
				m.Anchored = true
				m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
				m.Massless = true
				m.Parent = ctx.folder
				d.rings[k] = m
			end)
		end
	end
	d.native = entry and entry.nativeSize
	d.born = os.clock()
	d.nextScan, d.nearUntil = 0, 0
	d.groundAngle = 0
end

-- Anything but the pet and its owner within NEAR studs of the hood: other players' characters or models with a
-- Humanoid (enemies, NPCs).
local function somethingNear(ctx, at: Vector3)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { ctx.model }
	local me = Players.LocalPlayer and Players.LocalPlayer.Character
	if me then
		table.insert(exclude, me)
	end
	params.FilterDescendantsInstances = exclude
	params.MaxParts = 40
	for _, part in workspace:GetPartBoundsInRadius(at, NEAR, params) do
		local m = part:FindFirstAncestorOfClass("Model")
		if m and m:FindFirstChildOfClass("Humanoid") then
			return true
		end
	end
	return false
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.flashed = nil, nil, nil
		return
	end
	if i == 2 and not d.flashed then
		d.flashed = true
		d.ringAt = os.clock()
		for _, item in d.eyes or {} do
			if item.instance and f.visible and not f.reduced then
				Kit.emit(ctx, item.instance, 3)
			end
		end
		-- The floor spirals take three points round the pet for this beat.
		d.floorAt = {}
		local base = math.random() * math.pi * 2
		for k = 1, 3 do
			d.floorAt[k] = base + (k - 1) * math.pi * 2 / 3
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.spirals then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local H, R = ctx.H, ctx.R
	local pivot = Kit.frame(ctx)
	local strength = if f.visible then f.strength else 0
	local age = t - d.born
	local rise = Kit.smooth(age / ENTRANCE)
	local stage, p = d.stage, d.p or 0

	-- Row 1: a print every 1.6 s, the serpent's head the pet's way.
	if d.coiled and t >= d.nextPrint and f.visible and not f.penHeld then
		d.nextPrint = t + PRINT_EVERY
		local _, yaw = pivot:ToOrientation()
		d.coiled.instance.Rotation = NumberRange.new(math.deg(-yaw) + 180)
		Kit.emit(ctx, d.coiled.instance, 1)
	end
	-- Entrance: the sigil flares as it rises.
	if age < ENTRANCE and not d.entered and d.sigil and d.sigil.instance and f.visible then
		d.entered = true
		Kit.emit(ctx, d.sigil.instance, 2)
	end

	-- Sway: the beat's slow rhythm, 1.2 s per sway, dying down in the decay.
	local swayAmt = 0
	if stage == 1 then
		swayAmt = Kit.smooth(p / 0.5)
	elseif stage == 2 then
		swayAmt = 1
	elseif stage == 3 then
		swayAmt = 1 - Kit.smooth(p)
	end
	local sway = math.sin(t * math.pi * 2 / 1.2) * 0.07 * H * swayAmt
	local swayV = pivot.RightVector * sway
	local flare = 1 + 0.25 * (if stage == 1 then Kit.smooth(p) elseif stage == 2 then 1 elseif stage == 3 then 1 - Kit.smooth(p) else 0)

	-- Row 2 and row 5: the ground spiral turns once in 10 s; the floor smoke rides its arms.
	d.groundAngle = (d.groundAngle + dt * math.pi * 2 / GROUND_TURN) % (math.pi * 2)
	local g = ctx.ground.CFrame
	if d.groundSpiral then
		d.groundSpiral.state.place = g * CFrame.new(0, 0.03, 0) * CFrame.Angles(0, -d.groundAngle, 0)
		d.groundSpiral.state.k = math.max(0.001, rise)
		d.groundSpiral.state.a = rise
	end
	for _, arm in d.floor do
		local a = arm.phase - d.groundAngle
		local r0 = 0.45 * R
		-- Outward along a trailing spiral arm: the emit direction (+X) leans 35 degrees off the radius.
		local pos = Vector3.new(math.cos(a) * r0, 0.22 * H, math.sin(a) * r0)
		arm.attach.CFrame = CFrame.new(pos) * CFrame.Angles(0, -a + math.rad(35), 0)
	end

	-- Hood spirals: slow to near stop after 8 s idle, snap fast when anything comes within 12 studs.
	if t >= d.nextScan and d.hood then
		d.nextScan = t + 0.5
		if somethingNear(ctx, d.hood.WorldPosition) then
			d.nearUntil = t + 1.5
		end
	end
	local want = 1
	if t < d.nearUntil then
		want = 3
	elseif (f.idleTime or 0) > 8 then
		want = 0.08
	end
	if stage == 2 then
		want = 5
	end
	d.spinRate = (d.spinRate or 1) + (want - (d.spinRate or 1)) * math.min(1, dt * (if want > (d.spinRate or 1) then 10 else 1.5))

	if not d.hood then
		return
	end
	local hoodCF = (pivot.Rotation + d.hood.WorldPosition) + swayV
	local drop = (1 - rise) * (hoodCF.Position.Y - (f.groundY or hoodCF.Position.Y))
	hoodCF -= UP * drop
	local hw = d.hoodHalf
	for k, s in d.spirals do
		local side = if k == 1 then -1 else 1
		s.clock += dt * d.spinRate * side
		local cf = hoodCF * CFrame.new(side * 0.5 * hw * flare, 0.02 * H, 0.06 * H)
			* CFrame.Angles(math.rad(90), 0, 0) -- disc upright, facing along the pet's axis
			* CFrame.Angles(0, s.clock * math.pi * 2 / SPIN, 0)
		s.item.state.place = cf
		s.item.state.k = math.max(0.001, rise)
		s.item.state.a = rise * (if stage == 2 then 1 - Kit.smooth(p / 0.3) * 0.6 else 1)
		s.cf = cf
		if s.item.instance and not s.styled then
			s.styled = true
			s.item.instance.Material = Enum.Material.Neon
		end
	end
	if d.hoodGlow then
		d.hoodGlow.state.place = hoodCF * CFrame.new(0, 0, 0.07 * H)
		d.hoodGlow.state.k = math.max(0.001, rise * flare)
		d.hoodGlow.state.a = rise
		if d.hoodGlow.instance and not d.hoodGlow.styled then
			d.hoodGlow.styled = true
			d.hoodGlow.instance.Color = ctx.palette.core
			d.hoodGlow.instance.Material = Enum.Material.Neon
		end
	end
	-- Row 9: the crown, upright and tall.
	local c = d.crownItem
	if c and d.crown then
		local bob = math.sin(t * math.pi * 2 / 4) * 0.02 * H
		c.state.place = (pivot.Rotation + d.crown.WorldPosition) + swayV + UP * (bob + c.size.Y * 0.5 - drop)
		c.state.k = math.max(0.001, rise)
		c.state.a = rise
	end
	-- Row 10: the throne back behind the hood, standing on the floor.
	local floorY = f.groundY or (pivot.Position.Y)
	local back = d.hood.WorldPosition + pivot.LookVector * -0.32 * H + swayV * 0.5
	local th = d.throneHeight
	local throneBase = CFrame.fromMatrix(Vector3.new(back.X, floorY - drop, back.Z), pivot.RightVector, UP)
	d.throne.place(throneBase * CFrame.new(0, th * 0.5 + (0.96 - 0.885) * 0.5 * th / 0.885, 0) * CFrame.Angles(0, math.rad(90), 0))
	d.throneFrame = (d.throneFrame + dt * 32) % 64 -- the 2 s bake's 64 cells
	d.throne.set(d.throneFrame)
	local quiet = f.quiet and 0 or 1
	d.throne.alpha(d.throneOpacity * strength * rise * quiet)
	local halfW = th * 0.44 / 0.885 -- the bake's half-width over its height
	for k, item in d.ribs do
		local side = if k == 1 then -1 else 1
		-- A quarter rib, foot on the throne's side at the floor, curling up to the point at the top.
		local foot = throneBase * CFrame.new(side * halfW, 0, 0)
		item.size = Vector3.new(halfW, th, 0.08 * H)
		-- The kit rib's foot sits at its pivot and its arc curves toward -X: turn the left rib to face in.
		local scaled = RIB_NATIVE.pivot * (item.size / RIB_NATIVE.nativeSize)
		item.state.place = foot * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0) * CFrame.new(-scaled)
		item.state.k = math.max(0.001, rise)
		item.state.a = rise * quiet
		if item.instance and not item.styled then
			item.styled = true
			item.instance.Color = ctx.palette.gold
			item.instance.Material = Enum.Material.Neon
		end
	end
	-- Row 11: two gems round the hood, opposite ways.
	for k, item in d.gems do
		local dir = if k == 1 then 1 else -1
		local a = dir * t * math.pi * 2 / 4 + (k - 1) * math.pi
		local pos = hoodCF.Position + Vector3.new(math.cos(a), 0.12 * math.sin(a * 2), math.sin(a)) * R
		item.state.place = CFrame.new(pos) * CFrame.Angles(0, a, 0)
		item.state.k = math.max(0.001, rise)
		item.state.a = rise
	end
	-- Light sways with the hood.
	if d.light and d.light.instance and d.light.instance.Parent ~= nil then
		d.light.instance.Brightness = d.light.instance.Brightness -- the generic step sets brightness; the site sways
	end
	-- The beat's spiral rings: they leave the hood forward, growing to 1.5R and fading.
	if d.ringAt and d.native then
		for k, m in d.rings do
			local q = (t - d.ringAt - (k - 1) * 0.18) / 1.0
			if q >= 0 and q <= 1 and f.visible then
				local size = (0.55 * H + (1.5 * R - 0.55 * H) * Kit.smooth(q))
				m.Size = d.native * math.max(0.05, size)
				local from = hoodCF * CFrame.new(0, 0.02 * H, 0)
				m.CFrame = from * CFrame.new(0, 0, -q * 1.6 * R) * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, q * 6 + k, 0)
				m.Transparency = 1 - 0.75 * (1 - q) * strength
			else
				m.Transparency = 1
			end
		end
		if t - d.ringAt > 1.6 then
			d.ringAt = nil
		end
	end
	-- Row 13: three small floor spirals spin up and fade, drifting out, through the peak and decay.
	for k, item in d.floorSpirals do
		local shown, place = 0, g
		if d.floorAt and (stage == 2 or stage == 3) then
			local q = if stage == 2 then p * 0.45 else 0.45 + p * 0.55
			local a = d.floorAt[k]
			local radius = (0.7 + 0.5 * q) * R
			place = g * CFrame.new(math.cos(a) * radius, 0.04, math.sin(a) * radius) * CFrame.Angles(0, -q * 18, 0)
			shown = math.sin(math.clamp(q, 0, 1) * math.pi)
		end
		item.state.place = place
		item.state.k = math.max(0.001, 0.4 + 0.6 * shown)
		item.state.a = shown
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.throne then
		d.throne.destroy()
	end
	for _, m in d.rings or {} do
		m:Destroy()
	end
	table.clear(d)
end

return Sig
