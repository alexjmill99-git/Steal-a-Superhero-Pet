--!nonstrict
-- S23 Cloudseed: signature module for its tier II aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S23.md (rows arrive from PetAuraCatalog).
--
--   row 4   CU.SproutCloud rises from the tops of the upper gill pods, upright (no random spin) and untinted: the bake carries the
--           puff in main and the leaves in leaf. It plays over its baked 1.6 s life
--   row 5   four small puffs, one on each pod pair: the upper and lower pods on each side
--   row 6   the seed kernel orbits the body at 1.0R over 5 s, in the pet's horizontal plane. Every quarter turn it
--           drops a leaf shoot (MK.Petal, 0.1H) on the floor under it, which grows in 0.2 s and fades in 1 s. Each
--           shoot is fixed in the pet's frame, so nothing is left behind as it walks
--   row 7   the leaves and petals drift upward
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local SPROUT_LIFE = 1.6
local SHOOT_GROW, SHOOT_FADE = 0.2, 1.0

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
	local H = ctx.H
	local pods = {}
	for _, s in { "L", "R" } do
		local g = bone(ctx, "Gill" .. s)
		if g then
			local out = if s == "L" then -1 else 1
			-- The pods fan up and back from the gill root: one point on the upper pair, one on the lower.
			table.insert(pods, Kit.boneAttachment(ctx, g, "AuraPodUpper" .. s, Vector3.new(out * 0.04 * H, 0.12 * H, 0.06 * H)))
			table.insert(pods, Kit.boneAttachment(ctx, g, "AuraPodLower" .. s, Vector3.new(out * 0.08 * H, -0.05 * H, 0.14 * H)))
		end
	end
	if #pods > 0 then
		ctx.sites[5] = pods
		-- Row 4 rises from the tops of the upper pods (the gill root is inside the pod mesh, where a puff is hidden).
		local tops = {}
		for _, s in { "L", "R" } do
			local g = bone(ctx, "Gill" .. s)
			if g then
				local out = if s == "L" then -1 else 1
				table.insert(tops, Kit.boneAttachment(ctx, g, "AuraSproutFrom" .. s, Vector3.new(out * 0.06 * H, 0.2 * H, 0.04 * H)))
			end
		end
		ctx.sites[4] = tops
	end
	-- Row 6: the orbit centre carries the pivot's axes, at the body's middle height.
	local body = bone(ctx, "Body")
	if body then
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraSeedOrbit", Vector3.zero) }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(SPROUT_LIFE * 0.95, SPROUT_LIFE * 1.05)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.LightEmission = 0.15
		-- Rising: each puff climbs about 0.25H over its life, spreading a little.
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(18, 18)
		e.Speed = NumberRange.new(0.13 * H, 0.18 * H)
		e.Acceleration = Vector3.zero
		e.Drag = 0
	end
	for _, item in ctx.items(7) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(35, 35)
		e.Speed = NumberRange.new(0.12 * H, 0.25 * H)
		e.Acceleration = Vector3.new(0, 0.05 * H, 0)
	end
	d.gem = ctx.items(6)[1]
	d.shoots = {}
	d.lastQuarter = nil
	local entry = ctx.mesh("MK.Petal")
	if entry then
		d.petal = entry
		for k = 1, 3 do
			ctx.withMesh("Petal", entry.meshId, function(m)
				m.Name = "Aura06_LeafShoot"
				m.Color = ctx.palette.leaf
				m.Material = Enum.Material.SmoothPlastic
				m.Anchored = true
				m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
				m.Transparency = 1
				m.Size = entry.nativeSize * 0.1 * H
				m.Parent = ctx.folder
				table.insert(d.shoots, { part = m, at = -10, offset = nil })
			end)
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local gem = d.gem
	if not gem then
		return
	end
	local s = gem.state
	-- The gem's angle on its orbit (MV.Orbit: phase + t * 2pi / period); a new quarter drops a shoot.
	local turns = (s.phase + now * math.pi * 2 / s.period) / (math.pi * 2)
	local quarter = math.floor(turns * 4)
	local pivot = ctx.model:GetPivot()
	if d.lastQuarter ~= quarter then
		local first = d.lastQuarter == nil
		d.lastQuarter = quarter
		if not first and gem.instance and #d.shoots > 0 and f.visible then
			local shoot = d.shoots[quarter % #d.shoots + 1]
			local p = pivot:PointToObjectSpace(gem.instance.Position)
			local groundY = (f.groundY or pivot.Position.Y) - pivot.Position.Y
			shoot.offset = Vector3.new(p.X, groundY, p.Z)
			shoot.yaw = (quarter * 1.7) % (math.pi * 2)
			shoot.at = now
		end
	end
	for _, shoot in d.shoots do
		local age = now - shoot.at
		local part = shoot.part
		if shoot.offset and age >= 0 and age < SHOOT_GROW + SHOOT_FADE then
			local grow = Kit.smooth(age / SHOOT_GROW)
			local fade = 1 - math.clamp((age - SHOOT_GROW) / SHOOT_FADE, 0, 1)
			part.Size = d.petal.nativeSize * 0.1 * H * math.max(grow, 0.05)
			local root = pivot * CFrame.new(shoot.offset) * CFrame.Angles(0, shoot.yaw, 0)
			part.CFrame = root * CFrame.new(0, part.Size.Y * 0.5, 0) * CFrame.Angles(math.rad(-12), 0, 0)
			part.Transparency = 1 - fade * f.strength
		else
			part.Transparency = 1
		end
	end
end

function Sig.destroy(ctx)
	for _, shoot in ctx.data.shoots or {} do
		shoot.part:Destroy()
	end
	table.clear(ctx.data)
end

return Sig
