--!nonstrict
-- L14 Foilroll: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L14.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   CU.CrinkleFoil is baked in its three sheet colours (main foil, accent crease, dark folds), so the
--           print plays white and alpha-blended (an additive print washes the foil out on sand)
--   row 4   five MK.PleatSheet foil strips on the shell band seams, alternating flanks. Each peels off its seam:
--           it lifts 0.4H out along the shell's surface normal while curling up to 130 degrees, flattens, then
--           vanishes, 2.5 s each, staggered 0.5 s. Foil material in main, with a welded copy just under it in
--           second, so the curl shows the coral underside
--   row 5   the glints sit on the five seams (where the strips lift)
--   row 6   the punch ring pops once every 3 s on the front-right shoulder (the source's punching fist)
-- Tier I has no beat. The shroud rows (8, 9) are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local REF_H = 4.302 -- the measured rig the seam layout was taken from (12 Dec 2026); scale with the live H
local STRIP_CYCLE = 2.5
local STAGGER = 0.5
local POP_EVERY = 3
local FLANK = math.rad(50) -- the seams sit 50 degrees down the shell from the spine
-- Seams (pivot space on the reference rig): z along the body, the shell's spine height and half-width there.
local SEAMS = {
	{ z = -2.7, top = 3.85, half = 2.05, side = 1 },
	{ z = -2.0, top = 4.0, half = 2.18, side = -1 },
	{ z = -1.3, top = 4.0, half = 2.25, side = 1 },
	{ z = -0.6, top = 3.8, half = 2.2, side = -1 },
	{ z = 0.1, top = 3.5, half = 2.19, side = 1 },
}
local SHELL_CENTRE_Y = 2.4
local CAP = 1.1 -- under the sheet's 1.15H height cap, measured on the drawn strip's box

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local k = ctx.H / REF_H
	d.k = k
	local body = bone(ctx, "Body")
	d.seams = {}
	local glints = {}
	for i, s in SEAMS do
		local a, b = s.half * k, (s.top - SHELL_CENTRE_Y) * k
		local p = Vector3.new(s.side * a * math.sin(FLANK), SHELL_CENTRE_Y * k + b * math.cos(FLANK), s.z * k)
		-- Outward normal of the shell's cross-section ellipse at that point.
		local n = Vector3.new(s.side * math.sin(FLANK) / a, math.cos(FLANK) / b, 0).Unit
		local at = if body
			then Kit.boneAttachment(ctx, body, "AuraSeam" .. i, p - Kit.rest(ctx, body))
			else Kit.pivotAttachment(ctx, "AuraSeam" .. i, p)
		d.seams[i] = { at = at, normal = n }
		table.insert(glints, at)
	end
	ctx.sites[5] = glints
	-- Row 6: the front-right shoulder, at the shell's leading edge.
	local front = bone(ctx, "FrontR")
	if front then
		ctx.sites[6] = { Kit.boneAttachment(ctx, front, "AuraShoulder", Vector3.new(0.35 * k, 0.75 * k, 0.1 * k)) }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 1: baked colour, played white and alpha-blended.
	for _, item in ctx.items(1) do
		item.instance.Color = ColorSequence.new(Color3.new(1, 1, 1))
		item.instance.LightEmission = 0
	end
	-- Row 4: the strips.
	d.strips = {}
	for i, item in ctx.items(4) do
		Kit.absolute(ctx, item)
		item.seam = d.seams[(i - 1) % #d.seams + 1]
		item.offset = (i - 1) * STAGGER
		table.insert(d.strips, item)
	end
	d.entry = ctx.mesh("MK.PleatSheet")
	-- Row 6: one pop per 3 s, driven here.
	d.pops = {}
	for _, item in ctx.items(6) do
		item.rate = 0
		item.mover = "MV.Lock"
		table.insert(d.pops, item)
	end
end

local function dress(ctx, d, item)
	local part = item.instance
	item.dressed = true
	part.Material = Enum.Material.Foil
	part.Reflectance = 0.2
	local under = part:Clone()
	under.Name = "Aura04_Underside"
	under.Color = ctx.palette.second
	under.Material = Enum.Material.SmoothPlastic
	under.Reflectance = 0
	under.Anchored = false
	under.Massless = true
	under.CFrame = part.CFrame * CFrame.new(0, 0, -0.04 * d.k)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = part, under
	w.Parent = under
	under.Parent = ctx.folder
	item.under = under
end

-- One strip's pose at phase u (0..1 of its 2.5 s): hinge lift along the normal, curl angle, scale, alpha.
local function pose(u)
	if u < 0.12 then
		local e = Kit.smooth(u / 0.12)
		return 0, 0, 0.4 + 0.6 * e, e
	elseif u < 0.45 then
		local e = Kit.smooth((u - 0.12) / 0.33)
		return e, e * math.rad(130), 1, 1
	elseif u < 0.7 then
		local e = Kit.smooth((u - 0.45) / 0.25)
		return 1, math.rad(130) - e * math.rad(115), 1, 1
	else
		local e = Kit.smooth((u - 0.7) / 0.3)
		return 1, math.rad(15), 1 - 0.85 * e, 1 - e
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local entry = d.entry
	for _, item in d.strips do
		local part = item.instance
		if part and not item.dressed then
			dress(ctx, d, item)
		end
		local seam = item.seam
		local u = ((now - item.offset) % STRIP_CYCLE) / STRIP_CYCLE
		local lift, curl, k, a = pose(u)
		local frame = seam.at.WorldCFrame -- pivot axes, riding the body bone
		local pivot = ctx.model:GetPivot()
		local n = frame:VectorToWorldSpace(seam.normal)
		local back = frame:VectorToWorldSpace(Vector3.zAxis)
		local x = back:Cross(n).Unit -- the strip's length runs along the seam
		local length = item.size.X * k
		local hinge = frame.Position + n * (lift * 0.4 * H)
		-- Lying flat: its height (+Y) runs back along the shell, its face (+Z) out along the normal. The curl turns it
		-- about the seam, lifting the free edge out and up.
		local flat = CFrame.fromMatrix(hinge, x, back)
		local cf = flat * CFrame.Angles(curl, 0, 0)
		-- Keep the strip's highest corner under the 1.15H cap (on the top seams the full lift would cross it): the
		-- hinge gives up just enough of its lift along the normal.
		local h = item.size.Y * k
		local top = -math.huge
		for _, c in { Vector3.new(-length / 2, 0, 0), Vector3.new(length / 2, 0, 0), Vector3.new(-length / 2, h, 0), Vector3.new(length / 2, h, 0) } do
			top = math.max(top, cf:PointToWorldSpace(c).Y)
		end
		local limit = pivot.Position.Y + CAP * H
		-- Feedback from the drawn strip's oriented box (thickness, the underside copy and the idle body bob are not in the
		-- corner estimate): any excess last frame is carried as extra drop, eased off slowly once it is under.
		if part then
			local hs, pc = part.Size * 0.5, part.CFrame
			local drawn = pc.Position.Y + math.abs(pc.RightVector.Y) * hs.X + math.abs(pc.UpVector.Y) * hs.Y + math.abs(pc.LookVector.Y) * hs.Z
			local err = drawn - limit
			item.extra = math.clamp((item.extra or 0) + (if err > 0 then err else err * 0.05), 0, 0.3 * H)
		end
		local over = top - limit + (item.extra or 0)
		if over > 0 and n.Y > 0.1 then
			-- Past its whole lift the hinge may slip up to 0.25H further down the flank (the strip's root then tucks under
			-- the band edge), so a fully curled strip on a top seam still stays under the cap.
			cf = cf - n * math.min(over / n.Y, lift * 0.4 * H + 0.25 * H)
		end
		-- The mesh's pivot is its bottom-left corner: centre the strip on the seam.
		local mp = entry and entry.pivot or Vector3.new(-0.489, -0.489, 0)
		local native = entry and entry.nativeSize or Vector3.new(1, 0.98, 0.166)
		local s = item.size * k
		local centreFromPivot = Vector3.new(-mp.X / native.X * s.X, -mp.Y / native.Y * s.Y, 0)
		item.state.place = cf * CFrame.new(-length * 0.5, 0, 0) * CFrame.new(centreFromPivot)
		item.state.k = k
		item.state.a = a
		if item.under and part then
			item.under.Size = part.Size
			item.under.Transparency = part.Transparency
		end
	end
	-- Row 6.
	if not d.nextPop then
		d.nextPop = now + 1
	end
	if now >= d.nextPop then
		d.nextPop = now + POP_EVERY
		if f.visible ~= false and not f.penHeld and not f.quiet then
			for _, item in d.pops do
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
