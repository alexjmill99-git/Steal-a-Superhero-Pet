--!nonstrict
-- L10 Steelcoat: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L10.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the GP.Sigil prints are the framework's; CU.HexPlate is one flat card over them on the ground carrier,
--           turning once in 20 s (baked in colour, played white), the print's full width, inside the pink sigil rim
--   row 5   the pink glints sit on the two forepaws only (the rig's "feet" family is all four paws)
--   row 6   the cannonball hangs 0.3H over the raised right forepaw, bobbing gently over 2.4 s; Metal
--   row 7   the hex shell: every 4 s its panels fly in round the ball (it spins down and closes from 2.2x), lock
--           for 1.2 s, then release (it opens out and fades); main with a second-colour seam shell
--   row 8   the chrome sweep: one band crosses the body every 4 s in 0.4 s
-- Tier II has no beat. The shroud rows (10, 11) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local PLATE_LOOP = 4 -- seconds: the HexPlate bake's loop
local PLATE_TURN = 20 -- seconds per turn
local SHELL_EVERY = 4
local SHELL_IN, SHELL_LOCK, SHELL_OUT = 0.5, 1.2, 0.6
local SWEEP_EVERY, SWEEP_LIFE = 4, 0.4

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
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
	local H = ctx.H
	-- Row 5: the forepaws.
	local paws = {}
	for _, n in { "FrontPawL", "FrontPawR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(paws, ctx.attachment(b, "AuraForepaw", Vector3.zero))
		end
	end
	if #paws > 0 then
		ctx.sites[5] = paws
	end
	-- Row 6: over the raised (right) forepaw; the row's 0.3H is the hang height, the bob is small.
	local paw = bone(ctx, "FrontPawR") or bone(ctx, "FrontLowerR")
	if paw then
		ctx.sites[6] = { Kit.boneAttachment(ctx, paw, "AuraBall", Vector3.new(0, 0.3 * H, -0.04 * H)) }
	end
	-- Row 8: the sweep sits on the body's centre, a little toward the camera so it lies over the fur.
	local lo, hi = Kit.bounds(ctx)
	local body = bone(ctx, "Body")
	local c = (lo + hi) * 0.5
	ctx.sites[8] = {
		if body
			then Kit.boneAttachment(ctx, body, "AuraSweep", c - Kit.rest(ctx, body))
			else Kit.pivotAttachment(ctx, "AuraSweep", c),
	}
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 1: the plate card over the sigil prints.
	local row = ctx.layers[1]
	local scale = groundScale(ctx)
	-- A ground print particle spans twice its Size, so the sheet's 1.0R is the print's radius. The plate matches
	-- that width (fix 1, 12 Dec 2026: at 1x it sat wholly under the marmot), capped at the 9-stud card limit.
	local size = math.min(9, 2 * ctx.length(row.size.value, row.size.unit) * scale)
	local card = Kit.card(ctx, {
		name = "Aura01_Plate",
		texture = ctx.texture("CU.HexPlate"),
		size = size,
		colour = Color3.new(1, 1, 1),
		surface = true,
		brightness = 1,
	})
	card.plate.Name = "Aura01_PlateCard"
	d.plate = card
	-- Row 6: the ball's bob is small: the 0.3H is its height over the paw.
	for _, item in ctx.items(6) do
		item.state.amplitude = 0.035 * H
	end
	d.balls = ctx.items(6)
	-- Row 7: the shell is placed here, on the ball.
	d.shells = {}
	for _, item in ctx.items(7) do
		Kit.absolute(ctx, item)
		table.insert(d.shells, item)
	end
	d.shellEntry = ctx.mesh("MK.SphereHex")
	-- Row 8: one band per sweep, driven here.
	d.sweeps = {}
	for _, item in ctx.items(8) do
		item.rate = 0
		item.mover = "MV.Lock"
		local e = item.instance
		e.Lifetime = NumberRange.new(SWEEP_LIFE)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.LightEmission = 1
		e.ZOffset = 1.2
		table.insert(d.sweeps, item)
	end
end

local function dressShell(ctx, d, item)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Metal
	part.Reflectance = 0.1
	local entry = d.shellEntry
	if not (entry and entry.outlineMeshId) then
		return
	end
	ctx.withMesh("SphereHexOutline", entry.outlineMeshId, function(o)
		if not part.Parent then
			o:Destroy()
			return
		end
		o.Name = "Aura07_ShellSeams"
		o.Color = ctx.palette.second
		o.Material = Enum.Material.Neon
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
		item.seams = o
	end)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	-- Row 1.
	if d.plate then
		local g = ctx.ground.CFrame
		local turn = (now % PLATE_TURN) / PLATE_TURN * math.pi * 2
		d.plate.place(g * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, 0, math.pi / 2))
		d.plate.set(math.floor((now % PLATE_LOOP) / PLATE_LOOP * 64))
		d.plate.alpha((if f.visible == false then 0 else 0.95) * f.strength)
	end
	-- Rows 6 and 7: the ball and its shell.
	local ball = d.balls and d.balls[1]
	local ballPart = ball and ball.instance
	if ballPart and not ball.dressed then
		ball.dressed = true
		ballPart.Material = Enum.Material.Metal
		ballPart.Reflectance = 0.15
	end
	for _, item in d.shells or {} do
		if item.instance and not item.dressed then
			dressShell(ctx, d, item)
		end
		local p = (now % SHELL_EVERY)
		local k, a, spin
		if p < SHELL_IN then
			local u = Kit.smooth(p / SHELL_IN)
			k, a, spin = 2.2 - 1.2 * u, u, (1 - u) * 2.5
		elseif p < SHELL_IN + SHELL_LOCK then
			k, a, spin = 1, 1, 0
		elseif p < SHELL_IN + SHELL_LOCK + SHELL_OUT then
			local u = (p - SHELL_IN - SHELL_LOCK) / SHELL_OUT
			k, a, spin = 1 + 0.9 * u, 1 - u, -u * 0.8
		else
			k, a, spin = 1, 0, 0
		end
		-- The ball's own site, read this frame (the ball part itself is placed after step, so it is a frame old).
		local site = ball and ball.site
		local at = if site and site:IsA("Attachment") then site.WorldCFrame
			elseif ballPart then ballPart.CFrame
			else ctx.model:GetPivot()
		item.state.place = CFrame.new(at.Position) * CFrame.Angles(0.4, spin + now * 0.3, 0.2)
		item.state.k = k
		item.state.a = a
		if item.seams and item.instance then
			local entry = d.shellEntry
			local scale = item.instance.Size.Y / entry.nativeSize.Y
			local want = (entry.outlineNativeSize or entry.nativeSize) * scale
			if (item.seams.Size - want).Magnitude > 1e-3 then
				item.seams.Size = want
			end
			item.seams.Transparency = math.max(item.instance.Transparency, 0.15)
		end
	end
	-- Row 8.
	if not d.nextSweep then
		d.nextSweep = now + 1.5
	end
	if now >= d.nextSweep then
		d.nextSweep = now + SWEEP_EVERY
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.sweeps do
				if item.instance and item.instance.Parent then
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.plate then
		d.plate.destroy()
	end
	table.clear(d)
end

return Sig
