local Recipes = require(script.Parent.AtlasBodyRecipes)
local Faces = require(script.Parent.AtlasFaceTextures)

local AtlasPetRig = {}
local up = Vector3.yAxis
local min = math.min

local function newPart(name, parent, cf, size, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.CFrame, p.Size, p.Color = cf, size, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored, p.Massless = true, true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Parent = parent
	return p
end

local function mount(name, part, point)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = part.CFrame:PointToObjectSpace(point)
	a.Parent = part
	return a
end

local function kit(id, recipe)
	local model = Instance.new("Model")
	model.Name = id .. "Rig"
	model:SetAttribute("SpeciesId", id)
	local root = newPart("Root", model, CFrame.identity, Vector3.one * 0.17, Color3.new())
	root.Transparency, root.CastShadow = 1, false
	model.PrimaryPart = root
	local art, join = Instance.new("Folder"), Instance.new("Folder")
	art.Name, join.Name = "BlockArt", "Articulation"
	art.Parent, join.Parent = model, model
	local groups = {}
	local g = {
		model = model,
		root = root,
		groups = groups,
		recipe = recipe,
		body = Color3.fromHex(recipe.base),
		dark = Color3.fromHex(recipe.dark),
		glow = Color3.fromHex(recipe.accent),
		cream = Color3.fromHex("E7D8BF"),
	}
	g.pale = g.body:Lerp(g.cream, 0.73)
	g.light = g.body:Lerp(g.cream, 0.22)

	function g.group(name, parentName, point)
		if groups[name] then
			return groups[name]
		end
		local folder = Instance.new("Folder")
		folder.Name, folder.Parent = name, art
		local pivot = newPart(name, join, CFrame.new(point), Vector3.one * 0.14, Color3.new())
		pivot.Transparency, pivot.CastShadow = 1, false
		local motor = Instance.new("Motor6D")
		motor.Name = name .. "Joint"
		motor.Part0 = if groups[parentName] then groups[parentName].pivot else root
		motor.Part1 = pivot
		motor.C0 = motor.Part0.CFrame:ToObjectSpace(pivot.CFrame)
		motor.Parent = pivot
		local group = { pivot = pivot, art = folder }
		groups[name] = group
		return group
	end

	function g.block(groupName, name, cf, dims, color, studded, material)
		if typeof(cf) == "Vector3" then
			cf = CFrame.new(cf)
		end
		local parent = g.group(groupName, "Body", cf.Position).art
		local p = newPart(name, parent, cf, dims, color, material)
		if studded then
			local nx, nz = math.clamp(math.floor(dims.X / 0.57), 1, 5), math.clamp(math.floor(dims.Z / 0.61), 1, 6)
			local dx, dz = dims.X / nx, dims.Z / nz
			local diameter = math.clamp(min(dx, dz) * 0.57, 0.10, 0.40)
			local height = math.clamp(diameter * 0.24, 0.035, 0.085)
			local tint = color:Lerp(g.cream, 0.12)
			for i = 1, nx do
				for j = 1, nz do
					local location = cf
						* CFrame.new((i - 0.5) * dx - dims.X / 2, (dims.Y + height) / 2, (j - 0.5) * dz - dims.Z / 2)
					newPart(
						name .. " Stud",
						parent,
						location * CFrame.Angles(0, 0, math.pi / 2),
						Vector3.new(height, diameter, diameter),
						tint,
						material,
						Enum.PartType.Cylinder
					)
				end
			end
		end
		return p
	end

	function g.stroke(group, name, a, b, width, depth, color, studs, material)
		local step = b - a
		local axis = if math.abs(step.Y) > step.Magnitude * 0.98 then Vector3.zAxis else up
		return g.block(
			group,
			name,
			CFrame.lookAt(a:Lerp(b, 0.5), b, axis),
			Vector3.new(width, depth, step.Magnitude),
			color,
			studs,
			material
		)
	end

	function g.arc(group, name, center, radiusX, radiusY, angle, length, depth, steps, color)
		local previous
		for index = 0, steps do
			local t = angle + length * index / steps
			local point = center + Vector3.new(radiusX * math.cos(t), radiusY * math.sin(t), 0)
			if previous then
				g.stroke(group, name, previous, point, depth, depth, color, index % 2 == 1, Enum.Material.Metal)
			end
			previous = point
		end
	end
	return g
end

local quadrupeds = {
	weasel = true,
	gazelle = true,
	wombat = true,
	hare = true,
	lynx = true,
	mole = true,
	ibex = true,
	bison = true,
	gazelleCat = true,
	hippo = true,
	ape = true,
	boar = true,
	marmot = true,
	rhino = true,
}
local birds = { bird = true, crane = true, owl = true, runner = true, raptor = true, puffin = true, loon = true, bat = true }
local bugs = { beetle = true, mantis = true, cricket = true, spider = true, cicada = true, dragonfly = true }

local function body(g)
	local r = g.recipe
	local w, h, l = r.width, r.height, r.length
	local four, two, many = quadrupeds[r.form], birds[r.form], bugs[r.form]
	local flat = r.form == "ray" or r.form == "eel" or r.form == "cobra"
	local mound = r.form == "tortoise" or r.form == "hippo" or r.form == "walrus"
	local bodyWidth = w * (if two or many then 0.44 elseif flat then 0.37 elseif mound then 0.70 else 0.61)
	local thick = h * (if flat then 0.24 elseif two then 0.44 elseif mound then 0.54 else 0.44)
	local center = Vector3.new(0, h * (if flat then 0.40 else 0.46), l * 0.045)
	local trunk = Vector3.new(bodyWidth, thick, l * (if two then 0.42 elseif r.form == "eel" then 0.62 else 0.60))
	local breast = center + Vector3.new(0, thick * 0.07, -trunk.Z * 0.22)
	g.group("Body", nil, center)
	g.block("Body", "Torso Core", center, trunk, g.dark)
	g.block(
		"Body",
		"Stepped Shoulder",
		breast + up * thick * 0.16,
		Vector3.new(trunk.X * 0.92, thick * 0.87, trunk.Z * 0.58),
		g.body,
		true
	)
	g.block(
		"Body",
		"Dorsal Cap",
		center + up * thick * 0.43,
		Vector3.new(trunk.X * 0.86, thick * 0.27, trunk.Z * 0.83),
		g.light,
		true
	)
	g.block(
		"Body",
		"Ventral Mark",
		breast - up * thick * 0.24 - Vector3.zAxis * (trunk.Z * 0.20),
		Vector3.new(trunk.X * 0.62, thick * 0.54, trunk.Z * 0.27),
		g.pale
	)
	if r.form == "crane" or r.form == "loon" or r.form == "mantis" or r.form == "cobra" then
		local from = breast + up * thick * 0.19
		local elbow = from:Lerp(r.head, 0.51) + Vector3.zAxis * l * 0.11
		g.stroke("Body", "Neck Base", from, elbow, bodyWidth * 0.51, bodyWidth * 0.36, g.body, true)
		g.stroke("Body", "Neck Step", elbow, r.head, bodyWidth * 0.39, bodyWidth * 0.33, g.light, true)
	end
	return bodyWidth, center, trunk, four, two, many
end

local function head(g, id, bodyWidth, two, many)
	local r = g.recipe
	local form, w, h, l = r.form, r.width, r.height, r.length
	local size = Vector3.new(
		bodyWidth * (if form == "owl" or form == "puffin" then 1.08 else 0.82),
		h * (if form == "jelly" then 0.42 elseif form == "owl" then 0.32 else 0.25),
		l * 0.25
	)
	if form == "octopus" or form == "jelly" or form == "hippo" then
		size = Vector3.new(w * 0.78, h * 0.33, l * 0.42)
	elseif form == "weasel" or form == "lynx" or form == "mole" or form == "bat" then
		size = Vector3.new(bodyWidth * 0.82, h * 0.25, l * 0.20)
	end
	local center = r.head
	g.group("Head", "Body", center)
	g.block("Head", "Head", center, size, g.body, true)
	g.block(
		"Head",
		"Brow Step",
		center + Vector3.new(0, size.Y * 0.40, -size.Z * 0.33),
		Vector3.new(size.X * 0.91, size.Y * 0.23, size.Z * 0.38),
		g.dark,
		true
	)
	local face = g.block(
		"Head",
		"Painted Face Carrier",
		center - Vector3.zAxis * (size.Z * 0.5 + 0.012),
		Vector3.new(size.X * 0.97, size.Y * 0.99, 0.018),
		g.body
	)
	face.Transparency, face.CastShadow = 1, false
	local texture = Faces[id]
	if texture then
		local decal = Instance.new("Decal")
		decal.Name, decal.Texture = id .. " Painted Face", texture
		decal.Face, decal.Parent = Enum.NormalId.Front, face
	end
	local eyeAnchor = center - Vector3.zAxis * size.Z * 0.58 + up * size.Y * 0.17
	mount("PortraitAim", g.groups.Head.pivot, eyeAnchor)
	local muzzle = center + Vector3.new(0, -size.Y * 0.30, -size.Z * 0.52)
	g.group("FaceJaw", "Head", muzzle)
	if two and form ~= "bat" then
		local reach = if form == "crane" then 0.27 elseif form == "runner" or form == "loon" then 0.20 else 0.13
		local bill = g.pale:Lerp(g.glow, if form == "puffin" then 0.64 else 0.39)
		g.block("FaceJaw", "Beak Base", muzzle, Vector3.new(size.X * 0.55, size.Y * 0.32, l * reach), bill)
		g.stroke(
			"FaceJaw",
			"Tapered Beak Lip",
			muzzle - Vector3.zAxis * l * reach * 0.32,
			muzzle - Vector3.zAxis * l * reach + Vector3.new(0, -size.Y * 0.08, 0),
			size.X * 0.36,
			size.Y * 0.19,
			g.dark
		)
	else
		local jawWidth = size.X * (if form == "hippo" or form == "octopus" then 0.90 else 0.60)
		g.block(
			"FaceJaw",
			"Muzzle Plane",
			muzzle - Vector3.zAxis * size.Z * 0.13,
			Vector3.new(jawWidth, size.Y * 0.29, size.Z * 0.43),
			g.pale
		)
		if not many and form ~= "jelly" and form ~= "ray" then
			g.block(
				"FaceJaw",
				"Nose",
				muzzle + Vector3.new(0, 0.08, -size.Z * 0.35),
				Vector3.new(jawWidth * 0.32, size.Y * 0.12, size.Z * 0.12),
				g.dark
			)
		end
	end
	return size, center, muzzle
end

local function paws(g, bodyWidth, center, trunk, form)
	local h, l = g.recipe.height, g.recipe.length
	local tall = form == "gazelle" or form == "gazelleCat" or form == "ibex" or form == "lynx"
	for sign = -1, 1, 2 do
		local suffix = if sign == -1 then "L" else "R"
		for row = 1, 2 do
			local forward = row == 1
			local name = (if forward then "Fore" else "Hind") .. suffix
			local hip = center
				+ Vector3.new(
					sign * bodyWidth * 0.37,
					-trunk.Y * (if tall then 0.19 else 0.23),
					l * (if forward then -0.24 else 0.24)
				)
			local spread = if form == "newt" or form == "toad" or form == "tortoise" then 0.27 else 0.12
			local foot = Vector3.new(hip.X + sign * bodyWidth * spread, 0.21, hip.Z - l * (if forward then 0.07 else 0.012))
			local legWidth = bodyWidth * (if tall then 0.16 elseif form == "ape" and forward then 0.34 else 0.23)
			g.group(name, "Body", hip)
			g.stroke(name, "Upper Limb", hip + up * h * 0.09, hip:Lerp(foot, 0.66), legWidth, legWidth * 1.08, g.body, true)
			g.stroke(name, "Lower Limb", hip:Lerp(foot, 0.42), foot + up * 0.12, legWidth * 0.72, legWidth * 0.76, g.dark)
			local toeLength = if form == "hare" or form == "mole" then l * 0.25 else l * 0.15
			g.block(
				name,
				"Paw",
				foot - Vector3.zAxis * toeLength * 0.24,
				Vector3.new(legWidth * 1.18, 0.41, toeLength),
				g.body,
				true
			)
			for toe = -1, 1 do
				g.block(
					name,
					"Toe",
					foot + Vector3.new(toe * legWidth * 0.33, 0.04, -toeLength * 0.65),
					Vector3.new(legWidth * 0.21, 0.17, toeLength * 0.30),
					g.pale
				)
			end
		end
	end
end

local function ears(g, form, size, skull)
	local h = g.recipe.height
	if
		form == "hippo"
		or form == "rhino"
		or form == "boar"
		or form == "gazelle"
		or form == "bison"
		or form == "lynx"
		or quadrupeds[form]
		or form == "bat"
	then
		for sign = -1, 1, 2 do
			local suffix = if sign == -1 then "L" else "R"
			local group = "Ear" .. suffix
			local root = skull + Vector3.new(sign * size.X * 0.34, size.Y * 0.41, -size.Z * 0.09)
			local reach = if form == "hare" then h * 0.23 elseif form == "lynx" then h * 0.17 else h * 0.10
			local tip = root + Vector3.new(sign * size.X * (if form == "gazelle" then 0.34 else 0.16), reach, size.Z * 0.10)
			g.group(group, "Head", root)
			g.stroke(group, "Outer Ear", root, tip, size.X * 0.26, size.Z * 0.17, g.dark, true)
			g.stroke(
				group,
				"Inner Ear",
				root - Vector3.zAxis * 0.10,
				root:Lerp(tip, 0.84) - Vector3.zAxis * 0.10,
				size.X * 0.15,
				size.Z * 0.09,
				g.pale
			)
			if form == "lynx" or g.recipe.trim == "wheat" then
				g.stroke(
					group,
					"Ear Tip",
					tip - up * 0.11,
					tip + Vector3.new(sign * 0.11, reach * 0.47, 0.16),
					size.X * 0.13,
					size.Z * 0.11,
					if g.recipe.trim == "wheat" then g.glow else g.dark,
					true
				)
			end
		end
	end
end

local function wings(g, center, bodyWidth, form)
	local r = g.recipe
	local stretch = if r.flying or form == "dragonfly" or form == "ray" then 0.49 else 0.39
	for sign = -1, 1, 2 do
		local suffix = if sign == -1 then "L" else "R"
		local fins = form == "ray"
			or form == "seal"
			or form == "walrus"
			or form == "whale"
			or form == "narwhal"
			or form == "sailfish"
		local name = (if fins then "Fin" else "Wing") .. suffix
		local shoulder = center + Vector3.new(sign * bodyWidth * 0.36, r.height * 0.12, -r.length * 0.13)
		local tip = Vector3.new(
			sign * r.width * stretch,
			shoulder.Y + r.height * (if form == "raptor" then 0.09 else -0.08),
			r.length * 0.20
		)
		g.group(name, "Body", shoulder)
		g.stroke(name, "Leading Spar", shoulder, tip, bodyWidth * 0.47, r.height * 0.10, g.dark, true)
		local spans = if form == "dragonfly" or fins and form ~= "ray" then 2 elseif form == "bat" then 3 else 4
		for i = 1, spans do
			local t = (i - 1) / spans
			local a = shoulder:Lerp(tip, t * 0.84)
			local b = shoulder:Lerp(tip, math.clamp(0.46 + t * 0.63, 0, 1)) + Vector3.zAxis * r.length * (0.10 + (1 - t) * 0.19)
			g.stroke(
				name,
				if form == "dragonfly" then "Flight Membrane" else "Stepped Flight Panel",
				a,
				b,
				bodyWidth * (if form == "dragonfly" then 0.35 else 0.34),
				r.height * (0.075 - t * 0.03),
				if i == spans then g.glow else g.body,
				i % 2 == 1
			)
			if form == "bat" or form == "dragonfly" then
				g.stroke(name, "Rib", a + up * 0.09, b + up * 0.09, 0.10, 0.12, g.glow)
			end
		end
	end
end

local function insectLegs(g, center, trunk, family)
	local r = g.recipe
	for sign = -1, 1, 2 do
		local suffix = if sign == -1 then "L" else "R"
		for index = 1, if family == "spider" then 4 else 3 do
			local group = (if index == 1 then "Fore" elseif index == 2 then "Mid" elseif index == 3 then "Hind" else "Rear")
				.. suffix
			local z = r.length * (-0.22 + (index - 1) * 0.15)
			local root = Vector3.new(sign * trunk.X * 0.39, center.Y - trunk.Y * 0.17, z)
			local knee = Vector3.new(
				sign * r.width * (if index % 2 == 0 then 0.41 else 0.37),
				center.Y + trunk.Y * (if family == "cricket" and index == 3 then 0.45 else 0.05),
				z + 0.22
			)
			local tip = Vector3.new(sign * r.width * 0.49, 0.19, z + (if index < 3 then -0.36 else 0.67))
			g.group(group, "Body", root)
			g.stroke(group, "Leg Hinge", root, knee, 0.34, 0.43, g.body, true)
			g.stroke(group, "Leg Tip", knee, tip, 0.24, 0.29, g.dark)
			if family == "mantis" and index == 1 then
				local forward = knee - Vector3.zAxis * r.length * 0.32 + up * r.height * 0.12
				g.stroke(group, "Scythe Spine", knee, forward, 0.64, 0.70, g.dark, true)
				g.stroke(
					group,
					"Scythe Edge",
					knee:Lerp(forward, 0.21) + up * 0.14,
					forward + up * 0.14,
					0.43,
					0.24,
					g.glow,
					nil,
					Enum.Material.Glass
				)
			end
		end
	end
end

local function feet(g, center, width, l, tailRunner)
	for sign = -1, 1, 2 do
		local name = "Leg" .. (if sign < 0 then "L" else "R")
		local hip = center + Vector3.new(sign * width * 0.27, -0.32, -l * 0.07)
		local foot = Vector3.new(hip.X * 1.12, 0.17, hip.Z + l * 0.11)
		g.group(name, "Body", hip)
		local knee = hip:Lerp(foot, 0.64) + Vector3.zAxis * l * 0.11
		g.stroke(name, "Tarsus", hip, knee, 0.27, 0.35, g.body, true)
		g.stroke(name, "Heel", knee, foot, 0.22, 0.28, if tailRunner then g.glow else g.pale)
		for toe = -1, 1 do
			g.stroke(name, "Spread Toe", foot, foot + Vector3.new(toe * 0.29, -0.04, -l * 0.125), 0.15, 0.17, g.dark)
		end
	end
end

local function tentacles(g, center, jelly)
	local r = g.recipe
	for i = 1, if jelly then 4 else 8 do
		local a = (i - 0.3) * (if jelly then 1.57 else 0.785)
		local ray = Vector3.new(math.cos(a), 0, math.sin(a))
		local name = "Tendril" .. i
		local base = center + (jelly and -0.33 or -0.21) * r.height * up + ray * r.width * 0.18
		local curl = ray:Cross(up)
		local mid = center + ray * r.width * (if jelly then 0.27 else 0.37) + curl * r.width * 0.08 - up * r.height * 0.31
		local tip = base + ray * r.width * (if jelly then 0.20 else 0.33) + curl * r.width * 0.12 - up * r.height * 0.21
		g.group(name, "Body", base)
		g.stroke(name, "Mantle Limb", base, mid, r.width * 0.105, r.height * 0.10, g.body, true)
		g.stroke(name, "Curl", mid, tip, r.width * 0.076, r.height * 0.067, g.dark)
		g.stroke(name, "Limb Ridge", mid + up * 0.13, tip + up * 0.13, r.width * 0.046, 0.11, g.glow, true)
	end
end

local function tail(g, center, form)
	local r = g.recipe
	local isMarine = form == "whale"
		or form == "narwhal"
		or form == "sailfish"
		or form == "eel"
		or form == "seal"
		or form == "walrus"
	local base = Vector3.new(0, center.Y, r.length * 0.26)
	local length = if r.trim == "ruff" or r.trim == "wristCoils" then r.length * 0.08 else r.length * 0.19
	local tip = base + Vector3.new(r.width * 0.13, if isMarine then -r.height * 0.07 else r.height * 0.13, length)
	g.group("Tail", "Body", base)
	g.stroke("Tail", "Tail Root", base, base:Lerp(tip, 0.67), r.width * 0.20, r.height * 0.13, g.body, true)
	g.stroke("Tail", "Tail Taper", base:Lerp(tip, 0.56), tip, r.width * 0.14, r.height * 0.10, g.dark, true)
	if isMarine or r.trim == "fork" or r.trim == "sickleFeathers" or r.trim == "tripleCrown" then
		for sign = -1, 1, 2 do
			g.stroke(
				"Tail",
				"Forked Tail Tip",
				tip - Vector3.xAxis * sign * 0.15,
				tip + Vector3.new(sign * r.width * 0.29, r.height * 0.09, r.length * 0.08),
				r.width * 0.13,
				r.height * 0.08,
				g.light,
				true
			)
		end
	elseif r.trim == "vane" or r.trim == "broadVane" or r.trim == "brush" or r.trim == "tassel" then
		g.stroke(
			"Tail",
			"Raised Tail Vane",
			tip - Vector3.zAxis * 0.28,
			tip + Vector3.new(0.19, r.height * 0.19, r.length * 0.04),
			r.width * 0.18,
			r.height * 0.13,
			g.glow,
			true
		)
	end
end

local function ornament(g, id, center, muzzle, hw)
	local r = g.recipe
	local trim, h, w, l = r.trim, r.height, r.width, r.length
	local mode = r.source
	local top = r.head + up * h * 0.14
	if r.form == "narwhal" then
		local start = muzzle + up * 0.10
		local tip = r.castOrigin
		g.stroke("FaceJaw", "Ivory Tusk Root", start, start:Lerp(tip, 0.58), 0.49, 0.46, g.cream, true)
		g.stroke("FaceJaw", "Pointed Ivory Tusk", start:Lerp(tip, 0.52), tip, 0.26, 0.25, g.cream)
		for index = 1, 2 do
			local p = start:Lerp(tip, 0.33 + index * 0.20)
			g.arc("FaceJaw", "Tusk Orbit Band", p, 0.44 + index * 0.12, 0.52, 0, math.pi * 2, 0.12, 9, g.glow)
		end
	elseif mode == "horns" or mode == "tusks" then
		local start = if mode == "tusks" then muzzle else top
		local hue = if mode == "tusks" then g.cream else g.dark
		for sign = -1, 1, 2 do
			local group = "Horn" .. (if sign == -1 then "L" else "R")
			local joint = start + Vector3.xAxis * sign * hw * 0.32
			g.group(group, "Head", joint)
			if trim == "dialHorns" then
				g.arc(
					group,
					"Ridge Dial",
					joint + Vector3.new(sign * w * 0.08, h * 0.08, 0.15),
					hw * 0.30,
					h * 0.13,
					if sign == 1 then -0.32 else 0.85,
					math.pi * 1.62,
					hw * 0.18,
					7,
					hue
				)
			else
				local height = if mode == "tusks" then -0.13 elseif trim == "spade" then 0.05 else 0.17
				local endPoint = joint
					+ Vector3.new(
						sign * hw * (if trim == "beacons" then 0.09 else 0.25),
						h * height,
						-l * (if mode == "tusks" then 0.18 else 0.13)
					)
				local girth = hw * (if trim == "sevenBells" then 0.13 else 0.20)
				g.stroke(group, "Horn Root", joint, joint:Lerp(endPoint, 0.70), girth, girth, hue, true)
				g.stroke(group, "Horn Tip", joint:Lerp(endPoint, 0.66), endPoint, girth * 0.64, girth * 0.73, g.glow)
				if trim == "sevenBells" then
					for bell = 1, if sign < 0 then 4 else 3 do
						local startBell = joint:Lerp(endPoint, bell * 0.22)
						local tip = startBell + Vector3.new(sign * 0.32, 0.22 + bell * 0.17, 0.18)
						g.stroke(group, "Antler Fork", startBell, tip, 0.19, 0.18, hue)
						g.block(
							group,
							"Resonance Bell",
							tip - up * 0.18,
							Vector3.new(0.38, 0.34, 0.36),
							g.glow,
							true,
							Enum.Material.Metal
						)
					end
				end
			end
		end
	end
	if mode == "crest" or trim == "tripleCrown" or trim == "reeds" or trim == "throatBell" then
		g.group("Crest", "Head", top)
		if trim == "coil" or trim == "wireLoops" then
			local count = if trim == "wireLoops" then 2 else 1
			for i = 1, count do
				local p = top + Vector3.new((i - (count + 1) * 0.5) * hw * 0.47, h * 0.11, -l * 0.03)
				g.arc("Crest", "Open Crest Wire", p, hw * 0.30, h * 0.10, -0.47, math.pi * 1.74, 0.16, 9, g.glow)
			end
		else
			for i = -1, 1 do
				local a = top + Vector3.xAxis * i * hw * 0.19
				g.stroke(
					"Crest",
					"Crest Lobe",
					a,
					a + Vector3.new(i * 0.08, h * (0.11 - 0.03 * math.abs(i)), l * 0.09),
					hw * 0.24,
					0.31,
					g.glow,
					true
				)
			end
		end
	end
	if mode == "gills" then
		for sign = -1, 1, 2 do
			local name = "Emitter" .. (if sign < 0 then "L" else "R")
			local origin = if sign < 0 then r.castLeft else r.castRight
			g.group(name, "Head", origin)
			local anchor = r.head + Vector3.xAxis * sign * hw * 0.39
			for fan = -1, 1 do
				local tip = origin + Vector3.new(sign * (0.34 - 0.07 * math.abs(fan)), fan * h * 0.13, fan * 0.43)
				g.stroke(
					name,
					"Gill Blade",
					anchor,
					tip,
					0.32 + 0.13 * (1 - math.abs(fan)),
					0.34,
					if fan == 0 then g.glow else g.light,
					true
				)
			end
		end
	end
	if trim == "cairn" or trim == "bands" then
		for tier = 1, 4 do
			g.block(
				"Body",
				"Stepped Carapace Band",
				center + Vector3.new(0, h * (0.22 + tier * 0.054), -l * (0.12 - tier * 0.04)),
				Vector3.new(w * (0.77 - tier * 0.12), h * 0.12, l * (0.48 - tier * 0.065)),
				if tier % 2 == 0 then g.light else g.dark,
				true
			)
		end
	elseif trim == "crownHood" or trim == "backShield" or trim == "collar" then
		for sign = -1, 1, 2 do
			local cf = CFrame.new(r.head + Vector3.new(sign * hw * 0.55, -h * 0.05, l * 0.11))
				* CFrame.Angles(0, sign * 0.38, sign * 0.24)
			g.block("Head", "Banded Hood Plate", cf, Vector3.new(w * 0.28, h * 0.40, l * 0.13), g.dark, true)
			g.block(
				"Head",
				"Hood Edge",
				cf * CFrame.new(sign * 0.18, h * 0.14, -0.09),
				Vector3.new(w * 0.24, h * 0.10, l * 0.12),
				g.glow,
				true
			)
		end
	elseif trim == "tallSail" then
		for i = 1, 7 do
			local phase = (i - 1) / 6
			local z = l * (phase * 0.44 - 0.28)
			local point = center + Vector3.new(0, h * 0.19, z)
			local height = h * (0.22 + 0.15 * math.sin(phase * math.pi * 1.68 + 0.4))
			local edge = point + Vector3.new(0.03, height, l * phase * 0.07)
			g.stroke("Body", "Joined Sail Membrane", point, edge, 0.36, l * 0.083, g.dark, true)
			g.stroke("Body", "Sail Ray", point + Vector3.xAxis * 0.17, edge + Vector3.xAxis * 0.17, 0.12, 0.12, g.glow)
		end
	elseif trim == "sail" or trim == "net" or trim == "nodes" or trim == "spines" or trim == "lightPod" then
		for i = 1, if trim == "nodes" then 5 else 3 do
			local rise = h * (0.075 + 0.02 * i)
			local point = center + Vector3.new(0, h * 0.21, l * (-0.25 + i * 0.13))
			g.stroke(
				"Body",
				"Dorsal Power Fin",
				point,
				point + Vector3.new(0.11, rise, l * 0.09),
				w * (if trim == "lightPod" then 0.37 else 0.23),
				0.31,
				g.glow,
				true
			)
		end
	elseif trim == "basalt" or trim == "shovels" or trim == "wristCoils" or trim == "sunDiscs" then
		for sign = -1, 1, 2 do
			local group = "Fore" .. (if sign < 0 then "L" else "R")
			local point = Vector3.new(sign * w * 0.32, h * 0.28, -l * 0.31)
			if trim == "wristCoils" then
				g.arc(group, "Wrist Coil", point, w * 0.14, h * 0.10, 0.42, math.pi * 1.72, 0.16, 8, g.glow)
			else
				g.block(
					group,
					"Braced Foreplate",
					CFrame.new(point) * CFrame.Angles(-0.26, sign * 0.22, 0),
					Vector3.new(w * 0.25, h * 0.17, l * 0.17),
					g.dark,
					true,
					Enum.Material.Metal
				)
				g.block(group, "Rim Inset", point - Vector3.zAxis * l * 0.086, Vector3.new(w * 0.22, h * 0.07, 0.09), g.glow)
			end
		end
	else
		local phase = tonumber(id:sub(2)) or 1
		for sign = -1, 1, 2 do
			for j = 1, 2 + phase % 3 do
				local point = center + Vector3.new(sign * w * 0.24, h * (0.20 - 0.02 * j), l * (-0.15 + j * 0.09))
				g.block(
					"Body",
					"Species Panel " .. trim,
					CFrame.new(point) * CFrame.Angles(-0.12, sign * 0.23, -sign * (0.17 + 0.05 * j)),
					Vector3.new(w * 0.15, h * (0.10 + 0.010 * (j % 2)), l * 0.12),
					if j == 2 then g.glow else g.light,
					true
				)
			end
		end
	end
end

-- S28 uses short sculpting plates. A fixed stud pitch keeps neighboring facets
-- at the same brick scale and limits the number of independently posed parts.
local function buildInkwake(g, id, recipe)
	local block = g.block
	function g.block(group, name, at, size, color, studded, material)
		local part = block(group, name, at, size, color, false, material)
		if studded and math.min(size.X, size.Z) >= 0.34 then
			local columns = if size.X >= 1.05 then 2 else 1
			local rows = if size.Z >= 1.05 then 2 else 1
			for x = 1, columns do
				for z = 1, rows do
					local studFrame = part.CFrame
						* CFrame.new((x - (columns + 1) / 2) * 0.62, size.Y / 2 + 0.032, (z - (rows + 1) / 2) * 0.62)
						* CFrame.Angles(0, 0, math.pi / 2)
					newPart(name .. " Stud", part.Parent, studFrame, Vector3.new(0.068, 0.27, 0.27), color, material, Enum.PartType.Cylinder)
				end
			end
		end
		return part
	end


	function g.wedge(group, name, at, size, color, _studs, material)
		local cf = if typeof(at) == "Vector3" then CFrame.new(at) else at
		local part = Instance.new("WedgePart")
		part.Name, part.CFrame, part.Size, part.Color = name, cf, size, color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Anchored, part.Massless = true, true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Parent = g.groups[group].art
		return part
	end

	function g.face(group, center, size, color)
		local carrier = block(group, "Painted Face Carrier", center, Vector3.new(size.X, size.Y, 0.018), color)
		carrier.Transparency, carrier.CastShadow = 1, false
		local decal = Instance.new("Decal")
		decal.Name, decal.Texture = id .. " Painted Face", Faces[id]
		decal.Face, decal.Parent = Enum.NormalId.Front, carrier
		-- Transparent iris ink shares the print UVs. The original artwork carries the expression.
		local irises = Instance.new("Decal")
		irises.Name, irises.Texture = "S28 Iris Ink", "rbxassetid://90526777416931"
		irises.Face, irises.ZIndex, irises.Parent = Enum.NormalId.Front, decal.ZIndex + 1, carrier
		return carrier
	end

	function g.socket(name, group, point)
		return mount(name, g.groups[group].pivot, point)
	end

	require(script.Parent.SculptInkwake).Build(g, id, recipe)
	mount("GroundFX", g.root, Vector3.zero)
	mount("Label", g.root, up * (recipe.height + 0.45))
	return g.model
end

function AtlasPetRig.Build(id)
	local r = Recipes[id]
	if not r then
		return nil
	end
	local g = kit(id, r)
	if id == "S28" then
		return buildInkwake(g, id, r)
	end
	local width, center, trunk, four, two, many = body(g)
	local headSize, skull, muzzle = head(g, id, width, two, many)
	ears(g, r.form, headSize, skull)
	if four or r.form == "newt" or r.form == "toad" or r.form == "tortoise" then
		paws(g, width, center, trunk, r.form)
	elseif two then
		if r.form ~= "loon" then
			feet(g, center, width, r.length, r.form == "runner")
		end
		wings(g, center, width, r.form)
	elseif many then
		insectLegs(g, center, trunk, r.form)
		if r.form == "dragonfly" or r.form == "cicada" then
			wings(g, center, width, r.form)
		end
	elseif r.form == "octopus" or r.form == "jelly" then
		tentacles(g, center, r.form == "jelly")
	elseif
		r.form == "ray"
		or r.form == "seal"
		or r.form == "walrus"
		or r.form == "whale"
		or r.form == "narwhal"
		or r.form == "sailfish"
	then
		wings(g, center, width, r.form)
	end
	if r.form ~= "octopus" and r.form ~= "jelly" and r.form ~= "spider" then
		tail(g, center, r.form)
	end
	ornament(g, id, center, muzzle, headSize.X)

	local baseGroup = if r.source == "crest"
		then "Crest"
		elseif r.source == "wings" then "WingR"
		elseif r.source == "fore" or r.source == "claws" then "ForeR"
		elseif r.source == "heel" then (if two then "LegR" else "HindR")
		elseif r.source == "tail" or r.source == "lantern" then "Tail"
		elseif r.source == "jaw" or r.source == "tusks" then "FaceJaw"
		elseif
			r.source == "head"
			or r.source == "eyes"
			or r.source == "nose"
			or r.source == "horns"
			or r.source == "gills"
			or r.source == "blowhole"
		then "Head"
		else "Body"
	local main = g.group("Emitter", baseGroup, r.castOrigin)
	local sizes = Vector3.new(0.49, 0.22, 0.38) * (0.72 + r.width * 0.075)
	g.block(
		"Emitter",
		"Integrated Power Tip",
		r.castOrigin + Vector3.new(0, -sizes.Y * 0.46, 0.11),
		sizes,
		g.glow,
		true,
		Enum.Material.Metal
	)
	mount("CastOrigin", main.pivot, r.castOrigin)
	for sign = -1, 1, 2 do
		local suffix = if sign < 0 then "L" else "R"
		local parent = if r.source == "wings"
			then "Wing" .. suffix
			elseif r.source == "fore" or r.source == "claws" then "Fore" .. suffix
			elseif r.source == "heel" then (if two then "Leg" else "Hind") .. suffix
			elseif r.source == "horns" or r.source == "tusks" then "Horn" .. suffix
			else baseGroup
		local point = if sign < 0 then r.castLeft else r.castRight
		local emitter = g.group("Emitter" .. suffix, parent, point)
		mount("CastOrigin" .. suffix, emitter.pivot, point)
	end
	mount("GroundFX", g.root, Vector3.zero)
	mount("Label", g.root, up * (r.height + 0.45))
	return g.model
end

return AtlasPetRig
