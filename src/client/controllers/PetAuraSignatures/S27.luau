--!nonstrict
-- S27 Deepcall: signature module for its tier IV aura (a 20-stud whale: the giant rules apply).
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S27.md (rows arrive from PetAuraCatalog).
--
-- Giant rules (design 4.4): no sprite or card over 9 studs, coverage made of more emitters along the body, every
-- cycle slowed by 30% (PetAura's r.slow), and the aura kept off the line from the camera to the avatar where it
-- can be (the breach rises on the whale's far side).
--   row 1   CU.SeaFloor as cards on the floor under the whale: four water tiles of 0.64R (7 studs) tile a patch about
--           14 studs across, looping the sheet's water rows; three silhouette cards (fish school, ray, serpent coil)
--           swim slow loops beneath the surface, each on its own row of the sheet
--   row 2   five Under emitters along the spine
--   row 3   three Bloom glows along the spine
--   row 4   six bubble streams, three along each flank
--   row 5   song rings leave the two flukes every 3 s
--   row 7   the blowhole plume: a SOFT.Cloud 1.5 s plume every 6 s, rising 0.4H. Its lobes ride one travelling body
--           (the soft system's locked mode, as S20's cloud), so the smoke moves rigidly with the whale. The field's
--           species tag is dropped (S27 has no migrated ability kit, which would otherwise suppress it)
--   row 8   eight fish of light circle the whale as a loose school, 9 s a lap. 0.5R from the centre is inside this
--           20-stud body, so the school's loop runs 0.2R outside the body's box (a recorded deviation)
--   row 9   sparkles at the lip and on both flukes
-- The 10 s beat: one silhouette grows to twice its size (1 s); CU.BreachArc rises beside the whale to about 0.5H and
-- dives back, the next shape of serpent, ray and fin each beat, and the silhouettes rotate their loops (1.6 s);
-- BT.RingOut in second spreads across the print (1.5 s). Reduced Effects holds the breach at its peak.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [1] = true }

local MAX = 9
local WATER_FPS = 8 / 1.3 -- the sheet's 32-frame water loop over 4 s, slowed 30%
local SHAPE_FPS = 8 / 1.3
local BREACH_FRAMES = { { 0, 20 }, { 21, 41 }, { 42, 63 } } -- serpent, ray, fin
local SCHOOL_PERIOD = 9 * 1.3

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx = (lo.X + hi.X) * 0.5
	d.lo, d.hi, d.cx = lo, hi, cx
	local body = bone(ctx, "Body")
	local bp = if body then Kit.rest(ctx, body) else Vector3.new(cx, 0.5 * H, 0)
	-- The spine runs from behind the head to the tail stock.
	local z0, z1 = lo.Z + 0.22 * ctx.L, hi.Z - 0.25 * ctx.L
	local function along(n, y, name)
		local list = {}
		for i = 1, n do
			local z = z0 + (z1 - z0) * (i - 0.5) / n
			table.insert(list, Kit.pivotAttachment(ctx, name, Vector3.new(cx, y, z)))
		end
		return list
	end
	ctx.sites[2] = along(5, bp.Y - 0.05 * H, "AuraSpineUnder")
	ctx.sites[3] = along(3, bp.Y + 0.05 * H, "AuraSpineGlow")
	-- Row 4: three along each flank.
	local flanks = {}
	for _, s in { -1, 1 } do
		for i = 1, 3 do
			local z = z0 + (z1 - z0) * (i - 0.5) / 3
			table.insert(flanks, Kit.pivotAttachment(ctx, "AuraFlank", Vector3.new(cx + s * 0.42 * ctx.W, bp.Y - 0.08 * H, z)))
		end
	end
	ctx.sites[4] = flanks
	-- Rows 5 and 9: the flukes; the lip at the front of the jaw.
	local fl, fr = bone(ctx, "FlukeL"), bone(ctx, "FlukeR")
	local flukes = {}
	for _, b in { fl, fr } do
		if b then
			local a = Kit.boneAttachment(ctx, b, "AuraFluke", Vector3.zero)
			-- Song rings travel back from the tail.
			a.WorldCFrame = CFrame.lookAt(a.WorldPosition, a.WorldPosition + ctx.model:GetPivot().LookVector * -1)
			table.insert(flukes, a)
		end
	end
	if #flukes > 0 then
		ctx.sites[5] = flukes
	end
	local jaw = bone(ctx, "Jaw")
	local lip
	if jaw then
		lip = Kit.boneAttachment(ctx, jaw, "AuraLip", Vector3.new(0.3 * ctx.W, 0.02 * H, -0.06 * ctx.L))
	end
	local sparks = {}
	if lip then
		table.insert(sparks, lip)
	end
	for _, a in flukes do
		table.insert(sparks, a)
	end
	if #sparks > 0 then
		ctx.sites[9] = sparks
	end
	-- Row 7: the blowhole.
	local hole = bone(ctx, "Blowhole")
	if hole then
		d.hole = hole
		ctx.sites[7] = { hole }
	end
end

local function flatCard(ctx, name, texture, size)
	local card = Kit.card(ctx, {
		name = name,
		texture = texture,
		size = size,
		surface = true,
		colour = Color3.new(1, 1, 1),
		brightness = 1,
	})
	card.plate.Name = name .. "Plate"
	return card
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local tex = ctx.texture("CU.SeaFloor")
	-- Row 1: water tiles and the shapes below.
	-- Nine overlapping 9-stud tiles (the giant cap) make one patch about the whale's size; their soft edges blend.
	local tile = MAX
	d.tiles = {}
	local i = 0
	for gx = -1, 1 do
		for gz = -1, 1 do
			i += 1
			local c = flatCard(ctx, "Aura01_SeaFloor", tex, tile)
			table.insert(d.tiles, { card = c, x = gx * 0.68 * tile, z = gz * 0.8 * tile, start = (i * 11) % 32, yaw = (i * 90) % 360, y = 0.03 + i * 0.004 })
		end
	end
	local shapeSize = math.min(MAX, 0.45 * R)
	d.shapes = {}
	for k = 1, 3 do
		local c = flatCard(ctx, "Aura01_SeaShape", tex, shapeSize)
		table.insert(d.shapes, {
			card = c,
			row = k - 1, -- 0 fish school, 1 ray, 2 serpent
			lap = 0.25 * R + 0.06 * R * k,
			period = (16 + 5 * k) * 1.3,
			dir = if k == 2 then -1 else 1,
			phase = k * 2.1,
			size = shapeSize,
		})
	end
	d.shapeTurn = 0
	-- Row 7: lock the plume's lobes to one travelling body (S20's method), sized for the 0.4H plume.
	for _, item in ctx.items(7) do
		local field = item.field
		if field then
			-- The flipbook player draws a field tagged with a species only once that species' abilities are migrated
			-- (AbilityKits.IsMigrated), and S27 has no ability kit yet, so its plume would never show. The plume is
			-- aura art, not an ability cast: drop the tag so only the AbilityOverhaul switch gates it.
			field.speciesId = nil
			field.cfg.rideCell = { 4, 8 }
			field.cfg.rideFill = 6
			local rider = { look = Vector3.zAxis, parts = {} }
			field.bodies[rider] = true
			for _, tok in item.lobes or {} do
				tok.body = rider
			end
		end
		-- The plume's timing and rise run as a mover on the blowhole site, so the framework places it from the
		-- bone in the same frame (a position set from this module's step would lag the whale by a frame).
		item.mover = "S27.Plume"
		item.state = item.state or {}
		d.plume = item
	end
	local every, life, H0 = 6 * 1.3, 1.5 * 1.3, H
	ctx.movers["S27.Plume"] = function(s, t, _dt, base)
		local u = (t % every) / life
		local rise = 0.4 * H0 * Kit.smooth(math.min(1, u * 1.4)) * 0.6
		local a = if u < 1 then math.min(1, u * 6) * math.min(1, (1 - u) * 3) else 0
		local up = if base then base:VectorToObjectSpace(Vector3.yAxis) else Vector3.yAxis
		return CFrame.new(up * rise), 1, a
	end
	-- Row 8: the school. The generic orbit is replaced: each fish rides its own attachment under the skin.
	d.fish = {}
	for i, item in ctx.items(8) do
		local a = ctx.attachment(ctx.model.PrimaryPart, "AuraFish", Vector3.zero)
		item.instance.Parent = a
		item.attach = nil
		item.mover = "MV.Lock"
		item.instance.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- baked second with an accent glint
		item.instance.Lifetime = NumberRange.new(1.2)
		item.instance.Speed = NumberRange.new(0)
		item.instance.Rotation = NumberRange.new(0)
		item.instance.RotSpeed = NumberRange.new(0)
		local j = (i * 0.618034) % 1
		table.insert(d.fish, { a = a, lead = (i - 1) * 0.035, dy = (j - 0.5) * 0.12 * H, dr = (((i * 0.381966) % 1) - 0.5) * 0.08 * R })
	end
	-- Row 5: song rings by bursts every 3 s.
	d.rings = ctx.items(5)
	for _, item in d.rings do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Front
		e.Speed = NumberRange.new(0.12 * H, 0.16 * H)
		e.Lifetime = NumberRange.new(1.6)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12 * H), NumberSequenceKeypoint.new(1, math.min(MAX, 0.3 * H)) })
		e.SpreadAngle = Vector2.new(0, 0)
		d.ringRate = (d.ringRate or 0) + item.rate
		item.rate = 0
	end
	d.ringDue = 1
	-- Breach card for the beat (upright, faces the camera).
	d.breachAt = Kit.pivotAttachment(ctx, "AuraBreach", Vector3.zero)
	d.breach = Kit.card(ctx, {
		name = "AuraBeatBreach",
		texture = ctx.texture("CU.BreachArc"),
		size = MAX,
		adornee = d.breachAt,
		colour = Color3.new(1, 1, 1),
		brightness = 1.2,
	})
	d.breach.alpha(0)
	d.breachNo = 0
	d.ring = ctx.ground:FindFirstChild("AuraRingOut", true)
	if d.ring then
		d.ring.Color = ColorSequence.new(ctx.palette.second)
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.grown = nil, 0, nil
		if d.breach then
			d.breach.alpha(0)
		end
		return
	end
	if i == 1 and not d.grown then
		d.breachNo += 1
		d.grown = d.shapes[(d.breachNo - 1) % 3 + 1]
		-- The breach rises on the whale's far side from the camera.
		local cam = workspace.CurrentCamera
		local pivot = ctx.model:GetPivot()
		local side = 1
		if cam then
			side = if (cam.CFrame.Position - pivot.Position):Dot(pivot.RightVector) > 0 then -1 else 1
		end
		d.breachSide = side
	end
	if i == 2 and d.stage ~= 2 then
		d.shapeTurn += 1 -- rotate the three shapes' loops
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.tiles then
		return
	end
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local shown = if f.visible then f.strength else 0
	local ground = ctx.ground.CFrame
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	-- Row 1: water tiles loop the water rows.
	for _, t in d.tiles do
		t.card.set((t.start + math.floor(now * WATER_FPS)) % 32)
		t.card.place(ground * CFrame.new(t.x, t.y, t.z) * CFrame.Angles(0, math.rad(t.yaw), 0) * flat)
		t.card.alpha(0.8 * shown)
	end
	-- Shapes swim slow loops under the surface.
	for k, s in d.shapes do
		local slotK = (k - 1 + d.shapeTurn) % 3 + 1
		local lap = d.shapes[slotK].lap
		local period = d.shapes[slotK].period
		local a = s.phase + s.dir * now * math.pi * 2 / period
		local x, z = math.cos(a) * lap, math.sin(a) * lap * 1.5
		local heading = math.atan2(-math.sin(a) * s.dir * 1.3, -math.cos(a) * s.dir * -1)
		local grow = 1
		if d.grown == s then
			if d.stage == 1 then
				grow = 1 + Kit.smooth(d.p)
			elseif d.stage == 2 then
				grow = 2
			elseif d.stage == 3 then
				grow = 2 - Kit.smooth(d.p)
			end
		end
		s.card.resize(math.min(MAX, s.size * grow))
		s.card.set(32 + s.row * 8 + math.floor(now * SHAPE_FPS + k * 3) % 8)
		s.card.place(ground * CFrame.new(x, 0.09, z) * CFrame.Angles(0, heading, 0) * flat)
		s.card.alpha(0.7 * shown)
	end
	local pivot = ctx.model:GetPivot()
	-- Row 7: between plumes the soft system leaves the last plume's smoke to play out where it stands (about 1 s).
	-- Keep that holder riding the whale in its last pose in the pet's frame, so the fading smoke never trails.
	local field = d.plume and d.plume.field
	if field then
		d.holdOff = d.holdOff or {}
		for body in field.bodies do
			for key, part in body.parts do
				local h = part and part.slot and part.slot.h
				local holder = h and h.holder
				if holder then
					if part.stamp == field.frame then
						d.holdOff[key] = pivot:ToObjectSpace(holder.CFrame)
					elseif d.holdOff[key] then
						holder.CFrame = pivot * d.holdOff[key]
					end
				end
			end
		end
	end
	-- Row 8: the school laps the whale 0.2R outside its box.
	local ax = (d.hi.X - d.lo.X) * 0.5 + 0.2 * R
	local az = (d.hi.Z - d.lo.Z) * 0.5 + 0.2 * R
	local cz = (d.hi.Z + d.lo.Z) * 0.5
	local y = 0.45 * H
	for _, fsh in d.fish do
		local a = (now / SCHOOL_PERIOD - fsh.lead) * math.pi * 2
		local wob = math.sin(now * 1.7 + fsh.lead * 40) * 0.03 * R
		local p = Vector3.new(d.cx + math.cos(a) * (ax + fsh.dr + wob), y + fsh.dy, cz + math.sin(a) * (az + fsh.dr))
		fsh.a.WorldPosition = pivot:PointToWorldSpace(p)
	end
	-- Row 5: song rings every 3 s.
	if f.visible and not f.penHeld then
		d.ringDue -= dt
		if d.ringDue <= 0 then
			d.ringDue += 3 * 1.3
			local n = math.max(1, math.floor(d.ringRate * 3 * 1.3 / math.max(1, #d.rings) * f.strength * f.density + 0.5))
			for _, item in d.rings do
				Kit.emit(ctx, item.instance, n)
			end
		end
	end
	-- The breach (beat peak).
	if d.stage == 2 and d.breach then
		local range = BREACH_FRAMES[(d.breachNo - 1) % 3 + 1]
		local p = if f.reduced then 0.45 else d.p
		d.breach.set(range[1] + math.floor(p * (range[2] - range[1]) + 0.5))
		d.breach.alpha(shown)
		-- Beside the whale on its far side, the card's waterline on the floor.
		local fy = ctx.ground.Position.Y
		local side = (d.breachSide or 1) * ((d.hi.X - d.lo.X) * 0.5 + 0.18 * R)
		local at = pivot:PointToWorldSpace(Vector3.new(d.cx + side, 0, (d.lo.Z + d.hi.Z) * 0.5))
		d.breachAt.WorldPosition = Vector3.new(at.X, fy + MAX * 0.5 - MAX * 0.06, at.Z)
	elseif d.breach and d.stage ~= 2 then
		d.breach.alpha(0)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, t in d.tiles or {} do
		t.card.destroy()
	end
	for _, s in d.shapes or {} do
		s.card.destroy()
	end
	if d.breach then
		d.breach.destroy()
	end
	table.clear(d)
end

return Sig
