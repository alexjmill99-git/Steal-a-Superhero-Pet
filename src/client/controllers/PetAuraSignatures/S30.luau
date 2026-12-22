--!nonstrict
-- S30 Macewing: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S30.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the growth print spreads, wilts and regrows over 6 s (its flipbook stretched to the note's cycle)
--   row 4   the wing feathers lift rather than fall (a light upward pull)
--   row 7   CU.WingSpirit stands behind the falcon's elbows, its base on the floor, its wings opening and half
--           closing in the bake's own 5 s loop: the sheet played twice (storm alpha-blended at 45%, main additive)
--   row 8   CU.BeetleMoth: an emitter crawling a 0.8R circle on the print once every 6 s; each beetle walks with it,
--           then opens and lifts away (a rising pull on the particle once it has opened)
--   row 9   the glyphs drift beside the spirit: either side of it and one above
--   row 10  the accent glow pulses on the mace head every 2 s, not on the bird's head
-- and runs the 8 s beat: the mace glows and only the growth pauses (0.6 s); a main ring hits the ground, the whole
-- print blooms at once and a bare sapling (MK.BranchTree, main) shoots up to 1.0H (1 s); it comes apart into 24
-- FB.Feather over the decay (1.5 s). Reduced Effects holds the peak pose without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [7] = true, [8] = true }

local SPIRIT = 5 -- the spirit's baked loop
local GROWTH = 6 -- row 1's cycle
local CRAWL = 6 -- row 8's circuit
local MOTH_LIFE = 2

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz = cx, cz

	-- Row 7: behind the elbows. The wing elbows sit at the back of the rig's span; the spirit's card (1.5H, its base
	-- 0.39 of the card below the centre in the baked cell) stands a little behind the deeper elbow.
	local back = cz
	for _, e in ctx.site("forearms") do
		back = math.max(back, Kit.rest(ctx, e).Z)
	end
	back = math.max(back, cz) + 0.25 * ctx.R
	local size = 1.5 * ctx.H
	d.spiritSize = size
	d.spirit = Kit.pivotAttachment(ctx, "AuraWingSpirit", Vector3.new(cx, 0.39 * size, back))

	-- Row 9: glyphs beside the spirit and over it.
	ctx.sites[9] = {
		Kit.pivotAttachment(ctx, "AuraGlyphL", Vector3.new(cx - 0.46 * size, 0.55 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphR", Vector3.new(cx + 0.46 * size, 0.55 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphTop", Vector3.new(cx, 0.9 * size, back)),
	}

	-- Row 10: the mace head. The mace hangs from the right talon grip; its head is the lowest, most forward part
	-- below the grip (measured on the live rig, see MACE below).
	local grip = nil
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == "TalonGrip" then
			grip = b
		end
	end
	if grip then
		d.mace = Kit.boneAttachment(ctx, grip, "AuraMaceHead", Sig.MACE * ctx.H)
		ctx.sites[10] = { d.mace }
	end
end

-- Mace head offset from the right talon grip, in pivot axes and H units. Measured on the live rig in Play (10 Dec):
-- the skin carries no separate mace below the grip; the closed right talon at 0.04H is the mace head, so the glow
-- sits on the grip itself.
Sig.MACE = Vector3.new(0, 0, 0)

local function card(ctx, rowIndex, parent, life, size)
	local e = ctx.emitter(rowIndex, nil, parent)
	e.Rate = 0
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Lifetime = NumberRange.new(life, life)
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Speed = NumberRange.new(0)
	e.SpreadAngle = Vector2.zero
	e.Acceleration = Vector3.zero
	e.Size = NumberSequence.new(size)
	return e
end

-- The back figure stands behind the pet as the camera sees it: each frame its card is placed on the far side of the
-- body from the camera (its sheet distance behind the body's centre), its glyph and fist anchors kept beside it along
-- the camera's right. The pet's near surfaces are then always in front of the card, so the card needs only a small
-- ZOffset; a large one pushed it into the floor and cut its lower half (Play check 10 Dec, S26). Rigid with the pet:
-- nothing trails.
local function setupBack(ctx)
	local d = ctx.data
	if not d.spirit then
		return
	end
	local pivot = ctx.model:GetPivot()
	local s = pivot:PointToObjectSpace(d.spirit.WorldPosition)
	local lo, hi = Kit.bounds(ctx)
	local cz = (lo.Z + hi.Z) * 0.5
	local back = { centre = Vector3.new(s.X, s.Y, cz), dist = math.max(0, s.Z - cz), sats = {} }
	for _, a in d.spirit.Parent:GetChildren() do
		if a:IsA("Attachment") and (a.Name:match("^AuraGlyph") or a.Name:match("^AuraFist")) then
			local p = pivot:PointToObjectSpace(a.WorldPosition)
			table.insert(back.sats, { a = a, x = p.X - s.X, y = p.Y - s.Y })
		end
	end
	for k, sp in d.spirits do
		sp.e.ZOffset = if k == 1 then -0.6 else -0.5 -- the fill under the outline
	end
	d.back = back
end

local function placeBack(ctx)
	local d = ctx.data
	local b = d.back
	if not b then
		return
	end
	local pivot = ctx.model:GetPivot()
	local centre = pivot:PointToWorldSpace(b.centre)
	local cam = workspace.CurrentCamera
	local away = if cam then (centre - cam.CFrame.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	if away.Magnitude < 0.05 then
		away = -pivot.LookVector * Vector3.new(1, 0, 1)
	end
	away = away.Unit
	local p = centre + away * b.dist
	-- the small ZOffset still sinks the card by about 0.6 x the slope of the camera's ray to the floor under it
	local lift = 0.02 * d.spiritSize
	if cam then
		local ray = Vector3.new(p.X, ctx.ground.Position.Y, p.Z) - cam.CFrame.Position
		if ray.Magnitude > 0.1 then
			lift += 0.6 * math.max(0, -ray.Unit.Y)
		end
	end
	p += Vector3.yAxis * lift
	d.spirit.WorldPosition = p
	local right = away:Cross(Vector3.yAxis)
	for _, s in b.sats do
		s.a.WorldPosition = p + right * s.x + Vector3.yAxis * s.y
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 1: the growth cycle is 6 s.
	for _, item in ctx.items(1) do
		if item.instance then
			item.instance.Lifetime = NumberRange.new(GROWTH * 0.95, GROWTH * 1.05)
		end
	end
	-- Row 4: feather licks lift.
	for _, item in ctx.items(4) do
		if item.instance then
			item.instance.Acceleration = Vector3.new(0, 0.35 * H, 0)
		end
	end

	-- Row 7: the spirit, one sheet twice.
	local texture = ctx.texture("CU.WingSpirit")
	d.spirits = {}
	for k, spec in
		{
			{ colour = ctx.palette.storm, light = 0, opacity = 0.45, z = -2.6 },
			{ colour = ctx.palette.main, light = 1, opacity = 0.9, z = -2.5 },
		}
	do
		local e = card(ctx, 7, d.spirit, SPIRIT * 3, d.spiritSize)
		e.Name = ("Aura07_BackFigure%d"):format(k)
		e.Texture = texture
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(64 / SPIRIT)
		e.Color = ColorSequence.new(spec.colour)
		e.LightEmission = spec.light
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.ZOffset = spec.z * math.max(1, math.max(ctx.L, ctx.W) / 2.5)
		e.Transparency = NumberSequence.new(1 - spec.opacity)
		d.spirits[k] = { e = e, opacity = spec.opacity }
	end
	d.spiritDue = 0

	-- Row 8: one emitter crawling the 0.8R circle; the beetles walk with it, then lift once they have opened.
	d.crawl = ctx.attachment(ctx.ground, "AuraBeetleCrawl", Vector3.new(0.8 * R, 0.03 * H, 0))
	local moth = ctx.emitter(8, nil, d.crawl)
	moth.Name = "Aura08_BeetleMoth"
	moth.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	moth.Lifetime = NumberRange.new(MOTH_LIFE, MOTH_LIFE)
	moth.Orientation = Enum.ParticleOrientation.FacingCamera
	moth.Rotation = NumberRange.new(0)
	moth.RotSpeed = NumberRange.new(0)
	moth.Size = NumberSequence.new(0.1 * H)
	moth.EmissionDirection = Enum.NormalId.Top
	moth.SpreadAngle = Vector2.new(70, 70)
	moth.Speed = NumberRange.new(0.02 * H, 0.06 * H)
	-- Half the life walking at floor level, then the rise: s = a t^2 / 2 climbs about 1.0H by the end.
	moth.Acceleration = Vector3.new(0, 0.5 * H, 0)
	moth.Drag = 0
	local mothItem = ctx.register(8, "emitter", moth, { rate = ctx.layers[8].rate or 6, opacity = 1 })
	d.moth = mothItem
	d.crawlAngle = 0

	-- Beat: the sapling and its feathers.
	d.ring = ctx.ground:FindFirstChild("AuraRingOut", true)
	if d.ring then
		d.ring.Color = ColorSequence.new(ctx.palette.main)
	end
	local tree = ctx.mesh("MK.BranchTree")
	if tree then
		ctx.withMesh("BranchTree", tree.meshId, function(m)
			m.Name = "AuraBeat_Sapling"
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Color = ctx.palette.main
			m.Material = Enum.Material.Neon
			m.Transparency = 1
			m.Parent = ctx.folder
			d.sapling, d.treeNative = m, tree.nativeSize
		end)
	end
	d.featherAt = ctx.attachment(ctx.ground, "AuraSaplingFeathers", Vector3.new(0, 0.5 * H, 0))
	local fe = ctx.emitter(4, "FB.Feather", d.featherAt)
	fe.Name = "AuraBeat_SaplingFeathers"
	fe.Rate = 0
	fe.Color = ColorSequence.new(ctx.palette.main, ctx.palette.second)
	fe.Size = NumberSequence.new(0.2 * H)
	fe.Lifetime = NumberRange.new(1.2, 1.6)
	fe.Speed = NumberRange.new(0.2 * H, 0.45 * H)
	fe.SpreadAngle = Vector2.new(180, 180)
	fe.Acceleration = Vector3.new(0, 0.15 * H, 0)
	fe.Drag = 2
	d.feathers = fe
	setupBack(ctx)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.featherSent, d.bloomed = nil, nil, nil, nil
		for _, item in ctx.items(10) do
			item.beatBright, item.beatSize, item.beatRate = nil, nil, nil
		end
		return
	end
	d.stage, d.p = i, p
	if i == 1 then
		-- Only the growth pauses: undo the default freeze of the body layers, freeze the print.
		for _, item in ctx.items(1) do
			if item.instance then
				item.instance.TimeScale = if p < 1 then 0 else 1
			end
		end
		for _, idx in { 4, 5, 6, 9, 10 } do
			for _, item in ctx.items(idx) do
				if item.kind == "emitter" and item.instance then
					item.instance.TimeScale = 1
				end
				item.frozen = nil
			end
		end
		-- The mace head glows up.
		for _, item in ctx.items(10) do
			item.beatSize = 1 + 1.2 * p
			item.beatRate = 3
		end
	elseif i == 2 then
		for _, item in ctx.items(1) do
			if item.instance then
				item.instance.TimeScale = 1
				if not d.bloomed then
					item.instance:Emit(2) -- the whole print blooms at once
				end
			end
		end
		d.bloomed = true
	elseif i == 3 and not d.featherSent and d.feathers and not f.reduced then
		d.featherSent = true
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	placeBack(ctx)
	local live = f.visible ~= false
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end

	-- Row 7: the spirit.
	local backRuns = live and not f.quiet and not f.penHeld
	if backRuns then
		d.spiritDue -= dt
		if d.spiritDue <= 0 then
			d.spiritDue += SPIRIT * 3
			for _, s in d.spirits do
				Kit.emit(ctx, s.e, 1)
			end
		end
	elseif not d.spiritCleared then
		for _, s in d.spirits do
			s.e:Clear()
		end
		d.spiritDue = 0
	end
	d.spiritCleared = not backRuns
	local strength = f.strength or 1
	if not d.shownStrength or math.abs(d.shownStrength - strength) > 0.04 then
		d.shownStrength = strength
		for _, s in d.spirits do
			s.e.Transparency = NumberSequence.new(math.clamp(1 - s.opacity * strength, 0, 1))
		end
	end

	-- Row 8: the crawl point goes round the 0.8R circle once every 6 s.
	d.crawlAngle = (d.crawlAngle + dt * math.pi * 2 / CRAWL) % (math.pi * 2)
	d.crawl.Position = Vector3.new(math.cos(d.crawlAngle) * 0.8 * R, 0.03 * H, math.sin(d.crawlAngle) * 0.8 * R)

	-- Row 10: the mace glow pulses every 2 s.
	for _, item in ctx.items(10) do
		if not d.stage then
			item.beatSize = 1 + 0.35 * math.max(0, math.sin(now * math.pi))
		end
	end

	-- Beat: the sapling grows during the peak and comes apart over the decay.
	local m = d.sapling
	if m then
		local stage, p = d.stage, d.p or 0
		local k, alpha = 0, 0
		if stage == 2 then
			k, alpha = Kit.smooth(math.min(1, p * 2.2)), 1
			if f.reduced then
				k = 1
			end
		elseif stage == 3 then
			k, alpha = 1, 1 - Kit.smooth(p)
		end
		if alpha > 0.01 then
			local tall = d.treeNative.Y
			local s = H / tall * math.max(k, 0.02)
			m.Size = d.treeNative * s
			local base = ctx.ground.Position
			m.CFrame = CFrame.new(base + Vector3.yAxis * (m.Size.Y * 0.5)) * ctx.model:GetPivot().Rotation
			m.Transparency = 1 - 0.85 * alpha * strength
		else
			m.Transparency = 1
		end
		if stage == 3 and d.feathers and not f.reduced then
			-- 24 feathers over the 1.5 s decay.
			d.featherAcc = (d.featherAcc or 0) + dt * 24 / 1.5
			local n = math.floor(d.featherAcc)
			if n > 0 then
				d.featherAcc -= n
				d.featherAt.Position = Vector3.new(0, H * (0.25 + 0.6 * math.random()), 0)
				Kit.emit(ctx, d.feathers, n)
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
