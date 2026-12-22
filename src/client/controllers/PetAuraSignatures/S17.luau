--!nonstrict
-- S17 Breakwater: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S17.md (rows arrive from PetAuraCatalog).
--
-- Only placement is set here; every row is built by PetAura from the sheet.
--   row 2   three Under emitters along the spine
--   row 4   four glass glints, two along the spine and one on each flank, all behind the neck so none crosses
--           the face
--   row 5   the glass pane 0.25H in front of the tusks, upright and facing forward
--   row 6   the thin ring on the pane's face (the accent ripple that crosses it every 3 s)
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local function bone(ctx, name)
	-- Bones only: a rig can also carry art folders with bone names (BlockArt.Head).
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local lo, hi = Kit.bounds(ctx)
	local cx = (lo.X + hi.X) * 0.5
	local length = hi.Z - lo.Z
	local neck = bone(ctx, "Neck")
	-- Forward is -Z; the face starts at the neck (or the front third if the rig has no neck bone).
	local neckZ = if neck then Kit.rest(ctx, neck).Z else lo.Z + length / 3
	local backZ = hi.Z - 0.1 * length
	local spineY = hi.Y - 0.12 * ctx.H

	local under = {}
	for i = 1, 3 do
		local z = neckZ + (backZ - neckZ) * (i - 0.5) / 3
		under[i] = Kit.pivotAttachment(ctx, "AuraUnder", Vector3.new(cx, (lo.Y + hi.Y) * 0.5 - 0.1 * ctx.H, z))
	end
	ctx.sites[2] = under

	local glints = {}
	for _, z in { 0.35, 0.75 } do
		table.insert(
			glints,
			Kit.pivotAttachment(ctx, "AuraGlint", Vector3.new(cx, spineY, neckZ + (backZ - neckZ) * z))
		)
	end
	local flankY = (lo.Y + hi.Y) * 0.5 + 0.1 * ctx.H
	local flankZ = neckZ + (backZ - neckZ) * 0.55
	for _, x in { lo.X + 0.08 * ctx.W, hi.X - 0.08 * ctx.W } do
		table.insert(glints, Kit.pivotAttachment(ctx, "AuraGlint", Vector3.new(x, flankY, flankZ)))
	end
	ctx.sites[4] = glints

	-- The pane: midway between the tusk tips, 0.25H further forward, its foot level with the tips.
	local tl, tr = bone(ctx, "TuskTipL"), bone(ctx, "TuskTipR")
	local head = bone(ctx, "Head")
	if tl and tr and head then
		local mid = (Kit.rest(ctx, tl) + Kit.rest(ctx, tr)) * 0.5
		local spot = mid + Vector3.new(0, 0, -0.25 * ctx.H)
		local pane = Kit.boneAttachment(ctx, head, "AuraPane", spot - Kit.rest(ctx, head))
		ctx.sites[5] = { pane }
		local ring = Kit.boneAttachment(
			ctx,
			head,
			"AuraPaneRing",
			spot + Vector3.new(0, 0.15 * ctx.H, -0.02 * ctx.H) - Kit.rest(ctx, head)
		)
		ctx.sites[6] = { ring }
	end
end

return Sig
