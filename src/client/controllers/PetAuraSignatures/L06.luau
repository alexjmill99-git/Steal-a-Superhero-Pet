--!nonstrict
-- L06 Belltusk: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L06.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   CU.HammeredDisc is baked in its own brass and oxblood, so it plays white; one extra print (a fresh
--           dent and ripple) goes down each time the hooves shift, when the boar starts or stops
--   row 3   the Bloom over the shoulders
--   row 4   the leaf storm tumbles, flashing accent as each leaf turns
--   row 5   a leaf hangs in the curve of each tusk
--   row 6   the front leaf before the chest, below the face
--   row 7   the hood ring: five brass spikes on a 0.45R ring centred over the shoulders at 1.25H, turning once in
--           8 s, brass with an accent edge shell
--   rows 8, 9  the brass shoulder plate on the boar's left shoulder: every 3 s it is struck, a bright dent ring
--           leaves it and the oxblood enamel under it pulses
--   row 10  the light over the shoulders
-- Tier III has no beat. The shroud rows (11, 12) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local STRIKE = 3 -- seconds between strikes on the shoulder plate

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
	local H, L, W = ctx.H, ctx.L, ctx.W
	local lo, hi = Kit.bounds(ctx)
	local body, head = bone(ctx, "Body"), bone(ctx, "Head")
	local front = bone(ctx, "FrontL")
	local shoulderZ = if front then Kit.rest(ctx, front).Z else lo.Z * 0.2
	d.shoulderZ = shoulderZ

	-- Rows 3 and 10: over the shoulders.
	local shoulders = at(ctx, body, "AuraShoulders", Vector3.new(0, 0.72 * H, shoulderZ))
	ctx.sites[3] = { shoulders }
	ctx.sites[10] = { shoulders }

	-- Row 5: the curve of each tusk, either side of the snout.
	local snout = bone(ctx, "CastOrigin")
	local s = if snout then Kit.rest(ctx, snout) else Vector3.new(0, 0.55 * H, lo.Z)
	local tusks = {}
	for _, side in { -1, 1 } do
		table.insert(tusks, at(ctx, head, "AuraTusk", Vector3.new(side * 0.085 * W, s.Y - 0.02 * H, s.Z + 0.07 * L)))
	end
	ctx.sites[5] = tusks

	-- Row 6: before the chest, low enough to leave the face clear.
	ctx.sites[6] = { at(ctx, body, "AuraChestFront", Vector3.new(0, 0.42 * H, s.Z * 0.55)) }

	-- Row 7: the ring's centre on the floor under the shoulders; the row's 1.25H lift raises it.
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraHoodRing", Vector3.new(0, 0, shoulderZ)) }

	-- Rows 8 and 9: the shoulder plate on the left shoulder, facing out.
	local plate = at(ctx, body, "AuraPlate", Vector3.new(lo.X * 0.72, 0.66 * H, shoulderZ))
	ctx.sites[8] = { plate }
	ctx.sites[9] = { plate }
end

function Sig.build(ctx)
	local d = ctx.data
	local pal = ctx.palette

	-- Row 1: baked colour.
	d.prints = {}
	for _, item in ctx.items(1) do
		item.instance.Color = ColorSequence.new(Color3.new(1, 1, 1))
		item.instance.LightEmission = 0 -- additive light turned the baked brass white on grass
		table.insert(d.prints, item)
	end

	-- Row 4: tumbling leaf that flashes as it turns.
	local flash = ColorSequence.new({
		ColorSequenceKeypoint.new(0, pal.main),
		ColorSequenceKeypoint.new(0.22, pal.main),
		ColorSequenceKeypoint.new(0.3, pal.accent),
		ColorSequenceKeypoint.new(0.38, pal.main),
		ColorSequenceKeypoint.new(0.62, pal.main),
		ColorSequenceKeypoint.new(0.7, pal.accent),
		ColorSequenceKeypoint.new(0.78, pal.main),
		ColorSequenceKeypoint.new(1, pal.main),
	})
	for _, item in ctx.items(4) do
		item.instance.Color = flash
		item.instance.RotSpeed = NumberRange.new(-140, 140)
		item.instance.LightEmission = 0.5
	end
	-- Row 5: the leaves hang in the tusk curve, barely drifting.
	for _, item in ctx.items(5) do
		item.instance.Speed = NumberRange.new(0.01 * ctx.H, 0.04 * ctx.H)
		item.instance.RotSpeed = NumberRange.new(-40, 40)
	end

	-- Row 7: brass spikes, each with its accent edge shell.
	d.spikes = {}
	for _, item in ctx.items(7) do
		table.insert(d.spikes, item)
	end
	d.spikeEntry = ctx.mesh("MK.SpikeSingle")

	-- Row 8: the struck ring, one per strike, facing out of the plate.
	d.rings = {}
	for _, item in ctx.items(8) do
		local e = item.instance
		item.rate = 0
		item.mover = "MV.Lock" -- the strike is driven here
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Left
		e.Speed = NumberRange.new(0.01)
		e.SpreadAngle = Vector2.zero
		local size = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.35), NumberSequenceKeypoint.new(1, size) })
		table.insert(d.rings, item)
	end
	-- Row 9: the enamel glow under the plate.
	d.enamel = ctx.items(9)
	for _, item in d.enamel do
		item.enamelBase = item.opacity
	end
	d.nextStrike = nil
end

local function dressSpike(ctx, d, item)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Metal
	part.Reflectance = 0.08
	local entry = d.spikeEntry
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh("SpikeSingleOutline", entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		local k = part.Size.Y / entry.nativeSize.Y
		o.Name = "Aura07_SpikeEdge"
		o.Size = (entry.outlineNativeSize or entry.nativeSize) * k
		o.Color = ctx.palette.accent
		o.Material = Enum.Material.Neon
		o.Anchored, o.Massless = false, true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.CFrame = part.CFrame * CFrame.new((entry.outlineOffset or Vector3.zero) * k)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = part, o
		weld.Parent = o
		o.Parent = ctx.folder
		item.edge = o
	end)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Row 1: a fresh dent when the hooves shift.
	if d.wasMoving ~= nil and d.wasMoving ~= f.moving and f.visible ~= false then
		for _, item in d.prints or {} do
			if item.instance and item.instance.Parent then
				Kit.emit(ctx, item.instance, 1)
			end
		end
	end
	d.wasMoving = f.moving

	-- Row 7: dress each spike once it loads, and keep its edge shell's transparency with it.
	for _, item in d.spikes or {} do
		if item.instance and not item.dressed then
			dressSpike(ctx, d, item)
		end
		if item.edge and item.instance then
			item.edge.Transparency = math.max(item.instance.Transparency, 0.25)
		end
	end

	-- Rows 8 and 9: the strike.
	if not d.nextStrike then
		d.nextStrike = now + STRIKE * 0.4
	end
	if now >= d.nextStrike then
		d.nextStrike = now + STRIKE
		d.struckAt = now
		if f.visible ~= false and not f.penHeld then
			for _, item in d.rings or {} do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	local since = if d.struckAt then now - d.struckAt else STRIKE
	local pulse = math.exp(-since * 2.2) -- bright at the strike, fading through the 3 s
	for _, item in d.enamel or {} do
		item.opacity = (item.enamelBase or 1) * (0.35 + 0.65 * pulse)
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
