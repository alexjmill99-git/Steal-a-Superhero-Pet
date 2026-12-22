--!nonstrict
-- Special pet ambient auras (design reference-analysis/build/production/special-pet-auras.md).
--
-- Every row of a pet's build sheet arrives as data in Shared.Pets.PetAuraCatalog (generated, never hand-written).
-- This module turns rows into instruments on the live rig and runs them:
--
--   sizing   the rig is measured at bind time; every size is H (height) or R (0.55 x the larger of L and W)
--   sites    a row's Where cell names site families (torso, fists, wings...). They resolve to bones on the live
--            rig by name, so a reworked rig still fits. Rows naming the pet's own set pieces are placed by its
--            signature module (PetAuraSignatures/<ID>), which also owns the beat's choreography and states.
--   slots    Ground, Under, Bloom, Body, Limbs, Front, Shed, Accent, Orbit, Signature, Back figure, Environment,
--            Light: the shop aura's layer builders (GearFx) ported to pet rigs, plus meshes, beams and soft masses
--   movers   the 21 MV routines of the parts library, by name (PetAura.Movers)
--   beat     the 12 BT routines (PetAura.Steps), scheduled from the sheet's step durations
--   limits   Reduced Effects cuts rates to 40% and drops Front, Shed and orbit particles, never Ground, Under, Body,
--            Signature or Light. Casts and enemy warnings yield the aura to 20%. Pens run the three residents
--            nearest the camera in full. Other players' pets halve beyond 44 studs and stop beyond 92. All pet
--            auras share a client cap of 350 particles/s on desktop and 100 on touch devices.
--
-- A pet binds only when the catalog lists it as fitted and its live skin is the mesh it was fitted to
-- (owner rule 3 Dec: auras attach only to completed rig reworks). Every other pet is untouched.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Pets.PetAuraCatalog)
local Art = require(Shared.PetAuraArt)
local MeshKit = require(Shared.Vfx.MeshKit)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Passives = require(script.Parent.PetPassives)

local PetAura = {}

local CAP_DESKTOP, CAP_TOUCH = 350, 100
local OTHER_HALF, OTHER_OFF = 44, 92
local PEN_FULL = 3
local YIELD = 0.2
local MAX_PARTICLE = 9
local UP = Vector3.yAxis

local active = {}
local pens = {}
local sequence = 0

-- ── Art ─────────────────────────────────────────────────────────────────────────────────────────

local PREFIX_GROUP = { FB = "Flipbook", GP = "Ground", TX = "Strip" }

local function texture(entryId: string, partId: string): string
	local prefix, name = partId:match("^(%u+)%.(.+)$")
	if prefix == "CU" then
		local custom = Art.Custom and Art.Custom[entryId]
		return custom and custom[name] or ""
	end
	local group = Art[PREFIX_GROUP[prefix] or ""]
	return group and group[name] or ""
end

local function meshEntry(partId: string)
	local name = partId:match("^%u+%.(.+)$")
	return name and MeshKit.Get(name)
end

-- Scripts cannot set MeshPart.MeshId. Clone a prepared template (ReplicatedStorage.VfxMeshKitTemplates, as
-- VfxMeshPool does) or load one with AssetService once per mesh, without yielding the caller.
local AssetService = game:GetService("AssetService")
local meshTemplates, meshWaiters = {}, {}
local function withMesh(name: string, meshId: string, callback)
	local ready = meshTemplates[name]
	if ready then
		callback(ready:Clone())
		return
	end
	if ready == false then
		return
	end
	local prepared = game:GetService("ReplicatedStorage"):FindFirstChild("VfxMeshKitTemplates")
	local template = prepared and prepared:FindFirstChild(name)
	if template and template:IsA("MeshPart") then
		meshTemplates[name] = template
		callback(template:Clone())
		return
	end
	local waiting = meshWaiters[name]
	if waiting then
		table.insert(waiting, callback)
		return
	end
	meshWaiters[name] = { callback }
	task.spawn(function()
		local ok, part = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(meshId))
		end)
		if not ok then
			ok, part = pcall(function()
				return (AssetService :: any):CreateMeshPartAsync(meshId)
			end)
		end
		meshTemplates[name] = if ok and part then part else false
		local list = meshWaiters[name]
		meshWaiters[name] = nil
		if not ok or not part then
			warn(("PetAura could not load mesh %s: %s"):format(name, tostring(part)))
			return
		end
		for _, cb in list do
			task.spawn(cb, part:Clone())
		end
	end)
end

-- Baked life per flipbook (seconds). The OneShot sheet plays its 64 frames over Lifetime.
local LIFE = {
	["FB.Glow"] = 1.2,
	["FB.Sparkle"] = 0.6,
	["FB.RingThin"] = 0.9,
	["FB.FlameStep"] = 4 * 5 / 12, -- baked as four silhouettes of 16 frames; 5/12 s each keeps the 12 fps hold of the sheet
	["FB.FlamePlume"] = 1.1,
	["FB.FlamePixel"] = 1.0,
	["FB.Ember"] = 1.6,
	["FB.MistRise"] = 1.6,
	["FB.MistFall"] = 1.5,
	["FB.SmokeRagged"] = 1.4,
	["FB.DustFall"] = 1.2,
	["FB.DustMote"] = 2.6,
	["FB.Flake"] = 2.0,
	["FB.Snow"] = 2.4,
	["FB.Static"] = 0.2,
	["FB.Bolt"] = 0.35,
	["FB.Strand"] = 0.9,
	["FB.Bubble"] = 1.4,
	["FB.Feather"] = 2.2,
	["FB.Leaf"] = 2.0,
	["FB.GlassGlint"] = 0.8,
	["FB.Ink"] = 1.8,
	["FB.Droplet"] = 0.6,
	["FB.StarMote"] = 1.2,
	["FB.Sand"] = 1.1,
	["FB.CloudBand"] = 2.4,
	["FB.Steam"] = 0.5,
	["FB.Streak"] = 0.5,
	["FB.Glyph"] = 1.4,
	["FB.Chaff"] = 1.6,
	["FB.Confetti"] = 2.0,
	["FB.Filings"] = 1.0,
	["FB.Slash"] = 0.4,
	["FB.Stroke"] = 1.2,
	["FB.ShockPop"] = 0.35,
}
local GROUND_LIFE = 3.2

-- ── Small helpers ───────────────────────────────────────────────────────────────────────────────

local function seq(points)
	local keys = {}
	for _, p in points do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0))
	end
	return NumberSequence.new(keys)
end

local function colourSequence(list)
	if #list == 0 then
		return ColorSequence.new(Color3.new(1, 1, 1))
	elseif #list == 1 then
		return ColorSequence.new(list[1])
	end
	local keys = {}
	for i, c in list do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#list - 1), c))
	end
	return ColorSequence.new(keys)
end

local function lengthOf(r, v)
	if not v then
		return nil
	end
	return v.value * (if v.unit == "R" then r.R else r.H)
end

-- A ground row's print size times the pet's optional groundScale (owner Q1 (c), 11 Dec 2026). Absent: unchanged.
local function printScaled(r, row, size)
	if row.kind == "ground" and r.entry.groundScale then
		return math.min(MAX_PARTICLE, size * r.entry.groundScale)
	end
	return size
end

local function hash(s: string, i: number): number
	local h = 2166136261
	for k = 1, #s do
		h = bit32.bxor(h, string.byte(s, k))
		h = (h * 16777619) % 4294967296
	end
	return ((h + i * 2654435761) % 4294967296) / 4294967296
end

-- ── Sizing (design 4.4) ─────────────────────────────────────────────────────────────────────────

local function measure(model: Model)
	local pivot = model:GetPivot()
	local low, high = Vector3.one * 1e6, -Vector3.one * 1e6
	for _, v in model:GetDescendants() do
		if v:IsA("BasePart") and v.Transparency < 1 then
			local c = pivot:ToObjectSpace(v.CFrame)
			local h = v.Size * 0.5
			local a, b, d = c.XVector, c.YVector, c.ZVector
			local e = Vector3.new(
				math.abs(a.X) * h.X + math.abs(b.X) * h.Y + math.abs(d.X) * h.Z,
				math.abs(a.Y) * h.X + math.abs(b.Y) * h.Y + math.abs(d.Y) * h.Z,
				math.abs(a.Z) * h.X + math.abs(b.Z) * h.Y + math.abs(d.Z) * h.Z
			)
			low = low:Min(c.Position - e)
			high = high:Max(c.Position + e)
		end
	end
	if low.X > high.X then
		return nil
	end
	local d = high - low
	return {
		H = d.Y,
		L = d.Z,
		W = d.X,
		R = 0.55 * math.max(d.X, d.Z),
		low = low,
		high = high,
		center = (low + high) * 0.5,
	}
end

-- ── Sites ───────────────────────────────────────────────────────────────────────────────────────

-- Name fragments per site family, in priority order. "single" families take the first match; the others take every
-- most-distal match (a chain's last matching bone), so "hands" is HandL and HandR, not every finger.
local SITES = {
	head = { single = true, "Head", "Skull", "Crest" },
	eyes = { "Eye", "Head" },
	jaw = { single = true, "Jaw", "Chin", "Mouth", "Head" },
	neck = { single = true, "Neck", "Head" },
	ears = { "Ear" },
	horns = { "Horn", "Antler", "Tusk" },
	chest = { single = true, "ChestStar", "Chest", "Breast", "Sternum", "Torso", "Body" },
	shoulders = { "Shoulder", "Clavicle", "UpperArm", "ArmL", "ArmR" },
	back = { single = true, "Spine", "Back", "Shell", "Hump", "Body" },
	torso = { single = true, "Body", "Torso", "Spine", "Pelvis", "Hips", "Root" },
	forearms = { "Forearm", "LowerArm", "Elbow" },
	hands = { "Hand", "Fist", "Claw", "Scythe", "Palm" },
	arms = { "Arm", "Fore", "Front" },
	legs = { "Leg", "Thigh", "Hind" },
	feet = { "Foot", "Paw", "Hoof", "Toe", "Ankle" },
	wingtips = { "WingTip", "Tip" },
	wings = { "Wing" },
	tailtip = { "TailTip", "TailEnd", "Fluke", "Tail" },
	tail = { single = true, "Tail" },
	fins = { "Fin", "Flipper", "Fluke", "Gill" },
}

local function anchorsOf(model: Model)
	local list = {}
	for _, v in model:GetDescendants() do
		if v:IsA("Bone") or (v:IsA("Attachment") and not v:IsA("Bone")) then
			table.insert(list, v)
		end
	end
	return list
end

local function resolveFamily(r, family: string)
	local cached = r.siteCache[family]
	if cached then
		return cached
	end
	local spec = SITES[family]
	local found = {}
	if spec then
		for _, fragment in ipairs(spec) do
			local low = fragment:lower()
			local matches = {}
			for _, a in r.anchors do
				local name = a.Name:lower()
				if name:find(low, 1, true) and not name:find("label") and not name:find("portrait") then
					table.insert(matches, a)
				end
			end
			if #matches > 0 then
				if spec.single then
					table.sort(matches, function(x, y)
						return #x:GetFullName() < #y:GetFullName()
					end)
					found = { matches[1] }
				else
					-- Keep each chain's most distal match.
					for _, m in matches do
						local distal = true
						for _, other in matches do
							if other ~= m and other:IsDescendantOf(m) then
								distal = false
								break
							end
						end
						if distal then
							table.insert(found, m)
						end
					end
					if family == "wingtips" then
						local wing = {}
						for _, m in found do
							if m:GetFullName():lower():find("wing", 1, true) then
								table.insert(wing, m)
							end
						end
						found = wing
					end
				end
				if #found > 0 then
					break
				end
			end
		end
	end
	r.siteCache[family] = found
	return found
end

-- Sites for a row: every family it names, else the torso. Ground rows use the ground carrier.
local function siteOverride(r, row)
	-- A signature claims a row's sites per bound rig (ctx.sites, set in prepare) or for every rig (signature.sites).
	local own = r.ctx and r.ctx.sites
	if own and own[row.index] then
		return own[row.index]
	end
	return r.signature and r.signature.sites and r.signature.sites[row.index]
end

local function sitesFor(r, row)
	local claimed = siteOverride(r, row)
	if claimed then
		return claimed
	end
	for _, family in row.sites or {} do
		if family ~= "ground" then
			local found = resolveFamily(r, family)
			if #found > 0 then
				return found
			end
		end
	end
	local torso = resolveFamily(r, "torso")
	if #torso > 0 then
		return torso
	end
	return { r.rootAttachment }
end

-- ── Ownership and cleanup ───────────────────────────────────────────────────────────────────────

local function own(r, object, parent)
	if parent ~= r.folder and not parent:IsDescendantOf(r.folder) then
		table.insert(r.external, object)
	end
	object.Parent = parent
	return object
end

local function attachment(r, parent, name, position)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position or Vector3.zero
	return own(r, a, parent)
end

local function carrier(r, name, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.Parent = r.folder
	return p
end

-- ── Emitters (GearFx element, ported) ───────────────────────────────────────────────────────────

local RIM_MAX = 8
local rimCount = 0

local ZOFFSET = {
	Ground = 0, -- flat on the floor: any pull back along the view ray sinks it below the floor and hides it
	Environment = -2.5,
	Under = -1.6,
	Bloom = -2,
	["Back figure"] = -2.4,
	Body = -0.9,
	Limbs = -0.4,
	Shed = -0.5,
	Accent = 0.2,
	Orbit = 0.1,
	Signature = 0,
	Front = 0.6,
}

local BACK_LAYERS = { Under = true, Bloom = true, ["Back figure"] = true }

local function emitterFor(r, row, part, parent)
	local partId = part.id
	local trait = Catalog.traits[partId] or {}
	local e = Instance.new("ParticleEmitter")
	e.Name = ("Aura%02d_%s"):format(row.index, row.slot:gsub(" ", ""))
	e.Texture = texture(r.id, partId)
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
	local life = trait.life or LIFE[partId] or (if row.kind == "ground" then GROUND_LIFE else 1.2)
	life *= r.slow
	e.Lifetime = NumberRange.new(life * 0.9, life * 1.1)
	e.LightInfluence = 0
	e.Brightness = 1
	e.Speed = NumberRange.new(0)
	e.Rotation = NumberRange.new(0, 360)
	local size = math.min(MAX_PARTICLE, lengthOf(r, row.size) or r.H * 0.3)
	size = printScaled(r, row, size)
	e.Size = NumberSequence.new(size)
	local alpha = trait.alpha or row.slot == "Under"
	e.LightEmission = if alpha then 0 elseif row.slot == "Body" or row.slot == "Limbs" then 0.35 else 1
	e.ZOffset = (ZOFFSET[row.slot] or 0) - (if row.behind then 0.6 else 0)
	if BACK_LAYERS[row.slot] then
		-- GearFx's offsets sit layers behind a 1-stud-deep avatar torso. Scale them with the pet's depth so a
		-- big body still covers its own Under smoke and Bloom (Play check 10 Dec: S55's smoke rose over its head).
		e.ZOffset *= math.max(1, math.max(r.L, r.W) / 2.5)
	end
	e.LockedToPart = true -- owner rule 10 Dec 2026: nothing trails the pet; every particle moves with its anchor
	if row.kind == "ground" then
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.LockedToPart = true
	elseif row.slot == "Under" then
		-- GearFx's Under, scaled to H: slow rise, grows from 73% to full size, never fully opaque.
		e.Speed = NumberRange.new(0.3 * r.H / 14, 0.8 * r.H / 14)
		e.EmissionDirection = Enum.NormalId.Top
		e.Size = seq({ { 0, size * 0.73 }, { 1, size } })
		e.RotSpeed = NumberRange.new(-20, 20)
	elseif row.slot == "Body" or row.slot == "Front" or row.slot == "Limbs" then
		e.Speed = NumberRange.new(0.3 * r.H / 7, 0.9 * r.H / 7)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(8, 8)
		if row.where and (row.where:find("shroud") or row.where:find("surface")) then
			-- The power-up shroud (owner, 10 Dec 2026), drawn as GearFx draws the avatar's aura: animated flame
			-- tongues rising from the torso volume behind the body, sized to the creature, plus small sparks.
			e.Rotation = NumberRange.new(-6, 6)
			e.SpreadAngle = Vector2.new(8, 8)
			if partId == "FB.Ember" then
				e.LightEmission = 1
				e:SetAttribute("AuraFade", true)
				e.Lifetime = NumberRange.new(0.5, 0.8)
				e.Speed = NumberRange.new(r.H * 0.6, r.H * 1.0)
				e.SpreadAngle = Vector2.new(15, 15)
				e.Size = seq({ { 0, size }, { 1, size * 0.3 } })
			else
				e.LightEmission = 0.35 -- GearFx's flames: low enough that the licks keep their colour on bright ground
				e.Lifetime = NumberRange.new(0.9, 1.1)
				e.Speed = NumberRange.new(0.6 * r.H / 5, 1.4 * r.H / 5)
				e.Acceleration = Vector3.new(0, 1.5 * r.H / 5, 0)
				e.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, size, size * 0.14),
					NumberSequenceKeypoint.new(1, size, size * 0.14),
				})
			end
		end
	elseif row.slot == "Accent" or row.slot == "Shed" then
		e.Speed = NumberRange.new(0.2, 0.8)
		e.SpreadAngle = Vector2.new(180, 180)
	end
	if partId == "FB.MistFall" or partId == "FB.DustFall" or partId == "FB.Droplet" or partId == "FB.Snow" then
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Acceleration = Vector3.new(0, -r.H * 0.25, 0)
	elseif partId == "FB.Static" or partId == "FB.Bolt" or partId == "FB.Slash" then
		e.Speed = NumberRange.new(0)
	end
	e.Parent = parent
	return e
end

local function rowColours(r, row)
	local list, opacity = {}, 1
	for _, c in row.colours or {} do
		local colour = r.palette[c.key]
		if colour then
			table.insert(list, colour)
			opacity = math.min(opacity, c.opacity)
		end
	end
	if #list == 0 then
		list = { r.palette.main or Color3.new(1, 1, 1) }
	end
	if row.slot == "Under" then
		opacity = math.min(opacity, 0.85) -- GearFx's Under is 15% transparent at least
	elseif row.slot == "Front" then
		opacity = math.min(opacity, 0.65) -- the face stays clear: Front is 35% transparent or more (design 4.6)
	end
	return list, opacity
end

-- ── Movers (parts library MV.*) ─────────────────────────────────────────────────────────────────
-- A mover maps (state, t) to an offset CFrame in the anchor's frame plus an optional scale and alpha.
-- state carries the row's numbers in studs (radius, amplitude, period...), the item's index and count.

local Movers = {}
PetAura.Movers = Movers

Movers["MV.Lock"] = function()
	return CFrame.identity, 1, 1
end
Movers["MV.Ground"] = Movers["MV.Lock"] -- the ground carrier does the work
Movers["MV.Orbit"] = function(s, t)
	local a = s.phase + t * math.pi * 2 / s.period
	local tilt = CFrame.Angles(math.rad(s.tilt or 0), 0, 0)
	return tilt * CFrame.new(math.cos(a) * s.radius, 0, math.sin(a) * s.radius), 1, 1
end
Movers["MV.Epicycle"] = function(s, t)
	local a = s.phase + t * math.pi * 2 / s.period
	local b = s.phase * 2 + t * math.pi * 2 / (s.period2 or s.period * 0.3)
	local r2 = s.radius2 or s.radius * 0.3
	return CFrame.new(math.cos(a) * s.radius + math.cos(b) * r2, 0, math.sin(a) * s.radius + math.sin(b) * r2), 1, 1
end
Movers["MV.Ellipse"] = function(s, t)
	-- Kepler-like: fastest at the near point (mean anomaly to an approximate eccentric anomaly).
	local near, far = s.radius, s.radius2 or s.radius * 2
	local a = (near + far) * 0.5
	local ecc = (far - near) / (far + near)
	local m = s.phase + t * math.pi * 2 / s.period
	local E = m + ecc * math.sin(m) + 0.5 * ecc * ecc * math.sin(2 * m)
	local x = a * (math.cos(E) - ecc)
	local z = a * math.sqrt(1 - ecc * ecc) * math.sin(E)
	return CFrame.new(x, 0, z), 1, 1
end
Movers["MV.Helix"] = function(s, t)
	local p = ((t / s.period) + s.phase / (math.pi * 2)) % 1
	local a = p * math.pi * 2 * (s.turns or 2)
	local alpha = math.min(1, p * 6, (1 - p) * 6)
	return CFrame.new(math.cos(a) * s.radius, (p - 0.5) * s.span, math.sin(a) * s.radius), 1, alpha
end
Movers["MV.Fan"] = function(s, t)
	local n = math.max(1, s.count)
	local f = if n == 1 then 0.5 else (s.i - 1) / (n - 1)
	local arc = math.rad(s.arc or 120)
	local a = -arc / 2 + arc * f
	local idle = math.sin(t * 1.3 + s.i) * math.rad(3)
	return CFrame.Angles(0, 0, a + idle) * CFrame.new(0, s.radius, s.radius * 0.35), 1, 1
end
Movers["MV.Ring"] = function(s, t)
	local a = (s.i - 1) / math.max(1, s.count) * math.pi * 2 + t * math.pi * 2 / s.period
	return CFrame.new(math.cos(a) * s.radius, 0, math.sin(a) * s.radius) * CFrame.Angles(0, -a, 0), 1, 1
end
Movers["MV.Stack"] = function(s, t)
	local h = s.spacing * (s.i - 1)
	local lean = math.sin(t * math.pi * 2 / s.period) * math.rad(6) * (if s.i % 2 == 0 then -1 else 1)
	local balance = math.max(0, -math.sin(t * math.pi * 2 / s.period))
		* s.spacing
		* 0.15
		* (if s.i % 2 == 0 then 1 else 0)
	return CFrame.new(0, h + balance, 0) * CFrame.Angles(0, 0, lean), 1, 1
end
Movers["MV.Formation"] = function(s, t)
	-- s.formations: list of functions (i, n) -> Vector3, supplied by the signature. Default: ring <-> line.
	local forms = s.formations
		or {
			function(i, n)
				local a = (i - 1) / n * math.pi * 2
				return Vector3.new(math.cos(a), 0, math.sin(a)) * s.radius
			end,
			function(i, n)
				return Vector3.new((i - (n + 1) / 2) * s.radius * 0.5, 0, 0)
			end,
		}
	local hold = s.period
	local k = t / hold
	local from = math.floor(k) % #forms + 1
	local to = from % #forms + 1
	local p = math.clamp((k % 1 - 0.6) / 0.4, 0, 1)
	p = p * p * (3 - 2 * p)
	return CFrame.new(forms[from](s.i, s.count):Lerp(forms[to](s.i, s.count), p)), 1, 1
end
Movers["MV.Bob"] = function(s, t)
	return CFrame.new(0, math.sin(s.phase + t * math.pi * 2 / s.period) * s.amplitude, 0) * CFrame.Angles(
		0,
		0,
		math.sin(s.phase + t * math.pi * 2 / s.period * 0.5) * math.rad(s.tilt or 0)
	),
		1,
		1
end
Movers["MV.Sweep"] = function(s, t)
	return CFrame.Angles(0, (s.direction or 1) * (s.phase + t * math.pi * 2 / s.period), 0), 1, 1
end
Movers["MV.Swing"] = function(s, t)
	return CFrame.Angles(0, 0, math.sin(s.phase + t * math.pi * 2 / s.period) * math.rad(s.arc or 25)), 1, 1
end
Movers["MV.Figure8"] = function(s, t)
	local a = s.phase + t * math.pi * 2 / s.period
	return CFrame.new(math.sin(a) * s.radius, 0, math.sin(a) * math.cos(a) * s.radius), 1, 1
end
Movers["MV.Drift"] = function(s, t)
	local cycle = s.period
	local k = (t + s.phase / (math.pi * 2) * cycle) / cycle
	local n = math.floor(k)
	local p = k - n
	local u, v, w = hash(s.key, n), hash(s.key, n + 101), hash(s.key, n + 202)
	local a, d = u * math.pi * 2, math.sqrt(v) * s.radius
	local alpha = math.min(1, p * 5, (1 - p) * 4)
	return CFrame.new(math.cos(a) * d, (w - 0.3) * s.radius * 0.4, math.sin(a) * d), 1, alpha
end
Movers["MV.Lag"] = function()
	-- Retired by the owner rule of 10 Dec 2026 (nothing trails the pet): held rigidly on its anchor, like MV.Lock.
	return CFrame.identity, 1, 1
end
Movers["MV.Grow"] = function(s, t)
	local cycle = s.period
	local p = ((t + s.phase / (math.pi * 2) * cycle) % cycle) / cycle
	local grow = s.grow or 0.15
	local hold = s.hold or 0.55
	local scale
	if p < grow then
		scale = p / grow
	elseif p < grow + hold then
		scale = 1
	elseif p < grow * 2 + hold then
		scale = 1 - (p - grow - hold) / grow
	else
		scale = 0
	end
	return CFrame.identity, math.max(scale, 0.001), if scale > 0 then 1 else 0
end
Movers["MV.Stall"] = Movers["MV.Lock"] -- an emitter setting: inward speed with drag, applied in build
Movers["MV.Scroll"] = Movers["MV.Lock"] -- UV scroll on the item's Texture, applied in step
Movers["MV.Flash"] = function(s, t)
	local every = s.every or 2
	local shown = (s.frames or 3) / 60
	local p = (t + s.phase / (math.pi * 2) * every) % every
	return CFrame.identity, 1, if p < shown then 1 else 0
end
Movers["MV.Fill"] = function(s, _t, dt)
	local want = if s.condition and s.condition() then 1 else 0
	s.level = math.clamp((s.level or 0) + (if want > 0 then dt / (s.period or 2) else -dt / (s.period or 2) * 2), 0, 1)
	return CFrame.identity, 1, s.level
end

-- Mover state from a row: its numbers in studs, with the parts library's parameter order.
local function moverState(r, row, i, n)
	local nums = row.numbers or {}
	local lengths = nums.lengths or {}
	local seconds = nums.seconds or {}
	local s = {
		key = r.id .. ":" .. row.index .. ":" .. i,
		i = i,
		count = n,
		phase = (i - 1) / math.max(1, n) * math.pi * 2 + r.seed * math.pi * 2,
		radius = lengthOf(r, lengths[1]) or r.R,
		radius2 = lengthOf(r, lengths[2]),
		amplitude = lengthOf(r, lengths[1]) or r.H * 0.03,
		span = r.H,
		spacing = (lengthOf(r, row.size) or r.H * 0.2) * 1.1,
		period = (seconds[1] or (if nums.every then nums.every[1] else 4)) * r.slow,
		period2 = seconds[2] and seconds[2] * r.slow,
		tilt = nums.degrees and nums.degrees[1],
		arc = nums.degrees and nums.degrees[1],
		frames = nums.frames and nums.frames[1],
		every = nums.every and (nums.every[1] + (nums.every[2] - nums.every[1]) * hash(r.id, row.index)) * r.slow,
	}
	if row.mover == "MV.Bob" and n == 2 and i == 2 then
		s.phase += math.pi -- "opposite phase" pairs default to antiphase
	end
	return s
end

-- ── Layers ──────────────────────────────────────────────────────────────────────────────────────

local function register(r, row, kind, instance, extra)
	local item = extra or {}
	item.row, item.kind, item.instance = row, kind, instance
	item.slot = row.slot
	table.insert(r.items, item)
	r.byRow[row.index] = r.byRow[row.index] or {}
	table.insert(r.byRow[row.index], item)
	return item
end

local function placeAt(r, site, lift)
	if not lift or lift == 0 then
		return site
	end
	local up = if site:IsA("Attachment") then site.WorldCFrame:VectorToObjectSpace(UP) else UP
	return attachment(r, site, "AuraLift", up * lift)
end

local function buildEmitterRow(r, row)
	local part = row.parts[1]
	local parent
	local sites = siteOverride(r, row)
	if sites then
		-- claimed by the signature
	elseif row.kind == "ground" or (row.sites[1] == "ground" and #row.sites == 1) then
		sites = { r.groundAttachment }
	elseif row.slot == "Body" or row.slot == "Under" or row.slot == "Bloom" then
		if #(row.sites or {}) == 0 or row.sites[1] == "torso" then
			sites = { r.bodyBox }
		end
	end
	sites = sites or sitesFor(r, row)
	local copies = math.max(part.n or 1, 1)
	local count = math.max(copies, #sites)
	local share = (row.rate or 0) / count
	local colours, opacity = rowColours(r, row)
	for i = 1, count do
		local site = sites[(i - 1) % #sites + 1]
		parent = placeAt(r, site, lengthOf(r, row.lift and { value = row.lift, unit = "H" }))
		local e = emitterFor(r, row, part, parent)
		own(r, e, parent)
		e.Color = colourSequence(colours)
		if site == r.bodyBox then
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = if row.where and row.where:find("surface")
				then Enum.ParticleEmitterShapeStyle.Surface
				else Enum.ParticleEmitterShapeStyle.Volume
		end
		if row.mover == "MV.Stall" then
			e.Speed = NumberRange.new(-r.R * 0.6)
			e.Drag = 3
			e.Shape = Enum.ParticleEmitterShape.Sphere
			e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		end
		local item = register(r, row, "emitter", e, {
			rate = share,
			opacity = opacity,
			mover = row.mover,
			state = moverState(r, row, i, count),
		})
		if row.kind == "ground" then
			e:Emit(1)
		end
		if row.mover and row.mover ~= "MV.Lock" and row.mover ~= "MV.Ground" and row.mover ~= "MV.Stall" then
			-- A moving emitter rides its own attachment under the site.
			local a = attachment(r, site, "AuraMover", Vector3.zero)
			e.Parent = a
			item.attach, item.site = a, site
		end
	end
end

local function buildMeshRow(r, row)
	local colours, opacity = rowColours(r, row)
	local sites = siteOverride(r, row)
		or (if row.sites[1] == "ground" then { r.groundAttachment } else sitesFor(r, row))
	local size = lengthOf(r, row.size) or r.H * 0.2
	for _, part in row.parts do
		local entry = meshEntry(part.id)
		if part.id:sub(1, 3) == "CU." then
			continue -- a custom bake on a mesh row (a material, an inlay) belongs to the signature module
		end
		if not entry then
			table.insert(r.missing, part.id)
			continue
		end
		for i = 1, part.n do
			local site = sites[(i - 1) % #sites + 1]
			local item = register(r, row, "mesh", nil, {
				site = site,
				lift = lengthOf(r, row.lift and { value = row.lift, unit = "H" }) or 0,
				size = entry.nativeSize * size,
				opacity = opacity,
				mover = row.mover or "MV.Lock",
				state = moverState(r, row, i, part.n),
			})
			withMesh(part.id:match("^%u+%.(.+)$"), entry.meshId, function(m)
				if r.dead then
					m:Destroy()
					return
				end
				m.Name = ("Aura%02d_%s"):format(row.index, (part.id:gsub("%.", "")))
				m.Size = item.size
				m.Color = colours[1]
				m.Material = if (row.colours[1] and row.colours[1].key == "core")
					then Enum.Material.Neon
					else Enum.Material.SmoothPlastic
				m.Transparency = 1
				m.Anchored = true
				m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
				m.Massless = true
				m.Parent = r.folder
				item.instance = m
			end)
		end
	end
end

local function buildLightRow(r, row)
	local site = sitesFor(r, row)[1]
	local light = Instance.new("PointLight")
	light.Name = "AuraLight"
	light.Color = rowColours(r, row)[1]
	light.Range = math.min(60, lengthOf(r, row.size) or (1.6 * r.R + 0.3 * r.tier))
	light.Brightness = row.brightness or 0.5
	light.Shadows = false
	own(r, light, site)
	register(r, row, "light", light, { brightness = light.Brightness })
end

local function buildBeamRow(r, row)
	-- Generic beams join two resolved sites ("A to B"). Beams that join set pieces are the signature's.
	local from, to = row.where:match("^(.-)%s+to%s+(.-)$")
	if not from then
		return
	end
	local a = sitesFor(r, { index = row.index, sites = { from:lower():match("%a+") } })
	local b = sitesFor(r, { index = row.index, sites = { to:lower():match("%a+") } })
	local colours, opacity = rowColours(r, row)
	for i = 1, (row.parts[1] and row.parts[1].n or 1) do
		local beam = Instance.new("Beam")
		beam.Name = ("Aura%02d_Beam"):format(row.index)
		beam.Attachment0 = a[(i - 1) % #a + 1]
		beam.Attachment1 = b[(i - 1) % #b + 1]
		beam.Texture = texture(r.id, row.parts[1].id)
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = math.max(0.5, (lengthOf(r, row.size) or r.H) * 0.25)
		beam.TextureSpeed = 1
		beam.Color = colourSequence(colours)
		beam.Width0, beam.Width1 = r.H * 0.04, r.H * 0.04
		beam.FaceCamera = true
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Transparency = NumberSequence.new(1 - opacity)
		beam.Parent = r.folder
		register(r, row, "beam", beam, { opacity = opacity })
	end
end

local function buildTrailRow(_r, _row)
	-- Owner rule 10 Dec 2026: no Trail instances, because a trail is left behind as the pet moves. The sheet
	-- builder refuses Trail rows, so this only guards against an old catalog.
end

local Soft
local function buildSoftRow(r, row)
	-- Soft masses: AbilitySoftVolume lobes over a dark core mesh (soft-hero rule, 3 Dec).
	if not Soft then
		local ok, mod = pcall(require, script.Parent.AbilitySoftVolume)
		Soft = ok and mod or false
	end
	local colours, opacity = rowColours(r, row)
	local dark = r.palette.dark or colours[#colours]
	local core = MeshKit.Get("DomeScallop")
	local site = sitesFor(r, row)[1]
	local size = lengthOf(r, row.size) or r.H * 0.5
	if not core then
		table.insert(r.missing, "MK.DomeScallop")
	end
	local field, lobes = nil, {}
	if Soft and Soft.Ready and Soft.Ready() then
		field = Soft.New({
			castId = r.id .. "Aura" .. row.index,
			quality = if r.frame.reduced then "Reduced" else "Full",
			speciesId = r.id,
		})
		for k = 1, 5 do
			lobes[k] = Soft.Lobe(field, colours[1])
		end
	end
	local item = register(r, row, "soft", nil, {
		site = site,
		lift = lengthOf(r, row.lift and { value = row.lift, unit = "H" }) or 0,
		size = core and core.nativeSize * size * 0.45,
		radius = size * 0.5,
		field = field,
		lobes = lobes,
		opacity = opacity,
		mover = row.mover or "MV.Lock",
		state = moverState(r, row, 1, 1),
	})
	if core then
		withMesh("DomeScallop", core.meshId, function(m)
			if r.dead then
				m:Destroy()
				return
			end
			m.Name = ("Aura%02d_SoftCore"):format(row.index)
			m.Size = item.size
			m.Color = dark
			m.Material = Enum.Material.SmoothPlastic
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Parent = r.folder
			item.instance = m
		end)
	end
end

local BUILD = {
	emitter = buildEmitterRow,
	ground = buildEmitterRow,
	mesh = buildMeshRow,
	light = buildLightRow,
	beam = buildBeamRow,
	trail = buildTrailRow,
	soft = buildSoftRow,
}

-- ── Beat steps (parts library BT.*) ─────────────────────────────────────────────────────────────
-- A step runs for its sheet duration with p from 0 to 1. Default targets follow the parts library; a signature's
-- beat hook narrows or extends them. Every step restores what it changed when the beat ends (r.beatScale reset).

local Steps = {}
PetAura.Steps = Steps

local function itemsIn(r, slots)
	local out = {}
	for _, item in r.items do
		if slots[item.slot] then
			table.insert(out, item)
		end
	end
	return out
end

Steps["BT.Hush"] = function(r, p, targets)
	for _, item in targets or itemsIn(r, { Body = true, Accent = true, Limbs = true, Orbit = true }) do
		item.beatRate = 1 - math.min(1, p * 4)
	end
end
Steps["BT.Gather"] = function(r, p, targets)
	for _, item in targets or itemsIn(r, { Body = true, Accent = true, Orbit = true }) do
		if item.kind == "emitter" then
			item.instance.Speed = NumberRange.new(-r.R * 0.5 * p)
		elseif item.kind == "mesh" then
			item.beatPull = p
		end
	end
end
Steps["BT.Burst"] = function(r, p, targets)
	local k = 1 + 1.5 * math.sin(math.min(1, p) * math.pi)
	for _, item in targets or itemsIn(r, { Body = true }) do
		item.beatRate, item.beatSize = k, k
	end
end
Steps["BT.RingOut"] = function(r, p)
	if p > 0 and not r.beatFlags.ringOut then
		r.beatFlags.ringOut = true
		local e = r.ringOut
		if e then
			e:Emit(1)
		end
	end
end
Steps["BT.Flash"] = function(r, p, targets)
	local cap = if r.frame.reduceFlashes or r.frame.reduced then 0.3 else 0.9
	local k = 1 + cap * math.sin(math.min(1, p) * math.pi)
	for _, item in targets or itemsIn(r, { Bloom = true, Light = true }) do
		item.beatBright = k
	end
end
Steps["BT.Freeze"] = function(r, p, targets)
	local frozen = p > 0 and p < 1
	for _, item in targets or itemsIn(r, { Body = true, Accent = true, Limbs = true, Front = true, Orbit = true }) do
		if item.kind == "emitter" then
			item.instance.TimeScale = if frozen then 0 else 1
		elseif item.kind == "mesh" then
			item.frozen = frozen
		end
	end
end
Steps["BT.Reverse"] = function(r, p, targets)
	-- Plays the reversed bake of each target's flipbook (Art key "<Name>Rev"), then restores the forward sheet.
	for _, item in targets or itemsIn(r, { Body = true }) do
		if item.kind == "emitter" then
			local part = item.row.parts[1].id
			local rev = texture(r.id, part .. "Rev")
			if rev ~= "" then
				item.instance.Texture = if p > 0 and p < 1 then rev else texture(r.id, part)
			end
		end
	end
end
Steps["BT.Converge"] = function(r, p, targets)
	local e = p * p * (3 - 2 * p)
	for _, item in targets or itemsIn(r, { Signature = true }) do
		if item.kind == "mesh" then
			item.beatPull = e
		end
	end
end
Steps["BT.Scatter"] = function(r, p, targets)
	for _, item in targets or itemsIn(r, { Signature = true }) do
		if item.kind == "mesh" then
			item.beatPush, item.beatAlpha = p, 1 - p
		end
	end
end
Steps["BT.Reform"] = function(r, p, targets)
	for _, item in targets or itemsIn(r, { Signature = true }) do
		if item.kind == "mesh" then
			item.beatPush, item.beatAlpha, item.beatSize = 0, p, math.max(0.05, p)
		end
	end
end
Steps["BT.Dim"] = function(r, p, targets)
	local k = 1 - 0.7 * math.sin(math.min(1, p) * math.pi)
	for _, item in targets or itemsIn(r, { Bloom = true, Light = true, Body = true }) do
		item.beatBright, item.beatRate = k, k
	end
end
Steps["BT.Spin"] = function(r, p, targets)
	local k = 1 + 3 * math.sin(math.min(1, p) * math.pi)
	for _, item in targets or itemsIn(r, { Signature = true, Orbit = true }) do
		item.beatSpeed = k
	end
end

local function clearBeat(r)
	for _, item in r.items do
		item.beatRate, item.beatSize, item.beatBright, item.beatPull, item.beatPush, item.beatAlpha, item.beatSpeed =
			nil, nil, nil, nil, nil, nil, nil
		if item.kind == "emitter" then
			item.instance.TimeScale = 1
		end
		item.frozen = nil
	end
	r.beatFlags = {}
end

-- ── Bind ────────────────────────────────────────────────────────────────────────────────────────

local function fittedSkin(model, entry)
	local skin = model.PrimaryPart
	return skin and skin:IsA("MeshPart") and skin.MeshId == entry.fittedMeshId
end

function PetAura.has(id: string): boolean
	return Catalog.get(id) ~= nil
end

-- True when a pet with this id on this model will get the new aura (and so loses the old idle sprite).
function PetAura.fits(model: Model, id: string): boolean
	local entry = Catalog.get(id)
	return entry ~= nil and fittedSkin(model, entry)
end

function PetAura.bind(model: Model, id: string, seed: number?, worldRoot: Instance?)
	local entry = Catalog.get(id)
	if not entry or not fittedSkin(model, entry) then
		return nil
	end
	local dims = measure(model)
	if not dims then
		return nil
	end
	sequence += 1
	local palette = {}
	for k, hex in entry.palette do
		palette[k] = Color3.fromHex(hex)
	end
	local folder = Instance.new("Folder")
	folder.Name = "PetAura"
	folder.Parent = model
	local slow = if math.max(dims.L, dims.W) > 9 then 1.3 else 1
	local r = {
		id = id,
		entry = entry,
		tier = entry.tier,
		model = model,
		folder = folder,
		worldRoot = worldRoot or workspace,
		seed = (seed or 0) % 1,
		sequence = sequence,
		H = dims.H,
		L = dims.L,
		W = dims.W,
		R = dims.R,
		dims = dims,
		slow = slow,
		palette = palette,
		budget = entry.budget,
		heightCap = dims.H * entry.heightCapH * (if entry.plan == "sprawler" then 0.85 else 1),
		items = {},
		byRow = {},
		external = {},
		missing = {},
		siteCache = {},
		beatFlags = {},
		frame = { strength = 1, density = 1, visible = false, reduced = false, penHeld = false, quiet = false },
	}
	r.anchors = anchorsOf(model)
	local skin = model.PrimaryPart
	r.rootAttachment =
		attachment(r, skin, "AuraRoot", skin.CFrame:PointToObjectSpace(model:GetPivot():PointToWorldSpace(dims.center)))
	-- Torso box: a welded carrier so Body, Under and Bloom emit from a volume, as GearFx's torso did.
	local box = carrier(r, "AuraBodyBox", Vector3.new(dims.W * 0.6, dims.H * 0.45, dims.L * 0.6))
	box.Anchored = false
	box.CFrame = model:GetPivot() * CFrame.new(dims.center)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, skin
	weld.Parent = box
	r.bodyBox = box
	-- Rim: a glowing outline that hugs the silhouette, the base layer of a game power aura (owner, 10 Dec 2026).
	-- Highlights are capped per client, so only the first few nearby special pets get one.
	if entry.rim and rimCount < RIM_MAX then
		local colour = Color3.fromHex(entry.palette[entry.rim.colour] or entry.palette.main)
		local rim = Instance.new("Highlight")
		rim.Name = "AuraRim"
		rim.Adornee = model
		rim.DepthMode = Enum.HighlightDepthMode.Occluded
		rim.FillColor, rim.OutlineColor = colour, colour
		rim.FillTransparency, rim.OutlineTransparency = 1, 1
		own(r, rim, r.folder)
		rimCount += 1
		r.rim = { instance = rim, fill = if entry.rim.level == "light" then 0.12 else 0.2 }
	end
	-- Ground: a world-space carrier under the pet, moved by MV.Ground's raycast.
	local ground = carrier(r, "AuraGround", Vector3.one * 0.1)
	ground.Parent = r.worldRoot
	table.insert(r.external, ground)
	r.ground = ground
	r.groundAttachment = attachment(r, ground, "AuraGroundPoint", Vector3.zero)
	-- One shared FB.RingThin for BT.RingOut.
	if entry.beat then
		local ring = Instance.new("ParticleEmitter")
		ring.Name = "AuraRingOut"
		ring.Texture = texture(id, "FB.RingThin")
		ring.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		ring.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.EmissionDirection = Enum.NormalId.Top
		ring.Speed = NumberRange.new(0.01)
		ring.Rate = 0
		ring.Lifetime = NumberRange.new(0.9 * slow)
		ring.Size = seq({ { 0, math.min(MAX_PARTICLE, r.R * 0.4) }, { 1, math.min(MAX_PARTICLE, r.R * 3) } })
		ring.Color = ColorSequence.new(palette.core or palette.main)
		ring.LightEmission, ring.LightInfluence = 1, 0
		ring.LockedToPart = true
		ring.Parent = r.groundAttachment
		r.ringOut = ring
	end
	-- Signature module first, so it can claim sites before rows are built.
	local sigModule = script:FindFirstChild(entry.signature or id)
		or (
			script.Parent:FindFirstChild("PetAuraSignatures")
			and script.Parent.PetAuraSignatures:FindFirstChild(entry.signature or id)
		)
	if sigModule then
		r.signature = require(sigModule)
	end
	r.ctx = PetAura.context(r)
	local ok, err = pcall(function()
		if r.signature and r.signature.prepare then
			r.signature.prepare(r.ctx)
		end
		for _, row in entry.layers do
			if r.signature and r.signature.skip and r.signature.skip[row.index] then
				continue
			end
			local build = BUILD[row.kind]
			if build then
				build(r, row)
			end
		end
		if r.signature and r.signature.build then
			r.signature.build(r.ctx)
		end
	end)
	if not ok then
		PetAura.destroy(r)
		warn(("PetAura %s bind failed: %s"):format(id, tostring(err)))
		return nil
	end
	if #r.missing > 0 then
		folder:SetAttribute("MissingParts", table.concat(r.missing, ","))
	end
	-- Beat schedule from the sheet (tier IV and up).
	if entry.beat then
		r.period = entry.beat.period * slow
		r.steps = {}
		local t = 0
		for _, s in entry.beat.steps do
			table.insert(r.steps, { from = t, seconds = s.seconds * slow, ids = s.steps or {} })
			t += s.seconds * slow
		end
		r.beatLength = t
	end
	active[r] = true
	r.destroying = model.Destroying:Connect(function()
		PetAura.destroy(r)
	end)
	return r
end

-- The signature module's view of a bound aura.
function PetAura.context(r)
	local ctx = {
		id = r.id,
		model = r.model,
		folder = r.folder,
		H = r.H,
		R = r.R,
		L = r.L,
		W = r.W,
		tier = r.tier,
		palette = r.palette,
		frame = r.frame,
		rows = r.byRow,
		movers = Movers,
		steps = Steps,
		sites = {}, -- rowIndex -> list of sites, claimed in prepare for this rig only
		ground = r.ground, -- the world carrier under the pet (yaws with it)
		bodyBox = r.bodyBox,
		data = {}, -- the signature's own state for this rig
		layers = r.entry.layers,
	}
	function ctx.withMesh(name, meshId, callback)
		withMesh(name, meshId, function(m)
			if r.dead then
				m:Destroy()
				return
			end
			callback(m)
		end)
	end
	function ctx.emitter(rowIndex, partId, parent)
		-- An emitter set up as the row's own (blend, size, life, sort order and colours), for set pieces.
		local row = r.entry.layers[rowIndex]
		local e = emitterFor(r, row, { id = partId or row.parts[1].id }, parent)
		own(r, e, parent)
		local colours, opacity = rowColours(r, row)
		e.Color = colourSequence(colours)
		return e, opacity
	end
	function ctx.colours(rowIndex)
		return rowColours(r, r.entry.layers[rowIndex])
	end
	function ctx.dead()
		return r.dead == true
	end
	function ctx.beating()
		return r.beatAt ~= nil
	end
	function ctx.site(family)
		return resolveFamily(r, family)
	end
	function ctx.items(index)
		return r.byRow[index] or {}
	end
	function ctx.texture(partId)
		return texture(r.id, partId)
	end
	function ctx.attachment(parent, name, position)
		return attachment(r, parent, name, position)
	end
	function ctx.own(object, parent)
		return own(r, object, parent)
	end
	function ctx.mesh(partId)
		return meshEntry(partId)
	end
	function ctx.length(value, unit)
		return value * (if unit == "R" then r.R else r.H)
	end
	function ctx.state(row, i, n)
		return moverState(r, row, i, n)
	end
	function ctx.register(rowIndex, kind, instance, extra)
		local row = r.entry.layers[rowIndex]
		return register(r, row, kind, instance, extra)
	end
	return ctx
end

-- ── Step ────────────────────────────────────────────────────────────────────────────────────────

local function clientCap()
	return if UserInputService.TouchEnabled then CAP_TOUCH else CAP_DESKTOP
end

-- Pen limiter: residents of one pen ranked by camera distance; only the nearest PEN_FULL run in full.
local function rankPens(camera)
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for key, members in pens do
		local list = {}
		for r in members do
			if active[r] and r.frame.visible then
				r.camDistance = (r.frame.position - eye).Magnitude
				table.insert(list, r)
			else
				r.frame.penHeld = false
			end
		end
		table.sort(list, function(a, b)
			if a.camDistance ~= b.camDistance then
				return a.camDistance < b.camDistance
			end
			return a.sequence < b.sequence
		end)
		for i, r in list do
			r.frame.penHeld = i > PEN_FULL
		end
		if next(members) == nil then
			pens[key] = nil
		end
	end
end

local HELD_SLOTS = { Ground = true, Under = true, Body = true, Signature = true, Light = true }
local REDUCED_DROP = { Front = true, Shed = true, Orbit = true }

local function slotRuns(r, item)
	local f = r.frame
	if not f.visible then
		return false
	end
	if item.row.beatOnly and not r.beatAt then
		return false
	end
	-- A particle row that reacts "on the beat" is outside the sheet's idle figure, so it emits only in a beat.
	if item.row.onBeat and item.kind == "emitter" and not r.beatAt then
		return false
	end
	if f.penHeld and not HELD_SLOTS[item.slot] then
		return false
	end
	if f.reduced and REDUCED_DROP[item.slot] and item.kind == "emitter" then
		return false
	end
	if item.row.movingOnly and not f.moving then
		return false
	end
	if (item.slot == "Back figure") and f.quiet then
		return false
	end
	return true
end

-- Wanted particles per second for one aura before the client cap.
local function demand(r)
	local total = 0
	for _, item in r.items do
		if item.kind == "emitter" and slotRuns(r, item) then
			total += item.rate * (item.beatRate or 1)
		end
	end
	return total * r.frame.density * r.frame.strength
end

local globalScale = 1
local function rebalance()
	local total = 0
	for r in active do
		r.wanted = demand(r)
		total += r.wanted
	end
	globalScale = if total > clientCap() then clientCap() / total else 1
end

local function floorBelow(r, position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { r.model, r.folder, r.ground }
	local hit = workspace:Raycast(position + UP * 2, -UP * (r.H * 6 + 20), params)
	return hit and hit.Position.Y
end

local function applyItems(r, t, dt)
	local f = r.frame
	if r.rim then
		local pulse = 0.85 + 0.15 * math.sin(t * 5)
		local shown = if f.visible == false then 0 else f.strength * pulse
		r.rim.instance.OutlineTransparency = 1 - 0.95 * shown
		r.rim.instance.FillTransparency = 1 - r.rim.fill * shown
	end
	local localScale = if r.wanted > r.budget * f.density then r.budget * f.density / math.max(r.wanted, 1e-6) else 1
	local scale = f.density * f.strength * globalScale * localScale
	for _, item in r.items do
		local runs = slotRuns(r, item)
		local inst = item.instance
		if inst == nil and item.kind ~= "soft" then
			continue -- a mesh still loading
		end
		if item.kind == "emitter" then
			local mover = item.mover and Movers[item.mover]
			local alpha = 1
			if item.attach and mover then
				local offset, _, a = mover(
					item.state,
					t * (item.beatSpeed or 1),
					dt,
					if item.site:IsA("Attachment") then item.site.WorldCFrame else item.site.CFrame
				)
				item.attach.Position = offset.Position
				alpha = a or 1
			elseif mover == Movers["MV.Flash"] then
				local _, _, a = mover(item.state, t, dt)
				alpha = a
			end
			inst.Enabled = runs and alpha > 0
			inst.Rate = if runs then item.rate * (item.beatRate or 1) * scale * alpha else 0
			if item.beatSize then
				local base = printScaled(r, item.row, math.min(MAX_PARTICLE, lengthOf(r, item.row.size) or r.H * 0.3))
				inst.Size = NumberSequence.new(math.min(MAX_PARTICLE, base * item.beatSize))
				item.sized = true
			elseif item.sized then
				inst.Size = NumberSequence.new(
					printScaled(r, item.row, math.min(MAX_PARTICLE, lengthOf(r, item.row.size) or r.H * 0.3))
				)
				item.sized = nil
			end
			local want = 1 - item.opacity * f.strength
			if item.shownTransparency == nil or math.abs(item.shownTransparency - want) > 0.04 then
				item.shownTransparency = want
				local w = math.clamp(want, 0, 1)
				inst.Transparency = if inst:GetAttribute("AuraFade")
					then NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.15, w),
						NumberSequenceKeypoint.new(0.6, w + (1 - w) * 0.3),
						NumberSequenceKeypoint.new(1, 1),
					})
					else NumberSequence.new(w)
			end
		elseif item.kind == "mesh" or item.kind == "soft" then
			local site = item.site
			local base = (if site:IsA("Attachment") then site.WorldCFrame else site.CFrame) + UP * (item.lift or 0)
			local mover = Movers[item.mover] or Movers["MV.Lock"]
			local clock = if item.frozen then (item.frozenAt or t) else t
			item.frozenAt = if item.frozen then clock else nil
			local offset, scaleK, alpha = mover(item.state, clock * (item.beatSpeed or 1), dt, base)
			local world = if item.state.absolute then item.state.absolute else base * offset
			if item.beatPull and item.pullTo then
				world = world:Lerp(item.pullTo, item.beatPull)
			end
			if item.beatPush then
				local away = (world.Position - r.frame.position) * Vector3.new(1, 0, 1)
				world += (if away.Magnitude > 0.01 then away.Unit else UP) * item.beatPush * r.R
			end
			-- Height cap outside a beat (design 4.2).
			if not r.beatAt and r.frame.groundY then
				local top = r.frame.groundY + r.heightCap
				if world.Y > top then
					world += UP * (top - world.Y)
				end
			end
			local shownAlpha = (alpha or 1) * (item.beatAlpha or 1) * f.strength
			if item.kind == "mesh" then
				inst.CFrame = world
				local k = (scaleK or 1) * (item.beatSize or 1)
				if math.abs((item.shownScale or 1) - k) > 0.01 then
					inst.Size = item.size * math.max(k, 0.001)
					item.shownScale = k
				end
				inst.Transparency = if runs then 1 - item.opacity * shownAlpha else 1
			else
				if inst and inst:IsA("BasePart") then
					inst.CFrame = world
					inst.Transparency = if runs then 1 - 0.85 * shownAlpha else 1
				end
				if item.field and runs and not item.softFailed then
					local ok = pcall(function()
						for k, lobe in item.lobes do
							local a = k / #item.lobes * math.pi * 2 + t * 0.3
							local p = world.Position
								+ Vector3.new(math.cos(a), 0.15 * math.sin(a * 2), math.sin(a)) * item.radius * 0.55
							Soft.Place(lobe, p, item.radius * 0.6, shownAlpha * item.opacity)
						end
						Soft.Flush(item.field, t)
					end)
					item.softFailed = not ok
				end
			end
		elseif item.kind == "light" then
			inst.Enabled = runs
			inst.Brightness = item.brightness * f.strength * (item.beatBright or 1)
		elseif item.kind == "beam" or item.kind == "trail" then
			inst.Enabled = runs
			if item.kind == "beam" then
				local want = 1 - item.opacity * f.strength * (item.beatAlpha or 1)
				if item.shownTransparency == nil or math.abs(item.shownTransparency - want) > 0.04 then
					item.shownTransparency = want
					inst.Transparency = NumberSequence.new(math.clamp(want, 0, 1))
				end
			end
		end
		if item.beatBright and item.kind == "emitter" then
			inst.Brightness = item.beatBright
		elseif item.kind == "emitter" and inst.Brightness ~= 1 then
			inst.Brightness = 1
		end
	end
end

local function resetEffects(r)
	for _, item in r.items do
		if item.kind == "emitter" or item.kind == "trail" then
			item.instance:Clear()
		end
		if item.state then
			item.state.pos, item.state.vel, item.state.absolute = nil, nil, nil
		end
	end
	if r.ringOut then
		r.ringOut:Clear()
	end
	clearBeat(r)
	r.beatAt, r.nextBeat = nil, nil
end

local function updateBeat(r, now)
	if not r.period then
		return
	end
	local f = r.frame
	if f.quiet or f.penHeld or not f.visible then
		if r.beatAt then
			clearBeat(r)
			r.beatAt = nil
		end
		r.nextBeat = nil
		return
	end
	if not r.nextBeat then
		-- Offset phases so pen-mates never fire together (design 4.3).
		local slot = if type(f.slot) == "number" then f.slot else 0
		r.nextBeat = now + r.period * (0.15 + 0.8 * ((r.seed + slot * 0.38196601125) % 1))
	end
	if not r.beatAt and now >= r.nextBeat then
		r.beatAt, r.nextBeat = now, now + r.period
		r.beatCount = (r.beatCount or 0) + 1
		r.beatFlags = {}
	end
	if not r.beatAt then
		return
	end
	local elapsed = now - r.beatAt
	if elapsed >= r.beatLength then
		clearBeat(r)
		r.beatAt = nil
		if r.signature and r.signature.beat then
			r.signature.beat(r.ctx, 0, 1, f)
		end
		return
	end
	for i, step in r.steps do
		local p = (elapsed - step.from) / step.seconds
		if p >= 0 and p <= 1 then
			if f.reduced then
				p = if i == 2 then 0.5 else p -- Reduced Effects holds the peak pose (design 4.6)
			end
			for _, id in step.ids do
				local fn = Steps[id]
				if fn then
					fn(r, p)
				end
			end
			if r.signature and r.signature.beat then
				r.signature.beat(r.ctx, i, p, f)
			end
		end
	end
end

-- Called after the rig's pose for this frame. Same arguments as PetPassives.step, plus options
-- { camera, preview, penKey, groundY, healthFraction }.
function PetAura.step(
	r,
	root: CFrame,
	moving: boolean,
	role,
	slot,
	snap,
	casting,
	owner,
	now: number,
	dt: number,
	options
)
	if not r or r.dead then
		return
	end
	options = options or {}
	local f = r.frame
	local camera = options.camera or workspace.CurrentCamera
	local remote = owner ~= nil and owner ~= Players.LocalPlayer and not options.preview
	local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else math.huge
	local showOthers = Settings.Get("SettingOthersCosmetics") ~= false
	local visible = camera ~= nil and (not remote or (showOthers and distance < OTHER_OFF))
	local moved = if f.position then (root.Position - f.position).Magnitude else 0
	local transferred = f.started and (role ~= f.role or slot ~= f.slot or owner ~= f.owner)
	local warped = f.started and (snap or moved > math.max(12, 1.8 * r.R))
	if transferred or warped or (f.visible and not visible) then
		resetEffects(r)
	end
	f.started = true
	f.role, f.slot, f.owner, f.position, f.root = role, slot, owner, root.Position, root
	f.visible, f.moving = visible, moving
	local quality = Settings.Quality()
	f.reduced = quality <= 1
	f.reduceFlashes = Settings.ReduceFlashes()
	f.casting = casting == true
	f.nearWarning = visible and not options.preview and Passives.nearWarning(root.Position, os.clock())
	f.quiet = f.casting or f.nearWarning
	local target = if f.quiet then YIELD else 1
	f.strength += (target - f.strength) * math.min(1, dt * (if f.quiet then 15 else 6))
	f.density = (if f.reduced then 0.4 elseif quality == 2 then 0.6 else 1)
		* (if remote and distance > OTHER_HALF then 0.5 else 1)
	f.healthFraction = options.healthFraction or 1
	f.idleTime = if moving or f.casting then 0 else (f.idleTime or 0) + dt
	-- Pen membership.
	local key = if role == "Pen" then (options.penKey or owner) else nil
	if r.penKey ~= key then
		if r.penKey and pens[r.penKey] then
			pens[r.penKey][r] = nil
		end
		r.penKey = key
		if key then
			pens[key] = pens[key] or {}
			pens[key][r] = true
		else
			f.penHeld = false
		end
	end
	if r.penKey and r.penStamp ~= now then
		rankPens(camera)
		for other in pens[r.penKey] or {} do
			other.penStamp = now
		end
	end
	-- Ground carrier (MV.Ground): raycast every half second; fade and shrink under a flyer (design 4.4).
	if not r.nextRay or now >= r.nextRay or warped then
		r.nextRay = now + 0.5
		f.groundY = options.groundY or floorBelow(r, root.Position) or (root.Position.Y - r.H * 0.5)
	end
	local height = root.Position.Y - f.groundY
	local _, yaw = root:ToOrientation()
	r.ground.CFrame = CFrame.new(root.Position.X, f.groundY + 0.05, root.Position.Z) * CFrame.Angles(0, yaw, 0)
	-- The rig pivot sits at the feet, so height is clearance above the floor.
	local hovering = height > 0.6 * r.H
	if hovering ~= r.hovering then
		r.hovering = hovering
		for _, item in r.items do
			if item.slot == "Ground" and item.kind == "emitter" then
				local base = math.min(MAX_PARTICLE, lengthOf(r, item.row.size) or r.R)
				base = printScaled(r, item.row, base)
				item.instance.Size = NumberSequence.new(if hovering then base * 0.7 else base)
				item.baseOpacity = item.baseOpacity or item.opacity
				item.opacity = if hovering then item.baseOpacity * 0.5 else item.baseOpacity
			end
		end
	end
	updateBeat(r, now)
	if r.signature and r.signature.step then
		local ok, err = pcall(r.signature.step, r.ctx, f, dt, now)
		if not ok and not r.warned then
			r.warned = true
			warn(("PetAura %s signature step: %s"):format(r.id, tostring(err)))
		end
	end
	rebalance()
	applyItems(r, now, dt)
end

function PetAura.destroy(r)
	if not r or r.dead then
		return
	end
	r.dead = true
	active[r] = nil
	if r.penKey and pens[r.penKey] then
		pens[r.penKey][r] = nil
	end
	if r.destroying then
		r.destroying:Disconnect()
	end
	if r.signature and r.signature.destroy and r.ctx then
		pcall(r.signature.destroy, r.ctx)
	end
	for _, item in r.items do
		if item.field and Soft then
			pcall(Soft.End, item.field)
		end
	end
	for _, object in r.external do
		object:Destroy()
	end
	if r.rim then
		rimCount -= 1
		r.rim = nil
	end
	r.folder:Destroy()
	table.clear(r.items)
	table.clear(r.external)
end

-- For tests and the gate: live counts of one bound aura.
function PetAura.inspect(r)
	local slots, rate, instances = {}, 0, 0
	for _, item in r.items do
		slots[item.slot] = (slots[item.slot] or 0) + 1
		if item.kind == "emitter" and item.instance.Enabled then
			rate += item.instance.Rate
		end
	end
	for _, d in r.folder:GetDescendants() do
		instances += 1
	end
	return {
		id = r.id,
		H = r.H,
		R = r.R,
		slots = slots,
		rate = rate,
		strength = r.frame.strength,
		penHeld = r.frame.penHeld,
		beat = r.beatAt ~= nil,
		instances = instances + #r.external,
		missing = r.missing,
		globalScale = globalScale,
	}
end

-- ViewportFrames do not draw particles. The shop Details stage projects these instead: one animated flipbook
-- sprite per running emitter row, at the row's anchor, in the row's size and first colour.
function PetAura.previewSprites(r, now: number)
	local out = {}
	if not r or r.dead then
		return out
	end
	for _, item in r.items do
		if item.kind == "emitter" and item.instance.Enabled and item.instance.Texture ~= "" then
			local parent = item.instance.Parent
			local position = if parent:IsA("Attachment") then parent.WorldPosition else parent.Position
			local life = item.instance.Lifetime.Max
			local frame = math.floor(((now + item.row.index * 0.37) % life) / life * 64)
			table.insert(out, {
				key = item,
				texture = item.instance.Texture,
				position = position,
				size = item.instance.Size.Keypoints[1].Value,
				color = item.instance.Color.Keypoints[1].Value,
				transparency = item.instance.Transparency.Keypoints[1].Value,
				frame = frame,
				flat = item.row.kind == "ground",
				z = ZOFFSET[item.slot] or 0,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.z < b.z
	end)
	return out
end

function PetAura.activeCount(): number
	local n = 0
	for _ in active do
		n += 1
	end
	return n
end

return PetAura
