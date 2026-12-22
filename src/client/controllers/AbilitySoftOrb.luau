--!nonstrict
-- AbilitySoftOrb: orbs, suns and glows (soft-hero retrofit F2, 8 Dec 2026; proven on S47 Sunorbit Q fireball and M1
-- finisher suns). It replaces Neon Ball parts: a fireball, a sun, a charge ball, a glowing bead.
--
-- An orb is a SphereShell kit mesh body, a smaller white-hot SphereShell core pushed toward the camera, and a looping
-- flipbook glow planted on the body that follows it. The move keeps its own choreography: the position and diameter it
-- used to give its balls go to Orb.Place instead.
--
--   local Orb = require(controllers.AbilitySoftOrb)
--   local set = Orb.New({ castId = id, quality = "Full" | "Reduced", speciesId = "S47",
--       library = "Energy", sheet = "ChargeOrb",      -- the glow sheet; omit both for the shared charge orb
--       colour = Color3, core = Color3, tint = Color3 | pass table,   -- defaults for every orb of the set
--       onError = function(err) end })
--   local orb = Orb.Add(set, { size = 10, core = 0.7, coreOff = 0.15, shell = 0, glow = 3.4, life = 4 })   -- hidden
--   Orb.Place(orb, pos, diameter, alpha, coreAlpha)     -- every frame it shows; alpha 1 = solid
--   Orb.Hide(orb)
--   Orb.End(set)                                        -- at cast end
--
-- size   the diameter the orb is designed at: it sizes the glow sheet (glow x size studs), which does not rescale.
-- core   core diameter per body diameter (0 or false: no core). coreOff pushes it toward the camera, per diameter, so
--        the white middle is not buried in an opaque body.
-- shell  the body's own transparency at alpha 1 (0.35 = a halo round a solid core, as a small sun).
-- glow   the glow sheet's size per orb size (false: none). The sheet is planted on the body mesh and follows it.
-- Budget. A glow is one looping emitter per pass for `life` seconds. At Reduced only the first `reducedGlows` orbs of
-- a set get one (the bodies and cores always show), so a string of small suns does not eat the cast's 8 emitters.

local Workspace = game:GetService("Workspace")

local Orb = {}

Orb.LIBRARY = "Energy"
Orb.SHEET = "ChargeOrb"

Orb.Defaults = table.freeze({
	core = 0.6,
	coreOff = 0.15,
	shell = 0,
	glow = 3.4,
	life = 4,
	reducedGlows = 2,
	material = Enum.Material.Neon,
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

function Orb.Ready(): boolean
	return Pool ~= nil
end

function Orb.New(o)
	return {
		castId = o.castId,
		quality = o.quality or "Full",
		speciesId = o.speciesId,
		library = o.library or Orb.LIBRARY,
		sheet = o.sheet or Orb.SHEET,
		colour = o.colour or Color3.new(1, 0.8, 0.3),
		core = o.core or Color3.new(1, 1, 1),
		tint = o.tint,
		onError = o.onError,
		orbs = {},
		glows = 0,
		stats = { orbs = 0, glows = 0, denied = 0 },
	}
end

local function acquire(set, colour: Color3, material)
	local ok, h = pcall(Pool.Acquire, "SphereShell", {
		castId = set.castId,
		quality = set.quality,
		lifetime = 120, -- a leak guard only: the cast ends its orbs on the cast clock
		cframe = PARK,
		size = Vector3.one,
		material = material,
		color = colour,
		outline = false,
		transparency = 1,
	})
	if not ok or not h then
		set.stats.denied += 1
		if not ok and set.onError then
			set.onError(h)
		end
		return nil
	end
	return h
end

-- Returns nil when the mesh pool is missing or refuses the body (the caller keeps its old ball as the fallback).
function Orb.Add(set, o)
	if not Pool then
		return nil
	end
	o = o or {}
	local d = Orb.Defaults
	local body = acquire(set, o.colour or set.colour, o.material or d.material)
	if not body then
		return nil
	end
	local coreK = if o.core == nil then d.core else (o.core or 0)
	local orb = {
		set = set,
		body = body,
		core = if coreK > 0 then acquire(set, o.coreColour or set.core, d.material) else nil,
		coreK = coreK,
		coreOff = o.coreOff or d.coreOff,
		shell = o.shell or d.shell,
		size = o.size or 4,
		glowK = if o.glow == nil then d.glow else (o.glow or 0),
		life = o.life or d.life,
		library = o.library or set.library,
		sheet = o.sheet or set.sheet,
		tint = o.tint or set.tint,
		shown = false,
	}
	if orb.glowK > 0 and set.quality == "Reduced" then
		if set.glows >= d.reducedGlows and not o.hero then
			orb.glowK = 0
		end
	end
	if orb.glowK > 0 then
		set.glows += 1
	end
	table.insert(set.orbs, orb)
	set.stats.orbs += 1
	return orb
end

local function stopGlow(orb)
	if orb.flip and Flip and Flip.Stop then
		pcall(Flip.Stop, orb.flip)
	end
	orb.flip = nil
end

function Orb.Hide(orb)
	if not orb or not orb.shown then
		return
	end
	orb.shown = false
	orb.body:SetTransparency(1)
	orb.body:PivotTo(PARK)
	if orb.core then
		orb.core:SetTransparency(1)
		orb.core:PivotTo(PARK)
	end
	stopGlow(orb)
	orb.glowDone = false -- a re-shown orb glows again
end

-- pos = centre, d = diameter, alpha 0..1 (1 = solid), coreAlpha defaults to alpha. look = an optional CFrame at pos
-- and stretch = Vector3 scale for a streaked orb (a blurred sun).
function Orb.Place(orb, pos: Vector3, d: number, alpha: number?, coreAlpha: number?, look: CFrame?, stretch: Vector3?)
	if not orb then
		return
	end
	local a = math.clamp(alpha or 1, 0, 1)
	if a <= 0.005 then
		Orb.Hide(orb)
		return
	end
	orb.shown = true
	d = math.max(0.05, d)
	local s = stretch or Vector3.one
	local cf = look or CFrame.new(pos)
	orb.body:SetSize(Vector3.new(d * s.X, d * s.Y, d * s.Z))
	orb.body:PivotTo(cf)
	orb.body:SetTransparency(1 - a * (1 - orb.shell))
	if orb.core then
		local camera = Workspace.CurrentCamera
		local to = if camera then camera.CFrame.Position - pos else Vector3.zAxis
		to = if to.Magnitude > 1e-3 then to.Unit else Vector3.zAxis
		local cd = d * orb.coreK
		orb.core:SetSize(Vector3.new(cd * s.X, cd * s.Y, cd * s.Z))
		orb.core:PivotTo(cf.Rotation + (pos + to * d * orb.coreOff))
		orb.core:SetTransparency(1 - math.clamp(coreAlpha or a, 0, 1))
	end
	if orb.glowK > 0 and not orb.flip and not orb.glowDone and Flip and Flip.Burst then
		orb.glowDone = true -- one try per showing: a refused glow is not asked for again every frame
		local set = orb.set
		local ok, h = pcall(Flip.Burst, orb.library, orb.sheet, {
			at = orb.body.Part,
			size = orb.size * orb.glowK,
			loopFor = orb.life,
			lifetime = orb.life,
			color = orb.tint,
			castId = set.castId,
			quality = set.quality,
			speciesId = set.speciesId,
		})
		if ok and h then
			orb.flip = h
			set.stats.glows += 1
		elseif not ok and set.onError then
			set.onError(h)
		end
	end
end

function Orb.End(set)
	if not set then
		return
	end
	for _, orb in set.orbs do
		stopGlow(orb)
		for _, h in { orb.body, orb.core } do
			pcall(function()
				h:Release()
			end)
		end
	end
	table.clear(set.orbs)
end

function Orb.Stats(set)
	return set.stats
end

return Orb
