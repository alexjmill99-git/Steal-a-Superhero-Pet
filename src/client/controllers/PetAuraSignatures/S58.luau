--!nonstrict
-- S58 Dronecrown: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S58.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the ring print, the under smoke, the wingtip and breast sparkles, the jet-wash grit and
-- the shroud. This module places what they cannot:
--   row 9   six MK.DeltaDrone (steel, a russet trim shell, a main engine-glow inlay) fly in formation and change it
--           every 5 s: crown ring 0.5R over the head, V behind, orbit at 1.2R, hexagon at 1.0R. Each change eases
--           over 1 s with the noses turned along the move. While the bird casts they face forward (its target line).
--           Entrance: the drones fly in one by one from high behind and take station
--   row 10  six TX.Thread beams link the drones in a ring; on the beat they redraw as a six-pointed figure
--   row 1   one CU.SearchCones oval under each drone (one print per drone per second) sweeping with it
--   row 11  a fire sparkle blinks at each drone's nose once a second, staggered
--   row 13  core sparkles sit at the middle of each beam
--   row 5   two CU.JetCone flames from the harness, pointing down and back, 24 /s shared
--   row 6   heat haze behind the jets
--   rows 4, 14  bloom and light at the harness
-- Beat (9 s): the drones scatter (0.7 s); they snap into the crown, the beams draw the six-pointed figure, CU.ScanRing
-- sweeps down over the bird from 1.5H and the jets flare to 1.5 times (1.4 s); they ease into the next formation
-- (1.2 s). Reduced Effects holds the crown, the figure and the ring at mid-sweep. Nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [10] = true }

local N = 6
local HOLD = 5
local EASE = 1
local FORMS = { "V", "orbit", "hexagon", "crown" }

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
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz, d.lo, d.hi = cx, cz, lo, hi
	local head = bone(ctx, "Head")
	d.headP = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.8 * H, lo.Z + 0.2 * ctx.L)
	local body = bone(ctx, "Body")
	local bp = if body then Kit.rest(ctx, body) else Vector3.new(cx, 0.55 * H, cz)
	d.bodyP = bp
	-- The harness on the back, and the two jets below and behind it.
	d.harness = Kit.pivotAttachment(ctx, "AuraHarness", Vector3.new(bp.X, bp.Y + 0.08 * H, bp.Z + 0.12 * ctx.L))
	ctx.sites[4] = { d.harness }
	ctx.sites[14] = { d.harness }
	local jets, haze = {}, {}
	for k, side in { -1, 1 } do
		local at = Vector3.new(bp.X + side * 0.16 * ctx.W, bp.Y - 0.02 * H, bp.Z + 0.18 * ctx.L)
		-- The jet axis points down and back (+Z is back in the pivot frame).
		local dir = Vector3.new(side * 0.12, -0.75, 0.65).Unit
		jets[k] = Kit.pivotAttachment(ctx, "AuraJet", at, CFrame.lookAt(Vector3.zero, dir).Rotation)
		haze[k] = Kit.pivotAttachment(ctx, "AuraJetHaze", at + dir * 0.45 * H)
	end
	d.jetDir = Vector3.new(0, -0.75, 0.65).Unit
	ctx.sites[5] = jets
	ctx.sites[6] = haze
	d.jets = jets
	-- Per-drone anchors: ground ovals, nose sparkles, beam ends and beam middles.
	d.ovals, d.noses, d.mids = {}, {}, {}
	for i = 1, N do
		d.ovals[i] = ctx.attachment(ctx.ground, "AuraSearch", Vector3.new(cx, 0.02 * H, cz))
		d.noses[i] = Kit.pivotAttachment(ctx, "AuraDroneNose", Vector3.new(cx, H, cz))
		d.mids[i] = Kit.pivotAttachment(ctx, "AuraBeamMid", Vector3.new(cx, H, cz))
	end
	ctx.sites[1] = d.ovals
	ctx.sites[13] = d.mids
	ctx.sites[11] = d.noses
	d.scanAt = Kit.pivotAttachment(ctx, "AuraScan", Vector3.new(cx, 1.5 * H, cz))
end

-- Station of drone i (1..6) in formation `form` at time t, pivot space; returns position and nose direction.
local function station(d, ctx, form, i, t)
	local H, R = ctx.H, ctx.R
	local a = (i - 1) / N * math.pi * 2
	if form == "crown" then
		local y = d.headP.Y + 0.32 * H
		local c = Vector3.new(d.headP.X, y, d.headP.Z + 0.1 * ctx.L)
		local out = Vector3.new(math.sin(a), 0, -math.cos(a))
		return c + out * 0.5 * R, (out * 0.6 + Vector3.new(0, 0.8, 0)).Unit
	elseif form == "V" then
		local rank = math.ceil(i / 2)
		local side = if i % 2 == 1 then -1 else 1
		local p = Vector3.new(
			d.cx + side * rank * 0.32 * R,
			d.bodyP.Y + 0.25 * H + rank * 0.04 * H,
			d.hi.Z + (rank - 0.4) * 0.3 * R
		)
		return p, Vector3.new(0, 0, -1)
	elseif form == "orbit" then
		local w = a + t * math.pi * 2 / 8
		local out = Vector3.new(math.cos(w), 0, math.sin(w))
		local tangent = Vector3.new(-math.sin(w), 0, math.cos(w))
		return Vector3.new(d.cx, 0.6 * H, d.cz) + out * 1.2 * R, tangent
	else -- hexagon
		local out = Vector3.new(math.sin(a + math.pi / N), 0, -math.cos(a + math.pi / N))
		return Vector3.new(d.cx, 0.5 * H + 0.05 * H * math.sin(t * 1.3 + i), d.cz) + out * 1.0 * R, out
	end
end

local function part(ctx, name, meshId, colour, material, transparency, done)
	ctx.withMesh(name, meshId, function(m)
		m.Name = "Aura09_" .. name
		m.Color = colour
		m.Material = material
		m.Transparency = 1
		m.Anchored = true
		m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
		m.Massless = true
		m.Parent = ctx.folder
		m:SetAttribute("AuraBase", transparency)
		done(m)
	end)
end

local function thread(ctx, a0, a1, width)
	local beam = Instance.new("Beam")
	beam.Name = "Aura10_Link"
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Texture = ctx.texture("TX.Thread") or ""
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.Color = ColorSequence.new(ctx.palette.main)
	beam.Width0, beam.Width1 = width, width
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Parent = ctx.folder
	return beam
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local P = ctx.palette
	d.drones = ctx.items(9)
	d.tail = {}
	local trim = ctx.mesh("AK.DeltaDrone") or ctx.mesh("MK.DeltaDrone")
	local glow = ctx.mesh("AK.DeltaDroneGlow") or ctx.mesh("MK.DeltaDroneGlow")
	d.trimEntry, d.glowEntry = trim, glow
	for i, item in d.drones do
		Kit.absolute(ctx, item)
		item.state.a = 0
		item.arrive = 0.3 + (i - 1) * 0.35
		item.pos, item.look = nil, nil
		-- Beam end on the drone.
		item.socket = Kit.pivotAttachment(ctx, "AuraDroneLink", Vector3.new(d.cx, H, d.cz))
		if trim and trim.outlineMeshId then
			part(ctx, "DroneTrim", trim.outlineMeshId, P.russet, Enum.Material.SmoothPlastic, 0.1, function(m)
				item.trim = m
			end)
		end
		if glow then
			part(ctx, "DroneGlow", glow.meshId, P.main, Enum.Material.Neon, 0, function(m)
				item.glow = m
			end)
		end
	end
	-- Row 10: six links, ring order by default.
	d.links = {}
	for i = 1, N do
		local a = d.drones[i] and d.drones[i].socket
		local b = d.drones[i % N + 1] and d.drones[i % N + 1].socket
		if a and b then
			local beam = thread(ctx, a, b, 0.025 * H)
			d.links[i] = ctx.register(10, "beam", beam, { opacity = 0.85 })
		end
	end
	d.hexagram = false
	-- Row 11: nose blinks, emitted by the signature.
	d.blink = ctx.items(11)
	for _, item in d.blink do
		item.rate = 0
	end
	-- Row 5: the jet flames; a flipbook cone drawn down its axis with its nozzle at the harness.
	d.jetItems = ctx.items(5)
	for _, item in d.jetItems do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.EmissionDirection = Enum.NormalId.Front
		e.SpreadAngle = Vector2.new(0, 0)
		e.Speed = NumberRange.new(0.01)
		e.Drag = 0
		e.Acceleration = Vector3.zero
		e.Rotation = NumberRange.new(180)
		e.RotSpeed = NumberRange.new(0)
		-- The particle is centred on its attachment: push it half a length down the axis.
		e.Parent.CFrame *= CFrame.new(0, 0, -0.3 * H)
	end
	-- The scan ring card, flat (a two-sided plate facing up and down).
	d.scan = Kit.card(ctx, {
		name = "S58ScanRing", -- not an Aura09 mesh: the check sizes Aura## parts by row
		texture = ctx.texture("CU.ScanRing"),
		size = math.min(16, 1.25 * math.max(ctx.L, ctx.W)),
		surface = true,
		colour = P.main,
		brightness = 1.8,
	})
	d.scan.alpha(0)
	d.formStart = nil
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, nil
		for _, item in d.jetItems or {} do
			item.beatSize = nil
		end
		return
	end
	d.stage, d.p = i, p
	for _, item in d.jetItems do
		item.beatSize = if i == 2 then 1.5 elseif i == 3 then 1.5 - 0.5 * p else nil
	end
	if i == 3 and not d.reformed then
		-- The next formation (V) starts as the decay begins, easing out of the crown.
		d.reformed = true
		d.reformNow = true
	end
	if i == 1 then
		d.reformed = false
	end
end

local function setLinks(d, star)
	if d.hexagram == star then
		return
	end
	d.hexagram = star
	for i, item in d.links do
		local j = if star then (i + 1) % N + 1 else i % N + 1
		item.instance.Attachment1 = d.drones[j].socket
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.drones then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local H, R = ctx.H, ctx.R
	local pivot = ctx.model:GetPivot()
	d.born = d.born or now
	d.formStart = d.formStart or now
	if d.reformNow then
		d.reformNow = false
		d.formStart = now
	end
	-- Formation clock: hold 5 s each; the crown also arrives on the beat.
	local held = now - d.formStart
	local index = math.floor(held / HOLD)
	local form = FORMS[index % #FORMS + 1]
	local prev = FORMS[(index - 1) % #FORMS + 1]
	local k = Kit.smooth(math.min(1, (held - index * HOLD) / EASE))
	local scatter = 0
	if d.stage == 1 then
		scatter = math.sin(d.p * math.pi * 0.5)
	elseif d.stage == 2 then
		prev, form, k = "crown", "crown", 1
		scatter = 1 - Kit.smooth(math.min(1, d.p * 4))
		if f.reduced then
			scatter = 0
		end
	end
	local star = d.stage == 2
	setLinks(d, star)
	-- Drones.
	for i, item in d.drones do
		local p1, n1 = station(d, ctx, prev, i, now)
		local p2, n2 = station(d, ctx, form, i, now)
		local pos = p1:Lerp(p2, k)
		local nose = (n1:Lerp(n2, k))
		if k > 0 and k < 1 then
			local move = (p2 - p1)
			if move.Magnitude > 0.05 then
				nose = nose:Lerp(move.Unit, math.sin(k * math.pi))
			end
		end
		if scatter > 0 then
			local a = (i - 1) / N * math.pi * 2 + 0.7
			pos += Vector3.new(math.cos(a), 0.4 + 0.3 * math.sin(i * 1.7), math.sin(a)) * 0.45 * R * scatter
		end
		-- Entrance: fly in from high behind, one by one.
		local enter = Kit.smooth(math.clamp((now - d.born - item.arrive) / 0.7, 0, 1))
		if enter < 1 then
			local from = Vector3.new(d.cx + (i - 3.5) * 0.4 * R, 1.9 * H, d.hi.Z + 2.2 * R)
			pos = from:Lerp(pos, enter)
			nose = nose:Lerp((pos - from).Magnitude > 0.01 and (pos - from).Unit or nose, 1 - enter)
		end
		if f.casting then
			nose = Vector3.new(0, 0, -1)
		end
		local hover = Vector3.new(0, 0.03 * H * math.sin(now * 2.1 + i * 1.3), 0)
		pos += hover
		nose = if nose.Magnitude > 1e-3 then nose.Unit else Vector3.new(0, 0, -1)
		local world = pivot:PointToWorldSpace(pos)
		local noseW = pivot:VectorToWorldSpace(nose)
		local up = if math.abs(noseW:Dot(pivot.UpVector)) > 0.95 then pivot.LookVector else pivot.UpVector
		local cf = CFrame.lookAt(world, world + noseW, up)
		item.state.place = cf
		item.state.a = if enter > 0.02 then 1 else 0
		local inst = item.instance
		local scaleK = 1
		if inst then
			if not item.styled then
				item.styled = true
				inst.Color = ctx.palette.steel
				inst.Material = Enum.Material.Metal
			end
			scaleK = inst.Size.X
		end
		local shownA = item.state.a * (f.strength or 1)
		local visible = f.visible ~= false
		if item.trim and d.trimEntry then
			local e = d.trimEntry
			local ks = scaleK / e.nativeSize.X
			item.trim.Size = e.outlineNativeSize * ks
			item.trim.CFrame = cf * CFrame.new(e.outlineOffset * ks)
			item.trim.Transparency = if visible then 1 - (1 - 0.1) * shownA else 1
		end
		if item.glow and d.glowEntry then
			local e = d.glowEntry
			local body = e.anchors and e.anchors.bodyScale or Vector3.new(0.73, 0.73, 0.73)
			local ks = scaleK / (d.trimEntry and d.trimEntry.nativeSize.X or 1)
			item.glow.Size = e.nativeSize * body * ks
			item.glow.CFrame = cf
			item.glow.Transparency = if visible then 1 - shownA else 1
		end
		item.socket.WorldPosition = world
		d.noses[i].WorldPosition = world + noseW * 0.42 * scaleK
		-- Ground oval under the drone (ground carrier space).
		local g = ctx.ground.CFrame:PointToObjectSpace(world)
		d.ovals[i].Position = Vector3.new(g.X, 0.02 * H, g.Z)
	end
	-- Beam middles.
	for i, item in d.links do
		local a0, a1 = item.instance.Attachment0, item.instance.Attachment1
		d.mids[i].WorldPosition = (a0.WorldPosition + a1.WorldPosition) * 0.5
	end
	-- Row 11: each nose blinks once a second, staggered.
	if f.visible ~= false and not f.quiet then
		for i, item in d.blink do
			local due = math.floor(now + i / N)
			if item.lastBlink ~= due then
				item.lastBlink = due
				if item.instance and (f.strength or 1) > 0.3 then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	-- Scan ring: sweeps from 1.5H to the floor through the peak.
	if d.stage == 2 and f.visible ~= false then
		local p = if f.reduced then 0.5 else d.p
		local y = (1.5 - 1.5 * Kit.smooth(p)) * H
		local c = pivot:PointToWorldSpace(Vector3.new(d.cx, y, d.cz))
		local frame = math.floor(p * 63)
		d.scan.set(frame)
		d.scan.place(CFrame.fromMatrix(c, pivot.UpVector, pivot.LookVector))
		d.scan.alpha((f.strength or 1) * math.sin(math.min(1, p * 1.2) * math.pi * 0.5 + 0.2))
	else
		d.scan.alpha(0)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.scan then
		d.scan.destroy()
	end
	table.clear(d)
end

return Sig
