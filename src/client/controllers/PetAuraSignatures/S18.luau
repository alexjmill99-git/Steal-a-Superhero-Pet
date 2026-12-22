--!nonstrict
-- S18 Glassbolt: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S18.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   CU.FacetFloor turns with the pet (no random spin), and one print is laid every 2.5 s, so exactly one
--           refracted line sweeps across the facets every 2.5 s (each print carries one sweep)
--   row 4   the cuts sit beside each scythe, within 0.8R of it, at the three fixed angles 30, 60 and 120 degrees
--           (one emitter per angle per scythe). The FB.Slash flipbook is itself the flash, so the emitters run
--           steadily: each cut opens and is gone in 0.4 s
--   row 5   one glass pane beside each scythe, rolled 30 degrees outward and turned 30 degrees across the
--           scythe's line, so blade and pane cross. MV.Grow on the sheet's clock: appear 0.2 s, hold 1.2 s,
--           fade 0.2 s, every 3 s. Glass in second at 50% with an accent frame (the pane's outline shell)
--   row 6   the sparkles sit on the scythe tips
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local PRINT_EVERY = 2.5 -- seconds between FacetFloor prints (row 1 note: one edge line every 2.5 s)
local PRINT_LIFE = 2.8 -- the bake's life: 64 frames, the sweep runs from 12% to 82%
local CUT_ANGLES = { 30, 60, 120 }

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
	local H, R = ctx.H, ctx.R
	local cuts, panes, tips = {}, {}, {}
	for _, side in { "L", "R" } do
		local blade, tip = bone(ctx, "Blade" .. side), bone(ctx, "BladeTip" .. side)
		if blade and tip then
			local b, t = Kit.rest(ctx, blade), Kit.rest(ctx, tip)
			local out = if side == "L" then -1 else 1
			local mid = (b + t) * 0.5
			-- Row 4: three cut sites around the scythe, outboard and forward of it (all within 0.8R of the blade),
			-- so the cuts frame the scythe and stay off the head.
			local offsets = {
				Vector3.new(out * 0.45 * R, 0.10 * H, -0.15 * R),
				Vector3.new(out * 0.30 * R, -0.08 * H, -0.45 * R),
				Vector3.new(out * 0.55 * R, 0.22 * H, 0.05 * R),
			}
			for k, o in offsets do
				local a = Kit.boneAttachment(ctx, blade, "AuraCut" .. side .. k, mid + o - b)
				table.insert(cuts, a)
			end
			-- Row 5: the pane stands outboard of the scythe, level with the head and no further forward than it, so
			-- the face stays clear. GlassPane's face points along Z: it is turned 60 degrees toward the side (30
			-- degrees off edge-on to the front, so the two panes and the blades cross) and rolled 30 degrees outward.
			local rot = CFrame.Angles(0, math.rad(out * 60), 0) * CFrame.Angles(0, 0, math.rad(out * 30))
			local paneAt = Vector3.new(b.X + out * 0.5 * R, b.Y - 0.12 * H, b.Z + 0.25 * R)
			table.insert(panes, Kit.boneAttachment(ctx, blade, "AuraPane" .. side, paneAt - b, rot))
			table.insert(tips, tip)
		end
	end
	if #cuts > 0 then
		ctx.sites[4] = cuts
		ctx.sites[5] = panes
		ctx.sites[6] = tips
	end
end

function Sig.build(ctx)
	local d = ctx.data
	-- Row 1: the print stays aligned with the pet and is laid by hand on the 2.5 s clock.
	d.prints = {}
	for _, item in ctx.items(1) do
		local e = item.instance
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(PRINT_LIFE)
		e:Clear()
		item.rate = 0
		table.insert(d.prints, item)
	end
	d.nextPrint = 0
	-- Row 4: fixed cut angles, steady emission (the flipbook flashes), the row's 8/s shared by the six emitters.
	local cuts = ctx.items(4)
	for i, item in cuts do
		local e = item.instance
		local a = CUT_ANGLES[(i - 1) % #CUT_ANGLES + 1]
		e.Rotation = NumberRange.new(a)
		e.RotSpeed = NumberRange.new(0)
		item.mover = "MV.Lock"
	end
	-- Row 5: the sheet's MV.Grow clock (appear 0.2 s, hold 1.2 s, fade 0.2 s, every 3 s), both panes together.
	for _, item in ctx.items(5) do
		local s = item.state
		s.period = 3
		s.grow = 0.2 / 3
		s.hold = 1.2 / 3
		s.phase = 0
	end
	d.panes = ctx.items(5)
end

-- The pane's accent frame: its outline shell, matched to the pane every frame.
local function frame(ctx, item)
	local entry = ctx.mesh("MK.GlassPane")
	item.framed = true
	if not (entry and entry.outlineMeshId) then
		return
	end
	local colours = ctx.colours(5)
	ctx.withMesh("GlassPaneOutline", entry.outlineMeshId, function(o)
		if not item.instance or not item.instance.Parent then
			o:Destroy()
			return
		end
		o.Name = "Aura05_PaneFrame"
		o.Color = colours[2] or ctx.palette.accent
		o.Material = Enum.Material.SmoothPlastic
		o.Anchored = true
		o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
		o.Transparency = 1
		o.Parent = ctx.folder
		item.frame = o
		item.frameEntry = entry
	end)
	item.instance.Material = Enum.Material.SmoothPlastic
	item.instance.Reflectance = 0.25
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Row 1: one print every 2.5 s.
	if d.prints and now >= (d.nextPrint or 0) and f.visible then
		d.nextPrint = now + PRINT_EVERY
		for _, item in d.prints do
			if item.instance.Enabled ~= false then
				Kit.emit(ctx, item.instance, 1)
			end
		end
	end
	for _, item in d.panes or {} do
		local p = item.instance
		if p and not item.framed then
			frame(ctx, item)
		end
		local o = item.frame
		if p and o then
			local k = p.Size.X / item.size.X
			o.Size = item.frameEntry.outlineNativeSize * (item.size.Y / item.frameEntry.nativeSize.Y) * k
			o.CFrame = p.CFrame * CFrame.new(item.frameEntry.outlineOffset * item.size.Y * k)
			local shown = 1 - p.Transparency -- 0.5 x alpha at full: the frame follows the pane, fully opaque at peak
			o.Transparency = 1 - math.clamp(shown * 2, 0, 1)
		end
	end
end

function Sig.destroy(ctx)
	for _, item in ctx.data.panes or {} do
		if item.frame then
			item.frame:Destroy()
		end
	end
	table.clear(ctx.data)
end

return Sig
