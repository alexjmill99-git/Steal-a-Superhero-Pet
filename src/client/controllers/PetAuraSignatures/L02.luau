--!nonstrict
-- L02 Rapierfin: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L02.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   each slash scars the shadow pool with a thin core line that fades in 1 s
--   row 2   six AK.ArchRib on the pool's rim leaning inward, each rising 0.25H, holding and sinking in turn
--   row 3   the Under smoke runs the body's length on three emitters, kept under 1.2H
--   row 4   the Body smoke runs along the spine on three emitters
--   row 5   the Bloom is dim (transparency 0.8)
--   row 6   slashes in crossing pairs at random points within 1.4R, 4 a second: two bright frames with a Beam, then
--           the 0.25 s afterline (the FB.Slash flipbook, core into second)
--   row 7   accent glows pulsing every 1.5 s: a second pair of eye slits under the real eyes, and the sail markings
--   row 8   the static sits at the bill tip
--   row 9   the Front smoke sits below the belly
--   row 10  two AK.Lance orbiting at 1.1R in 4 s, opposite each other, points leading
--   row 11  CU.GateCard behind the sail during the beat: one sheet alpha-blended in dark and additive in accent
-- The beat (8 s): silence (0.4 s); the bill ignites along its length, slashes return at triple rate in a crossed
-- grid, the gate stands behind and the last three slashes are a flourish from the bill tip (2 s); everything cuts
-- at once and the bill fire goes out last (0.8 s).
-- States: moving, the tail ribbons only and slashes halve. Entrance: three slashes cross where it appears, then the
-- pool spreads.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local RIBS = 6
local RIB_CYCLE = 6 -- seconds for one rib's rise, hold and sink
local SCAR_LIFE = 1
local RIB_NATIVE = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Vfx.MeshKit).Get("ArchRib")

Sig.skip = { [6] = true, [11] = true, [12] = true }

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	local midY = (lo.Y + hi.Y) * 0.5
	d.centre = Vector3.new(cx, midY, cz)

	-- Rows 3 and 4: three points along the body's length; the Body set sits on the spine.
	local under, spine = {}, {}
	for i = 1, 3 do
		local z = cz + (i - 2) * 0.3 * (hi.Z - lo.Z)
		under[i] =
			Kit.pivotAttachment(ctx, "AuraUnder" .. i, Vector3.new(cx, math.min(midY, 1.2 * ctx.H - 0.3 * ctx.H), z))
		spine[i] = Kit.pivotAttachment(ctx, "AuraSpine" .. i, Vector3.new(cx, hi.Y - 0.15 * ctx.H, z))
	end
	ctx.sites[3] = under
	ctx.sites[4] = spine
	d.spine = spine

	-- Row 7: eye slits under the real eyes (both sides of the head) and the sail markings (front and rear of the
	-- sail): the row's two glows, each shown on both sides.
	local head = ctx.site("head")[1]
	local accents = {}
	if head then
		local h = Kit.rest(ctx, head)
		for _, s in { -1, 1 } do
			table.insert(
				accents,
				Kit.boneAttachment(
					ctx,
					head,
					"AuraEyeSlit",
					Vector3.new(s * 0.09 * ctx.W, -0.08 * ctx.H, -0.05 * ctx.L)
				)
			)
		end
		d.headRest = h
	end
	for _, z in { -0.12, 0.12 } do
		table.insert(
			accents,
			Kit.pivotAttachment(ctx, "AuraSail", Vector3.new(cx, hi.Y - 0.12 * ctx.H, cz + z * (hi.Z - lo.Z)))
		)
	end
	ctx.sites[7] = accents

	-- Row 8: the bill tip, the front of the skin at head height, riding the head bone.
	if head then
		local h = Kit.rest(ctx, head)
		local tipZ = lo.Z -- forward is -Z
		d.billTip = Kit.boneAttachment(ctx, head, "AuraBillTip", Vector3.new(0, 0, tipZ - h.Z))
		d.billMid = Kit.boneAttachment(ctx, head, "AuraBillMid", Vector3.new(0, 0, (tipZ - h.Z) * 0.55))
		d.billBase = Kit.boneAttachment(ctx, head, "AuraBillBase", Vector3.new(0, 0, (tipZ - h.Z) * 0.15))
		ctx.sites[8] = { d.billTip }
	end

	-- Row 9: below the belly.
	ctx.sites[9] = { Kit.pivotAttachment(ctx, "AuraBelly", Vector3.new(cx, lo.Y + 0.05 * ctx.H, cz)) }

	-- Rows 2 and 10 are placed each frame; claim the ground carrier for the ribs.
	d.groundHub = ctx.attachment(ctx.ground, "AuraPoolHub", Vector3.zero)
	ctx.sites[2] = { d.groundHub }
end

function Sig.build(ctx)
	local d = ctx.data
	d.ribs = {}
	for i, item in ctx.items(2) do
		Kit.absolute(ctx, item)
		d.ribs[i] = item
	end
	d.lances = {}
	for i, item in ctx.items(10) do
		Kit.absolute(ctx, item)
		d.lances[i] = item
	end
	for _, item in ctx.items(5) do
		item.opacity = 0.2
	end
	d.accents = ctx.items(7)
	for _, item in d.accents do
		item.baseRate = item.rate
	end
	d.print = ctx.items(1)[1]

	-- Row 6: slashes, one emitter on a moving attachment so each slash is placed and turned on its own.
	local slashA = ctx.attachment(Kit.skin(ctx), "AuraSlash", Vector3.zero)
	local e, opacity = ctx.emitter(6, nil, slashA)
	e.Rate = 0
	e.LockedToPart = true -- owner rule 10 Dec 2026: cuts move with the fish, nothing is left behind
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.ZOffset = 0.4
	-- After Sukuna (owner, 10 Dec 2026): the thin straight Beam is the cut; the crescent card is only its crimson
	-- afterline, so the read is a surgical line, not a white swoosh.
	e.Color = ColorSequence.new(ctx.palette.second)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	opacity *= 0.65
	d.slash = ctx.register(6, "emitter", e, { rate = 0, opacity = opacity })
	d.slashA = slashA
	d.slashRate = ctx.layers[6].rate or 4
	d.nextSlash = os.clock() + 0.6

	-- The two bright frames' Beams and the ground scars: small pools.
	local colours = ctx.colours(6)
	d.beams, d.scars = {}, {}
	for i = 1, 4 do
		local a0 = ctx.attachment(Kit.skin(ctx), "AuraSlashBeam0", Vector3.zero)
		local a1 = ctx.attachment(Kit.skin(ctx), "AuraSlashBeam1", Vector3.zero)
		local b = Instance.new("Beam")
		b.Name = "Aura06_SlashBeam"
		b.Attachment0, b.Attachment1 = a0, a1
		b.Color = ColorSequence.new(ctx.palette.core)
		b.Width0, b.Width1 = 0.045 * ctx.H, 0.045 * ctx.H
		b.FaceCamera = true
		b.LightEmission, b.LightInfluence = 1, 0
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0),
			NumberSequenceKeypoint.new(0.85, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		b.Enabled = false
		b.Parent = ctx.folder
		d.beams[i] = { beam = b, a0 = a0, a1 = a1, off = 0 }
		local s0 = ctx.attachment(ctx.ground, "AuraScar0", Vector3.zero)
		local s1 = ctx.attachment(ctx.ground, "AuraScar1", Vector3.zero)
		local s = Instance.new("Beam")
		s.Name = "Aura01_Scar"
		s.Attachment0, s.Attachment1 = s0, s1
		s.Color = ColorSequence.new(ctx.palette.core)
		s.Width0, s.Width1 = 0.03 * ctx.R, 0.03 * ctx.R
		s.FaceCamera = false
		s.LightEmission, s.LightInfluence = 1, 0
		s.Enabled = false
		s.Parent = ctx.folder
		d.scars[i] = { beam = s, a0 = s0, a1 = s1, at = -10 }
	end
	d.beamNext, d.scarNext = 1, 1
	_ = colours

	-- Row 11: the gate card behind the sail, twice from one sheet (beat only).
	local back = Kit.pivotAttachment(
		ctx,
		"AuraGateCard",
		Vector3.new(d.centre.X, d.hi.Y + 0.3 * ctx.H, d.centre.Z + 0.25 * ctx.L)
	)
	d.cards = {}
	for k, spec in
		{
			{ colour = ctx.palette.dark, light = 0, z = -3.2, opacity = 0.9 },
			{ colour = ctx.palette.accent, light = 1, z = -3.0, opacity = 1 },
		}
	do
		local ce = ctx.emitter(11, nil, back)
		ce.Rate = 0
		ce.Color = ColorSequence.new(spec.colour)
		ce.LightEmission = spec.light
		ce.Lifetime = NumberRange.new(2.4, 2.4)
		ce.Rotation = NumberRange.new(0)
		ce.RotSpeed = NumberRange.new(0)
		ce.Speed = NumberRange.new(0)
		ce.ZOffset = spec.z * math.max(1, math.max(ctx.L, ctx.W) / 2.5)
		ce.Size = NumberSequence.new(1.6 * ctx.H) -- a figure card, not a puff: the 9-stud puff rule does not apply
		ce.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 1 - spec.opacity),
			NumberSequenceKeypoint.new(0.8, 1 - spec.opacity),
			NumberSequenceKeypoint.new(1, 1),
		})
		d.cards[k] = ce
	end

	-- Beat: the bill fire, three FB.FlamePlume emitters from the base of the bill to its tip.
	d.fire = {}
	for _, a in { d.billBase, d.billMid, d.billTip } do
		if a then
			local fe = ctx.emitter(6, "FB.FlamePlume", a)
			fe.Rate = 0
			fe.Color = ColorSequence.new(ctx.palette.fire, ctx.palette.accent)
			fe.Size = NumberSequence.new(0.18 * ctx.H, 0.08 * ctx.H)
			fe.Speed = NumberRange.new(0.2, 0.6)
			fe.EmissionDirection = Enum.NormalId.Top
			fe.LightEmission = 1
			fe.ZOffset = 0.6
			table.insert(d.fire, fe)
		end
	end

	-- Row 12: the tail ribbon template.
	d.born = os.clock()
	d.entrance = 0
end

local function emitSlash(ctx, d, pos: Vector3, dirAngle: number, len: number?)
	if not d.slash.instance then
		return
	end
	d.slashA.WorldPosition = pos
	local e = d.slash.instance
	e.Rotation = NumberRange.new(math.deg(dirAngle))
	Kit.emit(ctx, e, 1)
	-- The two bright frames: a Beam across the slash.
	local cam = workspace.CurrentCamera
	local half = (len or 0.9 * ctx.H) * 0.45
	local right = if cam then cam.CFrame.RightVector else Vector3.xAxis
	local up = if cam then cam.CFrame.UpVector else UP
	local axis = (right * math.cos(dirAngle) - up * math.sin(dirAngle))
	local b = d.beams[d.beamNext]
	d.beamNext = d.beamNext % #d.beams + 1
	b.a0.WorldPosition = pos - axis * half
	b.a1.WorldPosition = pos + axis * half
	b.off = os.clock() + 2 / 60
	b.beam.Enabled = ctx.frame.visible
	-- The scar: the slash's line projected onto the floor, fading in 1 s.
	local gy = ctx.ground.Position.Y + 0.04
	local s = d.scars[d.scarNext]
	d.scarNext = d.scarNext % #d.scars + 1
	local flat = Vector3.new(axis.X, 0, axis.Z)
	flat = if flat.Magnitude > 0.1 then flat.Unit else Kit.frame(ctx).RightVector
	local ground = Vector3.new(pos.X, gy, pos.Z)
	-- Flat on the floor: the beam runs along the attachments' X with its width across their Z (checked in Play).
	s.a0.WorldCFrame = CFrame.fromMatrix(ground - flat * half * 0.8, flat, UP:Cross(flat))
	s.a1.WorldCFrame = CFrame.fromMatrix(ground + flat * half * 0.8, flat, UP:Cross(flat))
	s.at = os.clock()
	s.beam.Enabled = ctx.frame.visible
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.flourish, d.cardShown = nil, nil, nil, nil
		for _, fe in d.fire or {} do
			fe.Rate = 0
		end
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.cardShown then
		d.cardShown = true
		if not f.quiet then
			for _, ce in d.cards do
				Kit.emit(ctx, ce, 1)
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local centre = pivot:PointToWorldSpace(d.centre)
	local stage, p = d.stage, d.p or 0
	local strength = f.strength

	-- Entrance: three slashes cross where it appears, then the pool spreads.
	local age = t - d.born
	if d.entrance < 3 and age > 0.15 + d.entrance * 0.12 and f.visible then
		d.entrance += 1
		emitSlash(ctx, d, centre, math.rad(-35 + (d.entrance - 1) * 35), 1.2 * ctx.H)
	end
	if d.print then
		local k = Kit.smooth((age - 0.55) / 0.5)
		d.print.beatSize = if k < 1 then math.max(0.05, k) else nil
	end

	-- Row 6: slashes. Silence in the anticipation; triple rate in a crossed grid at the peak, with the last three a
	-- flourish from the bill tip; none in the decay. Moving: half rate.
	local rate = d.slashRate * (if f.moving then 0.5 else 1)
	if stage == 1 or stage == 3 then
		rate = 0
	elseif stage == 2 then
		rate = d.slashRate * 3
	end
	if f.quiet or not f.visible then
		rate = 0
	end
	if rate > 0 and t >= d.nextSlash then
		d.nextSlash = t + 1 / rate
		if stage == 2 and p > 0.8 then
			-- The flourish: three slashes from the bill tip, fanning upward.
			d.flourish = (d.flourish or 0) + 1
			if d.flourish <= 3 and d.billTip then
				local tip = d.billTip.WorldPosition
				emitSlash(ctx, d, tip + pivot.LookVector * 0.3 * ctx.H, math.rad(-50 + d.flourish * 40), 0.7 * ctx.H)
			end
		elseif stage == 2 then
			-- Crossed grid: points on a 3x3 grid round the body, slashes on the two diagonals.
			local gx = math.random(-1, 1)
			local gy = math.random(-1, 1)
			local pos = centre
				+ pivot.RightVector * gx * 0.7 * ctx.R
				+ UP * gy * 0.45 * ctx.H
				+ pivot.LookVector * math.random(-1, 1) * 0.3 * ctx.R
			emitSlash(ctx, d, pos, math.rad(if math.random() < 0.5 then 45 else -45))
		else
			-- Random points within 1.4R, kept off the head.
			local pos
			for _ = 1, 6 do
				local u = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1)
				if u.Magnitude <= 1 then
					pos = centre + u * 1.4 * ctx.R
					local headAt = if d.billTip then d.billTip.WorldPosition else centre
					if (pos - headAt).Magnitude > 0.35 * ctx.H then
						break
					end
				end
			end
			if pos then
				-- Dismantle-style: a pair of quick cuts crossing at 60 to 90 degrees, the second 0.08 s later.
				local angle = math.random() * math.pi
				emitSlash(ctx, d, pos, angle)
				d.pair = {
					at = t + 0.08,
					offset = pivot:PointToObjectSpace(pos),
					angle = angle + math.rad(60 + math.random() * 30) * (if math.random() < 0.5 then 1 else -1),
				}
			end
		end
	end
	if d.pair and t >= d.pair.at then
		if rate > 0 then
			emitSlash(ctx, d, pivot:PointToWorldSpace(d.pair.offset), d.pair.angle)
		end
		d.pair = nil
	end
	for _, b in d.beams do
		if b.beam.Enabled and t >= b.off then
			b.beam.Enabled = false
		end
	end
	for _, s in d.scars do
		local a = (t - s.at) / SCAR_LIFE
		if a >= 1 then
			s.beam.Enabled = false
		elseif s.beam.Enabled then
			s.beam.Transparency = NumberSequence.new(math.clamp(a + (1 - strength), 0, 1))
		end
	end

	-- Bill fire at the peak; it goes out last in the decay.
	local fireRate = 0
	if stage == 2 then
		fireRate = 18 * Kit.smooth(p * 4)
	elseif stage == 3 then
		fireRate = 18 * (1 - Kit.smooth(p))
	end
	for _, fe in d.fire do
		fe.Rate = if f.reduced then fireRate * 0.4 else fireRate
	end

	-- Row 2: the ribs rise 0.25H in turn, hold and sink, leaning in over the pool.
	local hub = d.groundHub.WorldCFrame
	for i, item in d.ribs do
		local a = (i - 1) / RIBS * math.pi * 2
		local q = ((t / RIB_CYCLE) + (i - 1) / RIBS) % 1
		local rise
		if q < 0.2 then
			rise = Kit.smooth(q / 0.2)
		elseif q < 0.65 then
			rise = 1
		elseif q < 0.85 then
			rise = 1 - Kit.smooth((q - 0.65) / 0.2)
		else
			rise = 0
		end
		-- The rib's foot (anchor foot) stands on the rim; its arc curves over toward -X, which points at the
		-- pool's centre, tilted 12 degrees further in. Sunk 0.25H below the floor at rest, it rises to stand on it.
		local scale = item.size.Y / RIB_NATIVE.nativeSize.Y
		local outward = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = hub * CFrame.fromMatrix(outward * ctx.R + UP * (-0.25 * ctx.H * (1 - rise)), outward, UP)
		local cf = foot * CFrame.Angles(0, 0, math.rad(12)) * CFrame.new(-RIB_NATIVE.pivot * scale)
		item.state.place = cf
		item.state.k = 1
		item.state.a = 0.15 + 0.85 * rise
	end

	-- Row 10: two lances circling at 1.1R in 4 s, opposite each other, points leading.
	for i, item in d.lances do
		local a = (i - 1) * math.pi + t * math.pi * 2 / 4
		local radial = Vector3.new(math.cos(a), 0, math.sin(a))
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local pos = centre + pivot:VectorToWorldSpace(radial * 1.1 * ctx.R)
		local dir = pivot:VectorToWorldSpace(tangent)
		item.state.place = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.rad(90), 0, 0)
		item.state.k = 1
		item.state.a = 1
	end

	-- Row 7: pulse every 1.5 s.
	local pulse = 0.55 + 0.45 * math.sin(t * math.pi * 2 / 1.5)
	for _, item in d.accents do
		item.beatBright = pulse
		item.rate = item.baseRate * (0.5 + pulse)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	table.clear(d)
end

return Sig
