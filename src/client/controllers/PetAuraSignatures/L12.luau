--!nonstrict
-- L12 Melonmind: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L12.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   rows 2, 4  the Under and Body mist from three sites along the body: head, middle, tail stock
--   rows 3, 7, 10  the Bloom, the thought rings and the light on the melon (the glowing dome over the head)
--   row 6   the chin mist under the jaw, forward of the flippers
--   row 7   one thought ring leaves the melon every 2 s, with a soft pulse of the melon's Bloom
--   row 8   the wyrm: a dragon head and ten serpent segments on a helix of 0.5R and 1.5 turns round the whale's
--           long axis, turning once in 6 s (x1.3 for a large pet). The segments sit at fixed points along the
--           helix behind the head, so the whole coil is rigid with the pet. Glass, main at 55%, each with a
--           second-colour belly shell. The segments taper from 0.7 to 0.35 of the row size, behind the 0.9H head
--   row 9   the two eye glints ride the wyrm's head
-- The 8 s beat: the coil tightens to 0.35R (0.6 s); the wyrm rears above the head with its jaws open, a fan of
-- second-colour mist leaves them, the melon flashes idea and three rings fan out (1.2 s); then it breaks into
-- sparkles and re-forms out of the blowhole (1.5 s). Reduced Effects holds the reared pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local SEGMENTS = 10
local TURNS = 1.5
local SPACING = 0.085 -- of the helix per segment behind the head
local RING_EVERY = 2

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

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L = ctx.H, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body, tail = bone(ctx, "Head"), bone(ctx, "Body"), bone(ctx, "TailStock") or bone(ctx, "TailBase")
	-- Rows 2 and 4: three sites along the body behind the head (neck, middle, tail stock), low on the flanks,
	-- so the thought mist rises round the body and leaves the face clear.
	local along = {}
	local zFrom, zTo = lo.Z + 0.38 * L, hi.Z - 0.12 * L
	for k = 0, 2 do
		local z = zFrom + (zTo - zFrom) * k / 2
		table.insert(along, at(ctx, body, "AuraAlong", Vector3.new(0, lo.Y + 0.3 * H, z)))
	end
	ctx.sites[2] = along
	ctx.sites[4] = along
	-- The melon: the glowing dome part if the rig has one, else over the head.
	local melonPart
	for _, v in ctx.model:GetDescendants() do
		if v:IsA("BasePart") and v.Name:lower():find("melon") and v ~= ctx.model.PrimaryPart then
			melonPart = v
		end
	end
	local melon
	if melonPart then
		melon = ctx.attachment(melonPart, "AuraMelon", Vector3.zero)
	else
		local hp = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.6 * H, lo.Z * 0.5)
		melon = at(ctx, head, "AuraMelon", hp + Vector3.new(0, 0.25 * H, -0.05 * L))
	end
	d.melon = melon
	ctx.sites[3] = { melon }
	ctx.sites[7] = { melon }
	ctx.sites[10] = { melon }
	-- Row 6: under the chin.
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.5 * H, lo.Z * 0.5)
	ctx.sites[6] = { at(ctx, head, "AuraChin", Vector3.new(hp.X, 0.18 * H, lo.Z + 0.12 * L)) }
	-- The blowhole, for the re-forming wyrm.
	local blow = bone(ctx, "Blowhole")
	d.blowhole = if blow then ctx.attachment(blow, "AuraBlowhole", Vector3.zero) else melon
	-- The helix axis: the body's centre line, nose (-Z) to tail.
	-- Kept low enough that the top of the coil (radius plus a tilted segment) stays under the 1.6H cap outside the
	-- beat; the rig's bounds include the melon and blowhole, which lift the plain centre too high.
	local floorP = ctx.model:GetPivot().Position.Y - (ctx.frame.groundY or (ctx.model:GetPivot().Position.Y + lo.Y))
	local capP = 1.6 * H * 0.92 - floorP -- the cap in pivot space, with a margin
	local segHalf = 0.8 * 0.7 * ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	d.axisY = math.min((lo.Y + hi.Y) * 0.5, capP - 0.5 * ctx.R - segHalf)
	d.zFront, d.zBack = lo.Z + 0.1 * L, hi.Z - 0.12 * L
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 8: head first, then the segments, all placed here.
	d.wyrm = {}
	for _, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		table.insert(d.wyrm, item)
	end
	d.headEntry = ctx.mesh("MK.DragonHead")
	d.segEntry = ctx.mesh("MK.SerpentSegment")
	-- Segment sizes taper behind the head.
	-- Tell the head from the ten segments by the size buildMeshRow gave it (native size x the row size).
	local n = 0
	local rowSize = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	for _, item in d.wyrm do
		item.isHead = d.headEntry ~= nil and (item.size - d.headEntry.nativeSize * rowSize).Magnitude < 1e-3
		if not item.isHead then
			n += 1
			item.seg = n
			item.taper = 0.7 - 0.35 * (n - 1) / math.max(1, SEGMENTS - 1)
		end
	end
	-- Row 9: the eye glints ride the wyrm's head once it loads.
	d.eyes = ctx.items(9)
	-- Row 7: rings leave the melon, flat, on a timer.
	d.rings = {}
	for _, item in ctx.items(7) do
		item.rate = 0
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.Speed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(0.9 * 1.3)
		local s = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.35), NumberSequenceKeypoint.new(1, s) })
		table.insert(d.rings, item)
	end
	d.blooms = ctx.items(3)
	-- The jaw mist fan and the break-up sparkles, made from rows 4 and 5 (set pieces, no idle rate).
	local jaw = Instance.new("Attachment")
	jaw.Name = "AuraWyrmJaw"
	jaw.Parent = ctx.ground -- re-parented to the wyrm head once it loads
	local fan = ctx.emitter(4, "FB.MistRise", jaw)
	fan.Name = "Aura08_JawFan"
	fan.Color = ColorSequence.new(ctx.palette.second)
	fan.Rate = 0
	fan.Speed = NumberRange.new(0.5 * ctx.H, 0.9 * ctx.H)
	fan.SpreadAngle = Vector2.new(35, 10)
	fan.EmissionDirection = Enum.NormalId.Front
	fan.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3 * ctx.H), NumberSequenceKeypoint.new(1, 0.7 * ctx.H) })
	fan.Transparency = NumberSequence.new(0.35)
	d.fan, d.jaw = fan, jaw
	d.sparks = {}
end

local function helixPoint(ctx, d, s, phase, radius)
	-- s: 0 at the tail end, 1 at the nose. Returns a pivot-space point and the local tangent.
	local z = d.zBack + (d.zFront - d.zBack) * s
	local a = s * TURNS * math.pi * 2 + phase
	local p = Vector3.new(math.cos(a) * radius, d.axisY + math.sin(a) * radius, z)
	return p, a
end

local function dress(ctx, d, item)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Glass
	part.Reflectance = 0.05
	local entry = if item.isHead then d.headEntry else d.segEntry
	if item.isHead then
		-- Row 9: eye glints under the head; the jaw fan's attachment too.
		local eyeY, eyeZ = 0.12, -0.18 -- native units of the head (pivot at its neck)
		for i, eyeItem in d.eyes do
			local side = if i == 1 then -1 else 1
			local a = Instance.new("Attachment")
			a.Name = "AuraWyrmEye"
			a.Position = Vector3.new(side * part.Size.X * 0.28, part.Size.Y * eyeY, part.Size.Z * eyeZ)
			a.Parent = part
			if eyeItem.instance then
				eyeItem.instance.Parent = a
			end
		end
		d.jaw.Parent = part
		d.jaw.Position = Vector3.new(0, -part.Size.Y * 0.1, -part.Size.Z * 0.48)
		d.headPart = part
	end
	-- A second-colour belly shell.
	if entry and entry.outlineMeshId then
		ctx.withMesh((if item.isHead then "DragonHead" else "SerpentSegment") .. "Outline", entry.outlineMeshId, function(o)
			if not part.Parent then
				o:Destroy()
				return
			end
			o.Name = "Aura08_Belly"
			o.Color = ctx.palette.second
			o.Material = Enum.Material.Glass
			o.Anchored = false
		o.Massless = true
		-- Welded to its anchored part, so it moves in the same frame the framework places the part (placing it
		-- from the part's CFrame in step would lag a frame behind a running pet).
		o.CFrame = part.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = part, o
		w.Parent = o
			o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
			o.Parent = ctx.folder
			item.belly, item.bellyEntry = o, entry
		end)
	end
	-- Sparkles for the break-up.
	local sp = ctx.emitter(5, "FB.Sparkle", part)
	sp.Name = "Aura08_Sparkle"
	sp.Rate = 0
	sp.Color = ColorSequence.new(ctx.palette.second, ctx.palette.accent)
	sp.Speed = NumberRange.new(0.2 * ctx.H, 0.5 * ctx.H)
	sp.SpreadAngle = Vector2.new(180, 180)
	sp.Size = NumberSequence.new(0.12 * ctx.H)
	table.insert(d.sparks, sp)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.fanDone, d.ringsDone, d.sparkDone = nil, nil, nil, nil, nil
		for _, item in d.blooms or {} do
			if item.instance then
				item.instance.Color = ColorSequence.new(ctx.palette.main)
			end
		end
		return
	end
	d.stage, d.p, d.reduced = i, p, f.reduced
	if i == 2 then
		for _, item in d.blooms or {} do
			if item.instance then
				item.instance.Color = ColorSequence.new(if f.reduced then ctx.palette.main else ctx.palette.idea)
			end
		end
	elseif i == 3 then
		for _, item in d.wyrm or {} do
			-- Break up (first 35%), then re-form out of the blowhole.
			item.beatPush = nil
			if p < 0.35 then
				item.beatAlpha = 1 - p / 0.35
				item.beatSize = 1
			else
				local u = (p - 0.35) / 0.65
				item.beatAlpha = u
				item.beatSize = math.max(0.05, u)
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local pivot = ctx.model:GetPivot()
	local period = 6 * 1.3
	local phase = -(now % period) / period * math.pi * 2
	local radius = 0.5 * R
	local stage, p = d.stage, d.p or 0
	local rear = 0
	if stage == 1 then
		radius = R * (0.5 - 0.15 * Kit.smooth(p))
	elseif stage == 2 then
		radius = 0.35 * R
		rear = if d.reduced then 1 else Kit.smooth(math.min(1, p * 3))
	elseif stage == 3 then
		radius = R * (0.35 + 0.15 * Kit.smooth(p))
		rear = 1 - Kit.smooth(math.min(1, p / 0.35))
	end
	local blow = d.blowhole and d.blowhole.WorldPosition or pivot.Position
	local headS = 1.0
	for _, item in d.wyrm or {} do
		if item.instance and not item.dressed then
			dress(ctx, d, item)
		end
		local s = if item.isHead then headS else headS - (item.seg or 1) * SPACING
		local pt, a = helixPoint(ctx, d, s, phase, radius)
		local ahead = helixPoint(ctx, d, s + 0.02, phase, radius)
		local world, fwd = pivot:PointToWorldSpace(pt), pivot:PointToWorldSpace(ahead) - pivot:PointToWorldSpace(pt)
		if item.isHead and rear > 0 then
			-- Rear up over the head, jaws toward the front, tilted up.
			local over = pivot:PointToWorldSpace(Vector3.new(0, d.hi.Y + 0.25 * H, d.zFront + 0.1 * ctx.L))
			world = world:Lerp(over, rear)
			fwd = fwd:Lerp(pivot.LookVector + Vector3.yAxis * 0.6, rear)
		end
		if stage == 3 and p >= 0.35 then
			-- Re-form: pour out of the blowhole along the path.
			local u = Kit.smooth((p - 0.35) / 0.65)
			world = blow:Lerp(world, u)
		end
		fwd = if fwd.Magnitude > 1e-4 then fwd.Unit else pivot.LookVector
		-- The head's model faces +Z, so look along -fwd; up away from the axis.
		local axisPoint = pivot:PointToWorldSpace(Vector3.new(0, d.axisY, pt.Z))
		local up = world - axisPoint
		up = if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis
		local cf = CFrame.lookAt(world, world - fwd, up)
		if not item.isHead then
			-- A serpent segment's long axis is its Y: lay it along the path.
			cf *= CFrame.Angles(-math.pi / 2, 0, 0)
		end
		item.state.place = cf
		item.state.k = if item.isHead then 1 else item.taper
		item.state.a = 1
		if item.belly and item.instance then
			local e = item.bellyEntry
			local scale = item.instance.Size.Z / e.nativeSize.Z
			local want = (e.outlineNativeSize or e.nativeSize) * scale
			if (item.belly.Size - want).Magnitude > 1e-3 then
				item.belly.Size = want
			end
			item.belly.Transparency = math.clamp(0.55 + 0.45 * item.instance.Transparency, 0.6, 1)
		end
	end
	-- The beat's set pieces.
	if stage == 2 and not d.fanDone and p > 0.25 and not d.reduced then
		d.fanDone = true
		Kit.emit(ctx, d.fan, 6)
	end
	if stage == 2 and not d.ringsDone and p > 0.3 then
		d.ringsDone = true
		for _, item in d.rings or {} do
			if item.instance and not d.reduced then
				Kit.emit(ctx, item.instance, 3)
			end
		end
	end
	if stage == 3 and not d.sparkDone and not d.reduced then
		d.sparkDone = true
		for _, sp in d.sparks do
			Kit.emit(ctx, sp, 3)
		end
	end
	-- Row 7: a thought ring every 2 s, with a soft pulse of the melon's Bloom.
	if not d.nextRing then
		d.nextRing = now + 1
	end
	if now >= d.nextRing then
		d.nextRing = now + RING_EVERY
		d.pulseAt = now
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.rings or {} do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	local pulse = if d.pulseAt then math.exp(-(now - d.pulseAt) * 3) else 0
	for _, item in d.blooms or {} do
		if not (stage == 2) then
			item.beatBright = 1 + 0.35 * pulse
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
