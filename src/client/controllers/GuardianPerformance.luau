-- Enemy choreography and guardian camera response. The caller owns the clock, quality, pools and cleanup.
-- All dimensions are fractions of the current moving front or its inset footprint.
local Performance = {}
local V, A, CF = Vector3.new, CFrame.Angles, CFrame.new
local UP = Vector3.yAxis
local TAU = math.pi * 2
local WHITE = Color3.fromRGB(255, 252, 232)
local rgb = Color3.fromRGB

-- Accent, distinct from the family colour used by the moving crest.
local accent = {
	gaugeBeam = rgb(255, 179, 53), ceramicKnock = rgb(119, 215, 232), shockRing = rgb(255, 212, 109),
	signalBeam = rgb(255, 186, 62), lampFlash = rgb(96, 255, 197), brassRipple = rgb(94, 242, 162),
	amberCore = rgb(255, 106, 36), dustRing = rgb(255, 219, 86), sandEruption = rgb(255, 139, 47),
	whitePulse = rgb(74, 200, 255), orbitStrike = rgb(159, 119, 255), orbitCollapse = rgb(105, 245, 255),
	flameSeam = rgb(255, 202, 43), pressureFront = rgb(255, 89, 23), slagDrop = rgb(255, 156, 32),
	greenJet = rgb(190, 255, 44), spikeCrown = rgb(82, 255, 176), cloudSettle = rgb(190, 108, 255),
	sparkBeam = rgb(112, 192, 255), boltDown = rgb(255, 210, 38), crownDischarge = rgb(106, 167, 255),
	buttressDrive = rgb(255, 190, 91), counterweight = rgb(148, 203, 255), twinPress = rgb(255, 181, 51),
	meridianSight = rgb(255, 220, 125), steppedOrbit = rgb(114, 235, 255), fallingMarkers = rgb(196, 158, 255),
	sealCleave = rgb(255, 238, 156), recedingCrown = rgb(255, 145, 41), closingSeal = rgb(253, 177, 51),
	closingSealLane = rgb(255, 243, 169),
}
Performance.Accent = accent

-- The leading facets ride the same head as the wake. In local space -Z is forward.
-- An open centre lets the hot Niagara core read at player height.
function Performance.Front(fx, age, frame, width, fade, mesh)
	local name = fx.fam.name
	local secondary = accent[name]
	if not secondary or fade <= 0.02 then return end
	local t = math.clamp(age / fx.strokeTime, 0, 1)
	local spring = math.sin(math.pi * t)
	local primary = fx.fam.color
	local hot = primary:Lerp(WHITE, 0.58)
	local key = fx.id .. "facet"
	local function blade(i, localFrame, w, h, depth, color)
		local pose = frame * (localFrame.Rotation + localFrame.Position * width)
		local opacity = if pose.Y < fx.c.Y + 3 then 0.40 else 0.76
		mesh(key .. i, pose, V(w, h, depth) * width, color, fade * opacity)
	end
	local function wheel(n, spin, radius, length, tilt)
		for i = 1, n do
			local a = TAU * i / n + spin
			blade(i, A(0, 0, a) * CF(0, radius, 0) * A(tilt, 0, 0),
				0.075, length, 0.14, if i % 2 == 0 then secondary else hot)
		end
	end
	if name == "signalBeam" or name == "gaugeBeam" or name == "buttressDrive" or name == "twinPress" then
		for side = -1, 1, 2 do
			if name == "signalBeam" then
				blade(side, CF(side * 0.23, 0.22, 0) * A(-0.45, 0, -side * (0.4 + 0.7 * spring)), 0.16, 0.66, 0.1, secondary)
			elseif name == "buttressDrive" then
				blade(side, CF(side * 0.42, 0.2, 0.15) * A(0.65, 0, side * 0.25), 0.24, 1.4, 0.24, secondary)
			else
				local jaw = name == "twinPress"
				local gap = if jaw then 0.39 - 0.24 * t else 0.28 + 0.055 * math.sin(t * TAU * 3)
				blade(side, CF(side * gap, 0, 0) * A(0, side * (if jaw then 0.58 else 0.18), 0) * A(-1.57, 0, 0),
					0.16, 0.84, if jaw then 0.44 else 0.19, secondary)
				blade(side * 2, CF(side * gap * 0.78, 0, -0.21) * A(0, 0, side * 1.28), 0.08, 0.25, 0.08, hot)
			end
		end
	elseif name == "ceramicKnock" then
		for i = -1, 1 do
			blade(i, CF(i * 0.26, 0.16, -0.12) * A(-1.12, 0, 0), 0.27, 0.65 - 0.14 * math.abs(i), 0.33, hot)
		end
	elseif name == "lampFlash" or name == "meridianSight" then
		local iris = name == "lampFlash"
		wheel(if iris then 6 else 4, if iris then t * 1.9 else math.pi / 4,
			if iris then 0.38 - 0.26 * t else 0.32, if iris then 0.34 else 0.25, -0.42)
	elseif name == "amberCore" or name == "whitePulse" or name == "closingSealLane" then
		local ice = name == "whitePulse"
		wheel(if ice then 5 else 4, if ice then -2 * t else 3 * t, 0.19, if ice then 0.64 else 0.49, -1.05)
		blade(0, A(-1.57, 0, 0), 0.16, if ice then 0.72 else 1.12, 0.16, hot)
	elseif name == "orbitStrike" or name == "greenJet" then
		if name == "orbitStrike" then
			frame *= A(0.55, 0, 0)
			wheel(8, TAU * t, 0.38, 0.19, 0.42)
		else
			for i = 1, (if fx.q >= 2 then 4 else 2) do
				local a = math.pi * i + 8 * t - math.floor((i - 1) / 2) * 1.2
				blade(i, A(0, 0, a) * CF(0, 0.31, if i > 2 then 0.29 else 0) * A(-1.3, 0, 0.52), 0.12, 0.65, 0.15, secondary)
			end
		end
	elseif name == "flameSeam" or name == "sandEruption" or name == "sealCleave" then
		local cut = name == "sealCleave"
		local sand = name == "sandEruption"
		for i = -1, 1 do
			local h = (if cut then 1.65 else 0.96) * (1 - math.abs(i) * 0.4) * (0.6 + 0.64 * spring)
			blade(i, CF(i * (if cut then 0.12 else 0.23), h * 0.38, 0) * A(if sand then 0.05 else 0.34, 0, -i * 0.22),
				if sand then 0.28 else 0.11, h, 0.22, if i == 0 then hot else secondary)
		end
	elseif name == "sparkBeam" then
		for side = -1, 1, 2 do
			local fork = 0.32 + 0.16 * math.sin(t * 22)
			blade(side, CF(side * 0.21, 0, 0) * A(0, -side * fork, 0) * A(-1.57, 0, 0), 0.13, 0.92, 0.13, secondary)
		end
	end
end

-- Planted moves. Each spoke turns around its own mark. A ring uses a radial
-- interval inset at both ends, even for facets leaning over towards the centre.
-- count, lift, outward tilt, angular travel, radial travel (negative = implode)
local formations = {
	shockRing = { 8, 0.22, 1.13, 0.2, 0.75 },
	brassRipple = { 10, 0.47, 0.68, -0.42, 0.56 },
	dustRing = { 12, 0.26, 0.16, 1.9, 0.57 },
	orbitCollapse = { 6, 0.56, -0.68, 2.25, -0.68 },
	pressureFront = { 8, 0.51, 0.96, 0.12, 0.61 },
	slagDrop = { 6, 0.35, 0.75, -0.25, 0.48 },
	spikeCrown = { 8, 0.68, -0.41, 0.62, 0.64 },
	cloudSettle = { 7, 0.45, -0.14, -0.97, 0.38 },
	boltDown = { 5, 0.5, 0.65, 0.35, 0.49 },
	crownDischarge = { 10, 0.62, 0.37, 0.83, 0.65 },
	counterweight = { 7, 0.41, 0.89, -0.12, 0.56 },
	steppedOrbit = { 6, 0.42, 0.12, 0, 0 },
	fallingMarkers = { 5, 0.53, 0.96, 0.53, 0.43 },
	recedingCrown = { 8, 0.57, -0.15, -0.39, -0.47 },
	closingSeal = { 10, 0.38, 1.1, -1.2, 0.56 },
}

function Performance.Plant(fx, age, mesh, stepAngle, light, spike, board, solid)
	local name = fx.fam.name
	local plan = formations[name]
	if not plan then return end
	local life = math.min(fx.duration, 0.84)
	local t = age / life
	if t >= 1 then return end
	local color = accent[name]
	local alpha = (1 - t * t) * math.min(1, 4 - 4 * t)
	local ring = fx.kind == "ring"
	local band = fx.outer - fx.inner - 1.1
	local span = math.min(band, 19)
	local count = if fx.q >= 2 then plan[1] else math.ceil(plan[1] * 0.6)
	local spin = if name == "steppedOrbit" then stepAngle(age) else plan[4] * (2 - t) * t
	local fall = name == "cloudSettle" or name == "orbitCollapse" or name == "fallingMarkers"
	local rise = math.sin(math.pi * math.min(1, t * 1.65))
	local travel = 1 - (1 - t)^3
	local start = if plan[5] < 0 then 0.79 elseif ring then 0.5 else 0.09
	local radius = fx.inner + 0.55 + band * (start + travel * plan[5])
	local tip
	for i = 1, count do
		local a = TAU * i / count + spin + fx.index * 0.18
		local radial = fx.d * math.cos(a) + fx.r * math.sin(a)
		local length = plan[2] * span * (0.74 + 1.21 * rise) * (if i % 2 == 0 then 0.68 else 1)
		local lift = if fall then span * 0.8 * (1 - travel) else 0.35 * rise
		local tilt = plan[3] * (0.55 + rise * 0.45)
		length = math.min(length, band*0.78 / math.max(0.12,math.abs(math.sin(tilt))))
		local extent = math.abs(math.sin(tilt)) * length * 0.5 + band*0.09
		local at = math.clamp(radius, fx.inner + 0.55 + extent, fx.outer - 0.55 - extent)
		local pos = fx.c + radial * at + UP * (0.34 + lift + length * math.cos(tilt) * 0.5)
		local frame = CFrame.lookAlong(pos, radial) * A(-tilt, 0, 0)
		local edge = pos + frame.UpVector * (length * 0.5)
		if i == 1 then
			tip = edge
		end
		local broad = name == "shockRing" or name == "counterweight" or name == "closingSeal"
		local width = span * (if broad then 0.255 else 0.166)
		local tint = if i % 2 == 0 then color else fx.fam.color:Lerp(WHITE, 0.36)
		local ink = rgb(12, 7, 26):Lerp(color,0.04)
		local key = fx.id.."basalt"..i
		local function body(suffix, kind, cf, size, glow)
			solid(key..suffix, kind, cf, size, glow or ink, math.min(1,alpha*1.4),
				if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		end
		if name == "shockRing" or name == "counterweight" then
			-- Slam a pressure tread flat, or lever a broken battlement upright.
			local slab = name == "counterweight"
			local deep = width*(if slab then 0.74 else 0.47)
			body("block","Block",frame,V(width,length,deep))
			body("band","Block",frame*CF(0,length*0.28,0),V(width*1.06,length*0.084,deep*1.06),tint)
			if slab then
				body("tooth","Block",frame*CF(width*0.28,length*0.52,0),V(width*0.44,length*0.25,deep))
			end
		elseif name == "spikeCrown" or name == "cloudSettle" then
			local d = math.min(band*0.43, width*(1.06+rise*0.72))
			local bubble = CF(pos + UP*(d*0.18*math.sin(t*5+i)))
			body("drop","Ball",bubble,V(d,d,d))
			body("venom","Ball",bubble*CF(0,d*0.23,-d*0.22),V(d,d,d)*0.45,tint)
			if i%2 == 0 then
				spike(key, frame, V(width, length, width*0.66), ink, alpha, Enum.Material.SmoothPlastic)
			end
		elseif name == "brassRipple" or name == "dustRing" then
			-- Lantern shutters close in pairs. Sandstone tablets shear apart.
			local lean = if name=="brassRipple" then (if i%2==0 then 1 else -1)*0.57 else 0.39*rise
			local panel=frame*A(0,0,lean)
			body("slat","Block",panel,V(width*1.6,length,width*0.48))
			body("glyph","Block",panel*CF(0,0,-width*0.25)*A(0,0,math.pi/4),
				V(width*0.76,width*0.76,width*0.065),tint)
		elseif name == "steppedOrbit" or name == "fallingMarkers" then
			local size = math.min(band*0.37,width*1.43)
			body("star","Ball",frame,V(size,size,size))
			body("core","Ball",frame*CF(0,0,-size*0.37),V(size,size,size)*0.48,tint)
			for j=1,2 do
				body("ray"..j,"Block",frame*A(0,0,spin+j*math.pi/2),V(size*0.12,size*1.6,size*0.12))
			end
		else
			spike(key, frame, V(width, length, width*0.66), ink, math.min(1,alpha*1.4), Enum.Material.SmoothPlastic)
			if name == "boltDown" or name == "crownDischarge" then
				local fork=frame*CF(width*0.36,length*0.16,0)*A(0,0,-0.79)
				body("fork","Block",fork,V(width*0.37,length*0.52,width*0.42))
				body("arc","Block",fork*CF(0,0,-width*0.215),V(width*0.12,length*0.51,width*0.125),tint)
			elseif name == "closingSeal" or name == "recedingCrown" then
				spike(key.."pinion",frame*CF(-width*0.57,-length*0.04,0)*A(0,0,0.53),
					V(width*0.62,length*0.79,width*0.41),ink,alpha,Enum.Material.SmoothPlastic)
			end
		end
		mesh(fx.id .. "facet" .. i, frame*CF(width*0.23,length*0.06,0),
			V(width*0.27, length*0.96, width*0.28), tint, alpha)
		if i%2 == 1 and fx.q > 1 and fx.crest then
			board(fx.id.."fume"..i, pos, math.min(band*0.53,width*2.6), fx.crest,
				8+math.floor(t*7), 1-alpha*0.91, 4, ink)
		end
		if not ring and (fx.q >= 2 or i % 2 == 1) then
			light(fx, i, age, pos, edge, tint, alpha, span)
		end
	end
	if name == "boltDown" or name == "slagDrop" or name == "fallingMarkers" then
		local spear = name == "boltDown"
		local width = span * (if spear then 0.13 else 0.29)
		local h = span * (if spear then 1.42 else 0.69) * (1 - t)^2
		local frame = CF(fx.c + UP * (h * 0.51 + 0.4)) * A(0, t * 4, if spear then 0.12 else 0)
		mesh(fx.id .. "plunge", frame, V(width, h, width), color:Lerp(WHITE, 0.43), alpha * 0.69)
	end
	return tip
end

-- Original /Game/EnemyVFX/<family>/NS_<Family>Crest loops. Authored by
-- tools/niagara/bake_enemy_mantles.py. See world/art/EnemyVFX/mantles.json.
local Players = game:GetService("Players")
local VRService = game:GetService("VRService")
local Settings = require(script.Parent.Parent.feedback.Settings)
local surge = "rbxassetid://119806468815305"
local cinder = "rbxassetid://123639644320971"
local prism = "rbxassetid://96949161041766"
Performance.Sheets = { surge, cinder, prism }

-- The distant 256 px loop remains visible until all four local 512 px
-- pages are ready. Select by projected VFX size, never scale up the art.
local hdPages = {
	[surge] = { "rbxassetid://86846991756000", "rbxassetid://107901016548590", "rbxassetid://84074704330024", "rbxassetid://115502791637640" },
	[prism] = { "rbxassetid://84736721991196", "rbxassetid://73497850487673", "rbxassetid://104698971417948", "rbxassetid://89950666926359" },
	[cinder] = { "rbxassetid://104473637993084", "rbxassetid://76306955478632", "rbxassetid://126844026272972", "rbxassetid://131501776754172" },
}
Performance.HighDetail = hdPages
local hdLoaded = {}
local function warmPages(base, pages)
	local assets = {}
	for _, id in pages do
		local label = Instance.new("ImageLabel")
		label.Image = id
		table.insert(assets,label)
	end
	local ok = pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(assets, function(_, status)
			if status ~= Enum.AssetFetchStatus.Success then
				hdLoaded[base] = false
			end
		end)
	end)
	local loaded = ok and hdLoaded[base] ~= false
	for _, label in assets do
		label:Destroy()
	end
	hdLoaded[base] = loaded
end

function Performance.Detail(image, cell, position, span, reduced)
	local pages = hdPages[image]
	if pages and not reduced then
		if hdLoaded[image] == nil then
			hdLoaded[image] = "loading"
			task.defer(warmPages,image,pages)
		elseif hdLoaded[image] == true then
			local camera = workspace.CurrentCamera
			local depth = math.max(1,camera.CFrame.LookVector:Dot(position-camera.CFrame.Position))
			local pixels = span * camera.ViewportSize.Y / (2*depth*math.tan(math.rad(camera.FieldOfView)*0.5))
			if pixels > 164 then
				return pages[math.floor(cell/4)+1], cell%4, 2
			end
		end
	end
	return image, cell, 4
end

-- Loop, energy, contrasting trim, silhouette, cycles per second.
local yard = { surge, rgb(59, 211, 255), rgb(255, 171, 39), "dial", 1.14 }
local relay = { cinder, rgb(255, 158, 39), rgb(90, 255, 187), "signal", 0.79 }
local sun = { prism, rgb(255, 175, 37), rgb(255, 93, 14), "sun", 0.49 }
local rime = { prism, rgb(77, 218, 255), rgb(161, 136, 255), "orbit", 0.46 }
local forge = { cinder, rgb(255, 83, 14), rgb(255, 203, 49), "vent", 1.19 }
local purge = { cinder, rgb(133, 255, 54), rgb(77, 247, 191), "vapor", 0.59 }
local storm = { surge, rgb(78, 154, 255), rgb(255, 212, 51), "fork", 1.43 }
local keep = { prism, rgb(255, 161, 53), rgb(120, 199, 255), "wall", 0.38 }
local meridian = { prism, rgb(159, 110, 255), rgb(108, 248, 255), "stars", 0.65 }
local seal = { cinder, rgb(255, 213, 79), rgb(255, 252, 202), "wing", 0.68 }

local themes = {
	Pusher = yard, Sweeper = yard, Charger = yard, YardCustodian = yard,
	RelayScout = relay, RelayMarshal = relay, DuneSalvager = sun, SunwellRegent = sun,
	RimeAcolyte = rime, RimeAstronomer = rime, VentStoker = forge, FurnaceWarden = forge,
	FilterScavenger = purge, PurgeOverseer = purge, SurgeLineman = storm, GildedConductor = storm,
	BraceWarden = keep, ButtressColossus = keep, SightSurveyor = meridian, MeridianSeer = meridian,
	SealBearer = seal, SpireSealkeeper = seal,
}

-- Scale in body units. Leave the staff, raised shields, collar, wings and
-- face clear. Grip size, shoulder offset, vertical offset, plume span.
local fittings = {
	dial   = { 0.93, 2.08, 0.33, 2.94 }, -- hovers outside the helmet gauge
	signal = { 0.78, 2.22, 0.10, 2.32 }, -- room for both signal paddles
	sun    = { 0.84, 2.19, 0.63, 2.73 }, -- a small eclipse at the staff head
	orbit  = { 0.79, 2.27, 0.13, 2.42 }, -- below the tilted collar
	vent   = { 1.00, 2.18, 0.91, 3.78 }, -- tall vents outside the mask
	vapor  = { 0.86, 2.06, 0.22, 2.82 }, -- lower plumes on the tank
	fork   = { 0.95, 2.01, 0.46, 3.10 },
	wall   = { 0.83, 2.43, 0.77, 2.79 }, -- outside the shield backs
	stars  = { 0.73, 2.25, 0.48, 2.53 }, -- preserves the armillary rings
	wing   = { 0.78, 2.14, 0.05, 2.38 }, -- wing roots, below the halo
}

-- Each dark silhouette first assembles on the posed socket. A lane carries
-- that same object on its moving front. Planted spells break into the radial
-- formation instead, so no second missile ever crosses a safe space.
local shadows = {
	dial = rgb(19, 15, 30), signal = rgb(21, 12, 27), sun = rgb(37, 8, 25),
	orbit = rgb(11, 15, 47), vent = rgb(38, 7, 13), vapor = rgb(21, 8, 34),
	fork = rgb(15, 6, 39), wall = rgb(12, 16, 32), stars = rgb(22, 6, 45), wing = rgb(31, 10, 32),
}
local armor = Enum.Material.SmoothPlastic

function Performance.Signature(key, move, frame, width, t, release, opacity, low, solid, spike, board)
	local theme = themes[move:match("^[^.]+")]
	if not theme or opacity < 0.04 then return end
	local main, trim, style = theme[2], theme[3], theme[4]
	local ink = shadows[style]
	if not release then
		width *= fittings[style][1]
	end
	local open = if release then 1 - t else t
	local turn = if release then t * 2.9 else t * t * 2.6
	local alpha = math.min(1, opacity * 1.16)
	local function piece(i, shape, cf, w, h, d, light)
		local pose = frame * (cf.Rotation + cf.Position * width)
		local size = V(w, h, d) * width
		local color = light or ink
		local material = if light then Enum.Material.Neon else armor
		if shape == "horn" then
			spike(key..i, pose, size, color, alpha, material)
		else
			solid(key..i, shape, pose, size, color, alpha, material)
		end
	end
	local function orb(i, cf, d, color)
		piece(i, "Ball", cf, d, d, d, color)
	end
	local function fang(i, base, w, h, d, color)
		piece(i, "horn", base, w, h, d)
		piece(i.."edge", "horn", base * CF(0, 0.035*h, -0.39*d), w*0.29, h*0.92, d*0.28, color)
	end
	-- The bright channel cuts into a nearly opaque mass. Leave clear space
	-- between blades for the crest, and around the outside for the warning.
	local n = if low then 4 else 6
	if style == "dial" then
		-- Gear teeth wind against a single rotating pressure needle.
		local dial = A(0, 0, turn*1.7)
		piece("hub", "Cylinder", A(0, math.pi/2, 0), 0.36, 0.69, 0.69)
		piece("axle", "Cylinder", CF(0,0,-0.2)*A(0,math.pi/2,0), 0.09, 0.26, 0.26, trim)
		for i=1,n do
			local a = dial*A(0,0,TAU*i/n)*CF(0,0.356,0)*A(0,0,0.41)
			piece(i,"Block",a,0.155,0.211,0.26)
			piece("cut"..i,"Block",a*CF(0,-0.062,-0.154),0.105,0.14,0.057,trim)
		end
		piece("dial","horn",dial*CF(0,0.166,-0.249),0.112,0.48,0.07,main)
	elseif style == "signal" then
		-- Crossed semaphore blades scissor around a green signal light.
		for side=-1,1,2 do
			local arm = A(0,0,side*(0.33+open*0.84))
			piece(side,"Block",arm,0.131,0.93,0.17)
			fang("flag"..side,arm*CF(0,0.24,-0.06)*A(0,0,0.46*side),0.28,0.48,0.2,main)
		end
		orb("lens",CF(0,0,-0.13),0.245,trim)
	elseif style == "sun" then
		-- A black eclipse cuts across a hot, off-centre solar disc.
		orb("sun",CF(0,0,0.04),0.658,trim)
		orb("eclipse",CF(-0.072*open,0.03,-0.09),0.621)
		for i=1,n do
			piece(i,"horn",A(0,0,TAU*i/n-turn)*CF(0,0.36,0)*A(0,0,0.63),0.154,0.31,0.176)
		end
	elseif style == "orbit" then
		-- A tilted orbit of black ice folds into an icicle.
		orb("frost",CF(),0.33,main)
		for i=1,n do
			local ice = A(0.51,0,-0.56)*A(0,0,TAU*i/n+turn)*CF(0,0.306,0)*A(-1.25,0,0.45)
			fang(i,ice,0.19,if i%2==0 then 0.84 else 0.41,0.22,if i%2==0 then main else trim)
		end
	elseif style == "vent" then
		-- Slag splits along a white-hot seam as the furnace vents.
		orb("pit",CF(),0.535,main)
		for i=-1,1 do
			local vent=CF(i*(0.205+open*0.045),0.03,-0.08)*A(-0.41,0,-i*0.26)
			fang(i,vent,0.32,if i==0 then 1.36 else 0.82,0.51,if i==0 then trim else main)
		end
	elseif style == "vapor" then
		-- Venom glands swell above paired hooked fangs.
		orb("bile",CF(0,0.05,0),0.66)
		for side=-1,1,2 do
			local jaw=CF(0.22*side,-0.16,-0.09)*A(-2.84,0,side*(0.13+0.32*open))
			fang(side,jaw,0.245,0.69,0.27,main)
			orb("gland"..side,CF(side*0.13,0.14,-0.284),0.144,trim)
			if not low then
				orb("boil"..side,CF(side*0.26,0.31+0.1*math.sin(turn*3+side),0),0.21)
			end
		end
	elseif style == "fork" then
		-- A broken lightning fork with a dark body and a hot conductor.
		for i=-1,1 do
			local arc=CF(0.09*i,0.31*i,0)*A(0,0,if i==0 then -1.12 else 0.47)
			piece(i,"Block",arc,0.232,0.624,0.27)
			piece("wire"..i,"Block",arc*CF(0,0,-0.14),0.08,0.575,0.048,if i==0 then trim else main)
		end
		fang("prong",CF(-0.29,0.18,0)*A(0,0,0.88+open*0.37),0.19,0.53,0.19,main)
	elseif style == "wall" then
		-- Two crenellated jaws slam shut around the shield boss.
		for side=-1,1,2 do
			local slab=CF(side*(0.30-0.103*open),0,0)*A(0,-side*(0.57-0.44*open),0)
			piece(side,"Block",slab,0.34,0.87,0.39)
			piece("rail"..side,"Block",slab*CF(-side*0.1,0,-0.2),0.047,0.85,0.05,main)
			piece("tooth"..side,"Block",slab*CF(side*0.084,0.45,0),0.16,0.22,0.34)
		end
		orb("rivet",CF(0,0,-0.19),0.243,trim)
	elseif style == "stars" then
		-- A four-point star opens into a violet eye with a slit pupil.
		for i=1,4 do
			piece(i,"horn",A(0,0,i*TAU/4-0.34+turn*0.27)*CF(0,0.21,0),0.32,0.69,0.23)
		end
		orb("void",CF(),0.61)
		orb("eye",CF(0,0,-0.21),0.32,main)
		piece("pupil","Block",CF(0,0,-0.374),0.047,0.255,0.043,trim)
	else
		-- The seal fractures into paired, swept black pinions.
		for side=-1,1,2 do
			for i=1,(if low then 2 else 3) do
				local feather=CF(side*(0.146+0.052*i),0.275-0.14*i,0.086*i)*A(0.32,0,-side*(0.33+open*0.2+i*0.29))
				fang(side*i,feather,0.182,0.83-0.10*i,0.23,if i==1 then trim else main)
			end
		end
		piece("seal","Block",CF(0,0,-0.11)*A(0,0,math.pi/4+turn),0.19,0.19,0.16,trim)
	end
	-- Offset the same Niagara flipbook in depth. Its dark silhouette escapes
	-- the profile as wisps, with the live palette still visible along the rim.
	local cell = math.min(15,math.floor(t*16))
	board(key.."smoke", frame.Position + frame.LookVector*width*0.16, width*1.34, theme[1],
		cell, 1-0.9*alpha, 4, ink)
end

-- Cosmetic slots are drawn after damaging shapes so a busy field can't
-- displace a warning or a moving head. No emitters survive the actor.
function Performance.Bind(model)
	local theme = themes[model:GetAttribute("EnemyTemplate")]
	local chest = model:FindFirstChild("UpperTorso")
	local hand = model:FindFirstChild("RightHand")
	if not (theme and chest and hand) then return nil end
	return {
		key = "mantle/" .. tostring(model:GetAttribute("EnemyId")) .. "/",
		theme = theme, chest = chest, hand = hand, scale = model:GetAttribute("EnemyRigScale") or model:GetScale(),
		boss = model:GetAttribute("EnemyGuardian") == true,
	}
end

local function plume(key, theme, time, pos, span, tint, alpha, board)
	local frame = math.floor((time * theme[5] % 1) * 16)
	board(key, pos, span, theme[1], frame, 1 - math.clamp(alpha, 0, 1), 4, tint)
end

function Performance.Mantle(model, rig, now, eye, reduced, board, mesh)
	if not rig or model:GetAttribute("EnemyVisible") == false or model:GetAttribute("EnemyDefeated") then return end
	local chest, theme, s = rig.chest.CFrame, rig.theme, rig.scale
	local distance = (chest.Position - eye).Magnitude
	if distance > (if rig.boss then 115 else 44) then return end
	local key, main, trim, style = rig.key, theme[2], theme[3], theme[4]
	local state = model:GetAttribute("EnemyState")
	local active = model:GetAttribute("EnemyTargetUserId") ~= nil
	local wind = rig.wind
	local charge = if wind and wind.impactAt and wind.lockAt and not wind.canceled and wind.windup
		then math.clamp((now - wind.lockAt) / math.max(0.1, wind.impactAt - wind.lockAt), 0, 1) else 0
	local pulse = rig.pulse
	local age = if pulse and not pulse.canceled then now - rig.at else math.huge
	if pulse and age > 0.38 then
		rig.pulse = nil
	end
	if wind and not wind.windup then
		rig.wind = nil
	end
	local kick = math.clamp(1 - age / 0.38, 0, 1)^2
	local energy = math.max(charge, kick, if state == "Notice" then 0.9 else 0)
	if not rig.boss then
		if active and (not reduced or energy > 0) then
			plume(key .. "hand", theme, now, rig.hand.Position + UP * (0.28*s), (1.42 + 1.22*energy)*s,
				main, (0.36 + energy*0.46) * (if reduced then 0.6 else 1), board)
		end
		return
	end
	local fit = fittings[style]
	local camera = workspace.CurrentCamera
	-- A side view projects one shoulder directly over the chest. Thin the
	-- cosmetic aura as it rotates in front, leaving the hand cue at full weight.
	local facing = math.abs(chest.RightVector:Dot(camera.CFrame.LookVector))
	local view = (1 - 0.74*facing^4) * math.clamp((distance/s-1.7)/2.9,0,1)
	local strength = view*((if active then 0.76 else 0.44) + 0.14 * energy)
	local arc = style == "dial" or style == "sun" or style == "stars" or style == "orbit"
	local breath = 0.09 * math.sin(now * 3.3)
	local count = if reduced or distance > 74 then 0 elseif arc then 6 else 4
	for side = -1, 1, 2 do
		local spread = fit[2] + breath + 0.14*charge + 0.36*kick
		local span = fit[4] + 0.34*energy
		local anchor = chest * (V(side*spread, fit[3] + energy*0.22, 0.83)*s)
		if not reduced or energy > 0 then
			plume(key.."ash"..side, theme, now + side * 0.23, anchor + chest.RightVector*side*s*0.19,
				span*s*1.16, shadows[style], math.min(1,strength*1.1), board)
		end
		plume(key .. side, theme, now + side * 0.23, anchor,
			span*s, main, strength * (if reduced then 0.56 else 1), board)
	end
	-- Open-backed silhouette. Dial ticks rotate, stars travel in a tilted
	-- ellipse, vents pulse upwards, and the temple's crest fans out like pinions.
	for i = 1, count do
		local side = if i%2 == 0 then 1 else -1
		local tier = math.floor((i-1)/2)
		local wave = math.sin(now*3.4+i)
		local pose, length, width
		if arc then
			local a = i*TAU/count + now * theme[5] + 0.48*charge
			local tilted = style == "orbit" or style == "stars"
			local radius = 2.34 + 0.28*kick + 0.13*wave
			local x, y = math.cos(a)*radius, math.sin(a)*(if tilted then 0.68 else 1.55)
			local z = if tilted then 0.75 + math.sin(a)*0.68 else 0.95
			pose = chest * CF(V(x, 0.56+y+(if tilted then x*0.35 else 0), z)*s)
				* A(0, a, if tilted then 0.25*wave else a-math.pi/2)
			length = if style == "sun" then 0.92 elseif style == "dial" then 0.49 else 0.61
			width = if style == "dial" then 0.18 else 0.27
		else
			local tilt = if style == "wing" then 0.73+tier*0.39 elseif style == "fork" then 0.27+0.41*tier
				elseif style == "wall" then 0.07 else 0.34+0.18*wave
			local h = if style == "vapor" then (now*0.98 + i*0.61)%1.7 else 0.12*wave
			local reach = if style == "wing" then 0.71 else 0.38
			pose = chest * CF(V(side*(1.82+reach*tier+kick*0.41), 1.23-0.69*tier+h, 0.69-tier*0.46)*s)
				* A(0.16, now+side, -side*(tilt+0.16*energy))
			length = if style == "wall" then 1.7 elseif style == "vapor" then 0.47 else 1.02+0.31*wave
			width = if style == "wall" then 0.38 else 0.19
		end
		local size = V(width*1.52, length*(1.16+energy*0.61), width*1.52)*s
		mesh(key .. "spine" .. i, pose, size, shadows[style], strength, armor)
		mesh(key .. "edge" .. i, pose * CF(0,size.Y*0.23,-size.Z*0.18),
			V(size.X*0.53,size.Y*0.81,size.Z*0.53), if tier == 0 then trim else main, strength)
	end
end

-- A short low-frequency kick toward the viewer followed by damped lateral
-- vibration. Never move a spectator or add together simultaneous footprints.
local impulse, lastFrame, previousCamera
local offset = Vector3.zero
local function canShake(camera)
	return camera and camera.CameraType == Enum.CameraType.Custom and not VRService.VREnabled
		and Settings.Get("SettingCameraShake") ~= false and not Settings.Reduced()
end

function Performance.Beat(cast, at, position, move, beat)
	local model = cast.model
	local player = Players.LocalPlayer
	if not cast.guardian or not model or model:GetAttribute("EnemyTargetUserId") ~= player.UserId then return end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not canShake(workspace.CurrentCamera) then return end
	local distance = math.min((root.Position - position).Magnitude, (root.Position - model:GetPivot().Position).Magnitude)
	local near = math.clamp((52-distance)/36, 0, 1)
	local force = math.clamp(move.windup / 1.12, 0.46, 1) * near
	if beat > 0 then
		force *= 0.62
	end
	if Settings.ReduceFlashes() then
		force *= 0.5
	end
	if force <= 0 or (impulse and at <= impulse.at) then return end
	local axis
	if model:GetAttribute("EnemyTemplate") == "RelayMarshal" then
		local v = if move.key=="RelayMarshal.RallyDisc" then root.Position-position else cast.aim
		if v and (v*V(1,0,1)).Magnitude>.01 then axis=(v*V(1,0,1)).Unit end
	end
	impulse = { cast = cast, at = at, force = force, axis = axis }
end

function Performance.Camera()
	local camera = workspace.CurrentCamera
	if offset.Magnitude > 0 and camera and camera == previousCamera and camera.CFrame == lastFrame then
		camera.CFrame -= offset
	end
	offset = Vector3.zero
	if not impulse then return end
	local t = workspace:GetServerTimeNow() - impulse.at
	local cast = impulse.cast
	if t > 0.38 or cast.canceled or not cast.model or not canShake(camera) then
		impulse = nil
		return
	end
	if t < 0 then return end
	local envelope = impulse.force * (1-t/0.38)^2
	offset = camera.CFrame:VectorToWorldSpace(V(0.084*math.sin(79*t), -0.18*math.sin(55*t), 0.30*math.cos(29*t))) * envelope
	if impulse.axis then
		offset = (impulse.axis*(.29*math.cos(29*t)) - UP*(.17*math.sin(55*t))) * envelope
	end
	if cast.sunDirection then
  -- World-space recoil, with no camera rotation or accumulated drift.
  local axis=cast.sunDirection
  offset=offset*.43+axis*(.205*math.cos(27*t)*envelope)
 end
 camera.CFrame += offset
	lastFrame, previousCamera = camera.CFrame, camera
end

-- Readable, compact secondary silhouettes carried along the exact sampled
-- path of the field move. No extra lanes, wall-to-wall flashes or re-aim.
function Performance.FieldFront(fx, age, frame, width, fade, mesh, board)
	local theme = themes[fx.cast.move:match("^[^.]+")]
	if not theme then return end
	local k = math.min(1, age / fx.strokeTime)
	local fan = math.sin(k*math.pi)
	local name = fx.fam.name
	local sweep = name == "lowArc" or name == "toolArc" or name == "sandWake" or name == "frostLine"
	local ring = fx.kind == "ring"
	local tint = fx.fam.color:Lerp(WHITE, 0.52)
	for side = -1, 1, 2 do
		local dx = if ring then 0.15 elseif sweep then 0.32 else 0.21
		local tilt = if sweep then side*1.29 elseif name == "dustTrail" then k*TAU else side*(0.47+0.52*fan)
		local pose = frame * CF(V(side*dx, 0.16 + fan*0.11, 0.09)*width) * A(-0.65, 0, tilt)
		mesh(fx.id .. "fin" .. side, pose, V(0.11, if sweep then 0.36 else 0.5, 0.13)*width,
			if side == 1 then tint else theme[3], fade * 0.64)
	end
	if fx.q >= 2 then
		plume(fx.id .. "jet", theme, age*1.6, frame.Position+UP*width*0.32, width, theme[2], fade*0.61, board)
	end
end

-- Plant the secondary burst on a single resolved contact. At the instant of
-- contact the palette sheet blooms, then two smaller ridges lift and separate.
-- Use the inset band width even for a very large hollow ring.
function Performance.Contact(fx, age, board, mesh)
	local theme = themes[fx.cast.move:match("^[^.]+")]
	local point = fx.impactPoints and fx.impactPoints[1]
	if not theme or not point then return end
	local guardian = fx.guardian
	local duration = if guardian then 0.66 else 0.4
	local t = age / duration
	if t >= 1 or (not guardian and fx.q < 2) then return end
	local inside = if fx.kind == "lane" then math.min(fx.w, fx.l) - 1.1
		elseif fx.kind == "ring" then fx.outer - fx.inner - 1.1 else fx.outer * 1.25
	local span = math.min(inside, point[2], if guardian then 10 else 4)
	if span < 0.45 then return end
	local lift = 1 - (1-t)^3
	local alpha = (1-t*t) * (if fx.q < 2 then 0.38 else 0.72)
	local center = point[1] + UP * span * (0.27 + 0.47*lift)
	plume(fx.id.."surge", theme, t / theme[5], center, span*(0.53 + lift*0.45), theme[2], alpha, board)
	if not guardian or fx.q < 2 then return end
	for side = -1, 1, 2 do
		local delta = fx.r * side * (0.08 + 0.21*lift)
		local pos = center + span*(delta + UP*(0.36*math.sin(t*math.pi) - 0.09))
		local pose = CFrame.lookAlong(pos, fx.d) * A(0, t*4, -side*(0.43-0.32*t))
		mesh(fx.id.."lift"..side, pose, V(0.07, 0.58-0.36*t, 0.08)*span,
			theme[3]:Lerp(WHITE, 1-lift), alpha)
	end
end

-- Same studded mesh kit and surface sampler as the player and companion
-- impacts. Drive the pieces by enemy beat age so they can be scrubbed,
-- clipped to each individual warning and reclaimed immediately on cancel.
local Ground = require(script.Parent.GroundReaction)
local Pool = require(script.Parent.VfxMeshPool)
local ready = {}
local pieces = 0

function Performance.Warm()
	for _, name in { "BrickChunk", "BrickPlate", "CraterRim", "CrackPlane", "StarBurst", "ShockDisc" } do
		task.spawn(function()
			-- Never request a cold mesh from the render callback.
			local handle = Pool.Acquire(name, { castId = "enemyWarm:" .. name, outline = false, transparency = 1 })
			if handle then
				handle:Release()
				ready[name] = true
			end
		end)
	end
end

function Performance.ClearFloor(fx)
	if fx.rubble then
		for _, handle in fx.rubble do
			handle:Release()
			pieces -= 1
		end
		fx.rubble = nil
	end
end

local function place(fx, i, name, pose, size, color, opacity)
	if not ready[name] then return end
	local h = fx.rubble[i]
	if not h and pieces < 108 then
		h = Pool.Acquire(name, { castId = "enemyFloor:" .. fx.id, quality = if fx.q == 1 then "Reduced" else "Full",
			color = color, outline = false, transparency = 1 })
		if h then
			fx.rubble[i] = h
			pieces += 1
		end
	end
	if h and not h.released then
		-- These opaque brick/energy pairs have no outline or independent spin.
		local part = h.Part
		part.Size = size
		part.CFrame = pose
		part.Transparency = 1 - math.clamp(opacity, 0, 1)
	end
end

-- One bounded impact per footprint. The lane tears from near to far. The
-- ring raises a broken track in its own band, never a disc in the safe hole.
function Performance.Floor(fx, age, board)
	local boss, low = fx.guardian, fx.q == 1
	local life = if boss then 0.91 else 0.58
	if age >= life or not fx.floorSample and (workspace.CurrentCamera.CFrame.Position-fx.c).Magnitude > 148 then
		Performance.ClearFloor(fx)
		return
	end
	local lane, band = fx.kind == "lane", fx.kind == "ring"
	local span = if lane then math.min(fx.w, fx.l) - 1.3 elseif band then fx.outer - fx.inner - 1.3 else fx.outer*2 - 1.4
	if span < 1 then return end
	local power = if boss then 1 else 0.66
	local hit = fx.contact
	local d = math.min(span, if boss then 15 else 6.8)
	local t = age/life
	local fade = math.min(1, (1-t)*3.1)
	local normal = fx.d
	local mid = if lane then fx.c + normal * fx.l*0.5 elseif band then fx.c + normal*((fx.inner+fx.outer)*0.5) else fx.c
	if not fx.rubble then
		fx.rubble = {}
		fx.floorSample = Ground.Sample(mid)
	end
	local sample = fx.floorSample
	local y = if math.abs(sample.y - fx.c.Y) < 1.5 then sample.y else fx.c.Y
	mid = V(mid.X, y, mid.Z)
	local stone = sample.color
	local hot = fx.fam.color:Lerp(WHITE, 0.55)
	local primary = fx.fam.color
	local strength = if low then 0.69 else 1
	local pop = 1 - (1-math.min(1,t*6))^3
	local floorFrame = CFrame.lookAlong(mid,normal)
	if not band then
		local length = if lane then fx.l - 1.5 else d
		local wide = if lane then span*0.79 else d*0.91
		local h = math.min(2.15*power, d*0.21) * pop * fade
		place(fx, "rim", "CraterRim", floorFrame*CF(0, h*0.18-0.08, 0),
			V(wide, math.max(0.09,h), length*0.92), stone:Lerp(rgb(20,12,32), if boss then 0.76 else 0.53), 0.99*fade*strength)
		place(fx, "split", "CrackPlane", floorFrame*CF(0, 0.09, 0)*A(-math.pi/2, 0, 0),
			V(wide*0.97, length*0.84, 0.07), primary, 0.98*fade*strength)
		local wave = 0.26 + 0.7*(1-(1-t)^4)
		place(fx, "wave", "ShockDisc", floorFrame*CF(0, 0.17+0.46*pop, 0),
			V(wide*wave, 0.23*power, length*wave), hot, strength*0.72*(1-t)^3)
	end
	local count = if low then (if boss then 6 else 3) elseif boss then (if band then 20 else 14) else 7
	local radius = (fx.inner+fx.outer)*0.5
	for i = 1, count do
		local u = (i-0.5)/count
		local phase = i * 17.31 + fx.index
		local direction = if lane then fx.r*(if i%2==0 then 1 else -1)
			else normal*math.cos(u*TAU) + fx.r*math.sin(u*TAU)
		local lag = if lane then u*0.26 else (i%3)*0.031
		local k = math.clamp((t-lag)/(1-lag), 0, 1)
		local scale = math.min(d*0.244, 2.84*power) * (0.85+0.14*math.cos(phase))
		local along = if lane then normal*((u-0.5)*(fx.l-1.6-scale*1.6)) else Vector3.zero
		local reach = if band then radius + (k-0.5)*span*0.37 else d*(0.16+0.15*k)
		local popTime = math.min(1,k*(1.29+0.17*math.sin(phase)))
		local airborne = 4*popTime*(1-popTime)
		local height = if i%3==0 then 1.02 else 2.31+0.94*math.sin(phase)
		local lift = scale*(height*airborne-0.13) * (if low then 0.6 else 1)
		local base = if band then V(fx.c.X,y,fx.c.Z) else mid
		local pos = base + along + direction*reach + UP*lift
		local pose = CFrame.lookAlong(pos,direction)*A(phase + 4.8*popTime, k*2.7, phase*0.53)
		local plate = i%3==0
		local color = stone:Lerp(rgb(20,11,34), (if boss then 0.72 else 0.48)+0.19*math.cos(phase))
		if i%4 == 0 then
			color = color:Lerp(primary, 0.52)
		end
		local opacity = math.min(1,k*20)*fade*strength*(if plate then 0.94 else 0.99)
		place(fx, i, if plate then "BrickPlate" else "BrickChunk", pose,
			V(1, if plate then 0.39 else 0.81, if plate then 0.95 else 0.83)*scale, color, opacity)
	end
	-- Contact belongs to the server-confirmed victim. A miss still tears
	-- the locked ground but never flashes a hit on a player outside it.
	if hit and age >= 0.32 and fx.rubble.strike then
		fx.rubble.strike.Part.Transparency = 1
	elseif hit and age < 0.32 then
		local q = age/0.32
		local size = math.min(span*0.89, 6.6*power) * (0.52+0.48*math.sin(q*math.pi))
		local center = hit + UP * 0.38
		local cf = CFrame.lookAlong(center,normal)
		place(fx, "strike", "StarBurst", cf*A(0,0,q*0.64), V(size,size,0.52*size), hot,
			(1-q)^2*strength*0.83)
		local theme = themes[fx.cast.move:match("^[^.]+")]
		if theme then
			plume(fx.id.."contact",theme,q/theme[5],center,size,theme[3],strength*(1-q)*0.78,board)
		end
	end
end

return Performance
