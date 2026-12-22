--!nonstrict
-- L15 Sunstreak: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L15.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   GP.Brush redraws as one stroke every 5 s: one print per 5 s, living the 5 s, so a single circle draws
--           itself, holds and fades as the next begins
--   row 5   two AK.Ribbon blades, one beside each foreleg, rising forward from the paw like a drawn sword. They
--           alternate sides: each draws out from the paw in 0.3 s, holds 1.5 s and fades in 0.6 s. A MeshPart takes
--           one colour, so the main-to-second run along the length is carried by a Beam laid along each ribbon
--           (main at the paw to second at the point), over the ribbon in main
--   row 6   the leaves drift sideways at 0.5H, out to either flank
--   row 7   one hairline on each ear tassel slides down it over 2 s
-- Tier I has no beat. The shroud rows (9, 10) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local REF_H = 6.599
local BRUSH_EVERY = 5
local DRAW, HOLD, FADE = 0.3, 1.5, 0.6
local SIDE_CYCLE = 2 * (DRAW + HOLD + FADE) -- each side draws once per cycle; the two sides alternate
-- Blade path on the reference rig (pivot space, x for the left side; the right mirrors).
local BLADE_FROM = Vector3.new(1.2, 0.75, -0.35)
local BLADE_TO = Vector3.new(1.55, 2.45, -3.7) -- the point stays under the chin, clear of the face
local TASSEL_UP = 1.45 -- studs above the ear bone to the tassel tip, on the reference rig

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local k = ctx.H / REF_H
	d.k = k
	-- Row 6: the body centre at 0.5H.
	local lo, hi = Kit.bounds(ctx)
	local c = (lo + hi) * 0.5
	local body = bone(ctx, "Body")
	local at = Vector3.new(c.X, 0.5 * ctx.H, c.Z)
	ctx.sites[6] = {
		if body then Kit.boneAttachment(ctx, body, "AuraLeaf", at - Kit.rest(ctx, body)) else Kit.pivotAttachment(ctx, "AuraLeaf", at),
	}
	-- Row 7: the tassel tips.
	local tips = {}
	for _, n in { "EarL", "EarR" } do
		local ear = bone(ctx, n)
		if ear then
			table.insert(tips, Kit.boneAttachment(ctx, ear, "AuraTassel", Vector3.new(0, TASSEL_UP * k, 0)))
		end
	end
	if #tips > 0 then
		ctx.sites[7] = tips
	end
	-- Row 5: the blade roots, riding each foreleg's upper bone.
	d.blades = {}
	for i, side in { -1, 1 } do
		local leg = bone(ctx, if side < 0 then "FrontL" else "FrontR")
		local from = Vector3.new(side * BLADE_FROM.X, BLADE_FROM.Y, BLADE_FROM.Z) * k
		local to = Vector3.new(side * BLADE_TO.X, BLADE_TO.Y, BLADE_TO.Z) * k
		local a0 = if leg
			then Kit.boneAttachment(ctx, leg, "AuraBladeRoot", from - Kit.rest(ctx, leg))
			else Kit.pivotAttachment(ctx, "AuraBladeRoot", from)
		d.blades[i] = { side = side, root = a0, from = from, to = to, offset = (i - 1) * (DRAW + HOLD + FADE) }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 1: one stroke per 5 s.
	d.brush = {}
	for _, item in ctx.items(1) do
		item.rate = 0
		item.instance.Lifetime = NumberRange.new(BRUSH_EVERY)
		item.instance:Clear()
		table.insert(d.brush, item)
	end
	-- Row 5: the ribbons and their gradient beams.
	local colours = ctx.colours(5)
	local main, second = colours[1], colours[2] or colours[1]
	for i, item in ctx.items(5) do
		Kit.absolute(ctx, item)
		local blade = d.blades[(i - 1) % #d.blades + 1]
		blade.item = item
		item.native = item.size
		local a1 = ctx.attachment(ctx.model.PrimaryPart, "AuraBladeA", Vector3.zero)
		local a2 = ctx.attachment(ctx.model.PrimaryPart, "AuraBladeB", Vector3.zero)
		local beam = Instance.new("Beam")
		beam.Name = "Aura05_BladeGlaze"
		beam.Attachment0, beam.Attachment1 = a1, a2
		beam.Color = ColorSequence.new(main, second)
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.FaceCamera = true
		beam.Segments = 12
		beam.Texture = ""
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = ctx.folder
		blade.beam, blade.a1, blade.a2 = beam, a1, a2
	end
	-- Row 6: leaves drift out to the flanks, slowly, settling a little.
	for _, item in ctx.items(6) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Right
		e.SpreadAngle = Vector2.new(15, 180)
		e.Speed = NumberRange.new(0.35 * H / 6, 0.7 * H / 6)
		e.Acceleration = Vector3.new(0, -0.04 * H, 0)
		e.RotSpeed = NumberRange.new(-60, 60)
	end
	-- Row 7: each hairline slides down its tassel over 2 s.
	for _, item in ctx.items(7) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Lifetime = NumberRange.new(2)
		e.Speed = NumberRange.new(TASSEL_UP * d.k / 2)
		e.SpreadAngle = Vector2.new(0, 0)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Acceleration = Vector3.zero
	end
end

-- Draw (0..1 of the length), alpha.
local function bladePhase(t)
	if t < DRAW then
		return Kit.smooth(t / DRAW), 1
	elseif t < DRAW + HOLD then
		return 1, 1
	elseif t < DRAW + HOLD + FADE then
		return 1, 1 - Kit.smooth((t - DRAW - HOLD) / FADE)
	end
	return 0, 0
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Row 1.
	if not d.nextBrush then
		d.nextBrush = now + 0.3
	end
	if now >= d.nextBrush then
		d.nextBrush = now + BRUSH_EVERY
		if f.visible ~= false then
			for _, item in d.brush do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	-- Row 5.
	local pivot = Kit.frame(ctx)
	local entry = ctx.mesh("AK.Ribbon")
	for _, blade in d.blades do
		local item = blade.item
		if not item then
			continue
		end
		local part = item.instance
		if part and not item.dressed then
			item.dressed = true
			part.Material = Enum.Material.Neon
		end
		local t = (now - blade.offset) % SIDE_CYCLE
		local draw, a = bladePhase(t)
		local root = blade.root.WorldPosition
		local dir = pivot:VectorToWorldSpace(blade.to - blade.from)
		local length = 0.6 * ctx.H -- the sheet's 0.6H blade, laid along the path
		local along = dir.Unit
		local out = pivot:VectorToWorldSpace(Vector3.new(blade.side, 0, 0))
		-- The ribbon's length runs along +Y from its start; its width faces out from the leg.
		local zAxis = out:Cross(along).Unit
		local xAxis = along:Cross(zAxis).Unit
		local base = CFrame.fromMatrix(root, xAxis, along, zAxis)
		local grown = math.max(draw, 0.02)
		local native = item.native
		local size = Vector3.new(native.X, length * grown, native.Z)
		if (item.size - size).Magnitude > 1e-3 then
			item.size = size
			item.shownScale = -1
		end
		local pv = entry and entry.pivot or Vector3.new(-0.021, -0.499, 0)
		local nv = entry and entry.nativeSize or Vector3.new(0.241, 1, 0.199)
		item.state.place = base * CFrame.new(-pv.X / nv.X * size.X, -pv.Y / nv.Y * size.Y, -pv.Z / nv.Z * size.Z)
		item.state.k = 1
		item.state.a = if draw > 0.02 then a * 0.75 else 0
		-- The glaze: main at the paw to second at the point, drawn with the ribbon. The ribbon bows toward +X.
		local shown = f.visible ~= false and draw > 0.02
		blade.a1.WorldPosition = root
		blade.a2.WorldPosition = root + along * length * grown
		blade.beam.Width0 = native.X * 0.7
		blade.beam.Width1 = native.X * 0.35
		blade.beam.CurveSize0 = 0.12 * length * grown
		blade.beam.CurveSize1 = -0.05 * length * grown
		blade.beam.Transparency = NumberSequence.new(if shown then 1 - 0.9 * a * f.strength else 1)
		blade.beam.Enabled = shown
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
