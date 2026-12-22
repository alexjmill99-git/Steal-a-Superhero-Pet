--!nonstrict
-- L11 Icewire: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L11.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 3, 11   the Bloom and the light at the crown, between the two loops of the helmet
--   row 4   three static emitters on the shoulder armour: the two wing shoulders and the mantle between them
--   row 5   the wingtip arcs sit at the wrists (the rig's wing chain ends there)
--   row 6   sparse chest specks in front of the breast, below the beak
--   row 7   the broadcast: six thin rings, three per crown loop, each rising 0.8H over 1.5 s and widening from
--           0.15H to 0.5H, staggered half a second apart, fading as they rise. A ring is invisible before it
--           reaches the tier's height cap, so the cap never pins it
--   row 8   the red interference flicker where the two ring sets cross, over the midline
--   row 9   a bolt between the two crown loops every 1.2 s
-- Tier III has no beat. The shroud rows (12, 13) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local RISE = 1.5 -- seconds per ring
local PER_LOOP = 3
local BOLT_EVERY = 1.2
local FLICKER_EVERY = 0.25

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function at(ctx, b, name, p: Vector3)
	if b then
		return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b))
	end
	return Kit.pivotAttachment(ctx, name, p)
end

-- The helmet's two crown loops, from the head bone (measured on the reworked rig, 12 Dec): they stand either
-- side of the helmet's crest, 0.27W apart, their tops at 0.93H.
local LOOP_X, LOOP_Y, LOOP_Z = 0.09, 0.9, 0.06 -- W, H, L units in the pivot frame

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local head = bone(ctx, "Head")
	local body = bone(ctx, "Body")
	local hx = if head then Kit.rest(ctx, head).X else 0
	local loops = {}
	for _, side in { -1, 1 } do
		table.insert(loops, at(ctx, head, "AuraCrownLoop", Vector3.new(hx + side * LOOP_X * W, LOOP_Y * H, LOOP_Z * L)))
	end
	d.loops = loops
	local mid = at(ctx, head, "AuraCrownMid", Vector3.new(hx, LOOP_Y * H, LOOP_Z * L))
	ctx.sites[3] = { mid }
	ctx.sites[11] = { mid }
	ctx.sites[9] = { at(ctx, head, "AuraCrownBolt", Vector3.new(hx, (LOOP_Y + 0.02) * H, LOOP_Z * L)) }
	ctx.sites[8] = { at(ctx, head, "AuraCrossing", Vector3.new(hx, (LOOP_Y + 0.28) * H, LOOP_Z * L)) }
	-- Row 4: the shoulder armour.
	local s4 = {}
	for _, n in { "WingL", "WingR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(s4, ctx.attachment(b, "AuraShoulder", Vector3.zero))
		end
	end
	table.insert(s4, at(ctx, body, "AuraMantle", Vector3.new(0, 0.52 * H, 0.08 * L)))
	ctx.sites[4] = s4
	-- Row 5: the wrists.
	local s5 = {}
	for _, n in { "WristL", "WristR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(s5, ctx.attachment(b, "AuraWingtip", Vector3.zero))
		end
	end
	if #s5 > 0 then
		ctx.sites[5] = s5
	end
	-- Row 6: before the breast, under the beak.
	ctx.sites[6] = { at(ctx, body, "AuraChest", Vector3.new(0, 0.42 * H, -0.3 * L)) }
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 7: rings placed here.
	d.rings = {}
	for i, item in ctx.items(7) do
		Kit.absolute(ctx, item)
		item.loop = ((i - 1) % 2) + 1
		item.offset = ((i - 1) // 2) / PER_LOOP * RISE
		table.insert(d.rings, item)
	end
	d.ringEntry = ctx.mesh("MK.RingTorus")
	-- Rows 8 and 9: driven here.
	d.flicker, d.bolts = {}, {}
	for _, item in ctx.items(8) do
		item.rate = 0
		item.mover = "MV.Lock"
		item.instance.Lifetime = NumberRange.new(0.12, 0.2)
		table.insert(d.flicker, item)
	end
	for _, item in ctx.items(9) do
		item.rate = 0
		item.mover = "MV.Lock"
		item.instance.Rotation = NumberRange.new(-20, 20)
		table.insert(d.bolts, item)
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pivot = ctx.model:GetPivot()
	local floorY = f.groundY or (pivot.Position.Y)
	local capTop = floorY + 1.4 * H
	local entry = d.ringEntry
	for _, item in d.rings or {} do
		local loop = d.loops[item.loop]
		if loop and item.instance then
			if not item.dressed then
				item.dressed = true
				item.instance.Material = Enum.Material.Neon
			end
			local p = ((now + item.offset + (item.loop - 1) * RISE / PER_LOOP * 0.5) % RISE) / RISE
			local base = loop.WorldPosition
			local y = base.Y + 0.8 * H * p
			local width = 0.15 + (0.5 - 0.15) * p -- H
			-- Fade in quickly, then out as it rises; gone before the cap.
			local room = math.max(0.05, capTop - base.Y - width * H * (entry and entry.nativeSize.Y or 0.1) * 0.5)
			local reachP = math.clamp(room / (0.8 * H), 0.05, 1)
			local fade = math.clamp(1 - p / reachP, 0, 1)
			local a = math.min(1, p * 8) * fade ^ 0.8
			item.state.place = CFrame.new(base.X, y, base.Z) * pivot.Rotation
			item.state.k = width / 0.5 -- the row's size is the 0.5H end width
			item.state.a = a
		end
	end
	-- Row 8: the interference flicker, in bursts.
	if not d.nextFlicker or now >= d.nextFlicker then
		d.nextFlicker = now + FLICKER_EVERY
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.flicker do
				if item.instance and item.instance.Parent and math.random() < 0.85 then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
	-- Row 9: the bolt.
	if not d.nextBolt or now >= d.nextBolt then
		d.nextBolt = now + BOLT_EVERY
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.bolts do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
