--!nonstrict
-- S50 Sevenbell: signature module for its tier V aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S50.md (rows arrive from PetAuraCatalog).
--
-- Tell: a small thundercloud caught in the antlers, with lightning forking down to seven bronze bells.
-- The rig has no antler bones (the antlers are rigid on Head), so the antler points below are fixed in the Head
-- bone's frame, measured on the live skin (SevenbellSkin, 11 Dec rework) in units of the bound rig (x: W, y: H,
-- z: L, forward is -z). The skin already carries seven modelled bells; the aura's seven MK.Bell sit over them
-- (same hooks, 0.1H mouth over the 0.07H modelled bell) and rock on their hooks, so there are seven bells, not 14.
-- Placed here:
--   row 1   CU.BellMarks: a second print at the centre of the scorch, in bronze, its four marks on the pet's left
--   row 3   six MK.BoulderRound pebbles on a ring in the print, jumping 0.2H on the beat's peak
--   row 5   the bloom at the antler crown
--   row 6   the cloud caught in the antlers at 1.0H to 1.3H, 0.8R wide
--   row 7   the antler tips
--   row 8   the brow
--   row 9   MK.Bell x7: four on the left antler, three on the right, each hanging from its hook and swinging on its
--           own 1.5 to 2.5 s; a pale glow at each mouth
--   row 10  FB.Bolt from the cloud to one antler tip at a time (MV.Flash every 2 to 3 s), a new tip each flash
--   row 11  CU.EyeEmblem above the bells, in the cloud: a closed line that opens during the beat
--   row 12  sparkles orbit the antler crown
--   row 13  the light flickers with the bolts
-- and runs the 8 s beat: the seven bells light in order, each sending one FB.RingThin in bronze (1 s);
-- CU.BoltColumn strikes from 2H into the antlers with BT.Flash in core (0.4 s); the ground print glows and fades
-- while FB.Static skitters outward to 1.4R (1.5 s). Reduced Effects holds the peak pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [11] = true }

-- Antler points in the Head bone's frame (x: W, y: H, z: L). Measured on SevenbellSkin.
local CROWN = Vector3.new(0.024, 0.355, 0.047) -- the middle of the antler crown (mean of the crown above 0.73H)
local TIPS = { -- the highest tine on each side, then the forward tines
	Vector3.new(-0.249, 0.507, 0.192),
	Vector3.new(0.289, 0.507, 0.192),
	Vector3.new(-0.087, 0.288, -0.209),
	Vector3.new(0.142, 0.370, -0.155),
}
-- The seven modelled bells (pet-forge S50 bells.json after the 7-bell fix, matched to vertex clusters on the
-- live skin): four on the left antler, three on the right. centre = the bell, hook = the top of its hanger.
local BELLS = {
	{ centre = Vector3.new(-0.087, 0.310, -0.168), hook = Vector3.new(-0.087, 0.361, -0.168) },
	{ centre = Vector3.new(-0.416, 0.324, -0.056), hook = Vector3.new(-0.416, 0.378, -0.056) },
	{ centre = Vector3.new(-0.250, 0.435, 0.231), hook = Vector3.new(-0.250, 0.487, 0.231) },
	{ centre = Vector3.new(-0.223, 0.306, 0.301), hook = Vector3.new(-0.223, 0.344, 0.301) },
	{ centre = Vector3.new(0.218, 0.424, -0.083), hook = Vector3.new(0.218, 0.472, -0.083) },
	{ centre = Vector3.new(0.466, 0.323, -0.057), hook = Vector3.new(0.466, 0.378, -0.057) },
	{ centre = Vector3.new(0.382, 0.302, 0.108), hook = Vector3.new(0.382, 0.353, 0.108) },
}
local SWING = 10 -- degrees each way: the aura bell sits over its modelled bell, so it rocks rather than flies
local CLOUD_Y = 1.15 -- H above the floor: the middle of 1.0H to 1.3H
local COLUMN_TOP = 2.0 -- H

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function headPoint(ctx, v)
	return Vector3.new(v.X * ctx.W, v.Y * ctx.H, v.Z * ctx.L)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local head = bone(ctx, "Head")
	d.head = head
	if not head then
		return
	end
	local pivot = ctx.model:GetPivot()
	d.crown = Kit.boneAttachment(ctx, head, "AuraCrown", headPoint(ctx, CROWN))
	ctx.sites[5] = { d.crown }
	ctx.sites[12] = { d.crown }
	ctx.sites[13] = { d.crown }
	-- Row 6: the cloud at 1.0H to 1.3H above the floor, over the crown.
	local lo = Kit.bounds(ctx)
	local floorY = lo.Y
	local crownAt = pivot:PointToObjectSpace(d.crown.WorldPosition)
	d.cloud = Kit.boneAttachment(ctx, head, "AuraCloud", Vector3.new(0, floorY + CLOUD_Y * H - crownAt.Y, 0) + headPoint(ctx, CROWN))
	-- The row carries its own 1.0H lift (the framework adds it above the site), so its site sits that much lower.
	local lift = (ctx.layers[6].lift or 0) * H
	ctx.sites[6] = { Kit.boneAttachment(ctx, head, "AuraCloudSite", Vector3.new(0, floorY + CLOUD_Y * H - crownAt.Y - lift, 0) + headPoint(ctx, CROWN)) }
	-- Row 7 and 10: the tine tips.
	d.tips = {}
	for i, v in TIPS do
		d.tips[i] = Kit.boneAttachment(ctx, head, "AuraTineTip", headPoint(ctx, v))
	end
	ctx.sites[7] = d.tips
	-- Row 10: the bolt's own site, moved each flash between the cloud and a tip.
	d.boltAt = ctx.attachment(head, "AuraBolt", Vector3.zero)
	ctx.sites[10] = { d.boltAt }
	-- Row 8: the brow.
	ctx.sites[8] = { Kit.boneAttachment(ctx, head, "AuraBrow", headPoint(ctx, Vector3.new(0, 0.12, -0.14))) }
	-- Row 9: the bell hooks.
	d.hooks = {}
	d.drops = {}
	for i, v in BELLS do
		d.hooks[i] = Kit.boneAttachment(ctx, head, "AuraBellHook", headPoint(ctx, v.hook))
		d.drops[i] = headPoint(ctx, v.hook - v.centre).Y
	end
	ctx.sites[9] = d.hooks
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local bronze, pale = ctx.palette.bronze, ctx.palette.pale

	-- Row 6: the storm cloud's lobes ride one travelling body (the soft system's locked mode), so the puffs move
	-- rigidly with the pet. Free lobes are born in world space and were left strung out behind a running pet
	-- (nothing-trails rule; AB8 found 8-stud puffs up to 40 studs behind at 30 studs/s). The ride cell is the free
	-- lobes' own smallest smoke cell (16 studs, drawn as 8-stud sprites), so the cloud keeps its look. Same method
	-- as S20 row 2.
	for _, item in ctx.items(6) do
		local field = item.field
		if field then
			field.cfg.rideCell = { 16, 16 }
			field.cfg.rideFill = 8
			local body = { look = Vector3.zAxis, parts = {} }
			field.bodies[body] = true
			for _, tok in item.lobes or {} do
				tok.body = body
			end
		end
	end

	-- Row 1: the bell marks, a second print at the centre of the scorch. The row's 3 /s is shared between them.
	local scorch = ctx.items(1)[1]
	if scorch and scorch.instance then
		local e, opacity = ctx.emitter(1, "CU.BellMarks", scorch.instance.Parent)
		e.Name = "Aura01_BellMarks"
		e.Color = ColorSequence.new(bronze)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		local share = scorch.rate / 3
		scorch.rate = 2 * share
		ctx.register(1, "emitter", e, { rate = share, opacity = opacity })
		d.scorch = scorch
	end

	-- Row 3: the pebbles on a ring in the print.
	d.pebbles = {}
	for i, item in ctx.items(3) do
		Kit.absolute(ctx, item)
		local a = (i - 1) / 6 * math.pi * 2 + 0.4
		d.pebbles[i] = { item = item, at = Vector3.new(math.cos(a), 0, math.sin(a)) * (0.75 + 0.12 * (i % 2)) * R, spin = a * 3 }
	end

	-- Row 9: the bells hang from their hooks; each swings on its own 1.5 to 2.5 s.
	d.bells = {}
	for i, item in ctx.items(9) do
		Kit.absolute(ctx, item)
		local period = 1.5 + (i - 1) / 6
		d.bells[i] = { item = item, period = period, phase = i * 1.7, hook = d.hooks and d.hooks[i],
			drop = d.drops and d.drops[i] or 0.05 * H }
		-- The pale glow at the mouth: a small light at the mouth of each bell (no particles).
		local mouth = ctx.attachment(d.head or ctx.model.PrimaryPart, "AuraBellMouth", Vector3.zero)
		local glow = Instance.new("PointLight")
		glow.Name = "Aura09_MouthGlow"
		glow.Color = pale
		glow.Range = 0.15 * H
		glow.Brightness = 1
		glow.Shadows = false
		glow.Parent = mouth
		d.bells[i].mouth, d.bells[i].glow = mouth, glow
		-- The anticipation's ring from this bell.
		local ring = ctx.emitter(9, "FB.RingThin", mouth)
		ring.Name = "Aura09_BellRing"
		ring.Rate = 0
		ring.Color = ColorSequence.new(bronze)
		ring.Speed = NumberRange.new(0)
		ring.Lifetime = NumberRange.new(0.5)
		ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05 * H), NumberSequenceKeypoint.new(1, 0.22 * H) })
		d.bells[i].ring = ring
	end

	-- Row 10: the bolt jumps to a new tip at each flash.
	d.bolt = ctx.items(10)[1]
	d.tip = 1

	-- Row 11: the eye in the cloud, above the bells.
	if d.cloud then
		local row = ctx.layers[11]
		local s = ctx.length(row.size.value, row.size.unit)
		local tex = ctx.texture("CU.EyeEmblem")
		d.eyeAt = ctx.attachment(d.head, "AuraCloudEye", Vector3.zero)
		d.eye = Kit.card(ctx, { name = "Aura11_EyeEmblem", texture = tex, size = s, adornee = d.eyeAt,
			colour = ctx.palette.main, brightness = 1.8 })
		d.glint = Kit.card(ctx, { name = "Aura11_EyeGlint", texture = tex, size = s, adornee = d.eyeAt,
			colour = ctx.palette.core, brightness = 2.2 })
		d.eyeFrame, d.eyeClock = 0, 0
	end

	-- The beat's column, from 2H down into the antlers.
	d.columnAt = Kit.pivotAttachment(ctx, "AuraColumn", Vector3.zero)
	d.column = Kit.card(ctx, { name = "Aura10_BoltColumn", texture = ctx.texture("CU.BoltColumn"), size = H,
		adornee = d.columnAt, colour = Color3.new(1, 1, 1), brightness = 2 })
	d.column.alpha(0)

	-- The decay's static, skittering outward on four spokes.
	d.spokes = {}
	local ground = d.scorch and d.scorch.instance and d.scorch.instance.Parent
	for k = 1, 4 do
		local a = ctx.attachment(ctx.ground, "AuraStaticSpoke", Vector3.zero)
		local e = ctx.emitter(2, "FB.Static", a)
		e.Name = "Aura02_StaticSpoke"
		e.Rate = 0
		d.spokes[k] = { at = a, e = e, angle = (k - 1) * math.pi / 2 + 0.3 }
	end
	d.groundAt = ground
	d.light = ctx.items(13)[1]
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.lit = nil, nil, nil
		return
	end
	if i ~= d.stage then
		if i == 1 then
			d.lit = 0
		elseif i == 2 then
			d.peakAt = os.clock()
			-- The pebbles jump on the peak.
			for _, pb in d.pebbles do
				pb.jumpAt = os.clock()
			end
		elseif i == 3 then
			d.decayAt = os.clock()
			if d.scorch and d.scorch.instance and not f.reduced then
				Kit.emit(ctx, d.scorch.instance, 1)
			end
		end
	end
	d.stage, d.p = i, p
end

local function stepEye(d, dt, open)
	if not d.eye then
		return
	end
	d.eyeClock += dt * 12
	local steps = math.floor(d.eyeClock)
	d.eyeClock -= steps
	for _ = 1, steps do
		local fr = d.eyeFrame
		if open then
			if fr >= 24 then
				fr = 0
			elseif fr < 23 then
				fr += 1
			end
		elseif fr > 0 then
			fr = if fr < 24 then 24 elseif fr < 31 then fr + 1 else 0
		end
		d.eyeFrame = fr
	end
	d.eye.set(d.eyeFrame)
	d.glint.set(32 + d.eyeFrame)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local live = f.visible ~= false
	local strength = f.strength or 1
	local pivot = ctx.model:GetPivot()
	local clock = os.clock()
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0

	-- Row 9: the bells hang and swing about their hooks; anticipation lights them in order.
	for i, b in d.bells do
		local item = b.item
		local hook = if b.hook then b.hook.WorldPosition else pivot.Position
		local swing = math.sin(b.phase + now * math.pi * 2 / b.period) * math.rad(SWING)
		local hang = CFrame.new(hook) * pivot.Rotation * CFrame.Angles(0, 0, swing)
		local size = item.size and item.size.Y or 0.1 * H
		-- centred on its modelled bell, mouth down (MK.Bell's crown is +Y)
		item.state.place = hang * CFrame.new(0, -b.drop, 0)
		item.state.k, item.state.a = 1, 1
		b.mouth.WorldPosition = (hang * CFrame.new(0, -b.drop - size * 0.5, 0)).Position
		local lit = stage == 1 and p >= (i - 1) / 7
		if lit and (d.lit or 0) < i then
			d.lit = i
			if live and not f.quiet then
				Kit.emit(ctx, b.ring, 1)
			end
		end
		b.glow.Enabled = live
		b.glow.Brightness = (if stage == 1 and lit then 3 elseif stage == 2 then 3 else 0.8) * strength
	end

	-- Row 10: the bolt runs from the cloud to one tip; a new tip each flash.
	if d.bolt and d.bolt.instance and d.cloud and d.tips and #d.tips > 0 then
		local on = d.bolt.instance.Enabled
		if on and not d.boltOn then
			d.tip = d.tip % #d.tips + 1
		end
		d.boltOn = on
		local a, b = d.cloud.WorldPosition, d.tips[d.tip].WorldPosition
		d.boltAt.WorldPosition = (a + b) * 0.5
	end

	-- Row 13: the light flickers with the bolts and flashes core on the peak.
	if d.light and d.light.instance then
		local flick = if d.boltOn then 1.5 + 0.5 * math.sin(now * 60) else 1
		local col = ctx.palette.main
		if stage == 2 and not f.reduced then
			flick, col = 2.4, ctx.palette.core
		end
		d.light.brightness = 0.7 * flick
		d.light.instance.Color = col
	end

	-- Row 11: the eye opens during the beat.
	if d.eye and d.cloud then
		local cam = workspace.CurrentCamera
		local toCam = if cam then (cam.CFrame.Position - d.cloud.WorldPosition) * Vector3.new(1, 0, 1) else -pivot.LookVector
		toCam = if toCam.Magnitude > 0.01 then toCam.Unit else -pivot.LookVector
		d.eyeAt.WorldPosition = d.cloud.WorldPosition + Vector3.yAxis * 0.05 * H + toCam * 0.3 * R
		stepEye(d, dt, stage ~= nil)
		local a = if live then strength else 0
		d.eye.alpha(a * (if d.eyeFrame == 0 then 0.6 else 1))
		d.glint.alpha(a)
	end

	-- The peak's column: from 2H down into the antler crown, three holds over 0.4 s.
	if d.column then
		local shown, frame = 0, 0
		if stage == 2 and d.peakAt then
			local t = clock - d.peakAt
			frame = math.clamp(math.floor(t / 0.4 * 64), 0, 63)
			shown = if t < 0.45 then 1 else 0
			if f.reduced then
				frame, shown = 30, 1
			end
		end
		local crown = d.crown and d.crown.WorldPosition or pivot.Position
		local top = Vector3.new(crown.X, (f.groundY or (crown.Y - H)) + COLUMN_TOP * H, crown.Z)
		local length = math.max(0.3 * H, top.Y - crown.Y)
		d.column.resize(length)
		d.columnAt.WorldPosition = (top + crown) * 0.5
		d.column.set(frame)
		d.column.alpha(if live then shown * strength else 0)
	end

	-- The pebbles: on a ring in the print, jumping 0.2H on the peak.
	local floorY = f.groundY or (pivot.Position.Y - H * 0.5)
	for _, pb in d.pebbles do
		local jump = 0
		if pb.jumpAt then
			local u = (clock - pb.jumpAt) / 0.5
			if u < 1 then
				jump = 4 * u * (1 - u) * 0.2 * H
			else
				pb.jumpAt = nil
			end
		end
		local base = pivot:PointToWorldSpace(pb.at)
		pb.item.state.place = CFrame.new(base.X, floorY + jump, base.Z) * CFrame.Angles(0, pb.spin, 0)
		pb.item.state.k, pb.item.state.a = 1, 1
	end

	-- The decay's static skitters outward to 1.4R on four spokes.
	if d.decayAt then
		local u = (clock - d.decayAt) / 0.6
		if u <= 1 and live and not f.reduced then
			for _, s in d.spokes do
				local a = s.angle
				local r = 1.4 * R * u
				s.at.WorldPosition = Vector3.new(pivot.Position.X + math.cos(a) * r, floorY + 0.05 * H, pivot.Position.Z + math.sin(a) * r)
				if math.random() < dt * 14 then
					Kit.emit(ctx, s.e, 1)
				end
			end
		elseif u > 1 then
			d.decayAt = nil
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in { d.eye, d.glint, d.column } do
		if c then
			c.destroy()
		end
	end
	table.clear(d)
end

return Sig
