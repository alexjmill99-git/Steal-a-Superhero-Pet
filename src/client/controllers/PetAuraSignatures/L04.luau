--!nonstrict
-- L04 Ashbell: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L04.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 3   the Bloom behind the back at transparency 0.8
--   row 4   the ash rises from the whole footprint (a box as wide and long as the toad, low on the floor), 0.9H
--           in its life, dull main flecks that flicker accent, not fire
--   row 5   CU.AshFoam from a strip above the back: each flake swells into a bubble and pops as it rises
--   row 6   one broken ember ring round each cheek pouch, facing out to the side and swelling with a 2.4 s breath
--   row 7   the light under the belly, close to the floor, so it lights the toad from below
-- Tier I has no beat. The shroud rows (8, 9) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local BREATH = 2.4 -- seconds
local FOAM_LIFE = 1.6 -- seconds, the CU.AshFoam bake's length

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

-- A carrier box welded to the skin at a pivot-space centre, for emitters that spawn from a volume.
local function carrier(ctx, name: string, centre: Vector3, size: Vector3)
	local skin = ctx.model.PrimaryPart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = false
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.CFrame = ctx.model:GetPivot() * CFrame.new(centre)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = p, skin
	weld.Parent = p
	p.Parent = ctx.folder
	return p
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.lo, d.hi = lo, hi

	-- Row 4: the whole footprint, low on the floor.
	d.foot = carrier(ctx, "AuraCarrierFootprint", Vector3.new(cx, 0.12 * H, cz), Vector3.new(0.95 * W, 0.24 * H, 0.95 * L))
	ctx.sites[4] = { d.foot }

	-- Row 5: a strip over the back, behind the head.
	local body = bone(ctx, "Body")
	local back = if body then Kit.rest(ctx, body) else Vector3.new(cx, 0.5 * H, cz)
	d.backStrip = carrier(
		ctx,
		"AuraCarrierBack",
		Vector3.new(back.X, 0.7 * H, back.Z + 0.12 * L),
		Vector3.new(0.45 * W, 0.08 * H, 0.4 * L)
	)
	ctx.sites[5] = { d.backStrip }

	-- Row 6: the cheek pouches, the two sides of the pale throat sac (measured on the live rig: about 3.2 studs up,
	-- 1.2 out and 0.45 in front of the head bone, which sits at the crown).
	local head = bone(ctx, "Head")
	if head then
		local pouches = {}
		for _, side in { -1, 1 } do
			local a = Kit.boneAttachment(ctx, head, "AuraPouch", Vector3.new(side * 0.2 * W, -0.34 * H, -0.07 * L))
			a:SetAttribute("Side", side)
			table.insert(pouches, a)
		end
		ctx.sites[6] = pouches
	end

	-- Row 7: under the belly, near the floor.
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraBelly", Vector3.new(cx, 0.06 * H, cz)) }
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette

	-- Row 3: transparency 0.8.
	for _, item in ctx.items(3) do
		item.opacity = 0.2
	end

	-- Row 4: ash, not fire. A dull rise of 0.9H over the ember's 1.6 s life, main flecks that flicker accent.
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Speed = NumberRange.new(0.45 * H, 0.65 * H)
		e.Acceleration = Vector3.zero
		e.Drag = 0
		e.SpreadAngle = Vector2.new(12, 12)
		e.LightEmission = 0.15
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pal.main),
			ColorSequenceKeypoint.new(0.18, pal.accent),
			ColorSequenceKeypoint.new(0.3, pal.main),
			ColorSequenceKeypoint.new(0.55, pal.accent),
			ColorSequenceKeypoint.new(0.68, pal.main),
			ColorSequenceKeypoint.new(1, pal.main),
		})
	end

	-- Row 5: the foam flakes drift up slowly from the back strip, one bake life each.
	for _, item in ctx.items(5) do
		local e = item.instance
		e.Lifetime = NumberRange.new(FOAM_LIFE)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.12 * H, 0.22 * H)
		e.SpreadAngle = Vector2.new(15, 15)
		e.Rotation = NumberRange.new(-20, 20)
		e.RotSpeed = NumberRange.new(-15, 15)
		e.LightEmission = 0.4
	end

	-- Row 6: each ring faces out of its pouch.
	d.rings = {}
	for _, item in ctx.items(6) do
		local e = item.instance
		local side = e.Parent:GetAttribute("Side") or 1
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right
		e.Speed = NumberRange.new(0.01)
		e.SpreadAngle = Vector2.zero
		e.Rotation = NumberRange.new(0, 360)
		e.LightEmission = 0.8
		table.insert(d.rings, item)
	end
	d.ringSize = ctx.length(ctx.layers[6].size.value, ctx.layers[6].size.unit)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Row 6: the pouches swell with the breath.
	local breath = 0.5 - 0.5 * math.cos(now * math.pi * 2 / BREATH)
	local s = d.ringSize * (0.82 + 0.36 * breath)
	for _, item in d.rings or {} do
		local e = item.instance
		if e and e.Parent then
			if not item.lastSize or math.abs(item.lastSize - s) > 0.01 then
				item.lastSize = s
				e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.85), NumberSequenceKeypoint.new(1, s) })
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
