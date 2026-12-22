--!nonstrict
-- S53 Clearbell: signature module for its tier III aura (a light shroud: its theme is going unseen).
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S53.md (rows arrive from PetAuraCatalog).
--
-- Most rows name a part of the bell that has no generic site family. This module places them on the rebuilt rig:
--   row 2   mist under the bell (below the Body bone)
--   row 3   the bloom inside the bell
--   row 4   glass glints at the four rim bones (RimL, RimR, RimFront, RimBack)
--   row 5   sparkles at the four oral arm tips
--   row 6   glints below the bell, between the arms
--   row 7   four AK.BeadString strings hang from the four rim points (turned to hang down) and swing on MV.Swing, in
--           Glass so they read as glass beads
--   row 8   the outline double: CU.OutlineDouble on one camera-facing card 0.15H to the bell's right, looping its
--           64 frames (an emitter would stack overlapping copies of a looping outline)
--   row 9   sparkles along the curtains (the arm middles)
--   row 10  the orbit sparkle circles the bell at 1R
--   row 11  the light inside the bell
-- The 8 s beat: the strings draw up round (0.6 s); BT.Dim takes the aura down and the pet to 85% clear (1.2 s);
-- it returns with 12 glass glints from the rim (1.0 s). Reduced Effects keeps the dim and the return glints.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [8] = true }

local OUTLINE_FPS = 64 / 3.0 -- the bake's 3 s loop
local CLEAR = 0.85

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local body = bone(ctx, "Body")
	local bp = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.3 * H, 0)
	local function onBody(name, p)
		if body then
			return Kit.boneAttachment(ctx, body, name, p - bp)
		end
		return Kit.pivotAttachment(ctx, name, p)
	end
	local rimY = bp.Y + 0.25 * H
	local rimBone = bone(ctx, "RimFX")
	if rimBone then
		rimY = Kit.rest(ctx, rimBone).Y
	end
	ctx.sites[2] = { onBody("AuraUnderBell", Vector3.new(bp.X, rimY - 0.18 * H, bp.Z)) }
	local inside = onBody("AuraInsideBell", Vector3.new(bp.X, rimY + 0.05 * H, bp.Z))
	ctx.sites[3] = { inside }
	ctx.sites[11] = { inside }
	-- Rim points.
	local rims = {}
	for _, n in { "RimL", "RimR", "RimFront", "RimBack" } do
		local b = bone(ctx, n)
		if b then
			table.insert(rims, Kit.boneAttachment(ctx, b, "AuraRim", Vector3.zero))
			-- The strings hang: turned half a turn about the pivot X so the bead line runs down.
		end
	end
	if #rims > 0 then
		ctx.sites[4] = rims
		ctx.sites[7] = rims
	end
	d.rims = rims
	-- Arm tips and middles.
	local tips, mids = {}, {}
	for _, s in { "FL", "FR", "BL", "BR" } do
		local tip = bone(ctx, "ArmTip" .. s)
		local mid = bone(ctx, "ArmMid" .. s) or bone(ctx, "Arm" .. s)
		if tip then
			table.insert(tips, Kit.boneAttachment(ctx, tip, "AuraArmTip", Vector3.zero))
		end
		if mid then
			table.insert(mids, Kit.boneAttachment(ctx, mid, "AuraArmMid", Vector3.zero))
		end
	end
	if #tips > 0 then
		ctx.sites[5] = tips
	end
	if #mids > 0 then
		ctx.sites[9] = mids
	end
	ctx.sites[6] = { onBody("AuraBelowBell", Vector3.new(bp.X, rimY - 0.45 * H, bp.Z)) }
	-- Row 10: a level frame at the bell.
	local level = onBody("AuraBellLevel", Vector3.new(bp.X, rimY, bp.Z))
	ctx.sites[10] = { level }
	-- Row 8: 0.15H to the bell's right, at bell height.
	d.outlineAt = onBody("AuraOutline", Vector3.new(bp.X + 0.5 * ctx.W + 0.15 * H, bp.Y + 0.1 * H, bp.Z))
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local row = ctx.layers[8]
	local size = math.min(9, if row.size then ctx.length(row.size.value, row.size.unit) else H)
	d.outline = Kit.card(ctx, {
		name = "Aura08_OutlineDouble",
		texture = ctx.texture("CU.OutlineDouble"),
		size = size,
		adornee = d.outlineAt,
		colour = ctx.palette.main,
		brightness = 1.2,
	})
	-- Row 7: each string hangs from its rim point and swings about it (placed each frame, so it moves with the bell).
	d.strings = ctx.items(7)
	d.stringLen = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit)
	d.beadEntry = ctx.mesh("AK.BeadString")
	for k, item in d.strings do
		Kit.absolute(ctx, item)
		item.rim = d.rims[(k - 1) % math.max(1, #d.rims) + 1]
		item.swingPhase = k * 1.7
	end
	d.glints = ctx.items(4)
	d.skinParts = {}
	for _, p in ctx.model:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 and not p:IsDescendantOf(ctx.folder) then
			table.insert(d.skinParts, p)
		end
	end
end

local function setClear(d, k)
	if d.clearK and math.abs(d.clearK - k) < 0.01 then
		return
	end
	d.clearK = k
	for _, p in d.skinParts do
		p.LocalTransparencyModifier = k
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.returned = nil, 0, nil
		setClear(d, 0)
		for _, item in d.strings or {} do
			item.beatSize = nil
		end
		return
	end
	if i == 3 and not d.returned then
		d.returned = true
		local per = math.max(1, math.floor(12 / math.max(1, #d.glints)))
		for _, item in d.glints do
			Kit.emit(ctx, item.instance, per)
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.outline then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	-- Row 8.
	d.outline.set(math.floor(now * OUTLINE_FPS))
	-- The dim: aura and pet go clear together.
	local clear = 0
	if d.stage == 2 then
		clear = CLEAR * math.min(1, d.p * 2.5)
	elseif d.stage == 3 then
		clear = CLEAR * (1 - Kit.smooth(d.p * 1.5))
	end
	setClear(d, clear)
	d.outline.alpha((if f.visible then f.strength else 0) * 0.85 * (1 - clear))
	-- Row 7: hang and swing (MV.Swing's 3 s, about 12 degrees), drawn up shorter in the anticipation.
	local pivot = ctx.model:GetPivot()
	for _, item in d.strings do
		if item.instance and item.rim and d.beadEntry then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Glass
				item.instance.Reflectance = 0.25
				item.opacity = 0.8
			end
			local swing = math.rad(12) * math.sin(now * math.pi * 2 / 3 + item.swingPhase)
			local out = (item.rim.WorldPosition - pivot.Position) * Vector3.new(1, 0, 1)
			local axis = if out.Magnitude > 0.01 then out.Unit:Cross(Vector3.yAxis) else pivot.RightVector
			local hang = CFrame.new(item.rim.WorldPosition) * CFrame.fromAxisAngle(axis, swing) * CFrame.Angles(math.pi, 0, 0)
			local len = d.stringLen * (item.beatSize or 1)
			item.state.place = hang * CFrame.new(-d.beadEntry.pivot * len)
		end
	end
	-- Strings draw up round in the anticipation, fade with the dim.
	for _, item in d.strings do
		if d.stage == 1 then
			item.beatSize = 1 - 0.45 * Kit.smooth(d.p)
		elseif d.stage == 2 then
			item.beatSize = 0.55
			item.beatAlpha = 1 - clear
		elseif d.stage == 3 then
			item.beatSize = 0.55 + 0.45 * Kit.smooth(d.p)
			item.beatAlpha = 1 - clear
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.skinParts then
		setClear(d, 0)
	end
	if d.outline then
		d.outline.destroy()
	end
	table.clear(d)
end

return Sig
