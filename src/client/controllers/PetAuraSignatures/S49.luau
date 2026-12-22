--!nonstrict
-- S49 Wrathjaw: signature module for its tier V aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S49.md (rows arrive from PetAuraCatalog).
--
-- The rage meter. The sheet scales the whole aura with rage and cycles it from empty to full over the 12 s beat
-- period in a pen. The pet has no rage value of its own, so the same cycle runs everywhere: rage climbs from calm to
-- full between beats (a little faster while the hippo moves), holds full through the anticipation, snaps at the
-- peak and deflates to calm through the decay. Everything below reads it:
--   row 1   CU.MudCrater on a flat card under the pet; its 64 frames run calm to full, and the card shows the frame
--           for the current rage, so the cracks widen and close with the meter
--   row 2   five AK.Paver slabs round the feet; they hop 0.2H at the snap
--   row 4   the Bloom turns from purple at calm to main at full rage
--   row 5   steam jets from the nostrils and ears, a pair at a time, 0.6 s apart at calm and faster with rage
--   row 6   CU.VeinPulse on both flanks and shoulders: a heartbeat of two pulses 0.2 s apart every 1.2 s (doubled
--           in the anticipation), purple at calm to main at full rage
--   row 7   steam at all four feet (the generic "feet" family finds only the front feet on this rig)
--   row 9   the ghost jaws: two AK.JawArc round the head, hinged behind it, gaping 20 degrees at calm to 70 at full
--           rage, second at 50% with a core edge shell (the tusks read in core); they snap shut at the peak
--   row 10  the eye glows sit on the eyes and brighten with rage
--   row 11  the embers orbit level round the head
--   row 12  the light pulses with the veins, 0.4 to 0.8
-- The beat: BT.RingOut in second to 1.5R, 20 steam puffs at once and the slab hop at the snap.
-- Everything is placed in the pet's frame each frame: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [1] = true }

local GAPE_CALM, GAPE_FULL = 20, 70
local PULSE_EVERY, PULSE_GAP = 1.2, 0.2
local VEIN_LIFE = 0.7
local JET_CALM, JET_FULL = 0.6, 0.35
local HOP = 0.2 -- H
local HOP_TIME = 0.55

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
	local head = bone(ctx, "Head")
	local snout = bone(ctx, "FaceJaw") or bone(ctx, "CastOrigin")
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.7 * H, lo.Z + 0.3 * ctx.L)
	local sp = if snout then Kit.rest(ctx, snout) else Vector3.new(cx, 0.62 * H, lo.Z + 0.05 * ctx.L)
	d.head = head
	local function onHead(name, p)
		if head then
			return Kit.boneAttachment(ctx, head, name, p - hp)
		end
		return Kit.pivotAttachment(ctx, name, p)
	end
	-- Row 5: nostrils on top of the snout tip, ears behind the eyes on the crown.
	local nostrils, ears = {}, {}
	for _, s in { -1, 1 } do
		table.insert(nostrils, onHead("AuraNostril", Vector3.new(sp.X + s * 0.07 * ctx.W, sp.Y + 0.08 * H, sp.Z + 0.05 * ctx.L)))
		table.insert(ears, onHead("AuraEar", Vector3.new(hp.X + s * 0.13 * ctx.W, hp.Y + 0.17 * H, hp.Z + 0.04 * ctx.L)))
	end
	for _, a in nostrils do
		a.WorldCFrame = CFrame.lookAt(a.WorldPosition, a.WorldPosition + ctx.model:GetPivot().LookVector + Vector3.yAxis * 0.8)
	end
	d.nostrils, d.ears = nostrils, ears
	ctx.sites[5] = { nostrils[1], ears[1], nostrils[2], ears[2] }
	-- Row 6: two flanks and two shoulders, just outside the hide.
	local veins = {}
	for _, s in { -1, 1 } do
		table.insert(veins, Kit.pivotAttachment(ctx, "AuraVeinFlank", Vector3.new(cx + s * 0.47 * ctx.W, 0.5 * H, 0.12 * ctx.L)))
		table.insert(veins, Kit.pivotAttachment(ctx, "AuraVeinShoulder", Vector3.new(cx + s * 0.42 * ctx.W, 0.62 * H, -0.12 * ctx.L)))
	end
	ctx.sites[6] = veins
	-- Row 7: four feet on the floor.
	local feet = {}
	for _, n in { "FrontFootL", "FrontFootR", "HindPawL", "HindPawR" } do
		local b = bone(ctx, n)
		if b then
			local p = Kit.rest(ctx, b)
			table.insert(feet, Kit.boneAttachment(ctx, b, "AuraFoot", Vector3.new(0, -p.Y + 0.03 * H, 0)))
		end
	end
	if #feet > 0 then
		ctx.sites[7] = feet
	end
	-- Row 2: five slabs round the feet, on the ground carrier (it sits at the pivot and yaws with the pet).
	local slabs = {}
	for i = 1, 5 do
		local a = (i - 1) / 5 * math.pi * 2 + 0.4 + 0.35 * math.sin(i * 2.3)
		local radius = R * (0.72 + 0.18 * ((i * 0.618034) % 1))
		local s = ctx.attachment(ctx.ground, "AuraSlab", Vector3.new(math.cos(a) * radius, 0.0, math.sin(a) * radius))
		s.Orientation = Vector3.new(4 * math.sin(i * 1.3), (i * 67) % 360, 5 * math.cos(i * 1.9))
		slabs[i] = s
	end
	ctx.sites[2] = slabs
	-- Row 9: the jaws' hinge behind the head at mouth height; the chin reaches past the snout.
	d.hinge = Vector3.new(hp.X, (hp.Y + sp.Y) * 0.5 - 0.02 * H, hp.Z + 0.12 * ctx.L)
	-- Row 10: the eyes, high on the head in front of the ears.
	local eyes = {}
	for _, s in { -1, 1 } do
		table.insert(eyes, onHead("AuraEye", Vector3.new(hp.X + s * 0.1 * ctx.W, hp.Y + 0.1 * H, hp.Z - 0.08 * ctx.L)))
	end
	ctx.sites[10] = eyes
	-- Row 11: a level frame at the head for the orbit; row 12 the light on the head.
	local level = onHead("AuraHeadLevel", hp + Vector3.new(0, 0.05 * H, 0))
	level.WorldCFrame = ctx.model:GetPivot().Rotation + level.WorldPosition
	ctx.sites[11] = { level }
	ctx.sites[12] = { level }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	d.rage, d.stage, d.p = 0.3, nil, 0
	-- Row 1: the crater card.
	local size = math.min(9, ctx.length(ctx.layers[1].size.value, ctx.layers[1].size.unit))
	d.crater = Kit.card(ctx, {
		name = "Aura01_MudCrater",
		texture = ctx.texture("CU.MudCrater"),
		size = size,
		surface = true,
		colour = Color3.new(1, 1, 1),
		brightness = 1,
	})
	d.crater.plate.Name = "Aura01_MudCraterPlate"
	-- Row 2: slabs.
	d.slabs = ctx.items(2)
	for _, item in d.slabs do
		item.lift = 0
	end
	-- Rows 4, 6: colours that follow rage.
	d.bloom = ctx.items(4)
	d.purple, d.main = ctx.palette.purple, ctx.palette.main
	-- Row 5: steam jets by bursts.
	d.jets = {}
	for i, item in ctx.items(5) do
		local e = item.instance
		local isNose = (i % 2) == 1
		e.EmissionDirection = if isNose then Enum.NormalId.Front else Enum.NormalId.Top
		e.Speed = NumberRange.new(0.35 * H, 0.6 * H)
		e.SpreadAngle = Vector2.new(12, 12)
		e.Drag = 2.5
		e.Lifetime = NumberRange.new(0.5, 0.7)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12 * H), NumberSequenceKeypoint.new(1, 0.4 * H) })
		d.steamRate = (d.steamRate or 0) + item.rate
		item.rate = 0
		table.insert(d.jets, { item = item, nose = isNose })
	end
	d.jetDue, d.jetPair = 0.3, 1
	-- Row 6: veins by bursts, drawn over the hide.
	d.veins = {}
	for _, item in ctx.items(6) do
		local e = item.instance
		e.Lifetime = NumberRange.new(VEIN_LIFE)
		e.Speed = NumberRange.new(0)
		e.SpreadAngle = Vector2.new(0, 0)
		e.Rotation = NumberRange.new(-35, 35)
		e.ZOffset = 0.4
		e.LightEmission = 1
		d.veinRate = (d.veinRate or 0) + item.rate
		item.rate = 0
		table.insert(d.veins, item)
	end
	d.pulseClock, d.pulsesDone = 0, 0
	-- Row 9: the jaws, placed each frame.
	d.jaws = ctx.items(9)
	for i, item in d.jaws do
		Kit.absolute(ctx, item)
		item.lower = i == 2
	end
	d.gape = GAPE_CALM
	-- Row 10: eyes.
	d.eyes = ctx.items(10)
	-- Row 12.
	d.light = ctx.items(12)[1]
	d.ring = ctx.ground:FindFirstChild("AuraRingOut", true)
	if d.ring then
		d.ring.Color = ColorSequence.new(ctx.palette.second)
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, 0
		return
	end
	if i == 2 and d.stage ~= 2 then
		-- The snap: steam from every vent at once and the slabs hop.
		d.snapAt = os.clock()
		if not f.reduced then
			for _, j in d.jets or {} do
				Kit.emit(ctx, j.item.instance, 5)
			end
		end
	end
	d.stage, d.p = i, p
end

local function dressJaw(ctx, item)
	local d = ctx.data
	local part = item.instance
	part.Material = Enum.Material.Neon
	item.opacity = 0.4
	item.dressed = true
	local entry = ctx.mesh("AK.JawArc")
	if entry and entry.outlineMeshId then
		ctx.withMesh("JawArcOutline", entry.outlineMeshId, function(o)
			if not part.Parent then
				o:Destroy()
				return
			end
			o.Name = "Aura09_JawEdge"
			o.Color = ctx.palette.core
			o.Material = Enum.Material.Neon
			o.Anchored = true
			o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
			o.Parent = ctx.folder
			item.edge = o
		end)
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.jaws then
		return
	end
	local H = ctx.H
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	-- Rage.
	if d.stage == 1 then
		d.rage = math.min(1, d.rage + dt * 3)
	elseif d.stage == 2 then
		d.rage = 1
	elseif d.stage == 3 then
		d.rage = math.max(0, 1 - Kit.smooth(d.p))
	else
		local climb = 1 / 8.5 * (if f.moving then 1.3 else 1)
		d.rage = math.min(1, d.rage + dt * climb)
	end
	local rage = d.rage
	local tint = d.purple:Lerp(d.main, rage)

	-- Row 1: the crater frame follows rage.
	if d.crater then
		d.crater.set(math.floor(rage * 63 + 0.5))
		d.crater.place(ctx.ground.CFrame * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2))
		d.crater.alpha(f.strength * (if f.visible then 1 else 0))
	end
	-- Row 4: Bloom colour.
	for _, item in d.bloom do
		if d.lastTint == nil or (d.lastTint.R ~= tint.R or d.lastTint.G ~= tint.G) then
			item.instance.Color = ColorSequence.new(tint)
		end
	end
	d.lastTint = tint

	-- Row 5: steam jets, a pair at a time.
	if f.visible and not f.penHeld then
		d.jetDue -= dt
		if d.jetDue <= 0 then
			local every = JET_CALM + (JET_FULL - JET_CALM) * rage
			d.jetDue += every
			local n = math.max(1, math.floor(d.steamRate * every * 0.5 * f.strength * f.density + 0.5))
			for _, j in d.jets do
				if (j.nose and d.jetPair == 1) or (not j.nose and d.jetPair == 2) then
					Kit.emit(ctx, j.item.instance, n)
				end
			end
			d.jetPair = 3 - d.jetPair
		end
	end

	-- Row 6: the heartbeat (doubled in the anticipation).
	local every = if d.stage == 1 then PULSE_EVERY * 0.5 else PULSE_EVERY
	d.pulseClock += dt
	local pulse = 0
	for _, item in d.veins do
		item.instance.Color = ColorSequence.new(tint)
	end
	if d.pulseClock >= every then
		d.pulseClock -= every
		d.pulsesDone = 0
	end
	local wantDone = (if d.pulseClock >= 0 then 1 else 0) + (if d.pulseClock >= PULSE_GAP then 1 else 0)
	if wantDone > d.pulsesDone and f.visible and not f.penHeld then
		d.pulsesDone = wantDone
		local perPulse = d.veinRate * every / 2 * f.strength * f.density
		local base = math.floor(perPulse / #d.veins)
		local extra = perPulse - base * #d.veins
		for k, item in d.veins do
			local n = base + (if k <= extra + 0.5 then 1 else 0)
			if n > 0 then
				Kit.emit(ctx, item.instance, n)
			end
		end
		d.lastPulse = now
	end
	if d.lastPulse then
		local t = now - d.lastPulse
		pulse = math.exp(-t * 6)
	end
	-- Row 12: the light pulses with the veins.
	if d.light then
		d.light.brightness = 0.4 + 0.4 * pulse
		d.light.instance.Color = tint
	end
	-- Row 10: eyes brighten with rage.
	for _, item in d.eyes do
		item.beatBright = 0.6 + 1.2 * rage
	end

	-- Row 2: slabs hop at the snap.
	local hop = 0
	if d.snapAt then
		local t = if f.reduced and d.stage == 2 then HOP_TIME * 0.5 else os.clock() - d.snapAt
		if t < HOP_TIME then
			local u = t / HOP_TIME
			hop = HOP * H * 4 * u * (1 - u)
		else
			d.snapAt = nil
		end
	end
	for _, item in d.slabs do
		item.lift = hop
		if item.instance and not item.styled then
			item.styled = true
			item.instance.Material = Enum.Material.Slate
		end
	end

	-- Row 9: the jaws.
	local want = GAPE_CALM + (GAPE_FULL - GAPE_CALM) * rage
	if d.stage == 2 then
		want = GAPE_FULL * (1 - math.clamp(d.p / 0.25, 0, 1)) -- snap shut in the first quarter of the peak
	end
	d.gape += (want - d.gape) * math.min(1, dt * (if d.stage == 2 then 30 else 5))
	local entry = ctx.mesh("AK.JawArc")
	local width = ctx.length(ctx.layers[9].size.value, ctx.layers[9].size.unit)
	local pivot = ctx.model:GetPivot()
	local hinge = pivot * CFrame.new(d.hinge)
	local half = math.rad(d.gape * 0.5)
	for _, item in d.jaws do
		if item.instance then
			if not item.dressed then
				dressJaw(ctx, item)
			end
			-- The ghost jaws frame the head: the upper one rides above the crown, the lower one under the chin, so
			-- the face stays clear between them.
			local frame = if item.lower
				then hinge * CFrame.new(0, -0.2 * H, 0) * CFrame.Angles(-half, 0, 0) * CFrame.Angles(0, 0, math.pi)
				else hinge * CFrame.new(0, 0.24 * H, 0) * CFrame.Angles(half, 0, 0)
			local centre = frame * CFrame.new(-(entry and entry.pivot or Vector3.zero) * width)
			item.state.place = centre
			if item.edge and entry then
				item.edge.Size = entry.outlineNativeSize * width
				item.edge.CFrame = centre * CFrame.new(entry.outlineOffset * width)
				item.edge.Transparency = 1 - (1 - item.instance.Transparency) * 0.35
			end
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.crater then
		d.crater.destroy()
	end
	table.clear(d)
end

return Sig
