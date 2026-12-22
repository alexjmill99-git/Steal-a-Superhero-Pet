--!nonstrict
-- S21 Cragfist: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S21.md (rows arrive from PetAuraCatalog).
--
-- One stress value runs the aura: it builds over 4 s toward breaking, then relaxes in 1 s (row 1's note), and
--   row 1   the GP.Crack lines brighten with it
--   row 5   the knuckle glows brighten with it (on the fore paws)
--   row 6   the stone slices show a main-colour edge as it rises (each slab's outline shell)
--   row 7   the crack embers come up from across the print, faster under strain
--   row 8   the light follows it, brightness 0.3 to 0.6
-- and places the rows the generic sites miss:
--   row 3   the bloom on the forearms
--   row 4   the dust falls from three points on the back and shoulders
--   row 5   the knuckles are the fore paws
--   row 6   one slice orbits each forearm at 0.35R over 3 s, the two in opposite phase (x2 is the row's total)
--   row 7   a flat box over the print, so embers rise from the cracks and not from one point
--   row 8   the light between the forelimbs
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local BUILD, RELAX = 4, 1 -- seconds

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local fore, paws = {}, {}
	for _, s in { "L", "R" } do
		local f = bone(ctx, "FrontLower" .. s)
		local p = bone(ctx, "FrontPaw" .. s)
		if f then
			table.insert(fore, f)
		end
		if p then
			table.insert(paws, p)
		end
	end
	if #fore > 0 then
		ctx.sites[3] = fore
		-- Row 6 orbits in the pet's horizontal plane, so its centres carry the pivot's axes, not the bone's.
		-- "x2 around each forelimb": the row's two slices, one per forelimb (the catalog's count is the total).
		local centres = {}
		for _, f in fore do
			table.insert(centres, Kit.boneAttachment(ctx, f, "AuraSlabOrbit", Vector3.zero))
		end
		ctx.sites[6] = centres
	end
	if #paws > 0 then
		ctx.sites[5] = paws
	end
	-- Row 4: the back's ridge and the two shoulders.
	local top = hi.Y
	local length = hi.Z - lo.Z
	ctx.sites[4] = {
		Kit.pivotAttachment(ctx, "AuraDustBack", Vector3.new(0, top - 0.08 * H, lo.Z + 0.55 * length)),
		Kit.pivotAttachment(ctx, "AuraDustShoulderL", Vector3.new(lo.X * 0.55, top - 0.2 * H, lo.Z + 0.35 * length)),
		Kit.pivotAttachment(ctx, "AuraDustShoulderR", Vector3.new(hi.X * 0.55, top - 0.2 * H, lo.Z + 0.35 * length)),
	}
	-- Row 8: between the forelimbs, at knuckle height.
	ctx.sites[8] = { Kit.pivotAttachment(ctx, "AuraLight", Vector3.new(0, 0.25 * H, lo.Z + 0.2 * length)) }
end

function Sig.build(ctx)
	local d = ctx.data
	local R = ctx.R
	d.prints = ctx.items(1)
	d.knuckles = ctx.items(5)
	d.slabs = ctx.items(6)
	d.lights = ctx.items(8)
	-- Row 6: one slice round each forearm, the two half a turn apart (opposite phase).
	for i, item in d.slabs do
		item.state.phase = (i - 1) * math.pi
		item.state.radius = 0.35 * R
		item.state.period = 3
	end
	-- Row 7: embers from a flat box over the print, under the ground carrier.
	local box = Instance.new("Part")
	box.Name = "AuraCrackBox"
	box.Size = Vector3.new(1.5 * R, 0.05, 1.5 * R)
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	ctx.own(box, ctx.ground)
	d.crackBox = box
	d.embers = {}
	for _, item in ctx.items(7) do
		local e = item.instance
		e.Parent = box
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(12, 12)
		e.Speed = NumberRange.new(0.15 * ctx.H, 0.35 * ctx.H)
		item.baseRate = item.rate
		table.insert(d.embers, item)
	end
end

local function dressSlab(ctx, item)
	item.dressed = true
	item.instance.Material = Enum.Material.Slate
	local entry = ctx.mesh("MK.SlabTorn")
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh("SlabTornOutline", entry.outlineMeshId, function(o)
		if not item.instance or not item.instance.Parent then
			o:Destroy()
			return
		end
		o.Name = "Aura06_SlabEdge"
		o.Color = ctx.palette.main
		o.Material = Enum.Material.Neon
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Transparency = 1
		o.Parent = ctx.folder
		item.edge = o
		item.edgeEntry = entry
	end)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Stress: 4 s build (eased in, so it races toward the break), 1 s relax.
	local t = now % (BUILD + RELAX)
	local s = if t < BUILD then (t / BUILD) ^ 1.6 else 1 - Kit.smooth((t - BUILD) / RELAX)
	d.stress = s
	if d.crackBox then
		d.crackBox.CFrame = ctx.ground.CFrame + Vector3.yAxis * 0.05
	end
	for _, item in d.prints or {} do
		item.beatBright = 0.55 + 1.1 * s
	end
	for _, item in d.knuckles or {} do
		item.beatBright = 0.35 + 1.3 * s
		item.beatSize = 0.75 + 0.45 * s
	end
	for _, item in d.embers or {} do
		item.rate = item.baseRate * (0.4 + 1.4 * s)
	end
	for _, item in d.lights or {} do
		item.brightness = 0.3 + 0.3 * s
	end
	for _, item in d.slabs or {} do
		local m = item.instance
		if m and not item.dressed then
			dressSlab(ctx, item)
		end
		local o = item.edge
		if m and o then
			local k = m.Size.Y / item.edgeEntry.nativeSize.Y
			o.Size = item.edgeEntry.outlineNativeSize * k
			o.CFrame = m.CFrame * CFrame.new(item.edgeEntry.outlineOffset * k)
			local shown = if m.Transparency >= 0.99 then 0 else (1 - m.Transparency)
			o.Transparency = 1 - math.clamp(shown * Kit.smooth((s - 0.35) / 0.5), 0, 1)
		end
	end
end

function Sig.destroy(ctx)
	for _, item in ctx.data.slabs or {} do
		if item.edge then
			item.edge:Destroy()
		end
	end
	table.clear(ctx.data)
end

return Sig
