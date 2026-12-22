--!nonstrict
-- S39 Jadestance: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S39.md (rows arrive from PetAuraCatalog).
--
-- Tell: a jade aura that fills from the feet upward while the heron holds still.
-- Placed here:
--   row 1   GP.Swirl turns once every 6 s (the two reed-leaf commas chase round)
--   row 4   the jade column: FB.MistRise from a box 0.6R wide standing on the floor under the heron. It is ankle
--           high while the heron moves and fills to 1.3H over 4 s of standing still (MV.Fill), deep at the base,
--           main, then second as the mist rises
--   row 6   before the breast (ahead of the body bone, below the neck)
--   row 7   six MK.FeatherBlade reeds fanned 100 degrees behind the back (MV.Fan), their roots meeting at the back,
--           second at 50% with a deep spine down each blade
--   row 8   CU.EyeEmblem on the helm crest (the back of the crown): a closed eye line until the column is full,
--           then it opens, looks left and right while the heron stays still, and closes when the column drains.
--           The glint is a second card of the same sheet, tinted core
--   row 9   the wingtips (the wrists pushed out to the wing's edge; the rig's only "Tip" bone is the beak)
--   row 10  the light brightens from 0.3 to 0.7 as the column fills
-- No beat (tier III).
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [4] = true, [8] = true }

local FILL_TIME = 4 -- s of standing still to fill the column
local ANKLE = 0.08 -- H: the empty column's height
local TOP = 1.3 -- H: the full column's height
local EYE_FPS = 9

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
	if body then
		-- Row 6: before the breast.
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraBreast", Vector3.new(0, 0.1 * H, -0.3 * L)) }
		-- Row 7: the fan's hub on the back, oriented with the pivot so the fan turns about the pet's long axis
		-- (local Z points back, so the blades stand in the pet's cross-section plane, behind the body).
		local hub = Kit.boneAttachment(ctx, body, "AuraFanHub", Vector3.new(0, 0.04 * H, 0.12 * L))
		ctx.sites[7] = { hub }
		d.hub = hub
	end
	if head then
		-- Row 8: the helm crest at the back of the crown (the Head bone sits mid-neck on this rig, 1.7 studs
		-- below the crown).
		d.crest = Kit.boneAttachment(ctx, head, "AuraCrest", Vector3.new(0, 0.22 * H, -0.09 * L))
	end
	-- Row 9: the wingtips.
	local tips = {}
	for _, s in { "L", "R" } do
		local w = bone(ctx, "Wrist" .. s)
		if w then
			local side = if s == "L" then -1 else 1
			table.insert(tips, Kit.boneAttachment(ctx, w, "AuraWingtip", Vector3.new(side * 0.05 * W, -0.02 * H, 0.06 * L)))
		end
	end
	if #tips > 0 then
		ctx.sites[9] = tips
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 1: the swirl turns once every 6 s.
	for _, item in ctx.items(1) do
		if item.instance then
			item.instance.Rotation = NumberRange.new(0, 360)
			item.instance.RotSpeed = NumberRange.new(60)
		end
	end

	-- Row 4: the column. A carrier box under the heron, resized each frame as the column fills.
	local column = Instance.new("Part")
	column.Name = "Aura04_Column"
	column.Transparency = 1
	column.Anchored = true
	column.CanCollide, column.CanQuery, column.CanTouch, column.CastShadow = false, false, false, false
	column.Massless = true
	column.Size = Vector3.new(0.6 * R, ANKLE * H, 0.6 * R)
	column.Parent = ctx.folder
	d.column = column
	local row = ctx.layers[4]
	local e, opacity = ctx.emitter(4, nil, column)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, ctx.palette.deep),
		ColorSequenceKeypoint.new(0.5, ctx.palette.main),
		ColorSequenceKeypoint.new(1, ctx.palette.second),
	})
	-- Smooth and calm: a slow rise that grows a little, never fully opaque at the edges.
	e.Speed = NumberRange.new(0.04 * H, 0.09 * H)
	e.Acceleration = Vector3.zero
	e.SpreadAngle = Vector2.new(4, 4)
	e.RotSpeed = NumberRange.new(-12, 12)
	local size = ctx.length(row.size.value, row.size.unit)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.8), NumberSequenceKeypoint.new(1, size) })
	d.columnItem = ctx.register(4, "emitter", e, { rate = row.rate or 26, opacity = opacity, mover = "MV.Lock" })
	d.level = 0

	-- Row 7: the fan. Each blade's root meets the hub: radius = half the blade's length (0.9H long).
	local spineColour = ctx.palette.deep
	d.blades = {}
	for _, item in ctx.items(7) do
		item.state.radius = 0.45 * H
		table.insert(d.blades, item)
	end
	d.spineColour = spineColour

	-- Row 8: the eye emblem, a closed line until the column is full; the glint rides a second card.
	if d.crest then
		local eyeRow = ctx.layers[8]
		local s = ctx.length(eyeRow.size.value, eyeRow.size.unit)
		local tex = ctx.texture("CU.EyeEmblem")
		d.eye = Kit.card(ctx, { name = "Aura08_EyeEmblem", texture = tex, size = s, adornee = d.crest,
			colour = ctx.palette.accent, brightness = 1.6 })
		d.glint = Kit.card(ctx, { name = "Aura08_EyeGlint", texture = tex, size = s, adornee = d.crest,
			colour = ctx.palette.core, brightness = 2 })
		d.eyeFrame, d.eyeClock = 0, 0
	end

	-- Row 10: the light follows the column.
	d.light = ctx.items(10)[1]
end

-- The eye's pose: frames 0..31 (open 0-7, look left 8-15, look right 16-23, close 24-31).
local function stepEye(ctx, d, full, dt)
	if not d.eye then
		return
	end
	d.eyeClock += dt * EYE_FPS
	local steps = math.floor(d.eyeClock)
	d.eyeClock -= steps
	for _ = 1, steps do
		local f = d.eyeFrame
		if full then
			-- Open, then look left and right (ping-pong over the look frames) while the column stays full.
			if f >= 24 then
				f = 0
			elseif f < 23 and not d.back then
				f += 1
			else
				d.back = true
				f -= 1
				if f <= 7 then
					d.back = false
				end
			end
		elseif f > 0 then
			-- Close: from wherever it is, run the closing frames to the end, then rest closed.
			if f < 24 then
				f = 24
			elseif f < 31 then
				f += 1
			else
				f = 0
			end
			d.back = false
		end
		d.eyeFrame = f
	end
	d.eye.set(d.eyeFrame)
	d.glint.set(32 + d.eyeFrame)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pivot = ctx.model:GetPivot()
	local floorY = f.groundY or (pivot.Position.Y)

	-- Row 4: MV.Fill. Standing still fills over 4 s; moving or casting drains twice as fast.
	local still = not f.moving and not f.casting
	d.level = math.clamp(d.level + (if still then dt / FILL_TIME else -2 * dt / FILL_TIME), 0, 1)
	local level = Kit.smooth(d.level)
	local h = (ANKLE + (TOP - ANKLE) * level) * H
	if d.column then
		d.column.Size = Vector3.new(0.6 * ctx.R, h, 0.6 * ctx.R)
		local base = Vector3.new(pivot.Position.X, floorY, pivot.Position.Z)
		d.column.CFrame = CFrame.new(base + Vector3.yAxis * (h * 0.5)) * pivot.Rotation
	end

	-- Row 7: deep spines down each blade (thin rods that ride the blade's own frame).
	for _, item in d.blades or {} do
		local blade = item.instance
		if blade and not item.spine then
			local spine = Instance.new("Part")
			spine.Name = "Aura07_Spine"
			spine.Material = Enum.Material.SmoothPlastic
			spine.Color = d.spineColour
			spine.Anchored = true
			spine.CanCollide, spine.CanQuery, spine.CanTouch, spine.CastShadow = false, false, false, false
			spine.Massless = true
			spine.Size = Vector3.new(0.018 * H, 0.82 * blade.Size.Y, 0.018 * H)
			spine.Parent = ctx.folder
			item.spine = spine
			blade.Material = Enum.Material.SmoothPlastic
		end
		if item.spine and blade then
			item.spine.CFrame = blade.CFrame * CFrame.new(0, 0, -0.01 * H)
			item.spine.Transparency = 1 - (1 - blade.Transparency) * 1.2
		end
	end

	-- Row 8: the eye opens only when the column is full.
	local full = d.level >= 0.999 and still
	stepEye(ctx, d, full, dt)
	if d.eye then
		local live = f.visible ~= false
		local a = if live then (f.strength or 1) else 0
		d.eye.alpha(a * (if d.eyeFrame == 0 then 0.7 else 1))
		d.glint.alpha(a)
	end

	-- Row 10: the light brightens from 0.3 to 0.7 as the column fills.
	if d.light then
		d.light.brightness = 0.3 + 0.4 * level
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in { d.eye, d.glint } do
		if c then
			c.destroy()
		end
	end
	table.clear(d)
end

return Sig
