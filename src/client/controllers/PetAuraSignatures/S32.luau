--!nonstrict
-- S32 Faultline: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S32.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the dome smoke, the boulder orbit, the light and the shroud. This module places what
-- they cannot:
--   row 1   the split floor: CU.SplitFloor is one half-print, emitted on two ground anchors turned 180 degrees from
--           each other so the seam runs nose to tail. Over 3 s the two halves slip opposite ways along the seam by
--           0.1 stud each (0.2 apart), then snap back. One print per half every second (the row's 2 /s)
--   rows 3, 8, 10   the bloom, the seam sparkles and the light sit on the seam, not on the body
--   row 4   dust pours up from three points along the seam and falls back
--   row 5   the palm glows sit on the forepaws and pulse every 3 s
--   row 6   the front dust falls before the snout
--   row 7   four slate slabs, two beside each forepaw, tilted out like strata, each pair offset 0.1H in height. They
--           bob, and slide with their half of the floor. Rock, with a main edge shell
--   row 9   the three boulders orbit the body at mid height
-- Every piece is fixed in the pet's frame or on its ground carrier: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [1] = true }

local SLIP = 0.1 -- studs each half moves (0.2 between them)
local SLIP_TIME = 3
local PRINT_LIFE = 3.2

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
	d.cx, d.cz = cx, cz
	local g = ctx.ground
	-- Row 1: one anchor per half on the ground carrier (which yaws with the pet). Slid along Z in step.
	d.halves = {
		{ a = ctx.attachment(g, "AuraHalfL", Vector3.new(cx, 0, cz)), rot = 90, sign = 1 },
		{ a = ctx.attachment(g, "AuraHalfR", Vector3.new(cx, 0, cz)), rot = 270, sign = -1 },
	}
	-- Seam points along the body's length.
	local seam = {}
	for i, k in { -0.35, 0, 0.35 } do
		seam[i] = ctx.attachment(g, "AuraSeam", Vector3.new(cx, 0.02 * H, cz + k * (hi.Z - lo.Z)))
	end
	d.seam = seam
	ctx.sites[3] = { ctx.attachment(g, "AuraSeamBloom", Vector3.new(cx, 0.08 * H, cz)) }
	ctx.sites[4] = seam
	ctx.sites[8] = { seam[2] }
	ctx.sites[10] = { ctx.attachment(g, "AuraSeamLight", Vector3.new(cx, 0.3 * H, cz)) }
	-- Row 5: the forepaws (the rig names them FrontPaw).
	local paws = {}
	for _, n in { "FrontPawL", "FrontPawR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(paws, b)
		end
	end
	if #paws > 0 then
		ctx.sites[5] = paws
	end
	d.paws = paws
	-- Row 6: before the snout, low.
	local head = ctx.site("head")[1]
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.6 * H, lo.Z)
	ctx.sites[6] = { Kit.pivotAttachment(ctx, "AuraSnout", Vector3.new(hp.X, 0.35 * H, lo.Z - 0.05 * H)) }
	-- Row 9: orbit centre at mid height.
	ctx.sites[9] = { Kit.pivotAttachment(ctx, "AuraOrbitCentre", Vector3.new(cx, 0.4 * H, cz)) }
	-- Row 7: four slab rests in the pivot frame, two beside each forepaw, outboard. Side -1 is the pet's left.
	d.slabs = {}
	for _, spec in
		{
			{ "FrontPawL", -1, -0.10, 0.0 },
			{ "FrontPawL", -1, 0.12, 0.1 },
			{ "FrontPawR", 1, -0.10, 0.1 },
			{ "FrontPawR", 1, 0.12, 0.0 },
		}
	do
		local b = bone(ctx, spec[1])
		local p = if b then Kit.rest(ctx, b) else Vector3.new(spec[2] * 0.4 * ctx.W, 0, lo.Z + 0.3 * ctx.L)
		local x = p.X + spec[2] * 0.22 * H
		table.insert(d.slabs, {
			rest = Vector3.new(x, spec[4] * H, p.Z + spec[3] * H),
			side = spec[2],
			lean = spec[2] * math.rad(22),
			yaw = math.rad(spec[3] * 120),
		})
	end
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraSlabs", Vector3.new(cx, 0, cz)) }
end

local function edgeShell(ctx, item)
	local part = item.instance
	local entry = ctx.mesh("AK.Paver")
	if not (entry and entry.outlineMeshId) or item.shelled then
		return
	end
	item.shelled = true
	ctx.withMesh("PaverOutline", entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = "Aura07_PaverEdge"
		o.Size = entry.outlineNativeSize * 0.35 * ctx.H
		o.Color = ctx.palette.main
		o.Material = Enum.Material.Neon
		o.Transparency = 0.35
		o.Anchored, o.Massless = false, true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.CFrame = part.CFrame * CFrame.new(entry.outlineOffset * 0.35 * ctx.H)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = part, o
		weld.Parent = o
		o.Parent = ctx.folder
		item.edge = o
	end)
end

function Sig.build(ctx)
	local d = ctx.data
	local row = ctx.layers[1]
	d.prints = {}
	local tex = ctx.texture("CU.SplitFloor")
	for i, h in d.halves do
		local e, opacity = ctx.emitter(1, "CU.SplitFloor", h.a)
		e.Texture = tex
		e.Rotation = NumberRange.new(h.rot)
		e.RotSpeed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(PRINT_LIFE)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- baked in the sheet's colours
		e.Rate = 0
		h.e = e
		ctx.register(
			1,
			"emitter",
			e,
			{ rate = 0, opacity = opacity, mover = "MV.Ground", state = ctx.state(row, i, 2) }
		)
	end
	d.printRate = row.rate or 2
	d.printDue = 0
	-- Row 4: dust pours up from the seam and falls back.
	for _, item in ctx.items(4) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.8 * ctx.H, 1.1 * ctx.H)
		e.Acceleration = Vector3.new(0, -2.2 * ctx.H, 0)
		e.SpreadAngle = Vector2.new(14, 14)
	end
	-- Row 5: palm glows pulse every 3 s.
	d.palms = ctx.items(5)
	-- Row 7: slabs placed each frame.
	d.slabItems = ctx.items(7)
	for i, item in d.slabItems do
		Kit.absolute(ctx, item)
		item.slab = d.slabs[i]
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.halves then
		return
	end
	local live = f.visible ~= false
	local scale = (f.strength or 1) * (f.density or 1)
	-- Row 1: slip over 3 s, snap back.
	local p = (now % SLIP_TIME) / SLIP_TIME
	local slip = SLIP * p * p * (3 - 2 * p)
	for _, h in d.halves do
		h.a.Position = Vector3.new(d.cx, 0, d.cz + h.sign * slip)
	end
	if live then
		d.printDue -= dt * d.printRate * scale
		if d.printDue <= 0 then
			d.printDue += 2 -- one print per half each time: 2 particles
			for _, h in d.halves do
				Kit.emit(ctx, h.e, 1)
			end
		end
	end
	-- Row 5: palm pulse every 3 s.
	local pulse = 0.8 + 0.4 * (0.5 + 0.5 * math.sin(now * math.pi * 2 / 3))
	for _, item in d.palms or {} do
		item.beatSize = pulse
	end
	-- Row 7: slabs beside the paws, bobbing in pairs, sliding with their half's slip.
	local pivot = ctx.model:GetPivot()
	local H = ctx.H
	for i, item in d.slabItems or {} do
		local s = item.slab
		if s and item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Slate
				edgeShell(ctx, item)
			end
			local pair = if s.side < 0 then 0 else 1
			local bob = math.sin(now * math.pi * 2 / 4 + pair * math.pi) * 0.03 * H
			-- Left paw stands on the left half (sign +1 slips toward +Z), right on the right half.
			local half = if s.side < 0 then slip else -slip
			local at = s.rest + Vector3.new(0, bob, half)
			item.state.place = pivot
				* CFrame.new(at)
				* CFrame.Angles(0, s.yaw, 0)
				* CFrame.Angles(0, 0, s.lean)
				* CFrame.Angles(math.rad(-70), 0, 0)
			if item.edge then
				item.edge.Transparency = math.max(item.instance.Transparency, 0.35)
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
