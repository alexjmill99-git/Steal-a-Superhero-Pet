--!nonstrict
-- S46 Mendgill: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S46.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the tide print, the dome mist, the petals, the gill leaves, the light and the shroud.
-- This module places what they cannot:
--   row 1   CU.FrondRim: a second ground emitter beside GP.Tide on the same print (the row's 3/s shared), so coral
--           fronds sprout round the tide print's rim
--   row 3   one Bloom at the gills' centre (the generic "fins" family would put six glows on the six gill bones)
--   row 6   the chin leaves fall from under the chin (the rig has no jaw bone)
--   row 7   the double helix: two strands half a turn apart, three AK.BeadString strings end to end in each, on a
--           vertical helix of two turns round the body that they climb once in 8 s; main strand and second strand.
--           The reworked rig is 2.9 studs wide, so the sheet's 0.5R (0.93 studs) would sit inside the body: the
--           helix runs at 1.0R, just clear of the hide (a recorded deviation)
--   row 8   sparkles where the strands cross: on the helix axis at the strands' height, where they pass in front of
--           each other from any side
--   row 9   the light at the gills' centre
-- The 8 s beat: one gill frond brightens to core (0.6 s); it breaks off as a piece of light and drifts away while an
-- MK.BranchTree (0.6H, second) unfurls in its place with BT.RingOut (1.2 s); a main and pink pulse spreads across
-- the ground (1.5 s). Reduced Effects holds the unfurled tree without the light piece.
-- Everything is fixed in the pet's frame: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local CLIMB = 8 -- seconds for a strand to climb the helix once
local TURNS = 2
local HELIX_R = 1.0 -- R (sheet: 0.5R, see the header)

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local lo, hi = Kit.bounds(ctx)
	local cx = (lo.X + hi.X) * 0.5
	local head = bone(ctx, "Head")
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.5 * H, lo.Z + 0.2 * ctx.L)
	-- The gills' centre: the mean of the gill bones.
	local gills, sum = {}, Vector3.zero
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name:find("Gill") then
			table.insert(gills, b)
			sum += Kit.rest(ctx, b)
		end
	end
	local gc = if #gills > 0 then sum / #gills else hp + Vector3.new(0, 0.15 * H, 0)
	d.gills = gills
	local centre = if head
		then Kit.boneAttachment(ctx, head, "AuraGillCentre", gc - hp)
		else Kit.pivotAttachment(ctx, "AuraGillCentre", gc)
	ctx.sites[3] = { centre }
	ctx.sites[9] = { centre }
	-- Row 6: under the chin, a little ahead of the head bone.
	local chin = Vector3.new(hp.X, hp.Y - 0.18 * H, hp.Z - 0.12 * ctx.L)
	ctx.sites[6] = {
		if head then Kit.boneAttachment(ctx, head, "AuraChin", chin - hp) else Kit.pivotAttachment(ctx, "AuraChin", chin),
	}
	-- Row 7: the helix axis through the body's centre, from the floor to the cap.
	d.axis = Vector3.new(cx, 0, (lo.Z + hi.Z) * 0.5)
	d.y0, d.span = 0.12 * H, 1.05 * H
	-- Row 8: the crossing point rides the axis (moved each frame).
	d.cross = Kit.pivotAttachment(ctx, "AuraStrandCross", d.axis + Vector3.new(0, 0.5 * H, 0))
	ctx.sites[8] = { d.cross }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 1: fronds on the same print as the tide.
	local tide = ctx.items(1)[1]
	if tide then
		local row = ctx.layers[1]
		local share = (row.rate or 3) / 2
		tide.rate = share
		local e, opacity = ctx.emitter(1, "CU.FrondRim", ctx.ground:FindFirstChild("AuraGroundPoint"))
		e.Name = "Aura01_FrondRim"
		e.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- baked main to second
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.LockedToPart = true
		e.ZOffset = 0.05
		ctx.register(1, "emitter", e, { rate = share, opacity = opacity, mover = "MV.Ground" })
		e:Emit(1)
	end
	-- Row 7: strands.
	d.strings = ctx.items(7)
	local entry = ctx.mesh("AK.BeadString")
	d.len = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit)
	d.pivotOff = entry and entry.pivot or Vector3.zero
	local radius = HELIX_R * R
	local pathLen = math.sqrt((TURNS * 2 * math.pi * radius) ^ 2 + d.span ^ 2)
	d.step = d.len * 1.02 / pathLen -- one string length along the path, as a fraction of the climb
	d.radius = radius
	for i, item in d.strings do
		Kit.absolute(ctx, item)
		item.strand = if i <= 3 then 1 else 2
		item.slotIndex = (i - 1) % 3
	end
	d.second = ctx.palette.second
	-- Row 5: gill leaves, so the beat can brighten one.
	d.gillLeaves = ctx.items(5)
	-- Beat pieces: the branch tree, the light piece and the ground pulse.
	local tree = ctx.mesh("MK.BranchTree")
	if tree then
		ctx.withMesh("BranchTree", tree.meshId, function(m)
			m.Name = "AuraBeatBranch"
			m.Color = ctx.palette.second
			m.Material = Enum.Material.SmoothPlastic
			m.Transparency = 1
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Massless = true
			m.Parent = ctx.folder
			d.tree = m
			d.treeEntry = tree
		end)
	end
	local piece = Instance.new("Attachment")
	piece.Name = "AuraBeatPiece"
	ctx.own(piece, ctx.model.PrimaryPart)
	local pe = ctx.emitter(3, "FB.Glow", piece)
	pe.Name = "AuraBeatPiece"
	pe.Color = ColorSequence.new(ctx.palette.core)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22 * H), NumberSequenceKeypoint.new(1, 0.08 * H) })
	pe.Lifetime = NumberRange.new(1.2)
	pe.Speed = NumberRange.new(0.5 * H)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.Drag = 1
	pe.Rate = 0
	pe.ZOffset = 0.5
	pe.LightEmission = 1
	pe.Transparency = NumberSequence.new(0.1)
	d.piece, d.pieceEmitter = piece, pe
	d.ring = ctx.ground:FindFirstChild("AuraRingOut", true)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.gill, d.broke, d.pulsed = nil, 0, nil, nil, nil
		for _, item in d.gillLeaves or {} do
			item.beatRate = nil
			item.instance.Color = ColorSequence.new(ctx.palette.second)
		end
		if d.ring then
			d.ring.Color = ColorSequence.new(ctx.palette.core or ctx.palette.main)
		end
		return
	end
	if i == 1 and not d.gill and d.gills and #d.gills > 0 then
		d.beatNo = (d.beatNo or 0) + 1
		d.gill = d.gills[(d.beatNo * 5) % #d.gills + 1]
	end
	if i == 2 and not d.broke then
		d.broke = true
		if d.gill and not f.reduced then
			d.piece.WorldPosition = d.gill.WorldPosition
			Kit.emit(ctx, d.pieceEmitter, 1)
		end
	end
	if i == 3 and not d.pulsed then
		d.pulsed = true
		if d.ring then
			d.ring.Color = ColorSequence.new(ctx.palette.main, ctx.palette.pink or ctx.palette.main)
			Kit.emit(ctx, d.ring, 1)
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.strings then
		return
	end
	local H = ctx.H
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local pivot = ctx.model:GetPivot()
	local axis = pivot * CFrame.new(d.axis)
	-- Row 7: strands climb the helix.
	local phase = (now / (CLIMB * 1)) % 1
	local midY = {}
	for _, item in d.strings do
		if item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.SmoothPlastic
				if item.strand == 2 then
					item.instance.Color = d.second
				end
			end
			-- Each strand's three strings are spread a third of the climb apart, so both strands read top to bottom.
			local u = (phase - item.slotIndex / 3) % 1
			local a = u * math.pi * 2 * TURNS + (if item.strand == 2 then math.pi else 0)
			local y = d.y0 + u * d.span
			local pos = Vector3.new(math.cos(a) * d.radius, y, math.sin(a) * d.radius)
			local tangent = Vector3.new(
				-math.sin(a) * d.radius * math.pi * 2 * TURNS,
				d.span,
				math.cos(a) * d.radius * math.pi * 2 * TURNS
			).Unit
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local zAxis = radial:Cross(tangent).Unit
			local frame = CFrame.fromMatrix(pos, radial, tangent, zAxis)
			-- The mesh's middle sits on the path point; MeshPart CFrame is the box centre.
			local world = axis * frame
			item.state.place = world
			item.state.a = math.min(1, u * 8, (1 - u) * 8)
			if item.slotIndex == 1 then
				midY[item.strand] = y
			end
		end
	end
	-- Row 8: the crossing point on the axis between the two strands' middles.
	local cy = if midY[1] and midY[2] then (midY[1] + midY[2]) * 0.5 else d.y0 + d.span * 0.5
	d.cross.WorldPosition = axis:PointToWorldSpace(Vector3.new(0, cy, 0))

	-- Beat.
	if d.stage == 1 and d.gill then
		-- The chosen gill's leaves go core and quicken.
		for _, item in d.gillLeaves do
			local site = item.instance.Parent
			local on = site == d.gill or (site and site.Parent == d.gill)
			if on then
				item.instance.Color = ColorSequence.new(ctx.palette.core)
				item.beatRate = 1 + 2 * d.p
			end
		end
	end
	if d.tree and d.treeEntry then
		local grow = 0
		if d.stage == 2 then
			grow = if f.reduced then 1 else Kit.smooth(d.p / 0.6)
		elseif d.stage == 3 then
			grow = 1 - Kit.smooth((d.p - 0.4) / 0.6)
		end
		if grow > 0.01 and d.gill then
			local size = 0.6 * H * grow
			local at = d.gill.WorldPosition
			local up = (at - pivot:PointToWorldSpace(d.axis + Vector3.new(0, at.Y - pivot.Position.Y, 0)))
			up = (if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis) + Vector3.yAxis * 1.2
			local base = CFrame.lookAt(at, at + pivot.LookVector) -- placeholder orientation
			local yAxis = up.Unit
			local xAxis = yAxis:Cross(pivot.LookVector)
			xAxis = if xAxis.Magnitude > 1e-3 then xAxis.Unit else pivot.RightVector
			local zAxis = xAxis:Cross(yAxis).Unit
			base = CFrame.fromMatrix(at, xAxis, yAxis, zAxis)
			d.tree.Size = d.treeEntry.nativeSize * size
			d.tree.CFrame = base * CFrame.new(-d.treeEntry.pivot * size)
			d.tree.Transparency = 1 - 0.9 * f.strength
		else
			d.tree.Transparency = 1
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
