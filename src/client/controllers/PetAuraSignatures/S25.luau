--!nonstrict
-- S25 Stormnet: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S25.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the ground web, the dome mist, the crest bloom, the leg-tip static, the anchor gems,
-- the light and the shroud. This module places what they cannot:
--   row 4   the body static runs from 4 emitters: the body volume, the abdomen and the two middle leg joints
--   row 6   one thread crossing in front of the spider, low (0.15H), 0.8R long, main at 40%
--   row 7   the dome: six threads from the dorsal crest to six anchor points floating 1.3R out, at heights spread
--           from 0.4H to 1.1H. Every 1.5 s one thread is plucked (never the same one twice running): it brightens
--           and a core bead runs from the crest to its anchor in 0.5 s
--   row 8   the six anchor gems sit at those points (the generic MV.Bob, 0.03H over 4 s); the threads end on them
--   row 9   when a bead arrives, a burst of pale sparkles at that anchor
--   row 10  the charge bead orbits at the anchors' mean height, 1.3R out, every 6 s
-- Every piece sits at a fixed place in the pet's frame, so the dome moves rigidly with the spider: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [6] = true, [7] = true, [9] = true }

local PLUCK_EVERY = 1.5
local BEAD_TIME = 0.5
local SPARKS = 4 -- per arrival: 4 every 1.5 s is the row's 3 /s at full strength
-- Six anchor directions round the body (degrees from forward, clockwise from above) and heights in H. The two
-- front anchors stand wide of the head so no thread crosses the face.
local ANCHORS = {
	{ 40, 0.55 },
	{ 95, 0.9 },
	{ 150, 0.4 },
	{ 210, 1.1 },
	{ 265, 0.7 },
	{ 320, 0.85 },
}

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	-- The dorsal crest: the top of the abdomen (the Abdomen bone sits inside it, 0.45H up).
	local abdomen = ctx.site("back")[1]
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == "Abdomen" then
			abdomen = b
		end
	end
	local crestP = Vector3.new(
		cx,
		math.min(hi.Y - 0.08 * H, (if abdomen then Kit.rest(ctx, abdomen).Y else 0.45 * H) + 0.22 * H),
		cz
	)
	d.crest = Kit.pivotAttachment(ctx, "AuraCrest", crestP)

	-- Row 8 / 7 anchors: 1.3R from the body's centre, fixed in the pet's frame.
	d.anchors = {}
	for i, spec in ANCHORS do
		local a = math.rad(spec[1])
		local p = Vector3.new(cx + math.sin(a) * 1.3 * R, spec[2] * H, cz - math.cos(a) * 1.3 * R)
		d.anchors[i] = Kit.pivotAttachment(ctx, "AuraAnchor", p)
	end
	ctx.sites[8] = d.anchors

	-- Row 4: the body volume, the abdomen and the two middle leg joints.
	local sites = { ctx.bodyBox }
	if abdomen then
		table.insert(sites, abdomen)
	end
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and (b.Name == "Leg2L" or b.Name == "Leg3R") then
			table.insert(sites, b)
		end
	end
	ctx.sites[4] = sites

	-- Row 10: the orbit's centre at the anchors' mean height.
	local mean = 0
	for _, spec in ANCHORS do
		mean += spec[2]
	end
	ctx.sites[10] = { Kit.pivotAttachment(ctx, "AuraRimOrbit", Vector3.new(cx, mean / #ANCHORS * H, cz)) }

	-- Row 6: the low front thread, 0.1H ahead of the forelegs' tips.
	local front = lo.Z - 0.1 * H
	d.frontA = Kit.pivotAttachment(ctx, "AuraFront0", Vector3.new(cx - 0.4 * R, 0.15 * H, front))
	d.frontB = Kit.pivotAttachment(ctx, "AuraFront1", Vector3.new(cx + 0.4 * R, 0.15 * H, front))
end

local function thread(ctx, rowIndex, a0, a1, width, opacityOverride)
	local colours, opacity = ctx.colours(rowIndex)
	opacity = opacityOverride or opacity
	local beam = Instance.new("Beam")
	beam.Name = ("Aura%02d_Thread"):format(rowIndex)
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Texture = ctx.texture("TX.Thread")
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = math.max(0.5, ctx.H * 0.35)
	beam.TextureSpeed = 0.4
	beam.Color = ColorSequence.new(colours[1])
	beam.Width0, beam.Width1 = width, width
	beam.FaceCamera = true
	beam.Segments = 2
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Brightness = 1.2
	beam.Transparency = NumberSequence.new(1 - opacity)
	beam.Parent = ctx.folder
	local item = ctx.register(rowIndex, "beam", beam, { opacity = opacity })
	return beam, item
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 6.
	thread(ctx, 6, d.frontA, d.frontB, 0.025 * H)
	-- Row 7: six threads, crest to anchor. The far end follows its bobbing gem (see step).
	d.threads = {}
	for i, anchor in d.anchors do
		local tip = ctx.attachment(ctx.model.PrimaryPart, "AuraThreadTip", Vector3.zero)
		tip.WorldPosition = anchor.WorldPosition
		local beam = thread(ctx, 7, d.crest, tip, 0.04 * H)
		d.threads[i] = { beam = beam, tip = tip, anchor = anchor }
	end
	-- Row 7's bead: a small core sphere riding the plucked thread.
	local bead = Instance.new("Part")
	bead.Name = "Aura07_Bead"
	bead.Shape = Enum.PartType.Ball
	bead.Size = Vector3.one * 0.08 * H
	bead.Material = Enum.Material.Neon
	bead.Color = ctx.palette.core
	bead.Anchored = true
	bead.CanCollide, bead.CanQuery, bead.CanTouch, bead.CastShadow = false, false, false, false
	bead.Transparency = 1
	bead.Parent = ctx.folder
	d.bead = ctx.register(7, "mesh", bead, { size = bead.Size, opacity = 1, site = d.crest, lift = 0 })
	Kit.absolute(ctx, d.bead)
	d.bead.state.a = 0
	-- Row 9: a pale sparkle burst at each anchor when a bead arrives.
	d.sparks = {}
	local row9 = ctx.layers[9]
	for i, anchor in d.anchors do
		local e, opacity = ctx.emitter(9, nil, anchor)
		e.Rate = 0
		e.Speed = NumberRange.new(0.15 * H, 0.35 * H)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 3
		d.sparks[i] = e
		ctx.register(9, "emitter", e, { rate = 0, opacity = opacity, mover = "MV.Lock", state = ctx.state(row9, i, 6) })
	end
	d.gems = ctx.items(8)
	d.pluckDue, d.last = PLUCK_EVERY * 0.5, 0
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.threads then
		return
	end
	-- Thread tips sit on the gems (the gems bob 0.03H on the generic MV.Bob).
	for i, t in d.threads do
		local gem = d.gems[i]
		local p = if gem and gem.instance then gem.instance.Position else t.anchor.WorldPosition
		t.tip.WorldPosition = p
	end
	local live = f.visible ~= false and not f.penHeld
	-- Pluck: every 1.5 s, one thread (never the same twice running) brightens and carries a bead out.
	if live then
		d.pluckDue -= dt
		if d.pluckDue <= 0 then
			d.pluckDue += PLUCK_EVERY
			local pick = math.random(1, #d.threads - 1)
			if pick >= d.last then
				pick += 1
			end
			d.last, d.pluck, d.pluckAt, d.arrived = pick, d.threads[pick], now, false
		end
	end
	for _, t in d.threads do
		if t ~= d.pluck then
			t.beam.Brightness = 1.2
			t.beam.Width0, t.beam.Width1 = 0.04 * ctx.H, 0.04 * ctx.H
		end
	end
	local bead = d.bead
	if d.pluck and d.pluckAt then
		local u = (now - d.pluckAt) / BEAD_TIME
		local t = d.pluck
		if u <= 1 then
			local from, to = d.crest.WorldPosition, t.tip.WorldPosition
			bead.state.place = CFrame.new(from:Lerp(to, Kit.smooth(u)))
			bead.state.a = if f.quiet then 0.2 else 1
			-- The plucked thread thrums: brighter and a little wider, settling as the bead runs out.
			local k = 1 - u * 0.5
			t.beam.Brightness = 1.2 + 2.2 * k
			local w = 0.04 * ctx.H * (1 + 0.6 * k * (0.5 + 0.5 * math.sin(now * 60)))
			t.beam.Width0, t.beam.Width1 = w, w
		else
			bead.state.a = 0
			if not d.arrived then
				d.arrived = true
				local i = table.find(d.threads, t)
				local e = i and d.sparks[i]
				if e and live then
					local n = math.max(1, math.floor(SPARKS * (f.strength or 1) * (if f.reduced then 0.4 else 1) + 0.5))
					Kit.emit(ctx, e, n)
				end
			end
			t.beam.Brightness = 1.2
		end
	else
		bead.state.a = 0
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
