--!nonstrict
-- L09 Bigtop: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L09.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   CU.CircusRing is one flat card on the ground carrier, stepping through its 6.4 s loop, so there is
--           exactly one wandering spotlight (overlapping prints would each carry their own). It is baked in colour
--           and plays white, and it is sized from the row's R times the pet's groundScale.
--   row 3   the Bloom over the back
--   row 4   the confetti falls from a footprint-sized box 1.1H up, locked to the seal
--   row 5   the star circles above the back; its centre stays under the sprawler's height cap so the framework
--           never has to clamp it into the head
--   row 6   a cold puff from the nose every 3 s
--   row 7   the light over the back
-- Tier I has no beat. The shroud rows (8, 9) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [1] = true } -- row 1 is the ground card below

local RING_LOOP = 6.4 -- seconds: the bake's loop
local PUFF_EVERY = 3

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function groundScale(ctx)
	local ok, Catalog = pcall(function()
		return require(game:GetService("ReplicatedStorage").Shared.Pets.PetAuraCatalog)
	end)
	local entry = ok and Catalog and Catalog.get and Catalog.get(ctx.id)
	return entry and entry.groundScale or 1
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local lo, hi = Kit.bounds(ctx)
	local body = bone(ctx, "Body")
	local backP = Vector3.new(0, 0.55 * H, (lo.Z + hi.Z) * 0.5 + 0.1 * (hi.Z - lo.Z))
	-- Rows 3 and 7: over the back, behind the raised head.
	local back = if body
		then Kit.boneAttachment(ctx, body, "AuraBack", backP - Kit.rest(ctx, body))
		else Kit.pivotAttachment(ctx, "AuraBack", backP)
	ctx.sites[3] = { back }
	ctx.sites[7] = { back }
	-- Row 5: the orbit centre above the back. The row's 1.1H lift is applied by the framework; the anchor sits low
	-- enough that the star's top stays under the sprawler cap (1.15H x 0.85).
	local cap = 1.15 * 0.85 * H
	local star = 0.35 * H
	local centreY = math.min(1.1 * H, cap - star * 0.55)
	ctx.sites[5] = { Kit.pivotAttachment(ctx, "AuraStarCentre", Vector3.new(0, centreY - 1.1 * H, backP.Z)) }
	d.starY = centreY
	-- Row 6: the nose.
	local nose = bone(ctx, "CastOrigin") or bone(ctx, "Head")
	if nose then
		ctx.sites[6] = { ctx.attachment(nose, "AuraNose", Vector3.zero) }
	end
	-- Row 4: the falling confetti's box, the footprint 1.1H up, welded to the skin.
	local skin = ctx.model.PrimaryPart
	local box = Instance.new("Part")
	box.Name = "AuraConfettiBox"
	box.Size = Vector3.new((hi.X - lo.X) * 0.9, 0.1, (hi.Z - lo.Z) * 0.9)
	box.Transparency = 1
	box.Anchored = false
	box.Massless = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.CFrame = ctx.model:GetPivot() * CFrame.new((lo.X + hi.X) * 0.5, 1.1 * H, (lo.Z + hi.Z) * 0.5)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, skin
	weld.Parent = box
	box.Parent = ctx.folder
	d.confettiBox = box
	ctx.sites[4] = { box }
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 1: the ring card, flat on the ground carrier (its surface faces +X, turned to face up).
	local row = ctx.layers[1]
	local size = ctx.length(row.size.value, row.size.unit) * groundScale(ctx)
	local card = Kit.card(ctx, {
		name = "Aura01_Ground",
		texture = ctx.texture("CU.CircusRing"),
		size = size,
		colour = Color3.new(1, 1, 1),
		surface = true,
		brightness = 1,
	})
	card.plate.Name = "Aura01_GroundPlate"
	d.ring = card
	d.ringSize = size
	-- Row 4: confetti falls from the box and tumbles.
	for _, item in ctx.items(4) do
		local e = item.instance
		-- The framework lifts a part site with an attachment; a box shape needs the part itself.
		if d.confettiBox then
			e.Parent = d.confettiBox
		end
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(0.12 * H, 0.22 * H)
		e.Acceleration = Vector3.new(0, -0.12 * H, 0)
		e.SpreadAngle = Vector2.new(20, 20)
		e.RotSpeed = NumberRange.new(-160, 160)
		e.Lifetime = NumberRange.new(2.0, 2.4)
		e.LightEmission = 0.2
	end
	-- Row 6: the nose puff is driven here, one every 3 s, drifting forward and up.
	d.puffs = {}
	for _, item in ctx.items(6) do
		item.rate = 0
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Front
		e.Speed = NumberRange.new(0.15 * H, 0.25 * H)
		e.SpreadAngle = Vector2.new(15, 15)
		e.Acceleration = Vector3.new(0, 0.05 * H, 0)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4 * H * 0.35), NumberSequenceKeypoint.new(1, 0.4 * H) })
		e.Lifetime = NumberRange.new(1.2, 1.5)
		table.insert(d.puffs, item)
	end
	-- Row 5: the star.
	d.stars = ctx.items(5)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Row 1: the ring follows the ground carrier, flat, stepping its loop.
	local ring = d.ring
	if ring then
		local g = ctx.ground.CFrame
		ring.place(g * CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.pi / 2))
		local frame = math.floor((now % RING_LOOP) / RING_LOOP * 64)
		ring.set(frame)
		local hover = (f.root and f.groundY) and (f.root.Position.Y - f.groundY) > 0.6 * ctx.H
		local a = (if f.visible == false then 0 else 0.92) * f.strength * (if hover then 0.5 else 1)
		ring.alpha(a)
	end
	-- Row 5: dress the star once loaded.
	for _, item in d.stars or {} do
		if item.instance and not item.dressed then
			item.dressed = true
			item.instance.Material = Enum.Material.Neon
		end
	end
	-- Row 6: the cold breath.
	if not d.nextPuff then
		d.nextPuff = now + 1
	end
	if now >= d.nextPuff then
		d.nextPuff = now + PUFF_EVERY
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.puffs do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.ring then
		d.ring.destroy()
	end
	table.clear(d)
end

return Sig
