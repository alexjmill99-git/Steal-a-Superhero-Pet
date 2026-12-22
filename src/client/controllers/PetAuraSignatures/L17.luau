--!nonstrict
-- L17 Sunbastion: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L17.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   seven AK.Paver slabs in a ring at 0.9R on the ground carrier, lifted 0.05H, each tilted 6 degrees with
--           its outer edge up, bobbing 0.03H over 5 s, staggered. Sandstone in main with deep edges (the outline
--           shell). The glow print (row 2) shows in the gaps
--   row 5   the masonry dust falls from four points along the top of the shoulders and back, not inside the body
--   row 6   one dust point at each of the four feet
--   row 7   the chest dust sits low on the breast, under the head
--   row 8   four AK.Parapet blocks orbit the collar at 0.6R (above the horn, so they never cross the face), then
--           settle one after another into a curved battlement round the shoulders and back, hold, and part. Each
--           block lands with a FB.DustFall puff. Sandstone in main with the outline shell in second as mortar
--   row 9   the hinge glow at the horn base pulses over 2 s
--   row 10  the red pennant glints sit on the three wall joints, only while the wall stands
-- Tier III has no beat. Large class: every cycle runs 30% slower so the mass reads. The shroud rows are the
-- framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local REF_H = 8.373
local SLOW = 1.3
local ORBIT, SETTLE, HOLD, PART = 3 * SLOW, 1.0 * SLOW, 2.5 * SLOW, 1.0 * SLOW
local CYCLE = ORBIT + SETTLE + HOLD + PART
-- Reference rig points (pivot space).
local COLLAR = Vector3.new(0, 6.45, -0.6) -- the wall's centre: its base sits on the shoulders and back
local ORBIT_Y = 8.9 -- orbit height: over the horn tip (8.37)
local WALL_ANGLES = { -67.5, -22.5, 22.5, 67.5 } -- degrees round from straight back (+Z)
-- The settled wall: an arc of radius 3.0 round the middle of the back (pivot origin in x and z), each block's base on
-- the skin's top surface under it, sunk 0.2 studs so it rests on the hide. Surface heights read from the rest-pose
-- skin vertices of the 8.37-stud rework (12 Dec 2026): about 6.1 over the flanks at +/-67.5 and 6.4 behind at +/-22.5.
local WALL_RADIUS = 3.0
local WALL_BASE = { 5.9, 6.2, 6.2, 5.9 }
local DUST_POINTS = {
	Vector3.new(-2.4, 7.0, -0.6),
	Vector3.new(2.4, 7.0, -0.6),
	Vector3.new(-2.2, 6.5, 2.4),
	Vector3.new(2.2, 6.5, 2.4),
}
local CHEST = Vector3.new(0, 3.4, -2.6)
local HORN_BASE = Vector3.new(0, 6.5, -3.7)

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function onBone(ctx, b, name, p)
	return if b then Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b)) else Kit.pivotAttachment(ctx, name, p)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local k = ctx.H / REF_H
	d.k = k
	local body = bone(ctx, "Body")
	d.body = body
	-- Row 5.
	local dust = {}
	for i, p in DUST_POINTS do
		table.insert(dust, onBone(ctx, body, "AuraDust" .. i, p * k))
	end
	ctx.sites[5] = dust
	-- Row 6: the four feet, at the floor.
	local feet = {}
	for _, n in { "FrontFootL", "FrontFootR", "HindPawL", "HindPawR" } do
		local b = bone(ctx, n)
		if b then
			local rest = Kit.rest(ctx, b)
			table.insert(feet, Kit.boneAttachment(ctx, b, "AuraFoot", Vector3.new(0, -rest.Y + 0.05 * ctx.H, 0)))
		end
	end
	if #feet > 0 then
		ctx.sites[6] = feet
	end
	-- Rows 7 and 9.
	ctx.sites[7] = { onBone(ctx, body, "AuraChest", CHEST * k) }
	local head = bone(ctx, "Head")
	ctx.sites[9] = { onBone(ctx, head, "AuraHinge", HORN_BASE * k) }
	-- Rows 8 and 10: the wall, in the body's frame.
	d.collar = onBone(ctx, body, "AuraCollar", COLLAR * k)
	d.joints = {}
	local R = WALL_RADIUS * k
	for i = 1, 3 do
		local a = math.rad((WALL_ANGLES[i] + WALL_ANGLES[i + 1]) * 0.5)
		local base = (WALL_BASE[i] + WALL_BASE[i + 1]) * 0.5 * k
		local p = Vector3.new(math.sin(a) * R, base + 0.8 * 0.35 * ctx.H, math.cos(a) * R)
		table.insert(d.joints, onBone(ctx, body, "AuraJoint", p))
	end
	ctx.sites[10] = d.joints
	d.puffAt = {}
	for i = 1, 4 do
		d.puffAt[i] = ctx.attachment(ctx.model.PrimaryPart, "AuraPuff", Vector3.zero)
	end
end

local function dressStone(ctx, item, mortarKey)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Sandstone
	part.Reflectance = 0
	local entry = item.entry
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh(item.outlineName, entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = part.Name .. "Edge"
		o.Color = ctx.palette[mortarKey] or ctx.palette.main
		o.Material = Enum.Material.SmoothPlastic
		o.Anchored = false
		o.Massless = true
		o.CFrame = part.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = part, o
		w.Parent = o
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Parent = ctx.folder
		item.edge = o
	end)
end

function Sig.build(ctx)
	local d = ctx.data
	local paver, parapet = ctx.mesh("AK.Paver"), ctx.mesh("AK.Parapet")
	d.pavers = {}
	for i, item in ctx.items(1) do
		Kit.absolute(ctx, item)
		item.entry, item.outlineName = paver, "PaverOutline"
		item.index = i
		table.insert(d.pavers, item)
	end
	d.blocks = {}
	for i, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		item.entry, item.outlineName = parapet, "ParapetOutline"
		item.index = i
		table.insert(d.blocks, item)
	end
	-- Row 8's landing puffs: masonry dust shaped as the Body dust, fired in bursts.
	d.puffs = {}
	for i, at in d.puffAt do
		local e = ctx.emitter(5, "FB.DustFall", at)
		e.Name = "Aura08_Puff"
		e.Rate = 0
		e.Enabled = true
		e.Size = NumberSequence.new(0.15 * ctx.H)
		e.SpreadAngle = Vector2.new(60, 60)
		e.Speed = NumberRange.new(0.05 * ctx.H, 0.15 * ctx.H)
		d.puffs[i] = e
	end
	-- Row 9: the hinge pulse; row 10: glints only while the wall stands.
	d.hinge = ctx.items(9)
	d.glints = ctx.items(10)
	for _, item in d.glints do
		item.baseRate = item.rate
	end
end

-- The wall phase at time t: 0 in orbit, 1 standing; per block landing times are staggered through SETTLE.
local function blockPose(d, ctx, i, t, pivot, collarCF)
	local R = 0.6 * ctx.R
	local k = d.k
	local n = #d.blocks
	local c = t % CYCLE
	-- Orbit: the four go round the collar, evenly spaced, above the horn.
	local spin = (t / ORBIT) * math.pi * 2
	local oa = spin + (i - 1) / n * math.pi * 2
	local orbitPos = collarCF.Position
		+ pivot:VectorToWorldSpace(Vector3.new(math.sin(oa) * R, (ORBIT_Y - COLLAR.Y) * k, math.cos(oa) * R))
	local orbitCF = CFrame.lookAt(orbitPos, orbitPos + pivot:VectorToWorldSpace(Vector3.new(math.cos(oa), 0, -math.sin(oa))))
	-- The wall: block i at its angle round the back, facing out, its base on the shoulders.
	local wa = math.rad(WALL_ANGLES[i])
	local wr = WALL_RADIUS * k
	-- The seat rides the body: the collar attachment is on the Body bone, so offset from it in the pivot's axes.
	local seat = Vector3.new(math.sin(wa) * wr, WALL_BASE[i] * k, math.cos(wa) * wr) - COLLAR * k
	local wallPos = collarCF.Position + pivot:VectorToWorldSpace(seat)
	local outward = pivot:VectorToWorldSpace(Vector3.new(math.sin(wa), 0, math.cos(wa)))
	-- The parapet faces -Z: turn it so -Z points out.
	local wallCF = CFrame.lookAt(wallPos, wallPos - outward)
	local land = ORBIT + SETTLE * (i - 1) / n
	local landEnd = land + SETTLE / n * 1.6
	local w
	if c < land then
		w = 0
	elseif c < landEnd then
		w = Kit.smooth((c - land) / (landEnd - land))
	elseif c < ORBIT + SETTLE + HOLD then
		w = 1
	else
		w = 1 - Kit.smooth((c - ORBIT - SETTLE - HOLD) / PART)
	end
	return orbitCF:Lerp(wallCF, w), w, c >= landEnd and c - landEnd < 0.1
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pivot = Kit.frame(ctx)
	-- Row 1: the paver ring.
	local g = ctx.ground.CFrame
	local n = #d.pavers
	for i, item in d.pavers do
		if item.instance and not item.dressed then
			dressStone(ctx, item, "deep")
		end
		local a = (i - 1) / n * math.pi * 2
		local bob = math.sin(now * math.pi * 2 / (5 * SLOW) + (i - 1) * 0.9) * 0.03 * H
		-- The slab lies in XZ; its +X runs round the ring, its outer edge (+Z here) tilted up 6 degrees.
		item.state.place = g
			* CFrame.Angles(0, -a, 0)
			* CFrame.new(0, 0.05 * H + bob, 0.9 * R)
			* CFrame.Angles(math.rad(6), 0, 0)
		item.state.k = 1
		item.state.a = 1
		if item.edge and item.instance then
			item.edge.Size = item.instance.Size / item.entry.nativeSize * (item.entry.outlineNativeSize or item.entry.nativeSize)
			item.edge.Transparency = item.instance.Transparency
		end
	end
	-- Row 8: the battlement.
	local collarCF = d.collar.WorldCFrame
	local standing = 0
	for i, item in d.blocks do
		if item.instance and not item.dressed then
			dressStone(ctx, item, "second")
		end
		local cf, w, landed = blockPose(d, ctx, i, now, pivot, collarCF)
		-- The parapet's pivot is its base centre: place the base on the pose.
		local entry = item.entry
		local s = item.size
		local base = entry and entry.pivot or Vector3.new(0, -0.4, 0)
		local native = entry and entry.nativeSize or Vector3.new(1, 0.8, 0.32)
		item.state.place = cf * CFrame.new(0, -base.Y / native.Y * s.Y, 0)
		item.state.k = 1
		item.state.a = 1
		standing += w
		if item.edge and item.instance then
			item.edge.Size = item.instance.Size / item.entry.nativeSize * (item.entry.outlineNativeSize or item.entry.nativeSize)
			item.edge.Transparency = math.max(item.instance.Transparency, 0.1)
		end
		if landed and not item.puffed and f.visible ~= false and not f.quiet then
			item.puffed = true
			local at = d.puffAt[i]
			at.WorldPosition = cf.Position
			local e = d.puffs[i]
			if e then
				task.defer(function()
					if e.Parent then
						Kit.emit(ctx, e, 3)
					end
				end)
			end
		elseif not landed then
			item.puffed = false
		end
	end
	-- Row 10: glints while the wall stands.
	local wall = standing / math.max(1, #d.blocks)
	for _, item in d.glints do
		item.rate = if wall > 0.95 then item.baseRate else 0
	end
	-- Row 9: the hinge pulse, 2 s (slowed with the mass).
	local pulse = 0.75 + 0.5 * (0.5 + 0.5 * math.sin(now * math.pi * 2 / (2 * SLOW)))
	for _, item in d.hinge do
		item.beatBright = pulse
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
