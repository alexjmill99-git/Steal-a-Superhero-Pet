--!nonstrict
-- AbilitySoftPane: light panes, sheets and curtains (soft-hero retrofit F2, 8 Dec 2026; proven on L03 Stillwind M1
-- still-air panes). It replaces Neon Block panes: a still-air sheet, a force pane, a hard-light wall, a light curtain.
--
-- A pane is one GlassPane kit mesh (an upright sheet with a raised frame, pivot on its bottom edge) for the fill, and
-- camera-facing light ribbons (untextured Beams) for its bright top rim, side rims and base line, so no edge is a
-- block seen end-on. An optional haze flipbook gives the sheet its dark value. The move keeps its own choreography:
-- the base point, facing, width, height and fade it gave its blocks go to Pane.Place instead.
--
--   local Pane = require(controllers.AbilitySoftPane)
--   local set = Pane.New({ castId = id, quality = "Full" | "Reduced", speciesId = "L03",
--       colour = Color3, rim = Color3, edge = Color3, base = Color3, onError = function(err) end })
--   local pane = Pane.Add(set, { colour = fill, shell = 0.3, rimWidth = 0.7, edgeWidth = 0.32, baseWidth = 0.2,
--       haze = { library = "Impact", sheet = "SmokeLinger", size = 1.6, lifetime = 0.9, color = tint } })   -- hidden
--   Pane.Place(pane, base, normal, width, height, alpha)   -- every frame; base = bottom centre, alpha 1 = solid
--   Pane.Hide(pane)
--   Pane.End(set)                                          -- at cast end
--
-- shell      the fill's own transparency at alpha 1 (0.3: the sheet stays see-through, as still air or glass).
-- rim/edge/base   colours of the top rim, side rims and base line (false: leave that line out).
-- haze.size  the haze sheet's size per pane height; it is planted once, at the pane's middle, when the pane first shows.
-- Budget. Two pool meshes at most (fill, and its outline when asked), four Beams of this module's own (not counted
-- against the cast's flipbook beams), and one flipbook burst for the haze (Full only unless haze.reduced).

local Workspace = game:GetService("Workspace")

local Pane = {}

Pane.Defaults = table.freeze({
	shell = 0.3,
	thickness = 0.5,
	rimWidth = 0.7,
	edgeWidth = 0.32,
	baseWidth = 0.2,
	rimBrightness = 2.4,
	rimSolid = 0.6, -- 1 - LightEmission of the ribbons
	material = Enum.Material.Neon,
	minHeight = 0.3,
})

local PARK = CFrame.new(0, -4096, 0)

local controllers = script.Parent
local function optional(name)
	local module = controllers and controllers:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		return if ok then result else nil
	end
	return nil
end
local Flip = optional("AbilityFlipbookPlayer")
local Pool = optional("VfxMeshPool")

function Pane.Ready(): boolean
	return Pool ~= nil
end

function Pane.New(o)
	return {
		castId = o.castId,
		quality = o.quality or "Full",
		speciesId = o.speciesId,
		colour = o.colour or Color3.fromRGB(206, 214, 222),
		rim = if o.rim == nil then Color3.new(1, 1, 1) else o.rim,
		edge = if o.edge == nil then Color3.new(1, 1, 1) else o.edge,
		base = if o.base == nil then Color3.new(1, 1, 1) else o.base,
		onError = o.onError,
		panes = {},
		ribbons = {},
		stats = { panes = 0, denied = 0, haze = 0 },
	}
end

local function anchorOf(set)
	if not set.anchor then
		local p = Instance.new("Part")
		p.Name = "AbilitySoftPaneAnchor"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.one * 0.2
		p.CFrame = CFrame.new(0, 0, 0)
		p.Parent = Workspace.CurrentCamera or Workspace
		set.anchor = p
	end
	return set.anchor
end

local function newRibbon(set, colour: Color3)
	local d = Pane.Defaults
	local anchor = anchorOf(set)
	local beam = Instance.new("Beam")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = anchor, anchor
	beam.Name = "AbilitySoftPaneRim"
	beam.Texture = ""
	beam.Color = ColorSequence.new(colour)
	beam.LightEmission, beam.LightInfluence, beam.Brightness = 1 - d.rimSolid, 0, d.rimBrightness
	beam.FaceCamera, beam.Segments = true, 1
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Enabled = false
	beam.Parent = anchor
	local r = { beam = beam, a0 = a0, a1 = a1 }
	table.insert(set.ribbons, r)
	return r
end

local function poseRibbon(r, from: Vector3, to: Vector3, width: number, alpha: number)
	if not r then
		return
	end
	if alpha <= 0.01 then
		r.beam.Enabled = false
		return
	end
	r.a0.WorldPosition, r.a1.WorldPosition = from, to
	r.beam.Width0, r.beam.Width1 = width, width
	r.beam.Transparency = NumberSequence.new(1 - math.clamp(alpha, 0, 1))
	r.beam.Enabled = true
end

-- Returns nil when the mesh pool is missing or refuses the fill (the caller keeps its old blocks as the fallback).
function Pane.Add(set, o)
	if not Pool then
		return nil
	end
	o = o or {}
	local d = Pane.Defaults
	local ok, fill = pcall(Pool.Acquire, "GlassPane", {
		castId = set.castId,
		quality = set.quality,
		lifetime = 120, -- a leak guard only: the cast ends its panes on the cast clock
		cframe = PARK,
		size = Vector3.one,
		material = o.material or d.material,
		color = o.colour or set.colour,
		outline = o.outline == true,
		outlineColor = o.outlineColour,
		transparency = 1,
	})
	if not ok or not fill then
		set.stats.denied += 1
		if not ok and set.onError then
			set.onError(fill)
		end
		return nil
	end
	local function line(colour, fallback)
		if colour == false then
			return nil
		end
		return newRibbon(set, colour or fallback)
	end
	local pane = {
		set = set,
		fill = fill,
		shell = o.shell or d.shell,
		thickness = o.thickness or d.thickness,
		top = line(o.rim, set.rim),
		left = line(o.edge, set.edge),
		right = line(o.edge, set.edge),
		base = line(o.base, set.base),
		rimWidth = o.rimWidth or d.rimWidth,
		edgeWidth = o.edgeWidth or d.edgeWidth,
		baseWidth = o.baseWidth or d.baseWidth,
		haze = if o.haze and (set.quality ~= "Reduced" or o.haze.reduced) then o.haze else nil,
		shown = false,
	}
	table.insert(set.panes, pane)
	set.stats.panes += 1
	return pane
end

function Pane.Hide(pane)
	if not pane or not pane.shown then
		return
	end
	pane.shown = false
	pane.fill:SetTransparency(1)
	pane.fill:PivotTo(PARK)
	for _, r in { pane.top, pane.left, pane.right, pane.base } do
		r.beam.Enabled = false
	end
end

-- base = bottom centre on the floor, normal = the way the pane faces, alpha 0..1 (1 = solid). rimAlpha, edgeAlpha and
-- baseAlpha default to alpha (a move that fades its lines at other rates passes them).
function Pane.Place(pane, base: Vector3, normal: Vector3, width: number, height: number, alpha: number?, rimAlpha: number?, edgeAlpha: number?,
	baseAlpha: number?)
	if not pane then
		return
	end
	local a = math.clamp(alpha or 1, 0, 1)
	if a <= 0.01 or height <= Pane.Defaults.minHeight then
		Pane.Hide(pane)
		return
	end
	pane.shown = true
	local cf = CFrame.lookAlong(base, normal)
	-- the fill runs up through the top rim (a block pane's rim block stood half its width above the sheet)
	pane.fill:SetSize(Vector3.new(width, height + pane.rimWidth * 0.5, pane.thickness))
	pane.fill:PivotTo(cf)
	pane.fill:SetTransparency(1 - a * (1 - pane.shell))
	local half = cf.RightVector * (width * 0.5)
	local up = cf.UpVector
	local topMid = base + up * height
	poseRibbon(pane.top, topMid - half * 1.02, topMid + half * 1.02, pane.rimWidth, rimAlpha or a)
	poseRibbon(pane.left, base - half, topMid - half, pane.edgeWidth, edgeAlpha or a)
	poseRibbon(pane.right, base + half, topMid + half, pane.edgeWidth, edgeAlpha or a)
	poseRibbon(pane.base, base - half + up * 0.1, base + half + up * 0.1, pane.baseWidth, baseAlpha or a)
	local haze = pane.haze
	if haze and not pane.hazed and Flip and Flip.Burst then
		pane.hazed = true
		local set = pane.set
		local at = base + up * height * 0.5
		local camera = Workspace.CurrentCamera
		local ok, err = pcall(Flip.Burst, haze.library or "Impact", haze.sheet or "SmokeLinger", {
			at = if camera then CFrame.lookAt(at, camera.CFrame.Position) else CFrame.new(at),
			size = height * (haze.size or 1.6),
			lifetime = haze.lifetime or 0.9,
			color = haze.color,
			passes = haze.passes,
			castId = set.castId,
			quality = set.quality,
			speciesId = set.speciesId,
		})
		if ok then
			set.stats.haze += 1
		elseif set.onError then
			set.onError(err)
		end
	end
end

function Pane.End(set)
	if not set then
		return
	end
	for _, pane in set.panes do
		pcall(function()
			pane.fill:Release()
		end)
	end
	table.clear(set.panes)
	for _, r in set.ribbons do
		r.beam:Destroy()
		r.a0:Destroy()
		r.a1:Destroy()
	end
	table.clear(set.ribbons)
	if set.anchor then
		set.anchor:Destroy()
		set.anchor = nil
	end
end

function Pane.Stats(set)
	return set.stats
end

return Pane
