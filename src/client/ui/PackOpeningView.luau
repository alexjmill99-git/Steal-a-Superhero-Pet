-- The physical first-person view. All parts share one lens scale, so the
-- print, foil, raised seam and fingertips stay sharp at the bottom of the dip.
local ui = script.Parent
local Niagara = require(ui.PackRevealTextures)
local C, V, U, H = CFrame.new, Vector3.new, UDim2.fromScale, Color3.fromHex
local sin, cos, pi = math.sin, math.cos, math.pi
local function A(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end
local function pose(x, y, z, a, b, c)
	return C(x, y, z) * A(a or 0, b or 0, c or 0)
end
local function sat(x)
	return math.clamp(x, 0, 1)
end
local function ramp(x, a, b)
	return sat((x - a) / (b - a))
end
local function ease(x)
	x = sat(x)
	return x * x * (3 - 2 * x)
end
local function E(t, a, b)
	return ease((t - a) / (b - a))
end
local function arc(a, b, t, v)
	return a:Lerp(b, t) + v * (4 * t * (1 - t))
end
local off = C(0, -55, -9)
local function make(class, parent, props)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

-- Real lens separation: keep the whole presentation inside a small near-focus
-- volume, well ahead of the first visible floor stud even at the lowest dip.
local optical = 0.365
local function lensFrame(cf)
	return cf + (workspace.CurrentCamera.CFrame.Position - cf.Position) * (1 - optical)
end
local function part(parent, size, color, mat, typ)
	return make(typ or "Part", parent, {
		Anchored = true,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		CastShadow = false,
		Size = size * optical,
		Color = H(color),
		Material = mat or Enum.Material.SmoothPlastic,
		CFrame = off,
	})
end
local function surface(p, face, w, h)
	return make("SurfaceGui", p, {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		CanvasSize = Vector2.new(w, h),
		LightInfluence = 0,
		Brightness = 1.15,
		AlwaysOnTop = false,
		ClipsDescendants = false,
	})
end
local function label(parent, txt, x, y, w, h, col)
	local l = make("TextLabel", parent, {
		Text = txt,
		Font = Enum.Font.GothamBlack,
		TextColor3 = H(col or "FFFFFF"),
		TextScaled = true,
		BackgroundTransparency = 1,
		Size = U(w, h),
		Position = U(x, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 12,
	})
	make("UIStroke", l, { Thickness = 3.2, Color = H("10132C"), LineJoinMode = Enum.LineJoinMode.Round })
	return l
end
local asset = game:GetService("AssetService")
-- Editable objects have no place in the Instance tree. Register each one
-- before yielding, even the scratch mesh that feeds a fixed-size copy.
-- A cancelled shot can also finish an async allocation after its owner left.
local owned = setmetatable({}, { __mode = "k" })
local function releaseAssets(parent)
	local objects = owned[parent]
	owned[parent] = false
	if objects then
		for object in objects do
			object:Destroy()
		end
	end
end
local function hold(parent, object)
	assert(object, "Pack asset allocation failed")
	local objects = owned[parent]
	if objects == false then
		object:Destroy()
		error("Pack opening closed")
	end
	if not objects then
		objects = {}
		owned[parent] = objects
		parent.Destroying:Once(function()
			releaseAssets(parent)
		end)
	end
	objects[object] = true
	return object
end
local function newMesh(parent)
	return hold(parent, asset:CreateEditableMesh())
end
local function freeze(parent, mesh)
	local ok, copy = pcall(function()
		return asset:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	if owned[parent] then
		owned[parent][mesh] = nil
		mesh:Destroy()
	end
	if not ok then
		error(copy)
	end
	return hold(parent, copy)
end
local function renderMesh(mesh, name, parent, material)
	local center = Vector3.zero
	local body = asset:CreateMeshPartAsync(Content.fromObject(mesh))
	if owned[parent] == false then
		body:Destroy()
		error("Pack opening closed")
	end
	body.Name = name
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Material = material or Enum.Material.SmoothPlastic
	body.Color = H("FFFFFF")
	body.CastShadow = false
	body.Size *= optical
	body.CFrame = off
	body.Parent = parent
	return body, C(center)
end
local function times(c, value)
	return Color3.new(math.min(1, c.R * value), math.min(1, c.G * value), math.min(1, c.B * value))
end
local function painted(mesh)
	local colors, normals, uv = {}, {}, {}
	local function vertex(point, rgb, coords)
		local id = mesh:AddVertex(point)
		colors[id] = mesh:AddColor(rgb, 1)
		normals[id] = mesh:AddNormal()
		if coords then
			uv[id] = mesh:AddUV(coords)
		end
		return id
	end
	local function face(a, b, c)
		local f = mesh:AddTriangle(a, b, c)
		mesh:SetFaceColors(f, { colors[a], colors[b], colors[c] })
		mesh:SetFaceNormals(f, { normals[a], normals[b], normals[c] })
		if uv[a] then
			mesh:SetFaceUVs(f, { uv[a], uv[b], uv[c] })
		end
	end
	return vertex, face
end
-- Set printed artwork on an inflated foil sheet. The perimeter is flatter
-- where the two layers are heat-sealed. Edge creases compress near the grip.
local function foilMesh(parent, uri, ofs)
	local mesh = newMesh(parent)
	local grid, normal, uv, paint = {}, {}, {}, {}
	local sx, sy = 34, 32
	local function tri(a, b, c)
		local f = mesh:AddTriangle(a, b, c)
		mesh:SetFaceNormals(f, { normal[a], normal[b], normal[c] })
		mesh:SetFaceUVs(f, { uv[a], uv[b], uv[c] })
		mesh:SetFaceColors(f, { paint[a], paint[b], paint[c] })
	end
	for j = 0, sy do
		local row = {}
		grid[j] = row
		for i = 0, sx do
			local u, v = i / sx, j / sy
			local x, y = (u - 0.5) * 1.925, (0.5 - v) * 2.59
			local wx = math.abs(2 * u - 1)
			local wy = math.abs(2 * v - 1)
			local hem = E(wy, 0.772, 0.98)
			local pinch = E(wx, 0.53, 0.998)
			local body = (1 - wx ^ 5) * (1 - wy ^ 8)
			local fold = sin(29 * u + 7.1 * v) * 0.54 + sin(41 * u + 13.8 * v) * 0.28 + 0.18 * sin(99 * u + 9 * v)
			local pleat = sin(64 * u + 5 * sin(v * 8 + u * 1.15))
			local z = 0.024
				+ 0.092 * body
				+ 0.013 * fold
				+ 0.018 * pleat * (pinch + hem)
				+ 0.006 * sin(143 * v) * hem
			local k = mesh:AddVertex(V(x + 0.013 * sin(v * 14.6) * pinch, y + 0.004 * cos(107 * u) * hem, z))
			local shade = 0.987 - 0.155 * pinch + 0.061 * fold + 0.059 * pleat
			paint[k] = mesh:AddColor(times(H("FFFFFF"), shade), 1)
			uv[k] = mesh:AddUV(Vector2.new((ofs.X + 0.5 + 503 * u) / 1024, (ofs.Y + 84 + 659 * v) / 752))
			normal[k] = mesh:AddNormal()
			row[i] = k
			if i > 0 and j > 0 then
				local a, b, c, d = grid[j - 1][i - 1], grid[j - 1][i], row[i - 1], k
				tri(a, c, d)
				tri(a, d, b)
			end
		end
	end
	local fixed = freeze(parent, mesh)
	local body = renderMesh(fixed, "Printed • curved foil", parent, Enum.Material.SmoothPlastic)
	body.TextureID = uri
	return body
end
local function crinkle(base, parent)
	-- A second translucent surface shares every fold with the print. The specular
	-- response is computed along the creases, independently of the base colour.
	local mesh = hold(parent, asset:CreateEditableMeshAsync(base.MeshContent, { FixedSize = true }))
	local attr = {}
	for _, id in mesh:GetFaces() do
		local set = mesh:GetFaceColors(id)
		for j, v in mesh:GetFaceVertices(id) do
			attr[v] = set[j]
		end
	end
	local nodes = {}
	for id, c in attr do
		local p = mesh:GetPosition(id)
		local x, y, z = p.X, p.Y, p.Z
		local edge = E(math.abs(x), 0.562, 0.957)
		local top = E(math.abs(y), 0.895, 1.28)
		local k = 0.5 + 0.5 * sin(x * 61.41 + y * 3.7 + 0.75 * sin(x * 10.3 + y))
		local depth = 0.72 * (z - 0.064) + 0.032 * sin(x * 50.8 + y * 4.19)
		local line = x + y * 0.267 + depth
		local a = 0.029 + 0.025 * cos(48 * x + 7 * y)
		local baseShine = edge * (0.089 + 0.164 * k) + top * 0.100 * k
		local rgb = H("FFF5C5"):Lerp(H("6AE0FF"), 0.14 + 0.23 * sin(x * 4.72 + 2 * y) ^ 2)
		mesh:SetColor(c, rgb)
		mesh:SetColorAlpha(c, 0)
		table.insert(nodes, { c, line, baseShine, 0.064 + 0.058 * k + edge * 0.193 + top * 0.165, a, 0, x, y })
	end
	local shine = renderMesh(mesh, "Foil • reflection", parent, Enum.Material.Neon)
	shine.Transparency = 0.32
	local old = 10
	return function(cf, time, u, buckle)
		shine.CFrame = lensFrame(cf * C(0, 0, 0.009))
		local glint = 1.29 * math.sin(time * 1.96 - 1.68) + 0.355 * u + 0.33 * buckle
		if math.abs(glint - old) < 0.006 then
			return
		end
		old = glint
		for _, v in nodes do
			local d = v[2] - glint
			local line = math.exp(-d * d / 0.005) * 0.98 + math.exp(-d * d / 0.07) * 0.55
			local back = d - 0.279
			local flicker = math.exp(-back * back / 0.0021) * 0.49
			local glow = math.max(
				0,
				v[3] * (0.71 + 0.29 * sin(v[7] * 4.1 + v[8] * 1.5 + time * 2.8))
					+ (line + flicker) * v[4]
					+ v[5] * 0.21
			)
			if math.abs(glow - v[6]) > 0.006 then
				mesh:SetColorAlpha(v[1], math.min(0.76, glow))
				v[6] = glow
			end
		end
	end
end
local function dusk(parent)
	local m = newMesh(parent)
	local vert, face = painted(m)
	local cols = 36
	local rows = 19
	local last
	for j = 0, rows do
		local r = {}
		for i = 0, cols do
			local u, v = i / cols, j / rows
			local x, y = 18 * (u - 0.5), 9 * (0.5 - v)
			local dx, dy = x + 4.81, y - 2.66
			x -= dx * 0.655 * math.exp(-dx * dx / 3.4)
			y -= dy * 0.632 * math.exp(-dy * dy / 2.3)
			local sunset = (x + 4.81) ^ 2 + (y - 2.66) ^ 2 * 1.24
			local wash = (x + 5.8) ^ 2 + 0.56 * (y - 1.68) ^ 2
			local blue = (x - 4.19) ^ 2 + (y - 0.94) ^ 2
			local orange = 0.755 * math.exp(-sunset / 0.221) + 0.401 * math.exp(-wash / 8.45)
			local color = H("160D37"):Lerp(H("33509E"), 0.58 * math.exp(-blue / 14))
			color = color:Lerp(H("5C294E"), 0.56 * math.exp(-wash / 25))
			color = color:Lerp(H("FF843A"), sat(orange)):Lerp(H("FFEDA5"), sat(1.43 * orange - 0.687))
			r[i] = vert(V(x, y, 0.007), color)
			if i > 0 and last then
				face(last[i - 1], r[i - 1], r[i])
				face(last[i - 1], r[i], last[i])
			end
		end
		last = r
	end
	local fixed = freeze(parent, m)
	return renderMesh(fixed, "Atmosphere • skylight", parent, Enum.Material.Neon)
end
-- Existing Unreal 5.8 pack and species bakes. Play their core and emissive
-- sheets on a plane behind the physical stack. The matte is the actual card.
-- The split, the fingers and every light on the tear use this same local
-- coordinate. The free end follows a circular bend tangent to the sealed part.
local lipY = 1.289
local function splitX(u)
	return 0.965 - 1.93 * u
end
local function foilPoint(x, u)
	local edge = splitX(u)
	local d = math.max(0, x - edge)
	local bend = 0.533 - 0.186 * E(u, 0.449, 1)
	local radius = 0.423
	local a = math.min(bend, d / radius)
	local free = math.max(0, d - radius * a)
	local run = if d > 0 then edge + radius * sin(a) + free * cos(a) else x
	local lift = radius * (1 - cos(a)) + free * sin(a)
	local z = 0.067 + 0.11 * E(d, 0, 0.442) + 0.039 * free
	return pose(run, lipY + 0.136 + lift, z, 0, -6.4 * E(d, 0, 0.62), math.deg(a))
end
local function crimp(parent, seal)
	local m = newMesh(parent)
	local columns, steps = 72, 5
	local uv, n, paint, grid, heights = {}, {}, {}, {}, {}
	local function tri(a, b, c)
		local f = m:AddTriangle(a, b, c)
		m:SetFaceUVs(f, { uv[a], uv[b], uv[c] })
		m:SetFaceNormals(f, { n[a], n[b], n[c] })
		m:SetFaceColors(f, { paint[a], paint[b], paint[c] })
	end
	for col = 0, columns do
		local x = 0.965 * (2 * col / columns - 1)
		local row = {}
		grid[col] = row
		local ys = {}
		heights[col] = ys
		local crest = 0.176 - 0.131 * (1 - math.abs((col % 4) - 2) * 0.5)
		local fray = 0.893 + 0.013 * cos(col * 2.93)
		for j = 0, steps do
			local v = crest + (fray - crest) * j / steps
			local y = (0.5 - v) * 0.359
			ys[j] = y
			local id = m:AddVertex(foilPoint(x, 0) * V(0, y, 0))
			row[j] = id
			uv[id] = m:AddUV(Vector2.new(0.006 + 0.988 * col / columns, math.clamp(v, 0.08, 0.85)))
			n[id] = m:AddNormal()
			local lit = 0.959 + 0.041 * sin(col * 2.09 + 0.4)
			paint[id] = m:AddColor(Color3.new(lit, lit, lit), 1)
			if col > 0 and j > 0 then
				local prev = grid[col - 1]
				tri(prev[j - 1], prev[j], row[j])
				tri(prev[j - 1], row[j], row[j - 1])
			end
		end
	end
	m:AddVertex(V(-1.37, -0.3, -0.318))
	m:AddVertex(V(1.37, 2.61, 0.412))
	local mesh = freeze(parent, m)
	local gold = renderMesh(mesh, "Folding heat seal", parent, Enum.Material.SmoothPlastic)
	gold.TextureID = seal or require(ui.DispatchFoil).seal
	local old = -1
	return function(cf, u, flick)
		gold.CFrame = lensFrame(cf)
		local key = u + flick
		if math.abs(old - key) < 0.0008 then
			return
		end
		old = key
		for i = 0, columns do
			local x = 0.965 * (2 * i / columns - 1)
			local p = foilPoint(x, u) * A(5 * flick * sin(4 * x), 24 * flick * cos(4 * x), 7 * flick * sin(4 * x))
			local z = flick * 0.117 * sin(4 * x) - 0.006 * cos(x * 75)
			for j = 0, steps do
				local y = heights[i][j]
				mesh:SetPosition(grid[i][j], p * V(0, y, z + 0.004 * sin(7 * j)))
			end
		end
	end
end
-- The same seal animation on clients without dynamic mesh memory.
-- Each strip holds a contiguous interval of the original foil art.
local function foldedPanels(parent, seal, key)
	local aura = require(ui.PackAura)
	local parts, waiting = {}, {}
	local count = aura.teeth
	for i = 1, count do
		local slice = part(parent, V(1.932 / count + 0.003, 0.357, 0.001), "FFFFFF")
		slice.Name = "Folding seal panel"
		slice.Transparency = 1
		local sg = surface(slice, Enum.NormalId.Back, 36, 120)
		sg.ClipsDescendants = true
		local image = make("ImageLabel", sg, {
			BackgroundTransparency = 1,
			Image = seal or require(ui.DispatchFoil).seal,
			Size = U(count, 1),
			Position = U(1 - i, 0),
		})
		if not image.IsLoaded then
			waiting[image] = aura.reserve(image, key, i)
		end
		parts[i] = slice
	end
	return function(cf, u, flick)
		for image, reserve in waiting do
			if image.IsLoaded then
				waiting[image] = nil
				reserve:Destroy()
			end
		end
		for i, p in parts do
			local x = 0.965 * (2 * (i - 0.5) / count - 1)
			-- Hinge at the torn edge. Rotating each slice about its middle
			-- opens wedge-shaped holes through the foil at the bend.
			local angle = A(0, 0, 4 * flick * sin(4 * x))
			local bent = C(0, -0.157, 0) * foilPoint(x, u) * angle * C(0, 0.157, 0)
			p.CFrame = lensFrame(cf * bent)
		end
	end
end
local function zipper(parent, reduced)
	local plate = part(parent, V(3.8, 3.8, 0.003), "FFFFFF")
	plate.Name = "Niagara • mouth"
	plate.Transparency = 1
	local surfaceArt = surface(plate, Enum.NormalId.Back, 1120, 1120)
	surfaceArt.Brightness = 1.67
	local function film(name, size, layer, mirror)
		return make("ImageLabel", surfaceArt, {
			Name = name,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Image = Niagara[name],
			ImageRectSize = Vector2.new(if mirror then -256 else 256, 256),
			ImageColor3 = H("FFDB88"),
			Position = U(0.5, 0.5),
			Size = U(size / 3.8, size / 3.8),
			ZIndex = layer,
		})
	end
	local sparks = film("TearSparks", 1.287, 4, true)
	local leak = film("SeamLeak", 2.16, 2, true)

	local flecks = film("FoilFlecks", 3.254, 6, false)
	local shine = film("FoilTension", 2.147, 1, true)
	local function frame(node, t, weight)
		if weight < 0.003 or t < 0 or t >= 1 then
			node.Visible = false
			return
		end
		node.Visible = true
		local n = math.floor(t * 16)
		local mirror = node.ImageRectSize.X < 0
		node.ImageRectOffset = Vector2.new((n % 4 + (if mirror then 1 else 0)) * 256, math.floor(n / 4) * 256)
		node.ImageTransparency = 1 - sat(weight * (if reduced then 0.5 else 1))
	end
	local prior, energy = 0, 0
	return function(cf, u, time, dt, release, live)
		if not live then
			plate.CFrame = off
			prior = 0
			energy = 0
			return
		end
		plate.CFrame = lensFrame(cf * C(0, lipY, 0.087))
		local cut = splitX(u)
		local moving = math.abs(u - prior) / math.max(dt, 0.001)
		prior = u
		energy = math.max(energy * math.exp(-dt * 12), sat(moving * 2.4))
		local age = release or 0
		local lit = (1 - E(age, 0.008, 0.142)) * E(u, 0, 0.097)
		sparks.Position = U(0.5 + cut / 3.8, 0.5)
		frame(sparks, (time * 1.94) % 1, lit * (0.41 + 0.59 * energy))
		-- The printed bake is authored from the left. Mirror the UVs so the
		-- bright end meets the right-to-left fracture rather than its reflection.
		frame(leak, math.min(0.999, u), 0.298 * lit)
		frame(shine, math.min(0.998, u), 0.089 * lit)
		if release then
			sparks.Position = U(0.5 - 0.946 / 3.8, 0.5)
			frame(sparks, (time * 1.94) % 1, 0.754 * (1 - E(age, 0.014, 0.316)))
		end
		frame(flecks, age / 0.641, if release then 0.926 * (1 - E(age, 0.332, 0.621)) else 0)
	end
end
-- One bevel shared by all the cards. Only the faces are SurfaceGuis.
-- Keeping the printed surface separate preserves its full resolution.
local function cardstock(parent, count)
	local m = newMesh(parent)
	local vertex, face = painted(m)
	local previous, first
	for j = 0, 3 do
		local ax = if j == 0 or j == 3 then 1 else -1
		local ay = if j < 2 then 1 else -1
		for sub = 0, 7 do
			local angle = pi * 0.5 * (j + sub / 7)
			local row = {}
			for r, slice in
				{
					{ -0.013, 0.003, "324065" },
					{ -0.01, 0, "BDA366" },
					{ 0.004, 0, "FFEAB2" },
					{
						0.012,
						0.005,
						"F2F8FF",
					},
				}
			do
				local radius = 0.101 - slice[2]
				row[r] = vertex(
					V(ax * 0.719 + cos(angle) * radius, ay * 1.129 + sin(angle) * radius, slice[1]),
					H(slice[3])
				)
			end
			if not first then
				first = row
			end
			if previous then
				for r = 1, 3 do
					face(previous[r], row[r], row[r + 1])
					face(previous[r], row[r + 1], previous[r + 1])
				end
			end
			previous = row
		end
	end
	for r = 1, 3 do
		face(previous[r], first[r], first[r + 1])
		face(previous[r], first[r + 1], previous[r + 1])
	end
	local fixed = freeze(parent, m)
	local base = renderMesh(fixed, "Laminated edge", parent, Enum.Material.SmoothPlastic)
	local parts = { [0] = base }
	for i = 1, count do
		local obj = base:Clone()
		obj.Parent = parent
		parts[i] = obj
	end
	local size = base.Size
	return function(i, cf, scale, thickness)
		local obj = parts[i]
		obj.Size = size * V(scale, scale, thickness or 1)
		obj.CFrame = lensFrame(cf)
	end
end
-- A pair of tapered spectral fans. The alpha falloff is baked into
-- vertex colors so there is no hard cut where they disappear.
local function diffraction(parent)
	local m = newMesh(parent)
	local colors = {}
	local function vtx(x, y, z, col, alpha)
		local id = m:AddVertex(V(x, y, z))
		colors[id] = m:AddColor(col, alpha)
		return id
	end
	local function tri(a, b, c)
		local id = m:AddTriangle(a, b, c)
		m:SetFaceColors(id, { colors[a], colors[b], colors[c] })
	end
	local inks = { "FF427D", "FF8C35", "FFDF49", "9DFF6C", "2DFEEC", "4288FF", "8A49FF", "E643FF" }
	for _, side in { -1, 1 } do
		for i, ink in inks do
			local prev
			for step = 0, 14 do
				local u = step / 14
				local width = 0.073 + 0.811 * u
				local length = 2.59 + 0.21 * sin(i * 0.947)
				local center = 0.073 + u * (0.88 + 0.243 * u)
				local bright = (1 - E(u, 0.366, 0.996)) * (0.877 + 0.101 * sin(i * 1.71))
				local tint = H(ink):Lerp(H("FFFDE8"), 0.858 * (1 - E(u, 0.053, 0.283)))
				local row = {}
				for j = 1, 3 do
					local h = (i - 4.5 + (j - 2) * 0.516) / 8
					row[j] = vtx(
						side * (0.691 + u * length),
						center + width * h,
						-0.258 + 0.032 * u,
						tint,
						bright * (if j == 2 then 0.991 else 0.713)
					)
				end
				if prev then
					for j = 1, 2 do
						if side > 0 then
							tri(prev[j], row[j], row[j + 1])
							tri(prev[j], row[j + 1], prev[j + 1])
						else
							tri(prev[j], row[j + 1], row[j])
							tri(prev[j], prev[j + 1], row[j + 1])
						end
					end
				end
				prev = row
			end
		end
	end
	m:AddVertex(V(-3.64, -1.977, -0.343))
	m:AddVertex(V(3.64, 1.977, 0.343))
	local mesh = freeze(parent, m)
	local rainbow = renderMesh(mesh, "Prismatic light", parent, Enum.Material.Neon)
	local size = rainbow.Size
	rainbow.Transparency = 1
	return function(cf, phase, power)
		if power < 0.009 then
			rainbow.Transparency = 1
			return
		end
		rainbow.Transparency = 1 - 0.858 * power
		rainbow.Size = size
			* V(
				0.278 + 0.722 * E(phase, -0.041, 0.276),
				0.222 + 0.666 * E(phase, -0.024, 0.377) + 0.336 * phase,
				1
			)
		rainbow.CFrame = lensFrame(cf)
	end
end
-- Fold the crystal around its long axis to catch a different shade on each facet.
local function gemstone(parent, inks)
	local m = newMesh(parent)
	local tail = V(-0.49, 0, 0)
	local tip = V(0.51, 0.014, 0)
	local hoop = { V(-0.089, 0.509, 0), V(-0.162, 0.052, 0.334), V(-0.075, -0.491, 0), V(-0.156, -0.044, -0.354) }
	for j = 1, 4 do
		local a, b = hoop[j], hoop[j % 4 + 1]
		for l, point in { tip, tail } do
			local p = H(inks[j + (l - 1) * 4])
			local i, k, f = m:AddVertex(point), m:AddVertex(a), m:AddVertex(b)
			local c1 = m:AddColor(p:Lerp(H("FFFFFF"), if l == 1 then 0.526 else 0.038), 1)
			local c2 = m:AddColor(p, 1)
			local c3 = m:AddColor(times(p, 0.72), 1)
			local id = m:AddTriangle(i, if l == 1 then k else f, if l == 1 then f else k)
			m:SetFaceColors(id, { c1, c2, c3 })
		end
	end
	m:AddVertex(V(-0.54, -0.533, -0.375))
	m:AddVertex(V(0.54, 0.533, 0.375))
	local mesh = freeze(parent, m)
	local base = renderMesh(mesh, "Faceted light", parent, Enum.Material.Neon)
	local pieces = { base }
	base.Transparency = 1
	for _ = 2, 10 do
		local p = base:Clone()
		p.Parent = parent
		table.insert(pieces, p)
	end
	local index, count = 0, 0
	local function use(cf, length, width, alpha)
		if length < 0.022 or width < 0.011 then
			return
		end
		index += 1
		local p = pieces[index]
		p.CFrame = lensFrame(cf)
		p.Size = V(length * 1.08, width * 1.066, 0.75 * width) * optical
		p.Transparency = alpha
	end
	local function sweep()
		for i = index + 1, count do
			pieces[i].Transparency = 1
		end
		count = index
		index = 0
	end
	return use, sweep
end
-- Inlaid, stepped armor plates drawn from the beetle's dark elytra
-- and raised gold lip. Each pair unfolds on its own offset pivot.
local function platePair(parent)
	local m = newMesh(parent)
	local point, face = painted(m)
	local spine = {
		{ -0.52, 0.049, -0.025, 0.012 },
		{ -0.379, 0.292, -0.064, 0.041 },
		{ -0.204, 0.391, -0.077, 0.061 },
		{ -0.093, 0.387, -0.036, 0.093 },
		{ 0.132, 0.331, 0.029, 0.11 },
		{ 0.251, 0.212, 0.108, 0.073 },
		{ 0.263, 0.288, 0.156, 0.069 },
		{ 0.369, 0.176, 0.241, 0.041 },
		{ 0.498, 0.016, 0.441, 0.003 },
	}
	local prev
	for n, p in spine do
		local row = {}
		local w = p[2]
		local facet = {
			{ -1, 0.21, "C98027" },
			{ -0.89, 0.47, "FFE891" },
			{ -0.768, 0.56, "673415" },
			{ -0.692, 0.61, "271229" },
			{ -0.394, 0.832, "6E312A" },
			{ -0.305, 0.969, "F8A21B" },
			{ -0.223, 1, "FFEFA3" },
			{ 0.043, 1.132, "A55418" },
			{ 0.177, 1.08, "E6982C" },
			{ 0.595, 0.795, "FFA636" },
			{ 0.692, 0.734, "753D19" },
			{ 0.846, 0.571, "FFDE61" },
			{ 1, 0.228, "FFFA99" },
		}
		for j, v in facet do
			local k = if n == 1 then 0.539 elseif n == 8 then 1.117 elseif n == 9 then 1.66 else 1
			local ink = H(v[3]):Lerp(H("FFF4BB"), E(n, 7, 9) * 0.826)
			row[j] = point(V(p[1], p[3] + w * v[1], p[4] * v[2]), times(ink, k))
			if prev and j > 1 then
				face(prev[j - 1], row[j - 1], row[j])
				face(prev[j - 1], row[j], prev[j])
			end
		end
		prev = row
	end
	m:AddVertex(V(-0.53, -0.55, -0.14))
	m:AddVertex(V(0.53, 0.55, 0.14))
	local mesh = freeze(parent, m)
	local base = renderMesh(mesh, "Inlaid carapace", parent, Enum.Material.Neon)
	local parts = { base }
	for _ = 2, 10 do
		local p = base:Clone()
		p.Parent = parent
		table.insert(parts, p)
	end
	for _, p in parts do
		p.Transparency = 1
	end
	local function place(center, side, j, length, width, alpha)
		local p = parts[j + (if side == 1 then 5 else 0)]
		p.CFrame = lensFrame(center)
		p.Size = V(1.06 * length, 1.1 * width, 0.28 * length) * optical
		p.Transparency = alpha
	end
	local function endFrame()
		for _, p in parts do
			p.Transparency = 1
		end
	end
	return place, endFrame
end

return {
	A = A,
	pose = pose,
	sat = sat,
	ramp = ramp,
	ease = ease,
	E = E,
	arc = arc,
	off = off,
	make = make,
	optical = optical,
	lensFrame = lensFrame,
	part = part,
	surface = surface,
	label = label,
	release = releaseAssets,
	foilMesh = foilMesh,
	crinkle = crinkle,
	dusk = dusk,
	lipY = lipY,
	splitX = splitX,
	foilPoint = foilPoint,
	crimp = crimp,
	foldedPanels = foldedPanels,
	zipper = zipper,
	cardstock = cardstock,
	diffraction = diffraction,
	gemstone = gemstone,
	platePair = platePair,
}
