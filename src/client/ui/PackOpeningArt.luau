-- Species reveals use the existing Niagara sheets and local, noncolliding geometry.
-- The last card's actor uses the same species ID and model as the follower.
local ui = script.Parent
local RS = game:GetService("ReplicatedStorage")
local View = require(ui.PackOpeningView)
local C, V, U, H = CFrame.new, Vector3.new, UDim2.fromScale, Color3.fromHex
local sin, cos, pi = math.sin, math.cos, math.pi
local A = View.A
local pose = View.pose
local sat = View.sat
local E = View.E
local off = View.off
local make = View.make
local optical = View.optical
local lensFrame = View.lensFrame
local part = View.part
local surface = View.surface
local platePair = View.platePair
local diffraction = View.diffraction
local gemstone = View.gemstone
local Niagara = table.clone(require(ui.PackRevealTextures))
for k, v in require(RS.Shared.Pets.StarterSheets) do
	Niagara[k] = v
end
local moveSheets = require(RS.Shared.Pets.RosterNiagaraSheets)
local moves =
	{ S50 = "S50CrownNote", S13 = "FaultDrum", S18 = "S18SickleSnap", Quill = "ArcVolley", S21 = "S21BasaltJab" }
for _, move in moves do
	Niagara[move] = moveSheets[move].texture
end
local vfx = RS.Shared.Vfx
local foilBakes = require(vfx.L16FoilwingNiagara)
local springBakes = require(vfx.S01SpringbackNiagara)
local echoBakes = require(vfx.S02EchowingNiagara)
local prismBakes = require(vfx.S03PrismhornNiagara)
local glassBakes = require(vfx.S18GlassboltNiagara)
local voltBakes = require(vfx.S10VoltquillNiagara)
local cragBakes = require(vfx.S21CragfistNiagara)
local solarBakes = require(vfx.S47SunorbitNiagara)
local lunarBakes = require(vfx.S41MoonphaseNiagara)
local atlasBakes = require(vfx.S37AtlasbackNiagara)
local function fxStage(world, screen, warm)
	local object = part(world, V(13, 8, 0.01), "FFFFFF")
	object.Name = "Niagara • backlight"
	object.Transparency = 1
	local canvas = surface(object, Enum.NormalId.Back, 1920, 1080)
	canvas.Brightness = 2.33
	canvas.ClipsDescendants = false
	local sprites = {}
	local used, last = 0, 0
	local ratio, unit = 1.777, 1
	local function begin(view)
		ratio = screen.AbsoluteSize.X / math.max(1, screen.AbsoluteSize.Y)
		unit = 2 * math.tan(math.rad(workspace.CurrentCamera.FieldOfView * 0.5))
		local h = 7.59 * unit
		object.Size = V(ratio * h, h, 0.01) * optical
		object.CFrame = lensFrame(view * C(0, 0, -7.59))
		canvas.CanvasSize = Vector2.new(math.round(1080 * ratio), 1080)
		used = 0
	end
	local function sprite(top, z)
		used += 1
		local obj = sprites[used]
		if not obj then
			obj = make(
				"ImageLabel",
				canvas,
				{ Name = "Niagara", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1 }
			)
			sprites[used] = obj
		end
		local layer = if top then screen else canvas
		if obj.Parent ~= layer then
			obj.Parent = layer
		end
		obj.ZIndex = if top then 4 else z
		obj.Visible = true
		return obj
	end
	local function draw(spec, cf, size, fraction, color, opacity, rotation, top, depth)
		if fraction < 0 or fraction >= 1 or opacity < 0.008 then
			return
		end
		local d = -cf.Z
		if d < 0.1 then
			return
		end
		local x = 0.5 + cf.X / (d * unit * ratio)
		local y = 0.5 - cf.Y / (d * unit)
		local h = size / (d * unit)
		local typ = type(spec)
		local entry = if typ == "string" then nil elseif spec.chain and fraction >= 0.5 then spec.chain else spec
		local stage = if typ == "string" then fraction elseif spec.chain then (fraction * 2) % 1 else fraction
		for pass = 1, if typ == "string" then 1 else 2 do
			local row = if entry then (if pass == 1 then entry.emissive else entry.core) else nil
			local uri = if row then row.textureId elseif typ == "string" then Niagara[spec] else nil
			if uri then
				local dim = if row
					then row.cellSize
					elseif moveSheets[spec] then moveSheets[spec].cellWidth
					else 256
				local k = math.floor(stage * (if row then row.frames else 16))
				local length = if row then row.grid else 4
				local label = sprite(top, (depth or 2) + pass)
				label.Image = uri
				label.ImageRectOffset = Vector2.new(k % length * dim, math.floor(k / length) * dim)
				label.ImageRectSize = Vector2.new(dim, dim)
				label.Position = U(x, y)
				label.Size = U(h / ratio, h)
				label.Rotation = rotation or 0
				label.ImageTransparency = 1 - sat(opacity * (if pass == 2 then 0.855 else 1))
				label.ImageColor3 = if pass == 2 then H("FFF9EC") else H(color)
			end
		end
	end
	local function finish()
		for i = used + 1, last do
			sprites[i].Visible = false
		end
		last = used
	end
	for _, b in warm.bakes do
		for _, series in { b, b.chain } do
			if series then
				for _, key in { "core", "emissive" } do
					local pass = series[key]
					if pass then
						table.insert(warm.assets, pass.textureId)
					end
				end
			end
		end
	end
	return begin, draw, finish
end

local BodyPlan = require(RS.Shared.Pets.BodyPlanPose)
local Starters = require(RS.Shared.Pets.Starters)
local Atlas = require(RS.Shared.Pets.AtlasPetRig)
local Art = {}
Art.glitter = foilBakes.FoilGlitter
-- Each ID stores its existing sheet module, release and print highlight.
local signatures = {
	S01 = { "S01SpringbackNiagara", "JabHit", "FF9826" },
	S02 = { "S02EchowingNiagara", "CrescentHit", "30DCFF" },
	S03 = { "S03PrismhornNiagara", "BarrierShatter", "DD78FF" },
	S04 = { "S04ZipjackNiagara", "SonicBoom", "FFE04C" },
	S05 = { "S05MistcloakNiagara", "HazeIgnite", "A77CFF" },
	S06 = { "S06FennechoNiagara", "RadarPulse", "FF88BC" },
	S07 = { "S07SwitchstepNiagara", "PortalBurst", "5DEDA6" },
	S08 = { "S08RivetclawNiagara", "RivetPop", "FF963D" },
	S09 = { "S09FrostveilNiagara", "FreezeBurst", "85DEFF" },
	S10 = { "S10VoltquillNiagara", "CurrentSheet", "FFE440" },
	S11 = { "S11FogglassNiagara", "GlassBurst", "95F8F3" },
	S12 = { "S12ShellslingNiagara", "ShellStorm", "65ED91" },
	S13 = { "Roster", "FaultDrum", "A0E6FF" },
	S14 = { "S14SkyrushNiagara", "SailSnap", "ADE1FF" },
	S15 = { "S15CoilcrestNiagara", "CoilBloom", "FE7ED1" },
	S16 = { "S16VerdigrisNiagara", "PatinaBloom", "56FFBF" },
	S17 = { "S17BreakwaterNiagara", "PaneShatter", "70BEFF" },
	S18 = { "S18GlassboltNiagara", "MirrorShatter", "55FFBB" },
	S19 = { "S19SnowlensNiagara", "FrostBurst", "A4DBFF" },
	S20 = { "S20RainlopeNiagara", "SplashCrescent", "5BCCFF" },
	S21 = { "S21CragfistNiagara", "BasaltBreak", "FF8A37" },
	S22 = { "S22ClocktideNiagara", "ChimeRing", "FAC565" },
	S23 = { "S23CloudseedNiagara", "PetalBurst", "FDA1C8" },
	S24 = { "S24StarglideNiagara", "StarBlast", "B28AFF" },
	S25 = { "S25StormnetNiagara", "CocoonFlash", "5BDEFF" },
	S26 = { "S26ZephyrooNiagara", "AirRing", "9EEAFF" },
	S27 = { "S27DeepcallNiagara", "CrashCrown", "349FFF" },
	S28 = { "S28InkwakeNiagara", "InkBurst", "C77FFF" },
	S29 = { "S29WhiteoutNiagara", "SnowBurst", "ACECFF" },
	S30 = { "S30MacewingNiagara", "SonicStoop", "FFD078" },
	S31 = { "S31BlueflashNiagara", "LanternPop", "62DDFF" },
	S32 = { "S32FaultlineNiagara", "EarthFan", "FF9956" },
	S33 = { "S33CairnshellNiagara", "CairnSlam", "FFC361" },
	S34 = { "S34BowhornNiagara", "SignalFlare", "FFB155" },
	S36 = { "S36SiroccoNiagara", "GlassBurst", "FFCF85" },
	S37 = { "S37AtlasbackNiagara", "DiscTear", "FFD278" },
	S38 = { "S38ChimecrestNiagara", "StrokeBurst", "EE8786" },
	S39 = { "S39JadestanceNiagara", "ChiBurst", "79FFD2" },
	S40 = { "S40ShifttailNiagara", "ShiftBurst", "F090C7" },
	S41 = { "S41MoonphaseNiagara", "MoonHalo", "A391FF" },
	S42 = { "S42MeridartNiagara", "FoldPop", "9AE2FF" },
	S43 = { "S43EclipsaNiagara", "CoronaFlare", "FFAD48" },
	S44 = { "S44ZenithNiagara", "HeatErupt", "F97B43" },
	S45 = { "S45StarlaceNiagara", "StarPop", "B4ABFF" },
	S46 = { "S46MendgillNiagara", "HealBloom", "FFA9CB" },
	S47 = { "S47SunorbitNiagara", "SunBurst", "FFAD30" },
	S48 = { "S48CometrailNiagara", "CometBurst", "9BD0FF" },
	S49 = { "S49WrathjawNiagara", "ThunderClap", "CB85FF" },
	S50 = { "Roster", "S50CrownNote", "FFC877" },
	S51 = { "S51CrownfangNiagara", "SpiralBurst", "EFBDFF" },
	S52 = { "S52OrbithornNiagara", "PlanetChime", "FFD07A" },
	S53 = { "S53ClearbellNiagara", "GlitterPop", "D2A7FF" },
	S54 = { "S54TyphoonNiagara", "CycloneDrum", "65D3FF" },
	S55 = { "S55LodestarNiagara", "PolarArc", "8DE3FF" },
	S56 = { "S56LongnightNiagara", "LightReturn", "B390FD" },
	S57 = { "S57SunwheelNiagara", "Daybreak", "FFBD47" },
	S58 = { "S58DronecrownNiagara", "JetFlare", "FF7F4F" },
	L01 = { "L01StormrayNiagara", "ForkBolt", "9EE3FF" },
	L02 = { "L02RapierfinNiagara", "RingBurst", "BAE4FF" },
	L03 = { "L03StillwindNiagara", "IceDrop", "AFE8FF" },
	L04 = { "L04AshbellNiagara", "AshBurst", "FFA477" },
	L05 = { "L05DuskfangNiagara", "MistBurst", "BE95FF" },
	L06 = { "L06BelltuskNiagara", "GongBurst", "FFD469" },
	L07 = { "L07ReapjackNiagara", "ChaffBurst", "FFD770" },
	L08 = { "L08DawnpyreNiagara", "FireBurst", "FF893A" },
	L09 = { "L09BigtopNiagara", "ConfettiBurst", "FA90CB" },
	L10 = { "L10SteelcoatNiagara", "ChromeFlare", "C6E1FF" },
	L11 = { "L11IcewireNiagara", "DataBurst", "78FBFF" },
	L12 = { "L12MelonmindNiagara", "PsiBurst", "F791FF" },
	L13 = { "L13SilverglassNiagara", "GlassShatter", "BDFFFF" },
	L14 = { "L14FoilrollNiagara", "PaperBurst", "FFE170" },
	L15 = { "L15SunstreakNiagara", "SunFlare", "FFC868" },
	L16 = { "L16FoilwingNiagara", "SheetSplash", "FCD882" },
	L17 = { "L17SunbastionNiagara", "SunfoilFlare", "FFA929" },
	L18 = { "L18GoldchirrNiagara", "NuggetBurst", "FFCA52" },
	E01 = { "E01HollowhoofNiagara", "FoxfireBurst", "A7FF61" },
	E02 = { "E02BrickwrightNiagara", "MortarBurst", "F9AB63" },
	E03 = { "E03FissionNiagara", "FireballBloom", "FF9B48" },
	E04 = { "E04FractureHoundNiagara", "CrackFlash", "FF7155" },
	E05 = { "E05NullcrowNiagara", "FeatherShed", "BDC5EB" },
	E06 = { "E06CindermimicNiagara", "GlitchTear", "FF6277" },
	P01 = { "P01QuasarNiagara", "NovaBurst", "FFCF82" },
	P02 = { "P02SpearwingNiagara", "ConvergeFlare", "FCE7A5" },
	F01 = { "F01RazorlynxNiagara", "PounceBurst", "FF914C" },
}
function Art.signature(id)
	local row = signatures[id]
	if not row then
		return nil
	end
	if row[1] == "Roster" then
		return row[2], row[3]
	end
	local m = vfx:FindFirstChild(row[1])
	if m then
		local def = require(m)[row[2]]
		if def and not def.strip then
			return def, row[3]
		end
	end
	return nil, row[3]
end
function Art.rig(id)
	local pet = Starters.ById[id]
	local source = BodyPlan.RigFor(id)
	if not source and id == "L05" then
		source = RS:FindFirstChild("DuskbellRig")
	end
	if not source and pet then
		source = RS:FindFirstChild(pet.Rig)
	end
	if not source then
		local folder = RS:FindFirstChild("NextTenPets")
		if folder then
			for _, model in folder:GetChildren() do
				if model:IsA("Model") and model:GetAttribute("SpeciesId") == id then
					source = model
					break
				end
			end
		end
	end
	if not source and pet then
		source = RS:FindFirstChild(pet.Name .. "Rig")
	end
	if source and source:IsA("Model") then
		return source:Clone()
	end
	return Atlas.Build(id)
end

-- Measure visible geometry only. A whale or a spread wing should not cover
-- the lens when the card tips, and transparent effect markers add no height.
local function framing(model)
	local pivot = model:GetPivot()
	local lo, hi = V(1e5, 1e5, 1e5), V(-1e5, -1e5, -1e5)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.99 then
			local offset = pivot:ToObjectSpace(p.CFrame)
			local r = offset.RightVector:Abs() * p.Size.X / 2
				+ offset.UpVector:Abs() * p.Size.Y / 2
				+ offset.LookVector:Abs() * p.Size.Z / 2
			lo = lo:Min(offset.Position - r)
			hi = hi:Max(offset.Position + r)
		end
	end
	local span = hi - lo
	assert(span.Y > 0, "No visible actor geometry")
	return (hi + lo) / 2, span
end

-- Starlace's four eels share bone names. A single lookup table animates
-- only one of them. Keep the follower rig intact but stage each skin on
-- its own arc so a head-on view never flattens the school onto the print.
local function starlace(model, reduced)
	local swimmers = {}
	for _, skin in model:GetDescendants() do
		if not skin:IsA("MeshPart") or skin.Name ~= "StarlaceSkin" then
			continue
		end
		local joints = {}
		for _, b in skin:GetDescendants() do
			if b:IsA("Bone") then
				joints[b.Name] = b
			end
		end
		local function write(name, cf)
			local bone = joints[name]
			if bone then
				bone.Transform = cf
			end
		end
		table.insert(swimmers, { skin = skin, motion = BodyPlan.State(), write = write })
	end
	if #swimmers ~= 4 then
		return
	end
	table.sort(swimmers, function(a, b)
		local va, vb = a.skin.Position, b.skin.Position
		return if va.Z == vb.Z then va.X < vb.X else va.Z < vb.Z
	end)
	-- The lead swims above a pair crossing from the sides. The fourth
	-- lifts off the lower edge of the card and swims toward the camera.
	local marks = {
		{ 0.12, 0.998, -5.27, 1, 1.97 },
		{ -1.092, 0.192, -5.039, -1, 0.46 },
		{ 1.092, 0.192, -5.071, 1, 3.73 },
		{ -0.082, -0.483, -4.79, -1, 4.97 },
	}
	for i, item in swimmers do
		item.motion.phase = marks[i][5]
	end
	local fit = 1.862 / math.max(0.1, swimmers[1].skin.Size.Z)
	local function swim(view, r, dt, scale)
		local motion = if reduced then 0.24 else 1
		local t = E(r, 0.26, 2.15)
		for i, item in swimmers do
			local p = marks[i]
			local dir = p[4]
			local delay = (i - 1) * 0.044 * motion
			local lift = E(r, 0.26 + delay, 0.723 + delay) * (1 - E(r, 1.75 + delay, 2.14))
			local wave = r * 4.11 + p[5]
			local arc = sin(pi * lift)
			local x = (p[1] + dir * motion * (0.276 - t * 0.542 + 0.064 * cos(wave))) * lift
			local y = -1.026 + (p[2] + 1.026 + motion * 0.069 * sin(wave)) * lift
			local z = -5.171 + (p[3] + 5.171 + 0.106 * cos(0.67 * wave) * motion) * lift
			local yaw = dir * (134 + (10 * sin(wave * 0.69) - 15 * arc) * motion)
			local pitch = (6 * cos(wave) + 21 * arc * (if r < 1 then 1 else -1)) * motion
			local cf = pose(x, y, z, pitch, yaw, dir * motion * (4.7 * sin(wave) - 7 * arc))
			item.skin.CFrame = lensFrame(view * cf)
			BodyPlan.Apply("S45", item.motion, {
				now = r,
				dt = dt,
				travel = motion * (0.48 + 0.4 * arc),
				advance = 0,
				load = 0,
				release = 0,
				role = "Primary",
				look = cf.LookVector,
				scale = scale,
			}, item.write)
		end
	end
	return swim, fit
end

function Art.new(world, screen, draws, ids, hues, reduced)
	local cam = workspace.CurrentCamera
	local total = #draws
	local last = draws[total]
	local royal = last.id == "S37"
	local ownsAtlas = table.find(ids, "S37")

	-- Neon silhouettes backed by the game's authored Niagara impact and spark sheets.
	local neon = Enum.Material.Neon
	local strokes, shards = {}, {}
	for j = 1, 84 do
		strokes[j] = part(world, V(0.02, 0.02, 0.02), "FFFFFF", neon)
	end
	for j = 1, 36 do
		shards[j] = part(world, V(0.2, 0.3, 0.1), "FFFFFF", neon, "WedgePart")
	end
	local sn, wn = 0, 0
	local gain = 1
	local function line(a, b, w, col, alpha)
		if w <= 0.001 or (a - b).Magnitude < 0.001 then
			return
		end
		if reduced then
			alpha = 1 - (1 - (alpha or 0)) * 0.511
		end
		sn += 1
		local p = strokes[sn]
		if not p then
			return
		end
		p.Size = V(w, w, (a - b).Magnitude + w * 0.32) * optical
		p.CFrame = lensFrame(CFrame.lookAt((a + b) * 0.5, b))
		p.Color = H(col)
		p.Transparency = 1 - (1 - (alpha or 0)) * gain
	end
	local function wedge(cf, size, col, alpha)
		if reduced then
			alpha = 1 - (1 - (alpha or 0)) * 0.541
		end
		wn += 1
		local p = shards[wn]
		if not p then
			return
		end
		p.Size = size * optical
		p.CFrame = lensFrame(cf)
		p.Color = H(col)
		p.Transparency = 1 - (1 - (alpha or 0)) * gain
	end
	local bakeList = { foilBakes.ExposureFlash, foilBakes.FoilGlitter, prismBakes.FacetGlints }
	local visited = {}
	for _, id in ids do
		if visited[id] then
			continue
		end
		visited[id] = true
		local items = ({
			Pangolin = { springBakes.CoilSparks, springBakes.JabHit },
			Bat = { echoBakes.CrescentHit, echoBakes.ChorusScream },
			Ram = { prismBakes.BarrierShatter, prismBakes.VaultImplode },
			S13 = { echoBakes.ChorusScream },
			Quill = { voltBakes.CurrentSheet },
			S18 = { glassBakes.MirrorShatter, glassBakes.ShardBurst, glassBakes.CutFlash },
			S21 = { cragBakes.BasaltBreak, cragBakes.MagmaVent },
			S47 = { solarBakes.SunBurst, solarBakes.SolarFlare, solarBakes.SolarLick },
			S41 = { lunarBakes.GhostMist, lunarBakes.MoonHalo, lunarBakes.GlassShatter },
			S37 = { atlasBakes.DiscTear, atlasBakes.LiftFlare, atlasBakes.CraterSlam },
		})[id]
		for _, v in items or {} do
			table.insert(bakeList, v)
		end
	end
	for _, row in draws do
		if type(row.sheet) == "table" then
			table.insert(bakeList, row.sheet)
		end
	end
	local bakeAssets = {}
	for _, path in Niagara do
		table.insert(bakeAssets, path)
	end
	local beginBake, paintBake, endBake = fxStage(world, screen, { bakes = bakeList, assets = bakeAssets })
	local function bake(spec, cf, size, fraction, color, opacity, rotation, top, depth)
		if gain < 1 then
			if spec == foilBakes.ExposureFlash then
				return
			end
			opacity *= gain
		end
		if reduced then
			if
				spec == foilBakes.ExposureFlash
				or spec == "SnapRing"
				or spec == "LegendarySparks"
				or spec == "RareSparks"
			then
				return
			end
			opacity *= if top then 0.256 else 0.534
		end
		paintBake(spec, cf, size, fraction, color, opacity, rotation, top, depth)
	end
	local function highlight(cf, age, color)
		if age <= 0 or age >= 1.6 then
			return
		end
		for j = 1, 2 do
			local spot = if j == 1 then cf * C(-0.769, 1.18, 0.022) else cf * C(0.798, -1.009, 0.022)
			local u = age - 0.156 * (j - 1)
			bake(
				foilBakes.ExposureFlash,
				spot,
				if j == 1 then 1.15 else 0.82,
				u / 0.692,
				color,
				0.85,
				if j == 1 then -9 else 14,
				true
			)
		end
		bake(prismBakes.FacetGlints, cf * C(0, 0.21, 0.021), 3.18, age / 1.60, color, 0.55, 0, true)
	end
	local noop = function() end
	local prismBeam = noop
	local cutStone, finishStones = noop, noop
	local ram = table.find(ids, "Ram")
	local placePlate, stow = noop, noop
	if ownsAtlas then
		local ready, place, hide = pcall(platePair, world)
		if not screen.Parent then
			return nil
		end
		if ready then
			placePlate, stow = place, hide
		else
			warn(place)
		end
	end
	if ram then
		local ok, beam = pcall(diffraction, world)
		if not screen.Parent then
			return nil
		end
		if ok then
			prismBeam = beam
		else
			warn(beam)
		end
	end
	if ram or table.find(ids, "S18") then
		local ice = { "1C9B92", "1386B7", "1ABABC", "63CDED", "195C8D", "267678", "099796", "12A9BA" }
		local violet = { "B042EA", "65278C", "6436AD", "CC5BD4", "501B91", "331645", "A13EAC", "671684" }
		local ready, add, after = pcall(gemstone, world, if ram then violet else ice)
		if not screen.Parent then
			return nil
		end
		if ready then
			cutStone, finishStones = add, after
		else
			warn(add)
		end
	end
	local function armor(cf, age, scale, summon)
		if scale < 0.012 then
			return
		end
		local reducedAlpha = if reduced then 0.5 else 1
		for _, side in { -1, 1 } do
			for j = 1, 5 do
				local delay = (5 - j) * 0.032
				local s = E(age, delay, delay + 0.285)
				local settle = math.exp(-((age - delay - 0.295) ^ 2) / 0.012)
				local sweep = if summon then E(age, 0, 0.607) else E(age, 0.12, 0.79)
				local a = -51 + (j - 1) * 21 + (1 - s) * 56 + 9.4 * sweep + 4 * settle
				if summon then
					a += 19 - 6 * sin(age * 3.3)
				end
				local d = math.rad(a)
				local steer = V(side * cos(d), sin(d), -0.042)
				local length = (0.937 + 0.474 * math.sin(j * 0.57) + 0.099 * settle) * scale * s
				local base =
					V(side * (if summon then 0.419 else 0.629), (j - 2.61) * 0.148 + 0.142, -0.31 - j * 0.043)
				if summon then
					base *= math.min(1, scale)
				end
				local direction = if side == 1 then a else 165 - a
				if length > 0.036 then
					local frame = cf
						* C(base + steer * (length * 0.418))
						* A(0, 0, direction)
						* A(34 * (1 - s) + 9 * sin(age * 4 + j), 0, 0)
					placePlate(
						frame,
						side,
						j,
						length,
						0.448 * scale * (0.651 + 0.367 * s),
						1 - 0.835 * math.min(1, scale) * reducedAlpha
					)
					local width = 0.448 * scale * (0.651 + 0.367 * s)
					local ridge = frame * V(0.123 * length, 0.016 * width, 0.107 * length)
					local shoulder = frame * V(0.304 * length, 0.212 * width, 0.068 * length)
					local tip = frame * V(0.491 * length, 0.44 * width, 0.015 * length)
					line(ridge, shoulder, 0.011 * scale, "FFE19A", 0.315)
					line(shoulder, tip, 0.008 * scale, "FFF4CF", 0.181)
				end
			end
		end
	end
	local function showPower(i, deck, age)
		if age < -0.119 or age > 1.51 then
			return
		end
		local b = cam.CFrame * deck
		local f = E(age, -0.03, 0.19) * (1 - E(age, 0.431, 1.066))
		local hue = hues[i]
		local id = ids[i]
		if id == "Ram" then
			prismBeam(b, age, f * (if reduced then 0.49 else 1))
		end
		local k = draws[i].rank
		local heavy = k >= 5 or id == "Ram"
		local tintColor = if k >= 7 then hue elseif k >= 5 then "FFCB65" elseif k == 4 then "BB83FF" else hue
		local life = if heavy then 1.205 else 0.967
		local fade = 1 - E(age, life - 0.285, life)
		local caster = deck * C(0, 0.039, -0.12)
		bake(
			if heavy then "LegendaryLight" elseif k >= 3 then "RareLight" else "CommonLight",
			caster,
			5.61,
			(age + 0.079) / life,
			tintColor,
			(if heavy then 0.679 elseif k == 1 then 0.229 else 0.318) * fade
		)
		if heavy then
			bake("SnapRing", caster, 5.12, (age + 0.048) / 0.498, tintColor, 0.245 * fade, -8)
		end
		bake(
			if heavy then "LegendarySparks" else "RareSparks",
			caster,
			6.01,
			(age + 0.048) / (life + 0.172),
			tintColor,
			fade
		)
		bake(foilBakes.FoilGlitter, caster, 5.6, (age + 0.05) / 1.532, tintColor, 0.924 * fade)
		highlight(deck, age, hue)
		for _, side in { -1, 1 } do
			local edge = deck * C(0.774 * side, 0.113, -0.044)
			local a = age + 0.049 - 0.021 * side
			local turn = if side < 0 then 165 else -15
			if id == "Pangolin" then
				bake(
					springBakes.JabHit,
					edge * C(0.19 * side, 0.07, 0),
					3.55,
					a / 0.718,
					"FF951B",
					0.94 * fade,
					turn
				)
				bake(
					springBakes.CoilSparks,
					edge * C(0.324 * side, 0.25, 0),
					3.06,
					(a - 0.03) / 0.951,
					"FFC473",
					1 * fade,
					turn + 90
				)
				for j = 1, 5 do
					local step = E(a, 0.016 * j, 0.265 + 0.029 * j)
					local rad = 0.176 + step * (0.173 + 0.426 * sin(j * 0.63)) + 0.38 * a
					local lift = (j - 2.5) * 0.305 * (0.15 + 0.85 * step) + 0.26 * sin(a * 3) - 0.37 * a * a
					local angle = 16 * j - 41 + 45 * a
					local m = b
						* pose(
							side * (0.648 + rad),
							lift,
							-0.092 - 0.112 * sin(3 * a + j),
							angle,
							47 * sin(0.43 * j + a * 5),
							side * angle
						)
					local size = f * (0.052 + 0.031 * (j % 3))
					if size > 0.009 then
						for _, d in { -1, 1 } do
							wedge(
								m * C(d * size * 0.29, 0, 0) * A(0, d * -90, 0),
								V(size * 0.34, size * 1.41, size * 0.69),
								if d == side then "DC5014" else "FF942C",
								0.282
							)
						end
					end
				end
			elseif id == "Bat" or id == "S13" then
				local tone = if id == "Bat" then "16E0FF" else "C38AFF"
				bake(
					echoBakes.ChorusScream,
					edge * C(0.062 * side, 0.095, 0),
					2.926,
					a / 1.13,
					tone,
					0.595 * fade,
					turn
				)
				if id == "Bat" then
					bake(
						echoBakes.CrescentHit,
						edge * C(0.03, 0.18, 0),
						3.167,
						a / 0.713,
						"4EEDFF",
						0.795 * fade,
						turn
					)
				else
					bake(
						"FaultDrum",
						edge * C(0.21 * side, 0.22, 0),
						2.864,
						(a - 0.059) / 0.821,
						"FFBB67",
						0.95 * fade,
						turn
					)
				end
				for j = 1, 3 do
					local advance = E(a, 0.065 * (j - 1), 0.345 + 0.066 * (j - 1))
					local r = 0.15 + (0.163 * j + 0.171 * age) * advance
					local opacity = (1 - E(a, 0.483 + 0.086 * j, 0.709 + 0.112 * j))
					local function pt(num)
						local angle = (num / 12 - 0.5) * (2.053 + 0.164 * advance)
						return b
							* V(
								side * (0.64 + cos(angle) * r + 0.105 * j * advance),
								0.169 + sin(angle) * r,
								-0.148 - 0.035 * j
							)
					end
					for num = 1, 12 do
						local ww = 0.032 * (0.3 + 0.7 * sin((num - 0.5) * pi / 12)) * advance * opacity
						line(pt(num - 1), pt(num), ww, tone, 0.077 + 0.104 * (j - 1))
					end
				end
			elseif id == "S18" then
				local cut = edge * C(side * 0.393, 0.075, -0.14)
				bake(glassBakes.CutFlash, cut, 5.6, a / 0.803, "40FFC3", 0.94 * fade, -17 * side)
				bake(
					glassBakes.ShardBurst,
					edge * C(side * 0.324, 0.269, 0),
					3.77,
					a / 1.175,
					"7BFFE9",
					1 * fade,
					side * 14
				)
				for j = 1, 5 do
					local progress = E(a, j * 0.018, 0.341 + j * 0.026)
					local angle = side * (j * 17 - 42 + 13 * (1 - progress) - 18 * age)
					local m = b * pose(side * 0.617, 0.2, -0.245, 0, 0, angle)
					local from = m * V(side * 0.09, 0, 0)
					local tip = m * V(side * (0.12 + (0.81 + j % 3 * 0.23) * progress), 0.092, 0.028)
					local length = (from - tip).Magnitude
					local w = (0.193 + 0.021 * (j % 2)) * progress * f
					local axis = (tip - from).Unit
					local midpoint = from:Lerp(tip, 0.5)
					local frame = CFrame.fromMatrix(midpoint, axis, m.UpVector * side)
						* A(23 + 34 * sin(8.6 * a + j), 0, 0)
					cutStone(frame, length, w, if reduced then 0.681 else 0.239 + 0.187 * (1 - f))
					local middle = frame * V(-0.08 * length, -w * 0.498, 0)
					local edgePt = frame * V(-0.08 * length, w * 0.491, 0)
					line(from, middle, 0.009 * f, "14FA88", 0.425)
					line(middle, tip, 0.008 * f, "7BFFC9", 0.197)
					line(from, edgePt, 0.012 * f, "44FFEA", 0.483)
					line(edgePt, tip, 0.009 * f, "DFFFE8", 0.137)
				end
			elseif id == "S47" then
				bake(
					solarBakes.SunBurst,
					edge * C(0.173 * side, 0.199, 0),
					4.884,
					a / 1.143,
					"FF9418",
					0.92 * fade,
					turn
				)
				bake(
					solarBakes.SolarLick,
					edge * C(0.408 * side, 0.083, 0),
					2.637,
					(a + 0.047) / 1.221,
					"FF8924",
					0.802 * fade,
					-side * 42
				)
				for j = 1, 2 do
					local reach = E(a, 0.038 * j, 0.318 + 0.04 * j)
					local beat = reach * (1 - E(a, 0.584 + 0.1 * j, 1.137))
					local angle = 2.344 * reach
					local function orbit(u)
						local theta = (u - 0.5) * angle + 0.554 * age - 0.16
						local r = (1.317 + j * 0.222) * (0.59 + 0.41 * reach) + 0.129 * age
						return deck
							* V(
								side * r * cos(theta),
								0.118 + 1.096 * sin(theta) + side * (0.23 * j - 0.311),
								-0.288 - 0.124 * j
							)
					end
					for l = 1, 16 do
						local strength = 0.43 + 0.57 * sin(pi * l / 17)
						line(
							cam.CFrame * orbit((l - 1) / 16),
							cam.CFrame * orbit(l / 16),
							(0.043 - 0.011 * j) * strength * beat,
							if j == 1 then "FFC52D" else "FF6A19",
							0.13 + 0.125 * j
						)
					end
					local phase = E(a, 0.035 * j, 0.729 + 0.084 * j)
					local point = orbit(if j == 1 then phase else 1 - phase)
					if beat > 0.02 then
						bake(
							solarBakes.SolarFlare,
							C(point),
							1.498 + 0.239 * beat,
							(a / 0.938) % 1,
							"FFAF36",
							beat * 0.972
						)
						bake(foilBakes.ExposureFlash, C(point), 1.422, phase, "FFD65F", beat * 0.933)
					end
				end
			elseif id == "S41" then
				local center = edge * C(0.418 * side, 0.163, 0)
				bake(lunarBakes.GhostMist, center, 3.976, (a + 0.057) / 1.451, "9E83FF", 0.83 * fade, turn)
				bake(lunarBakes.MoonHalo, center, 3.271, (a + 0.017) / 1.369, "8DD2FF", 0.977 * fade)
				bake(lunarBakes.GlassShatter, edge, 3.75, (a - 0.041) / 0.982, "BFB9FF", 0.798 * fade, turn)
				local strength = E(a, 0.067, 0.288) * (1 - E(a, 0.589, 1.081))
				local function arcPt(u)
					local angle = (u - 0.5) * 3.456 + 0.376 * sin(a * 4.55)
					local s = 0.532 * strength
					return b * V(side * (1.208 + cos(angle) * s), 0.284 + sin(angle) * s, -0.264)
				end
				for j = 1, 24 do
					local width = sin(pi * (j - 0.5) / 24)
					line(
						arcPt((j - 1) / 24),
						arcPt(j / 24),
						(0.004 + 0.089 * width * width) * strength,
						if j < 9 then "9EDBFE" elseif j > 17 then "BD8BFF" else "F9F2FF",
						0.034
					)
				end
				for j = 1, 4 do
					local angle = a * 2.733 + 0.836 * j - 3.132
					local pos = b * V(side * (1.239 + 0.812 * cos(angle)), 0.312 + 0.926 * sin(angle), -0.267)
					local s = (0.032 + 0.039 * sin(a * 5.714 + j) ^ 2) * strength
					line(pos - V(0, s, 0), pos + V(0, s, 0), s * 0.324, "FBFFFF", 0.176)
					line(pos - V(s * 0.726, 0, 0), pos + V(s * 0.726, 0, 0), s * 0.296, "B7D8FF", 0.131)
				end
			elseif id == "S37" then
				if side == 1 then
					armor(b, age + 0.046, f, false)
					bake(
						atlasBakes.DiscTear,
						caster * C(0, 0.321, 0),
						6.834,
						(age + 0.03) / 1.404,
						"F78F40",
						0.973 * fade
					)
				end
				bake(
					atlasBakes.LiftFlare,
					edge * C(0.61 * side, 0.182, 0),
					3.945,
					a / 0.848,
					"FFDB68",
					0.944 * fade,
					turn
				)
			elseif id == "Quill" then
				-- Quills build from the edges first. A fork of current runs from
				-- each quill tip and retracts before the last few motes fade out.
				bake(
					voltBakes.CurrentSheet,
					edge * C(0.333 * side, 0, 0),
					4.326,
					a / 1.183,
					"FCD961",
					0.955 * fade,
					turn
				)
				bake(
					"ArcVolley",
					edge * C(0.291 * side, 0.153, 0),
					3.879,
					a / 0.889,
					"FFE45A",
					0.884 * fade,
					turn + 20
				)
				for j = 1, 4 do
					local step = E(a, j * 0.023, 0.252 + j * 0.019)
					local pulse = 0.78 + 0.22 * sin(a * 36 + 5 * j)
					local m = b
						* pose(
							side * 0.662,
							0.029,
							-0.116,
							0,
							0,
							side * ((j - 2.46) * 26 + 8.4 * sin(a * 6 + j * 0.257))
						)
					local distance = (if j == 1 or j == 4 then 0.793 else 1.136) * step
					local tip = m * V(side * distance, 0, 0)
					local origin = m * V(0, 0, 0)
					local facet = m * V(side * distance * 0.639, 0.102 * f, 0)
					local base = m * V(side * distance * 0.593, -0.035 * f, 0)
					local u = f * step
					line(origin, facet, 0.019 * u, "7D39ED", 0.413)
					line(origin, base, 0.034 * u, "9F53EF", 0.063)
					line(facet, tip, 0.028 * u, "FFDB16", 0.151)
					line(base, tip, 0.018 * u, "FFF7AF", 0.074)
					local surge = E(a, 0.133 + 0.031 * j, 0.285 + 0.051 * j) * (1 - E(a, 0.516 + 0.01 * j, 0.942))
					local prev = tip
					for frag = 1, 5 do
						local y = 0.096 * sin(4.226 * frag + j + a * 27) * pulse + 0.057 * sin(a * 17 + j * 0.3)
						local v = m * V(side * (distance + surge * (0.452 + 0.077 * j) * frag / 5), y * surge, 0)
						line(
							prev,
							v,
							(0.022 - 0.0023 * frag) * surge,
							if frag % 2 == 0 then "FFC52B" else "FFF8A1",
							0.114
						)
						prev = v
					end
				end
			elseif id == "S21" then
				-- A hot rim between darker basalt facets, with an initial outward
				-- impulse followed by a gravity-driven roll off the edge of the shot.
				bake(
					cragBakes.BasaltBreak,
					edge * C(0.363 * side, 0.117, 0),
					4.148,
					a / 1.162,
					"FF872F",
					0.974 * fade,
					turn
				)
				bake(
					"S21BasaltJab",
					edge * C(0.284 * side, 0.069, 0),
					3.739,
					a / 0.739,
					"FF932A",
					0.618 * fade,
					turn
				)
				for j = 1, 4 do
					local v = math.max(a - j * 0.021, 0)
					local step = E(v, 0.019, 0.34)
					local x = 0.687 + (0.49 + 0.253 * sin(3.05 * j) + 0.308 * (j % 2)) * step + 0.533 * v
					local y = 0.133 + (0.816 - 0.328 * j) * step + 1.214 * v - 2.071 * v * v
					local m = b
						* pose(
							side * x,
							y,
							-0.124 + 0.113 * sin(j + v * 8),
							20 + j * 41 + v * 58,
							33 + v * 169 + j * 76,
							side * (j * 42 + v * 89)
						)
					local size = (0.068 + 0.066 * (j % 3)) * f * step
					if size > 0.014 then
						for _, sign in { -1, 1 } do
							wedge(
								m * C(0, 0, sign * size * 0.331) * A(0, if sign > 0 then -173 else 0, 0),
								V(size * 1.27, size * 1.616, size),
								if sign > 0 then "832419" else "491528",
								0.073
							)
							local sp = m * V(sign * size * 0.61, sign * size * 0.667, 0.128 * size)
							local knee = m * V(0.187 * size, 0, sign * size * 0.51)
							local foot = m * V(-sign * size * 0.434, -sign * size * 0.398, 0.37 * size)
							line(sp, knee, 0.014 * f, "FF4405", 0.161)
							line(knee, foot, 0.019 * f, "FFBA31", 0.114)
						end
					end
				end
			elseif id == "Ram" then
				bake(
					prismBakes.BarrierShatter,
					edge * C(side * 0.28, 0.25, 0),
					3.277,
					a / 1.166,
					"C878FF",
					0.995 * fade,
					side * 17
				)
				bake(prismBakes.FacetGlints, edge * C(side * 0.18, -0.091, 0), 3.68, a / 1.323, "FFF7DD", 1 * fade)

				for j = 1, 4 do
					local v = E(a, j * 0.031, 0.332 + j * 0.059)
					local x = (0.681 + (0.467 + 0.242 * sin(j * 4.5) + 0.123 * j) * v + 0.136 * age) * side
					local y = 0.319 + (1.15 - j * 0.502) * v + 0.091 * sin(age * 4 + j)
					local m = b * pose(x, y, 0.099 + 0.126 * sin(j), 9, age * 42 + j * 12, side * (21 * j - 53))
					local s = f * v * (0.127 + 0.051 * (j % 3))
					if s > 0.001 then
						local length, width = s * 2.72, s * 1.23
						cutStone(m * A(0, 0, 90), length, width, if reduced then 0.526 else 0.037)
						for _, d in { -1, 1 } do
							for _, facet in { -1, 1 } do
								line(
									m * V(0, d * length * 0.496, 0),
									m * V(facet * width * 0.492, -length * 0.072, 0),
									0.0082 * f,
									if d == 1 then "FFE1FF" else "F183FF",
									0.176
								)
							end
						end
					end
				end
			else
				-- Keep a clear centre for the print. The unique Niagara release
				-- expands behind two tapered facets tinted to the illustration.
				if side == -1 and draws[i].sheet then
					local sheet = draws[i].sheet
					local pivot = type(sheet) == "table" and sheet.pivot
					local radius = if heavy then 5.74 else 4.91
					local shift = if pivot then math.clamp((pivot[2] - 0.5) * radius, -0.6, 0.6) else 0
					bake(sheet, caster * C(0, shift, 0), radius, a / life, hue, 0.93 * fade)
				end
				for j = 1, if reduced then 2 elseif heavy then 6 else 4 do
					local wave = E(a, 0.012 * j, 0.27 + 0.025 * j)
					local phi = (j - 3) * 0.36 + 0.15 * sin(k)
					local dir = V(side * cos(phi), sin(phi), 0)
					local m = b * pose(0.78 * side, 0.016, -0.16, 0, 0, 0)
					local length = (0.7 + 0.48 * (j % 2) + 0.033 * k) * wave
					local tip = m * (dir * length)
					local width = 0.033 * f * wave
					if width > 0.002 then
						line(m * (dir * length * 0.49), tip, width, if j % 2 == 1 then hue else "FFF4DB", 0.18)
						wedge(
							CFrame.new(tip) * A(22, j * 23 + age * 240, -side * 31),
							V(0.124, 0.175, 0.077) * f * wave,
							hue,
							0.065
						)
					end
				end
			end
		end
	end
	local beast, alive
	local function prepareActor()
		local id = last.species
		if not id then
			return
		end
		beast = Art.rig(id)
		if not beast then
			return
		end
		local motion = BodyPlan.State()
		local applyMotion = BodyPlan.Has(id)
			and not royal
			and last.id ~= "S21"
			and last.id ~= "S18"
			and last.id ~= "Ram"
		beast.Name = "Final • " .. last.name
		beast:SetAttribute("SpeciesId", id)
		local bones = {}
		for _, obj in beast:GetDescendants() do
			if
				obj:IsA("LayerCollector")
				or obj:IsA("LuaSourceContainer")
				or obj:IsA("Sound")
				or obj:IsA("Light")
				or obj:IsA("ParticleEmitter")
				or obj:IsA("Trail")
				or obj:IsA("Beam")
			then
				obj:Destroy()
			elseif obj:IsA("BasePart") then
				obj.LocalTransparencyModifier = 0
				obj.Anchored = true
				obj.CanCollide = false
				obj.CanQuery = false
				obj.CastShadow = false
				obj.CanTouch = false
			elseif obj:IsA("Bone") then
				bones[obj.Name] = obj
			end
		end

		beast:PivotTo(C(0, -300, 0))
		local centerOfMesh, span = framing(beast)
		local legacy = royal or last.id == "S21" or last.id == "S18" or last.id == "Ram"
		local unitHeight = if royal
			then 1.553
			elseif last.id == "S21" then 1.659
			elseif last.id == "S18" then 2.058
			else 2.103
		local baseScale = beast:GetScale()
		local fit = if legacy
			then unitHeight / beast:GetExtentsSize().Y
			else math.min(2.06 / span.Y, 3.28 / math.max(span.X, 0.01), 2.79 / math.max(span.Z, 0.01))
		local swim
		if id == "S45" and applyMotion then
			local school, schoolFit = starlace(beast, reduced)
			if school then
				swim, fit = school, schoolFit
			end
		end
		-- Hollowhoof's suspended head rises beyond the resting mesh as it rears.
		if id == "E01" then
			fit *= 0.81
		end
		-- Keep the narwhal's tusk and the long bills in silhouette through
		-- the bright beat. Deepcall turns from a broadside into its smile.
		local profile = id == "S52" or id == "L02" or id == "S44" or id == "E01"
		local full = fit * baseScale
		screen:SetAttribute("Actor", id)
		beast.Parent = world
		local lead = beast:FindFirstChildWhichIsA("MeshPart", true)
		local stageLight
		if lead then
			local socket = make("Attachment", lead, { Name = "Print light" })
			stageLight = make(
				"PointLight",
				socket,
				{ Color = H(if royal then "C3DEFF" else "FFF7ED"), Range = 4.7, Brightness = 0 }
			)
		end
		local edgeLight = make("Highlight", beast, {
			Adornee = beast,
			FillTransparency = 1,
			OutlineTransparency = 1,
			FillColor = H("BFADE9"),
			OutlineColor = H("FFE3A9"),
			DepthMode = Enum.HighlightDepthMode.Occluded,
		})
		task.spawn(function()
			pcall(function()
				game:GetService("ContentProvider"):PreloadAsync({ beast })
			end)
		end)
		local function joint(name, transform)
			local bone = bones[name]
			if bone then
				bone.Transform = transform
			end
		end
		alive = function(view, r, dt)
			local up = E(r, 0.26, 0.73)
			local leave = E(r, 1.79, 2.145)
			local size = up * (1 - leave)
			if size < 0.005 then
				beast:PivotTo(C(0, -300, 0))
				return
			end
			local hit = math.exp(-((r - 0.755) ^ 2) / 0.012)
			local s = size + (if reduced then 0.024 else 0.075) * hit
			beast:ScaleTo(full * optical * math.max(0.016, s))
			local fill = E(r, 0.322, 0.682) * (1 - E(r, 1.835, 2.106))
			if stageLight then
				stageLight.Range = 4.82
				stageLight.Brightness = fill
					* (
						if royal
							then 8.416
							elseif ids[total] == "S21" then 4.314
							elseif ids[total] == "Ram" then 2.959
							else 1.339
					)
				stageLight.Parent.Position = V(0.014, 0.216, -0.298) * s
			end
			edgeLight.FillTransparency = 1 - (if royal then 0.035 else 0.014) * fill
			edgeLight.OutlineTransparency = 1 - (0.423 + 0.362 * hit) * fill
			local rise = sin(r * pi * 1.73)
			local angle = if reduced
				then 164 + 23 * E(r, 0.26, 2.1)
				elseif royal then 115 + 31 * E(r, 0.26, 0.923) + 52 * E(r, 0.821, 1.754) + 29 * leave
				else 129 + 35 * E(r, 0.26, 0.97) + 38 * E(r, 0.9, 1.94) + 38 * leave
			if profile then
				angle = if reduced
					then 122 + 14 * E(r, 0.26, 2.11)
					else 87 + 34 * E(r, 0.26, 0.94) + 26 * E(r, 0.91, 1.99) + 17 * leave
			elseif id == "S27" then
				angle = if reduced
					then 139 + 16 * E(r, 0.26, 2.11)
					else 92 + 33 * E(r, 0.26, 0.88) + 58 * E(r, 0.75, 1.88) + 24 * leave
			end
			local thrust = E(r, 0.68, 0.88) * (1 - E(r, 0.94, 1.31))
			local z = -5.158 + 0.112 * size + 0.158 * thrust - (if royal then 0.268 * size else 0)
			local hover = -1.067 + 0.311 * size + 0.045 * rise * size + (if royal then 0.161 * size else 0)

			local frame = pose(0, hover, z, -2.3 * hit + 1.7 * rise, angle, 1.75 * rise)
			if not legacy then
				-- Use the visible lower extent as the contact point on the card.
				local baseY = -1.075 + (0.145 + 0.045 * rise) * size
				frame = pose(0, baseY + span.Y * 0.5 * fit * s, z, -2.3 * hit + 1.7 * rise, angle, 1.75 * rise)
					* C(-centerOfMesh * fit * s)
			end
			beast:PivotTo(lensFrame(view * frame))
			if swim then
				swim(view, r, dt, full * optical * s)
			elseif applyMotion then
				BodyPlan.Apply(id, motion, {
					now = r,
					dt = dt,
					travel = 0,
					advance = 0,
					load = 0,
					release = 0,
					role = "Primary",
					look = frame.LookVector,
					scale = full * optical * s,
				}, joint)
			else
				joint("Body", pose(0, 0.034 * rise, 0, -4 * rise + 7 * thrust, 0, 0))
				joint(
					"Head",
					A(
						7 * rise - 14 * thrust + (if royal then 14 * E(r, 0.99, 1.336) else 0),
						10 * sin(4.22 * r),
						4 * rise
					)
				)
				for _, side in { "L", "R" } do
					local sign = if side == "L" then 1 else -1
					joint("Front" .. side, A(-22 * hit - 26 * thrust + 7 * sign * rise, 0, 0))
					joint(
						"Arm" .. side,
						A(
							if royal then 8 * rise - 28 * thrust else 15 * rise - 48 * thrust,
							sign * 28 * thrust,
							sign * (12 * rise - 21 * thrust)
						)
					)
					if royal then
						joint("Mid" .. side, A(13 * thrust - 4 * rise, 0, sign * (5 * rise + 11 * thrust)))
						joint("Hind" .. side, A(-12 * thrust + 3 * rise, 0, sign * 7 * rise))
					end
					joint("Forearm" .. side, A(36 * thrust - 9 * rise, 0, 0))
					joint("Blade" .. side, A(-42 * thrust, 0, sign * 13 * thrust))
				end
			end
			local hue = hues[total]
			local center = C(0, 0.067, -5.134)
			if royal then
				local mantle = size * E(r, 0.314, 0.611) * (1 - E(r, 1.665, 1.999))
				local cf = view
					* pose(
						-0.112 * cos(math.rad(angle - 90)) * size,
						hover + 0.805 * size,
						z - 0.747,
						-1,
						0,
						-2.86 * sin(5 * r)
					)
				armor(cf, r - 0.268, mantle * 1.087, true)
				bake(atlasBakes.CraterSlam, C(0, 0.187, -5.339), 6.791, (r - 0.573) / 1.31, "FFC951", 0.96 * size)
				bake(atlasBakes.LiftFlare, center, 6.814, (r - 0.167) / 0.897, "FFEC9C", 0.783 * size)
			end
			bake("LegendaryAura", center, 5.602, (r / 2.14) % 1, hue, 0.196 * size)
			bake("LegendarySparks", center, 6.413, (r - 0.366) / 1.72, "FFEF95", 0.912 * size)
			bake("LegendaryLight", center * C(0, -0.67, 0), 5.704, (r - 0.306) / 1.031, hue, 0.856 * size)
			local erupt = if royal
				then atlasBakes.DiscTear
				elseif ids[total] == "Ram" then prismBakes.VaultImplode
				elseif ids[total] == "S21" then cragBakes.MagmaVent
				else last.sheet or "SnapRing"
			bake(erupt, if royal then center * C(0, 0.153, 0) else center, 5.79, (r - 0.219) / 1.631, hue, size)
			bake(foilBakes.FoilGlitter, center, 6.295, r / 2.328, "FCF3CD", size * 0.87)
			local function pt(a)
				return view
					* V(
						0.857 * cos(a) * size,
						-0.978 + 0.039 * sin(a * 2 + r * 4) - 0.105 * sin(a) * size,
						-5.092 + 0.701 * sin(a) * size
					)
			end
			for j = 1, 54 do
				local a = r * 3 + j * pi / 27
				line(
					pt(a),
					pt(a + 0.117),
					0.012 * size,
					if j % 3 == 0 then "FFF5BC" else hue,
					0.29 + 0.18 * sin(a * 3)
				)
			end
		end
	end
	local ok, detail = pcall(prepareActor)
	if not ok then
		warn("Unable to stage final pack model", last.name, detail)
		if beast then
			beast:Destroy()
		end
		beast, alive = nil, nil
		screen:SetAttribute("Actor", nil)
	end
	return {
		line = line,
		draw = bake,
		highlight = highlight,
		power = showPower,
		alive = alive,
		assets = bakeAssets,
		hide = function()
			if beast then
				beast:PivotTo(C(0, -300, 0))
			end
		end,
		begin = function(view, strength)
			gain = strength or 1
			sn, wn = 0, 0
			beginBake(view)
			prismBeam(off, 0, 0)
			stow()
		end,
		finish = function()
			for i = sn + 1, #strokes do
				strokes[i].Transparency = 1
			end
			for i = wn + 1, #shards do
				shards[i].Transparency = 1
			end
			finishStones()
			endBake()
		end,
	}
end
return Art
