--!nonstrict
-- S34 Bowhorn: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S34.md (rows arrive from PetAuraCatalog).
--
-- Tell: a string of light between the horn tips, and arrowheads of light circling behind the shoulders.
-- The rig has no horn bones (the horns are rigid on Head), so the horn tips are fixed points in the Head bone's
-- frame, measured on the live skin (HORN_TIP below, in H, W and L of the bound rig).
-- Placed here:
--   row 5   the four hooves (front feet and hind paws; the "Foot" family finds only the front pair)
--   row 6   the chest, ahead of the body bone
--   row 7   the bowstring: TX.Thread from horn tip to horn tip through a nock point at its middle, humming with a
--           2 mm wobble at 12 Hz. In the beat's anticipation the nock draws back 0.15H
--   row 8   CU.ArrowHeads x5 on an upright wheel behind the shoulders (MV.Ring 5, 0.5R, 6 s a turn), the wheel
--           standing in the pet's long plane like a quiver; each card points outward from the hub on screen
--   row 9   CU.EyeEmblem on the hood brow: a closed eye line that opens at the beat peak, glances through the
--           decay and closes. The glint rides a second card tinted core
--   row 10  the horn tips
--   row 11  embers orbit the wheel's hub in the wheel's plane
-- and runs the 8 s beat: the string draws back 0.15H while one arrowhead leaves the wheel and nocks (0.6 s); it
-- looses straight up and bursts at 1.6H as CU.EyeFlare with BT.Flash in second (0.8 s); FB.Streak dashes rain
-- down inside the print, 20 over the decay (1.5 s). Reduced Effects holds the peak pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [7] = true, [8] = true, [9] = true }

-- Horn tips in the Head bone's frame, in units of the bound rig (x: W, y: H, z: L). Measured on BowhornSkin.
local HORN_TIP = { x = 0.17, y = 0.445, z = 0.14 }
local WOBBLE = 0.0071 -- studs: 2 mm
local DRAW = 0.15 -- H
local FLARE_AT = 1.6 -- H
local STREAKS = 20
local EYE_FPS = 12

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local body, head = bone(ctx, "Body"), bone(ctx, "Head")
	d.body, d.head = body, head
	-- Row 5: four hooves.
	local hooves = {}
	for _, n in { "FrontFootL", "FrontFootR", "HindPawL", "HindPawR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(hooves, Kit.boneAttachment(ctx, b, "AuraHoof", Vector3.new(0, -0.01 * H, 0)))
		end
	end
	if #hooves > 0 then
		ctx.sites[5] = hooves
	end
	if body then
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraChest", Vector3.new(0, 0.02 * H, -0.32 * L)) }
		-- Row 8: the wheel hub behind the shoulders, its local Y along the pet's right so the ring (which turns in
		-- its attachment's XZ plane) stands upright in the pet's long plane.
		local rot = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, Vector3.xAxis, Vector3.zAxis)
		d.hub = Kit.boneAttachment(ctx, body, "AuraQuiverHub", Vector3.new(0, 0.2 * H + 0.5 * ctx.R, 0.05 * L), rot)
		ctx.sites[11] = { d.hub }
	end
	if head then
		d.tips = {}
		for i, side in { -1, 1 } do
			d.tips[i] = Kit.boneAttachment(ctx, head, "AuraHornTip",
				Vector3.new(side * HORN_TIP.x * W, HORN_TIP.y * H, HORN_TIP.z * L))
		end
		ctx.sites[10] = d.tips
		d.brow = Kit.boneAttachment(ctx, head, "AuraBrow", Vector3.new(0, 0.06 * H, -0.2 * L))
	end
end

local function newCard(ctx, name, texture, size, adornee, colour, brightness)
	return Kit.card(ctx, { name = name, texture = texture, size = size, adornee = adornee, colour = colour,
		brightness = brightness or 1.4 })
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 7: the bowstring, two Beams meeting at the nock (a straight string at rest).
	if d.tips and #d.tips == 2 then
		local colours, opacity = ctx.colours(7)
		d.nock = ctx.attachment(d.head, "AuraNock", Vector3.zero)
		d.string = {}
		for i, tip in d.tips do
			local beam = Instance.new("Beam")
			beam.Name = "Aura07_Bowstring"
			beam.Attachment0, beam.Attachment1 = tip, d.nock
			beam.Texture = ctx.texture("TX.Thread")
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = 0.3 * H
			beam.TextureSpeed = 0
			beam.Color = ColorSequence.new(colours[1])
			beam.Width0, beam.Width1 = 0.014 * H, 0.014 * H
			beam.Segments = 10
			beam.FaceCamera = true
			beam.LightEmission, beam.LightInfluence = 1, 0
			beam.Transparency = NumberSequence.new(1 - opacity)
			beam.Parent = ctx.folder
			ctx.register(7, "beam", beam, { opacity = opacity })
			d.string[i] = beam
		end
	end

	-- Row 8: five arrowhead cards on the wheel.
	local row8 = ctx.layers[8]
	d.headSize = ctx.length(row8.size.value, row8.size.unit)
	d.wheelR = ctx.length(0.5, "R")
	d.arrows = {}
	local tex = ctx.texture("CU.ArrowHeads")
	for k = 1, 5 do
		local at = ctx.attachment(d.body or ctx.model.PrimaryPart, "AuraArrow", Vector3.zero)
		local card = newCard(ctx, "Aura08_ArrowHead", tex, d.headSize, at, Color3.new(1, 1, 1), 1.5)
		card.set((k - 1) * 12 + 5)
		d.arrows[k] = { at = at, card = card, shape = k - 1 }
	end
	d.ringClock = 0

	-- Row 9: the eye on the hood brow.
	if d.brow then
		local row = ctx.layers[9]
		local s = ctx.length(row.size.value, row.size.unit)
		local eye = ctx.texture("CU.EyeEmblem")
		d.eye = newCard(ctx, "Aura09_EyeEmblem", eye, s, d.brow, ctx.palette.accent, 1.6)
		d.glint = newCard(ctx, "Aura09_EyeGlint", eye, s, d.brow, ctx.palette.core, 2)
		d.eyeFrame, d.eyeClock = 0, 0
	end

	-- Beat pieces: the flare card at 1.6H, and the streak rain inside the print.
	d.flareAt = Kit.pivotAttachment(ctx, "AuraFlare", Vector3.new(0, FLARE_AT * H, 0))
	d.flare = newCard(ctx, "Aura08_EyeFlare", ctx.texture("CU.EyeFlare"), 0.7 * H, d.flareAt, ctx.palette.second, 1.8)
	d.flare.alpha(0)
	local rain = ctx.attachment(ctx.ground, "AuraRain", Vector3.new(0, 1.4 * H, 0))
	local s = ctx.emitter(8, "FB.Streak", rain)
	s.Name = "Aura08_StreakRain"
	s.Rate = 0
	s.Color = ColorSequence.new(ctx.palette.accent)
	s.Orientation = Enum.ParticleOrientation.VelocityParallel
	s.EmissionDirection = Enum.NormalId.Bottom
	s.Speed = NumberRange.new(1.6 * H, 2.0 * H)
	s.SpreadAngle = Vector2.new(0, 0)
	s.Acceleration = Vector3.zero
	s.Lifetime = NumberRange.new(0.5, 0.6)
	s.Size = NumberSequence.new(0.12 * H)
	s.Shape = Enum.ParticleEmitterShape.Box
	s.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	s.Rotation = NumberRange.new(0)
	d.rain, d.rainPart = s, nil
	-- The streaks fall inside the print: a flat carrier 1.4H up over the print (an attachment emits from a point).
	local disc = Instance.new("Part")
	disc.Name = "AuraRainDisc"
	disc.Transparency = 1
	disc.Anchored = true
	disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = false, false, false, false
	disc.Size = Vector3.new(1.4 * R, 0.05, 1.4 * R)
	disc.Parent = ctx.folder
	s.Parent = disc
	d.rainPart = disc
	rain:Destroy()
	d.streaksLeft = 0
end

local function stepEye(d, dt, open)
	if not d.eye then
		return
	end
	d.eyeClock += dt * EYE_FPS
	local steps = math.floor(d.eyeClock)
	d.eyeClock -= steps
	for _ = 1, steps do
		local f = d.eyeFrame
		if open then
			if f >= 24 then
				f = 0
			elseif f < 23 then
				f += 1
			end
		elseif f > 0 then
			f = if f < 24 then 24 elseif f < 31 then f + 1 else 0
		end
		d.eyeFrame = f
	end
	d.eye.set(d.eyeFrame)
	d.glint.set(32 + d.eyeFrame)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.loosed, d.burstAt = nil, nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 3 and not d.rainStarted then
		d.rainStarted = true
		d.streaksLeft = STREAKS
		d.streakDue = 0
	end
	if i ~= 3 then
		d.rainStarted = nil
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local live = f.visible ~= false
	local strength = f.strength or 1
	local pivot = ctx.model:GetPivot()
	local cam = workspace.CurrentCamera
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0

	-- Row 7: the string. The nock sits at the middle of the tips, humming 2 mm at 12 Hz; drawn back 0.15H in the
	-- anticipation and released at the peak.
	local draw = 0
	if stage == 1 then
		draw = Kit.smooth(p)
	elseif stage == 2 then
		draw = math.max(0, 1 - p * 8)
	end
	if d.nock and d.tips then
		local a, b = d.tips[1].WorldPosition, d.tips[2].WorldPosition
		local mid = (a + b) * 0.5
		local hum = math.sin(now * math.pi * 2 * 12) * WOBBLE
		local back = pivot.LookVector * -1
		d.nock.WorldPosition = mid + back * (DRAW * H * draw) + pivot.UpVector * hum
	end

	-- Row 8: the quiver wheel. Each card's position on the upright ring; the card turns outward on screen.
	d.ringClock += dt * (if f.quiet then 0.2 else 1)
	local hub = d.hub and d.hub.WorldCFrame or pivot
	for k, arrow in d.arrows do
		local ang = (k - 1) / 5 * math.pi * 2 + d.ringClock * math.pi * 2 / 6
		-- The ring turns in the hub's XZ plane (hub X = pet up, hub Z = pet back).
		local pos = hub:PointToWorldSpace(Vector3.new(math.cos(ang) * d.wheelR, 0, math.sin(ang) * d.wheelR))
		local outward = (pos - hub.Position)
		local alpha = 1
		if k == 1 and stage then
			-- The first arrowhead leaves the wheel and nocks, then looses straight up and bursts at 1.6H.
			local nockPos = d.nock and d.nock.WorldPosition or pos
			if stage == 1 then
				pos = pos:Lerp(nockPos, Kit.smooth(p))
				outward = pivot.UpVector
			elseif stage == 2 then
				local u = math.clamp((p - 0.05) / 0.35, 0, 1)
				local top = pivot.Position + pivot.UpVector * FLARE_AT * H
				pos = nockPos:Lerp(top, u * u)
				outward = pivot.UpVector
				alpha = 1 - math.clamp((p - 0.38) / 0.08, 0, 1)
				if u >= 1 and not d.loosed then
					d.loosed = true
					d.burstAt = now
				end
			else
				-- Decay: it grows back into its place on the wheel.
				alpha = Kit.smooth(p)
			end
		end
		arrow.at.WorldPosition = pos
		if cam then
			local s0 = cam.CFrame:PointToObjectSpace(pos)
			local s1 = cam.CFrame:PointToObjectSpace(pos + outward.Unit)
			local ang2 = math.atan2(s1.X - s0.X, s1.Y - s0.Y)
			for _, img in arrow.card.images do
				img.Rotation = math.deg(ang2)
			end
		end
		arrow.card.set(arrow.shape * 12 + math.floor(now * 8 + k * 2) % 12)
		arrow.card.alpha(if live then alpha * strength else 0)
	end

	-- Peak burst: the eye flare at 1.6H (held at its open frame in Reduced Effects, no flash).
	if d.flare then
		local shown = 0
		if d.burstAt then
			local t = now - d.burstAt
			local frame = math.clamp(math.floor(t / 0.8 * 64), 0, 63)
			if f.reduced then
				frame = 20
			end
			d.flare.set(frame)
			shown = if t < 0.85 then 1 else 0
		elseif f.reduced and stage == 2 then
			d.flare.set(20)
			shown = 1
		end
		d.flareAt.WorldPosition = pivot.Position + pivot.UpVector * FLARE_AT * H
		d.flare.alpha(if live then shown * strength else 0)
	end

	-- Decay: 20 accent streaks rain down inside the print.
	if d.rainPart then
		d.rainPart.CFrame = CFrame.new(ctx.ground.Position + Vector3.yAxis * 1.4 * H)
		if d.streaksLeft > 0 and live then
			d.streakDue = (d.streakDue or 0) - dt
			if d.streakDue <= 0 then
				d.streakDue += 1.5 / STREAKS
				d.streaksLeft -= 1
				if not f.reduced then
					Kit.emit(ctx, d.rain, 1)
				end
			end
		end
	end

	-- BT.Flash in second: the light takes the second colour through the peak (not in Reduced Effects).
	local light = ctx.items(12)[1]
	if light and light.instance then
		light.instance.Color = if stage == 2 and not f.reduced then ctx.palette.second else ctx.palette.main
	end

	-- Row 9: the eye opens at the peak and stays open through the decay.
	local open = stage == 2 and (d.loosed or f.reduced) or stage == 3
	stepEye(d, dt, open)
	if d.eye then
		d.eye.alpha(if live then strength * (if d.eyeFrame == 0 then 0.7 else 1) else 0)
		d.glint.alpha(if live then strength else 0)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in { d.eye, d.glint, d.flare } do
		if c then
			c.destroy()
		end
	end
	for _, a in d.arrows or {} do
		a.card.destroy()
	end
	table.clear(d)
end

return Sig
