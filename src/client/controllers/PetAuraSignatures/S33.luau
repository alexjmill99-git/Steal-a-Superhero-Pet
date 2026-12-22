--!nonstrict
-- S33 Cairnshell: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S33.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 2   twelve pebbles on a ring at 1.0R round the pet, hovering 0.03H off the floor, bobbing 0.02H in 4 s,
--           staggered
--   row 5   the strands rise from a box over the shell, not the torso centre
--   row 7   the front strands stand at the front edge of the shell
--   row 8   four cairn slabs balanced in a floating stack over the shell, widths 0.5H, 0.4H, 0.32H, 0.24H, each with
--           a moss cap. The stack starts just above the shell and is laid thin (thickness 0.17 of width, see the
--           sheet note) so its top stays under the sprawler height cap. The stack leans and balances (MV.Stack)
--   row 9   three thin rims round the stack at three heights, each tilted 8 degrees and precessing once in 7 s,
--           alternate directions, main and second
--   row 10  the crown sits low over the head, tipped forward so the back two points drop behind the skull
-- and runs the 9 s beat: the stack wobbles (0.6 s), comes apart and the four slabs hang frozen in a ring at 1.0R
-- (1.2 s), then reform in a new order with one main ring out on the floor (1.2 s). Reduced Effects holds the ring.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local WIDTHS = { 0.5, 0.4, 0.32, 0.24 } -- H, bottom to top (sheet row 8)
local THIN = 0.17 -- slab thickness over width: keeps the stack under the sprawler cap (sheet row 8 note)
local GAP = 0.025 -- H between floating slabs
local RING_TILT = math.rad(8)
local RING_PERIOD = 7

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
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local H, R = ctx.H, ctx.R
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5

	-- Row 2: twelve pebbles on a ring at 1.0R, on the ground carrier (it yaws with the pet).
	local pebble = ctx.mesh("MK.BoulderRound")
	local half = if pebble then pebble.nativeSize.Y * 0.05 * H * 0.5 else 0.1
	local ring = {}
	for i = 1, 12 do
		local a = (i - 1) / 12 * math.pi * 2 + 0.13
		local p = Vector3.new(cx + math.cos(a) * R, 0.03 * H + half, cz + math.sin(a) * R)
		local at = ctx.attachment(ctx.ground, "AuraPebble", p)
		at.Orientation = Vector3.new(0, (i * 47) % 360, 0)
		ring[i] = at
	end
	ctx.sites[2] = ring

	-- Shell: the body bone carries the back; the stack and its rims ride an attachment over the shell's top.
	local body = bone(ctx, "Body")
	local shellZ = if body then Kit.rest(ctx, body).Z else cz
	d.shellTop = hi.Y
	d.stackBase = Kit.pivotAttachment(ctx, "AuraStackBase", Vector3.new(cx, hi.Y + 0.03 * H, shellZ))

	-- Row 5: a box over the shell.
	local box = Instance.new("Part")
	box.Name = "AuraShellBox"
	box.Size = Vector3.new((hi.X - lo.X) * 0.7, 0.25 * H, (hi.Z - lo.Z) * 0.5)
	box.Transparency = 1
	box.Anchored = false
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.Massless = true
	box.CFrame = Kit.frame(ctx) * CFrame.new(cx, 0.78 * H, shellZ)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, Kit.skin(ctx)
	weld.Parent = box
	box.Parent = ctx.folder
	ctx.sites[5] = { box }

	-- Row 7: the front edge of the shell.
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraShellFront", Vector3.new(cx, 0.7 * H, shellZ - 0.27 * (hi.Z - lo.Z))) }

	-- Row 10: low over the head.
	local head = bone(ctx, "Head") or ctx.site("head")[1]
	if head then
		d.crown = Kit.boneAttachment(ctx, head, "AuraCrown", Vector3.new(0, 0.14 * H, 0.02 * H))
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 8: the slabs, sized step by step and laid thin.
	d.slabs = {}
	local entry = ctx.mesh("MK.CairnSlab")
	for i, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		local w = WIDTHS[i] or WIDTHS[#WIDTHS]
		if entry then
			local n = entry.nativeSize
			item.size = Vector3.new(n.X, THIN, n.Z) * w * H
		end
		d.slabs[i] = { item = item, width = w, thick = THIN * w * H }
	end
	d.order = { 1, 2, 3, 4 } -- slab index at each stack level, bottom to top
	-- Row 9: the rims.
	d.rims = {}
	for i, item in ctx.items(9) do
		Kit.absolute(ctx, item)
		-- The sheet's "thin rims": the kit torus's tube is 0.1 of its width, which at 0.6H hides the slabs it
		-- circles. Draw the tube at 0.4 of that so the stone stays the read.
		item.size = item.size * Vector3.new(1, 0.4, 1)
		d.rims[i] = item
	end
	-- Row 10: the crown, low and wide.
	d.crownItem = ctx.items(10)[1]
	if d.crownItem then
		Kit.absolute(ctx, d.crownItem)
		d.crownItem.size = d.crownItem.size * Vector3.new(1, 0.55, 1) -- low: flattened, width stays the sheet size
	end
	-- Row 2's pebbles: stone, no shine.
	d.pebbles = ctx.items(2)
	-- BT.RingOut fires in main (sheet beat, decay).
	for _, v in ctx.ground:GetDescendants() do
		if v.Name == "AuraRingOut" and v:IsA("ParticleEmitter") then
			v.Color = ColorSequence.new(ctx.palette.main)
		end
	end
	d.born = os.clock()
end

-- Stack levels: the centre height of each level above the stack base, bottom to top.
local function levels(d, H)
	local out, y = {}, 0
	for level, i in d.order do
		local s = d.slabs[i]
		if not s then
			continue
		end
		y += s.thick * 0.5
		out[level] = y
		y += s.thick * 0.5 + GAP * H
	end
	return out, y
end

local function dress(ctx, s)
	local part = s.item.instance
	s.dressed = true
	part.Material = Enum.Material.Slate
	-- The moss cap: a thin copy of the slab on its top face.
	local entry = ctx.mesh("MK.CairnSlab")
	if not entry then
		return
	end
	ctx.withMesh("CairnSlab", entry.meshId, function(m)
		if not part.Parent then
			m:Destroy()
			return
		end
		m.Name = "Aura08_MossCap"
		m.Size = Vector3.new(entry.nativeSize.X * 0.92, 0.05, entry.nativeSize.Z * 0.92) * s.width * ctx.H
		m.Color = ctx.palette.moss
		m.Material = Enum.Material.Grass
		m.Anchored = true
		m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
		m.Massless = true
		m.Parent = ctx.folder
		s.cap = m
	end)
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	-- The generic Scatter and Reform fade and shrink signature meshes; this beat keeps them whole.
	for _, s in d.slabs or {} do
		s.item.beatPush, s.item.beatAlpha, s.item.beatSize = nil, nil, nil
	end
	for _, item in d.rims or {} do
		item.beatPush, item.beatAlpha, item.beatSize = nil, nil, nil
	end
	if i == 0 then
		if d.stage == 3 or d.stage == 2 then
			d.order = d.nextOrder or d.order
		end
		d.stage, d.p, d.nextOrder = nil, nil, nil
		return
	end
	if i == 2 and not d.nextOrder then
		-- A new order for the reform: the base stays, the upper three turn round.
		local o = d.order
		d.nextOrder = { o[1], o[4], o[2], o[3] }
		d.scatterFrom = {}
		for k, s in d.slabs do
			d.scatterFrom[k] = s.world
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.slabs then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local H, R = ctx.H, ctx.R
	local base = d.stackBase.WorldCFrame
	local pivot = Kit.frame(ctx)
	local flat = CFrame.fromMatrix(base.Position, pivot.RightVector, UP)
	local entrance = Kit.smooth((t - d.born) / 1.2)
	local stage, p = d.stage, d.p or 0
	local lv, top = levels(d, H)
	local wobble = 0
	if stage == 1 then
		wobble = math.sin(t * 22) * math.rad(7) * Kit.smooth(p * 1.5)
	end
	-- MV.Stack's balance: the stack leans one way, the upper slabs answer the other way.
	local lean = math.sin(t * math.pi * 2 / 4) * math.rad(3)
	for level, i in d.order do
		local s = d.slabs[i]
		local item = s.item
		if item.instance and not s.dressed then
			dress(ctx, s)
		end
		local y = lv[level] or 0
		local sway = (if level % 2 == 0 then -1 else 1) * lean + wobble * (level / 4)
		local stacked = flat * CFrame.Angles(0, 0, sway * 0.5) * CFrame.new(0, y, 0) * CFrame.Angles(0, (i * 0.7) % 1, sway)
		local world = stacked
		if stage == 2 or stage == 3 then
			-- Hang frozen in a ring at 1.0R round the stack, each at its own level's height.
			local a = (i - 1) / 4 * math.pi * 2 + 0.4
			local hang = flat * CFrame.new(math.cos(a) * R, top * 0.35, math.sin(a) * R) * CFrame.Angles(0.25, a, 0.15)
			if stage == 2 then
				world = stacked:Lerp(hang, Kit.smooth(p / 0.3))
			else
				-- Reform into the new order.
				local newLv = levels({ order = d.nextOrder or d.order, slabs = d.slabs }, H)
				local newLevel = table.find(d.nextOrder or d.order, i) or level
				local target = flat * CFrame.new(0, newLv[newLevel] or y, 0) * CFrame.Angles(0, (i * 0.7) % 1, 0)
				world = hang:Lerp(target, Kit.smooth(p / 0.8))
			end
		end
		s.world = world
		item.state.place = world
		item.state.k = math.max(0.001, entrance)
		item.state.a = entrance
		if s.cap and item.instance then
			s.cap.CFrame = item.instance.CFrame * CFrame.new(0, s.thick * 0.5 + 0.02, 0)
			s.cap.Transparency = item.instance.Transparency
		end
	end
	-- Row 9: three rims round the stack at three heights, precessing in alternate directions.
	local frozen = stage == 2
	d.rimClock = (d.rimClock or 0) + (if frozen then 0 else dt)
	local heights = { (lv[1] or 0), ((lv[2] or 0) + (lv[3] or 0)) * 0.5, (lv[4] or top) }
	for k, item in d.rims do
		local dir = if k % 2 == 0 then -1 else 1
		local a = dir * d.rimClock * math.pi * 2 / RING_PERIOD + k * 2.1
		local tilt = CFrame.Angles(0, a, 0) * CFrame.Angles(RING_TILT, 0, 0)
		local y = heights[k] or 0
		item.state.place = flat * CFrame.new(0, y, 0) * tilt
		item.state.k = math.max(0.001, entrance)
		item.state.a = entrance
		if item.instance and not item.coloured then
			item.coloured = true
			item.instance.Color = if k == 2 then ctx.palette.second else ctx.palette.main
			item.instance.Material = Enum.Material.Neon
		end
	end
	-- Row 10: the crown, low over the head and tipped forward.
	local c = d.crownItem
	if c and d.crown then
		local bob = math.sin(t * math.pi * 2 / 4) * 0.015 * H
		c.state.place = (pivot.Rotation + d.crown.WorldPosition) * CFrame.new(0, bob, 0) * CFrame.Angles(math.rad(-24), 0, 0)
		c.state.k = math.max(0.001, entrance)
		c.state.a = entrance
	end
	for _, item in d.pebbles or {} do
		if item.instance and not item.styled then
			item.styled = true
			item.instance.Material = Enum.Material.Slate
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, s in d.slabs or {} do
		if s.cap then
			s.cap:Destroy()
		end
	end
	table.clear(d)
end

return Sig
