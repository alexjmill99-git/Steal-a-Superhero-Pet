--!nonstrict
-- S40 Shifttail: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S40.md (rows arrive from PetAuraCatalog).
--
-- Tell: a green ghost of a different animal flickering behind it each time.
-- Placed here:
--   row 1   CU.PrintRing: the signature emits the print itself, one every 1/3 s (the row's 3 /s), each turned
--           30 degrees on from the last, so the twelve ring places light in turn; each card carries the four
--           species (paw, hoof, talon, pad) at its quarters, so every place changes species on the next pass.
--           A print lives 1 s and runs second into dark over its life
--   row 4   leaves rise from the shoulder crest and along the back, tumbling, and curl round the body on two thin
--           wind lines (Beams fixed in the body frame: nothing trails)
--   row 5   the tail vane and the two forepaws
--   row 6   the chest, ahead of the body bone
--   row 7   CU.BeastCards behind the mongoose: every 3 s the next beast (wolf, hawk, bear, serpent) fades in over
--           0.4 s, holds 1 s and fades out over 0.4 s. The card stands 0.4R behind the body on the side away from
--           the camera, so the mongoose always reads in front of it, and faces the way the mongoose faces on
--           screen. Its outline wavers at 12 frames a second
--   row 8   CU.EyeEmblem on the shoulder crest, open, glancing left and right; it blinks at each beast change.
--           The glint rides a second card tinted core
-- No beat (tier III).
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [7] = true, [8] = true }

local CYCLE, FADE_IN, HOLD, FADE_OUT = 3, 0.4, 1, 0.4
local PRINT_LIFE = 1.0
local WAVER_FPS = 12
local EYE_FPS = 12

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L = ctx.H, ctx.L
	local body, head = bone(ctx, "Body"), bone(ctx, "Head")
	d.body, d.head = body, head
	if body then
		-- Row 4: the shoulder crest and the back, two emitters along the top line.
		d.crestAt = Kit.boneAttachment(ctx, body, "AuraShoulderCrest", Vector3.new(0, 0.2 * H, -0.18 * L))
		local back = Kit.boneAttachment(ctx, body, "AuraBack", Vector3.new(0, 0.16 * H, 0.08 * L))
		ctx.sites[4] = { d.crestAt, back }
		-- Row 6: the chest.
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraChest", Vector3.new(0, 0.0, -0.3 * L)) }
		-- Row 8: the eye sits just above the shoulder crest.
		d.eyeAt = Kit.boneAttachment(ctx, body, "AuraEyeCrest", Vector3.new(0, 0.3 * H, -0.16 * L))
	end
	-- Row 5: the tail vane (the tip of the tail chain) and the forepaws.
	local limbs = {}
	local tip = bone(ctx, "TailTip")
	if tip then
		table.insert(limbs, Kit.boneAttachment(ctx, tip, "AuraVane", Vector3.zero))
	end
	for _, n in { "FrontPawL", "FrontPawR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(limbs, Kit.boneAttachment(ctx, b, "AuraForepaw", Vector3.zero))
		end
	end
	if #limbs > 0 then
		ctx.sites[5] = limbs
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 1: the print ring, emitted here (see step).
	d.prints = {}
	for _, item in ctx.items(1) do
		local e = item.instance
		if e then
			e.Rotation = NumberRange.new(0)
			e.RotSpeed = NumberRange.new(0)
			e.Lifetime = NumberRange.new(PRINT_LIFE)
			e:Clear()
			d.printRate = (d.printRate or 0) + item.rate
			item.rate = 0
			table.insert(d.prints, e)
		end
	end
	d.printDue, d.place = 0, 0

	-- Row 4: tumbling leaves that lift off the crest and back and drift a little forward-and-round.
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Speed = NumberRange.new(0.12 * H, 0.22 * H)
		e.SpreadAngle = Vector2.new(35, 35)
		e.Acceleration = Vector3.new(0, -0.05 * H, 0)
		e.RotSpeed = NumberRange.new(-160, 160)
		e.Rotation = NumberRange.new(0, 360)
		e.Drag = 1.5
		e.Lifetime = NumberRange.new(1.4, 2.0)
	end
	-- The two thin wind lines the leaves ride: curved Beams from the crest over the back and round the flank,
	-- fixed in the body frame.
	d.wind = {}
	if d.body then
		local colours, opacity = ctx.colours(4)
		for k, side in { -1, 1 } do
			local a0 = Kit.boneAttachment(ctx, d.body, "AuraWind0", Vector3.new(side * 0.1 * ctx.W, 0.24 * H, -0.2 * ctx.L))
			local a1 = Kit.boneAttachment(ctx, d.body, "AuraWind1", Vector3.new(-side * 0.42 * ctx.W, -0.02 * H, 0.22 * ctx.L))
			local beam = Instance.new("Beam")
			beam.Name = "Aura04_WindLine"
			beam.Attachment0, beam.Attachment1 = a0, a1
			beam.Texture = ctx.texture("TX.Thread")
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = 0.4 * H
			beam.TextureSpeed = 0.8 * side
			beam.Color = ColorSequence.new(colours[#colours])
			beam.Width0, beam.Width1 = 0.02 * H, 0.008 * H
			beam.CurveSize0, beam.CurveSize1 = 0.35 * H * side, -0.25 * H * side
			beam.Segments = 20
			beam.FaceCamera = true
			beam.LightEmission, beam.LightInfluence = 1, 0
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 1 - 0.55 * opacity),
				NumberSequenceKeypoint.new(0.75, 1 - 0.55 * opacity),
				NumberSequenceKeypoint.new(1, 1),
			})
			beam.Parent = ctx.folder
			-- Registered so it yields and hides with the aura (opacity per the row; the framework sets Enabled).
			ctx.register(4, "beam", beam, { opacity = 0.55 * opacity })
			d.wind[k] = beam
		end
	end

	-- Row 7: the beast card.
	local sig = ctx.layers[7]
	d.beastSize = ctx.length(sig.size.value, sig.size.unit)
	d.beastAt = Kit.pivotAttachment(ctx, "AuraBeast", Vector3.new(0, 0.5 * d.beastSize, 0))
	d.beast = Kit.card(ctx, { name = "Aura07_BeastCards", texture = ctx.texture("CU.BeastCards"), size = d.beastSize,
		adornee = d.beastAt, colour = Color3.new(1, 1, 1), brightness = 1.25 })
	d.beast.alpha(0)
	d.animal, d.cycle = 0, 0

	-- Row 8: the eye on the shoulder crest.
	if d.eyeAt then
		local row = ctx.layers[8]
		local s = ctx.length(row.size.value, row.size.unit)
		local tex = ctx.texture("CU.EyeEmblem")
		d.eye = Kit.card(ctx, { name = "Aura08_EyeEmblem", texture = tex, size = s, adornee = d.eyeAt,
			colour = ctx.palette.accent, brightness = 1.6 })
		d.glint = Kit.card(ctx, { name = "Aura08_EyeGlint", texture = tex, size = s, adornee = d.eyeAt,
			colour = ctx.palette.core, brightness = 2 })
		d.eyeFrame, d.eyeClock, d.blink = 6, 0, nil
	end
end

-- The eye rests open (frame 6), glancing left and right (8..23) and blinking at each beast change
-- (the closing frames 24..31, then the opening frames 0..6).
local function stepEye(d, dt, now)
	if not d.eye then
		return
	end
	d.eyeClock += dt * EYE_FPS
	local steps = math.floor(d.eyeClock)
	d.eyeClock -= steps
	for _ = 1, steps do
		local f = d.eyeFrame
		if d.blink then
			if f < 24 then
				f = 24
			elseif f < 31 then
				f += 1
			else
				d.blink = nil
				f = 0
			end
		elseif f < 6 then
			f += 1
		else
			-- glance: frames 6..23 back and forth, slowly (every other tick)
			d.glanceTick = ((d.glanceTick or 0) + 1) % 2
			if d.glanceTick == 0 then
				local dir = d.glanceDir or 1
				f += dir
				if f >= 23 then
					d.glanceDir = -1
				elseif f <= 6 then
					d.glanceDir = 1
				end
			end
		end
		d.eyeFrame = f
	end
	d.eye.set(d.eyeFrame)
	d.glint.set(32 + d.eyeFrame)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local live = f.visible ~= false
	local strength = f.strength or 1
	local pivot = ctx.model:GetPivot()

	-- Row 1: one print every 1/3 s at the rate the framework would give it, 30 degrees on from the last.
	if live and #d.prints > 0 then
		local scale = strength * (f.density or 1)
		d.printDue -= dt * (d.printRate or 3) * scale
		if d.printDue <= 0 then
			d.printDue += 1
			d.place = (d.place + 1) % 12
			for _, e in d.prints do
				e.Rotation = NumberRange.new(d.place * 30)
				Kit.emit(ctx, e, 1)
			end
		end
	end

	-- Row 7: the beast cycle.
	d.cycle += dt
	if d.cycle >= CYCLE then
		d.cycle -= CYCLE
		d.animal = (d.animal + 1) % 4
		d.blink = true
	end
	local t = d.cycle
	local a
	if t < FADE_IN then
		a = Kit.smooth(t / FADE_IN)
	elseif t < FADE_IN + HOLD then
		a = 1
	elseif t < FADE_IN + HOLD + FADE_OUT then
		a = 1 - Kit.smooth((t - FADE_IN - HOLD) / FADE_OUT)
	else
		a = 0
	end
	if d.beast then
		-- Stand 0.4R behind the body on the side away from the camera, so the mongoose stays in front.
		local cam = workspace.CurrentCamera
		local away = -pivot.LookVector
		if cam then
			local v = (pivot.Position - cam.CFrame.Position) * Vector3.new(1, 0, 1)
			if v.Magnitude > 0.1 then
				away = (away * 0.35 + v.Unit).Unit
			end
		end
		d.beastAt.WorldPosition = pivot.Position + away * 0.4 * ctx.R + Vector3.yAxis * (0.5 * d.beastSize)
		local frame = d.animal * 16 + math.floor(now * WAVER_FPS) % 16
		d.beast.set(frame, Kit.facingLeft(ctx))
		d.beast.alpha(if live then a * strength else 0)
	end

	-- Row 8.
	stepEye(d, dt, now)
	if d.eye then
		d.eye.alpha(if live then strength else 0)
		d.glint.alpha(if live then strength else 0)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in { d.beast, d.eye, d.glint } do
		if c then
			c.destroy()
		end
	end
	table.clear(d)
end

return Sig
