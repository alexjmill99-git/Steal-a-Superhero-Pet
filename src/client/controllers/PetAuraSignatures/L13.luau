--!nonstrict
-- L13 Silverglass: signature module for its tier V aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L13.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the AK.Disc is dark glass with a main rim; CU.MirrorFloor is one flat card on it stepping its 6.4 s loop
--           (frost creeping in and melting back). Both are sized from the row's R times the pet's groundScale
--   row 2   ten small ice spikes stand on the disc rim at the sheet's 0.15H, and grow to twice that at the beat
--   row 5   the snowfall comes from a 1.0R-wide box 1.8H up, locked to the owl
--   row 6   the wingtip glints sit at the wrists (the rig's wing chain ends there)
--   row 7   the front snow falls low before the chest, at 40%
--   row 8   six mirror panes: three at 1.3R and 0.9H turning clockwise, three at 1.3R and 1.4H turning the other
--           way, once in 9 s. Each faces outward, in Glass with a silver frame shell and a CU.PaneFeather face;
--           every 1.5 s the next pane turns edge-on and is gone for 0.3 s
--   row 9   six hooked ice claws, three round each shoulder, bobbing
--   row 10  CU.PaneEyes: a pair of eyes plays on one pane 0.4 s after the owl blinks (every 4 s), a beat behind
--   row 11  a cold glow in each eye
-- The 8 s beat: the six panes converge into one ring at 1.15H facing out (0.6 s); flash, one pane shows CU.GhostOwl
-- for 1 s, the frost floor spreads to 1.6R and the rim spikes grow (1 s); the panes shatter outward into snow and
-- re-form (1.2 s). Reduced Effects holds the converged ring with the ghost owl and no flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local FLOOR_LOOP = 6.4
local FEATHER_LOOP = 3.0
local EYES_LIFE, OWL_LIFE = 1.6, 1.2
local RING_PERIOD = 9
local VANISH_EVERY, VANISH = 1.5, 0.3
local BLINK_EVERY, BLINK_DELAY = 4, 0.4

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function at(ctx, b, name, p: Vector3, rot: CFrame?)
	if b then
		return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b), rot)
	end
	return Kit.pivotAttachment(ctx, name, p, rot)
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
	local H, R, L = ctx.H, ctx.R, ctx.L
	local lo, hi = Kit.bounds(ctx)
	local body, head = bone(ctx, "Body"), bone(ctx, "Head")
	-- Row 5: the snow box.
	local skin = ctx.model.PrimaryPart
	local box = Instance.new("Part")
	box.Name = "AuraSnowBox"
	box.Size = Vector3.new(R, 0.1, R)
	box.Transparency = 1
	box.Anchored = false
	box.Massless = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.CFrame = ctx.model:GetPivot() * CFrame.new(0, 1.8 * H, (lo.Z + hi.Z) * 0.5)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, skin
	weld.Parent = box
	box.Parent = ctx.folder
	ctx.sites[5] = { box }
	-- Row 6: the wrists.
	local tips = {}
	for _, n in { "WristL", "WristR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(tips, ctx.attachment(b, "AuraWingtip", Vector3.zero))
		end
	end
	if #tips > 0 then
		ctx.sites[6] = tips
	end
	-- Row 7: low, in front of the chest.
	ctx.sites[7] = { at(ctx, body, "AuraFrontLow", Vector3.new(0, 0.25 * H, lo.Z - 0.05 * L)) }
	-- Row 9: three claws round each shoulder, pointing out, up and back.
	local claws = {}
	for _, n in { "WingL", "WingR" } do
		local b = bone(ctx, n)
		if b then
			local p = Kit.rest(ctx, b)
			local side = if p.X < 0 then -1 else 1
			for k, off in { Vector3.new(0.10, 0.10, 0.0), Vector3.new(0.06, 0.16, 0.08), Vector3.new(0.12, 0.0, 0.10) } do
				local rot = CFrame.Angles(0, 0, -side * math.rad(35 + 20 * k)) * CFrame.Angles(math.rad(-15 * k), 0, 0)
				table.insert(claws, at(ctx, b, "AuraClaw", p + Vector3.new(side * off.X * H, off.Y * H, off.Z * H), rot))
			end
		end
	end
	if #claws > 0 then
		ctx.sites[9] = claws
	end
	-- Row 11: the eyes, either side of the beak, a little above it, from the head bone.
	if head then
		local beak = bone(ctx, "BeakTip")
		local hw = head.WorldCFrame
		local fwd = if beak then (beak.WorldPosition - head.WorldPosition) else -ctx.model:GetPivot().LookVector
		fwd = Vector3.new(fwd.X, 0, fwd.Z)
		fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else -ctx.model:GetPivot().LookVector
		local right = fwd:Cross(Vector3.yAxis).Unit
		local eyes = {}
		for _, side in { -1, 1 } do
			local world = head.WorldPosition + fwd * 0.07 * H + right * side * 0.07 * H + Vector3.yAxis * 0.03 * H
			table.insert(eyes, ctx.attachment(head, "AuraEye", hw:PointToObjectSpace(world)))
		end
		ctx.sites[11] = eyes
	end
	d.centreY = 0
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local scale = groundScale(ctx)
	-- Row 1: the disc and its mirror card.
	local row = ctx.layers[1]
	d.floorSize = ctx.length(row.size.value, row.size.unit) * scale
	d.discs = {}
	for _, item in ctx.items(1) do
		Kit.absolute(ctx, item)
		table.insert(d.discs, item)
	end
	local card = Kit.card(ctx, {
		name = "Aura01_Mirror",
		texture = ctx.texture("CU.MirrorFloor"),
		size = d.floorSize * 0.97,
		colour = Color3.new(1, 1, 1),
		surface = true,
		brightness = 1,
	})
	card.plate.Name = "Aura01_MirrorCard"
	d.mirror = card
	-- Row 2: spikes on the rim.
	d.spikes = {}
	for i, item in ctx.items(2) do
		Kit.absolute(ctx, item)
		item.angle = (i - 1) / 10 * math.pi * 2
		table.insert(d.spikes, item)
	end
	-- Row 8: panes with a face card each.
	d.panes = {}
	local paneEntry = ctx.mesh("MK.GlassPane")
	d.paneEntry = paneEntry
	local paneH = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	local faceSize = paneH * (paneEntry and paneEntry.nativeSize.X or 0.8) * 0.9
	for i, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		-- Clear glass (half the row's opacity), so a pane passing before the owl's face never hides it.
		item.opacity = (item.opacity or 1) * 0.5
		item.set = if i <= 3 then 1 else 2
		item.k = (i - 1) % 3
		local face = Kit.card(ctx, {
			name = "Aura08_Face",
			texture = ctx.texture("CU.PaneFeather"),
			size = faceSize,
			colour = ctx.palette.core,
			surface = true,
			brightness = 2,
		})
		face.plate.Name = "Aura08_FaceCard"
		item.face = face
		item.faceSize = faceSize
		table.insert(d.panes, item)
	end
	d.ghostTex = ctx.texture("CU.GhostOwl")
	d.featherTex = ctx.texture("CU.PaneFeather")
	-- Row 10: the eyes emitter rides a pane; one life per blink.
	d.eyesItems = {}
	for _, item in ctx.items(10) do
		item.rate = 0
		local e = item.instance
		e.Lifetime = NumberRange.new(EYES_LIFE)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.ZOffset = 0.3
		local a = Instance.new("Attachment")
		a.Name = "AuraPaneEyes"
		a.Parent = ctx.ground
		e.Parent = a
		item.eyeAttach = a
		table.insert(d.eyesItems, item)
	end
	-- Row 9: claws bob gently.
	for _, item in ctx.items(9) do
		item.state.amplitude = 0.03 * H
		item.state.period = 2.2
	end
	d.claws = ctx.items(9)
	-- The shatter snow, from row 5's part.
	d.shards = {}
	d.nextVanish, d.vanishIndex = nil, 0
end

local function dressPane(ctx, d, item)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Glass
	part.Reflectance = 0.2
	local entry = d.paneEntry
	if entry and entry.outlineMeshId then
		ctx.withMesh("GlassPaneOutline", entry.outlineMeshId, function(o)
			if not part.Parent then
				o:Destroy()
				return
			end
			o.Name = "Aura08_Frame"
			o.Color = ctx.palette.silver
			o.Material = Enum.Material.Metal
			o.Anchored = false
		o.Massless = true
		-- Welded to its anchored part, so it moves in the same frame the framework places the part (placing it
		-- from the part's CFrame in step would lag a frame behind a running pet).
		o.CFrame = part.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = part, o
		w.Parent = o
			o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
			o.Parent = ctx.folder
			item.frame = o
		end)
	end
	local snow = ctx.emitter(5, "FB.Snow", part)
	snow.Name = "Aura08_Shatter"
	snow.Rate = 0
	snow.Speed = NumberRange.new(0.3 * ctx.H, 0.6 * ctx.H)
	snow.SpreadAngle = Vector2.new(180, 180)
	snow.Acceleration = Vector3.new(0, -0.6 * ctx.H, 0)
	snow.Size = NumberSequence.new(0.1 * ctx.H)
	item.snow = snow
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.ghostPane, d.shattered = nil, nil, nil, nil
		return
	end
	d.stage, d.p, d.reduced = i, p, f.reduced
	if i == 2 and not d.ghostPane then
		d.ghostPane = (d.beats or 0) % 6 + 1
		d.beats = (d.beats or 0) + 1
		d.ghostAt = os.clock()
	end
	if i == 3 then
		-- Shatter (first 45%), then re-form.
		for _, item in d.panes or {} do
			if p < 0.45 then
				local u = p / 0.45
				item.beatPush, item.beatAlpha, item.beatSize = u * 0.4, 1 - u, 1
			else
				local u = (p - 0.45) / 0.55
				item.beatPush, item.beatAlpha, item.beatSize = 0, u, math.max(0.05, u)
			end
		end
		if not d.shattered and not f.reduced then
			d.shattered = true
			for _, item in d.panes do
				if item.snow then
					Kit.emit(ctx, item.snow, 6)
				end
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local pivot = ctx.model:GetPivot()
	local g = ctx.ground.CFrame
	local stage, p = d.stage, d.p or 0
	-- The frost reach: 1.15R at rest, 1.6R at the peak.
	local spread = 1
	if stage == 2 then
		spread = 1 + (1.6 / 1.15 - 1) * (if d.reduced then 1 else Kit.smooth(math.min(1, p * 2)))
	elseif stage == 3 then
		spread = 1 + (1.6 / 1.15 - 1) * (1 - Kit.smooth(p))
	end
	local hover = (f.root and f.groundY) and (f.root.Position.Y - f.groundY) > 0.6 * H
	local floorAlpha = (if f.visible == false then 0 else 1) * f.strength * (if hover then 0.5 else 1)
	-- Row 1.
	for _, item in d.discs or {} do
		if item.instance and not item.dressed then
			item.dressed = true
			item.instance.Material = Enum.Material.Glass
			item.instance.Color = ctx.palette.dark
			item.instance.Reflectance = 0.25
		end
		item.state.place = g * CFrame.new(0, 0.02, 0)
		item.state.k = (d.floorSize / (ctx.length(ctx.layers[1].size.value, ctx.layers[1].size.unit))) * spread
		item.state.a = 0.9
	end
	if d.mirror then
		d.mirror.resize(d.floorSize * 0.97 * spread)
		d.mirror.place(g * CFrame.new(0, 0.07, 0) * CFrame.Angles(0, 0, math.pi / 2))
		d.mirror.set(math.floor((now % FLOOR_LOOP) / FLOOR_LOOP * 64))
		d.mirror.alpha(0.95 * floorAlpha)
	end
	-- Row 2: rim spikes.
	local grow = 1 -- the sheet's 0.15H at rest; twice that at the peak
	if stage == 2 then
		grow = 1 + (if d.reduced then 1 else Kit.smooth(math.min(1, p * 3)))
	elseif stage == 3 then
		grow = 2 - Kit.smooth(p)
	end
	local rim = d.floorSize * 0.5 * spread
	for _, item in d.spikes or {} do
		if item.instance and not item.dressed then
			item.dressed = true
			item.instance.Material = Enum.Material.Glass
		end
		local a = item.angle
		item.state.place = g * CFrame.new(math.cos(a) * rim, 0.02, math.sin(a) * rim) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25)
		item.state.k = grow
		item.state.a = 1
	end
	-- Row 8: the panes.
	if not d.nextVanish then
		d.nextVanish = now + VANISH_EVERY
	end
	if now >= d.nextVanish then
		d.nextVanish = now + VANISH_EVERY
		d.vanishIndex = d.vanishIndex % 6 + 1
		d.vanishAt = now
	end
	local entry = d.paneEntry
	local converge = 0
	if stage == 1 then
		converge = Kit.smooth(p)
	elseif stage == 2 then
		converge = 1
	elseif stage == 3 then
		converge = 1 - Kit.smooth(p)
	end
	-- The ring is laid out in the pet's own frame, so it turns with the pet and stays rigid with it.
	local flat = CFrame.new(pivot.Position) * CFrame.Angles(0, select(2, pivot:ToEulerAnglesYXZ()), 0)
	for i, item in d.panes or {} do
		if item.instance and not item.dressed then
			dressPane(ctx, d, item)
		end
		local dir = if item.set == 1 then -1 else 1
		local height = if item.set == 1 then 0.9 * H else 1.4 * H
		local a = item.k / 3 * math.pi * 2 + (item.set - 1) * math.pi / 3 + dir * (now % RING_PERIOD) / RING_PERIOD * math.pi * 2
		-- Converge: one ring of six, evenly spaced, at 1.15H, turning slowly (once in 36 s). Each pane takes the
		-- short way round to its place, so a wrap of either angle never swings a pane across the ring.
		local ca = (i - 1) / 6 * math.pi * 2 + (now % (RING_PERIOD * 4)) / (RING_PERIOD * 4) * math.pi * 2
		local gap = (ca - a + math.pi) % (math.pi * 2) - math.pi
		a = a + gap * converge
		height = height + (1.15 * H - height) * converge
		local radius = 1.3 * R
		local pos = flat:PointToWorldSpace(Vector3.new(math.cos(a) * radius, height, math.sin(a) * radius))
		local out = flat:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		-- Edge-on vanish, in turn.
		local turn, hidden = 0, false
		if d.vanishAt and i == d.vanishIndex and not stage then
			local t = now - d.vanishAt
			local ramp = 0.15
			if t < ramp then
				turn = t / ramp
			elseif t < ramp + VANISH then
				turn, hidden = 1, true
			elseif t < ramp * 2 + VANISH then
				turn = 1 - (t - ramp - VANISH) / ramp
			end
		end
		-- The pane's face normal is its local Z; centre it on its height (its pivot is at the bottom edge).
		local cf = CFrame.lookAt(pos, pos + out) * CFrame.Angles(0, turn * math.pi / 2, 0)
		local paneH = item.size.Y
		cf = cf * CFrame.new(0, -paneH * 0.5, 0)
		item.state.place = cf
		item.state.k = 1
		item.state.a = if hidden then 0 else 1
		item.shownCF = cf * CFrame.new(0, paneH * 0.5, 0)
		-- The face card on the pane's outer face; the ghost owl on one pane during the peak.
		local face = item.face
		if face then
			local ghost = stage == 2 and d.ghostPane == i
			local wantTex = if ghost then d.ghostTex else d.featherTex
			if face.tex ~= wantTex then
				face.tex = wantTex
				for _, img in face.images do
					img.Image = wantTex
				end
				face.colour(ctx.palette.core)
			end
			local frame
			if ghost then
				local q = if d.reduced then 0.7 else math.clamp((os.clock() - (d.ghostAt or os.clock())) / OWL_LIFE, 0, 1)
				frame = math.floor(q * 63)
			else
				frame = math.floor(((now + i * 0.5) % FEATHER_LOOP) / FEATHER_LOOP * 64)
			end
			face.set(frame)
			local depth = (entry and entry.nativeSize.Z or 0.05) * paneH * 0.5 + 0.03
			face.place(item.shownCF * CFrame.new(0, 0, depth) * CFrame.Angles(0, math.pi / 2, 0))
			local shown = if item.instance then 1 - item.instance.Transparency else 0
			face.alpha(if hidden then 0 else math.clamp(shown * 1.6, 0, 1) * (if ghost then 1 else 0.85))
		end
		if item.frame and item.instance then
			local scale = item.instance.Size.Y / entry.nativeSize.Y
			local want = (entry.outlineNativeSize or entry.nativeSize) * scale
			if (item.frame.Size - want).Magnitude > 1e-3 then
				item.frame.Size = want
			end
			item.frame.Transparency = math.max(item.instance.Transparency, 0.1)
		end
	end
	-- Row 10: the eyes, a beat behind the owl's blink.
	if not d.nextBlink then
		d.nextBlink = now + 1.5
	end
	if now >= d.nextBlink then
		d.nextBlink = now + BLINK_EVERY
		d.eyesAt = now + BLINK_DELAY
		d.eyesPane = (d.eyesPane or 2) % 6 + 1
		d.eyesShown = false
	end
	if d.eyesAt and now >= d.eyesAt and not d.eyesShown then
		d.eyesShown = true
		if f.visible ~= false and not f.quiet and not f.penHeld and not stage then
			for _, item in d.eyesItems do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	local pane = d.panes and d.panes[d.eyesPane or 1]
	if pane and pane.shownCF then
		for _, item in d.eyesItems or {} do
			if item.eyeAttach then
				item.eyeAttach.WorldCFrame = pane.shownCF * CFrame.new(0, 0, 0.1)
			end
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.mirror then
		d.mirror.destroy()
	end
	for _, item in d.panes or {} do
		if item.face then
			item.face.destroy()
		end
	end
	table.clear(d)
end

return Sig
