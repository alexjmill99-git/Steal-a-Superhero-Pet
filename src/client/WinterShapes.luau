-- Client-local faceted fir skirts and folded stars.
local AssetService = game:GetService("AssetService")
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local tau = 2 * pi
local templates = {}
local function generate(name, shape)
	local mesh = AssetService:CreateEditableMesh()
	if not mesh then
		return false
	end
	local low, high = V(100, 100, 100), V(-100, -100, -100)
	local function vertex(v)
		low, high = low:Min(v), high:Max(v)
		return mesh:AddVertex(v)
	end
	local function triangle(a, b, c)
		local face = mesh:AddTriangle(a, b, c)
		local n = mesh:AddNormal()
		mesh:SetFaceNormals(face, { n, n, n })
	end
	shape(vertex, triangle)
	local mid = (low + high) * 0.5
	for _, id in mesh:GetVertices() do
		mesh:SetPosition(id, mesh:GetPosition(id) - mid)
	end
	-- Static scenery needs no resizable vertex buffers. Keep room for the
	-- player's hand rig and wrapper even while the whole hub is visible.
	local fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	mesh:Destroy()
	if not fixed then
		return false
	end
	local part =
		AssetService:CreateMeshPartAsync(Content.fromObject(fixed), { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.DoubleSided = true
	templates[name] = { part = part, source = fixed, mid = (low + high) / 2, size = high - low }
	return true
end
local function fir(snow)
	return function(vertex, triangle)
		local rings = {}
		local count = 32
		for k, level in
			(if snow
				then { { 0.88, 0.22 }, { 0.74, 0.39 }, { 0.42, 0.71 }, { 0.03, 1.025 } }
				else { { 0.73, 0.03 }, { 1, 0.09 }, { 0.75, 0.34 }, { 0.42, 0.67 }, { 0.02, 1 } })
		do
			local row = {}
			for i = 1, count do
				local a = (i - 1) * tau / count
				local t = level[2]
				local point = if i % 2 == 0 then 1 else -1
				local wobble = math.sin(5 * a + 0.71) * 0.026 + math.sin(3 * a) * 0.014
				local radius = level[1] * (1 + point * 0.105 * (1 - t) + wobble)
				local y = t - (1 - t) * (point * 0.07 + wobble * 2)
				if snow and k == 1 then
					y += math.sin(a * 7) * 0.043
				end
				row[i] = vertex(V(radius * math.sin(a), y, radius * math.cos(a)))
			end
			local prev = rings[k - 1]
			if prev then
				for i = 1, count do
					local j = i % count + 1
					triangle(prev[i], prev[j], row[i])
					triangle(row[i], prev[j], row[j])
				end
			end
			rings[k] = row
		end
		local apex = vertex(V(0, 1.05, 0))
		local bottom = vertex(V(0, 0.16, 0))
		for i = 1, count do
			local j = i % count + 1
			triangle(rings[#rings][i], rings[#rings][j], apex)
			if not snow then
				triangle(rings[1][j], rings[1][i], bottom)
			end
		end
	end
end
local function star(vertex, triangle)
	local front, back = vertex(V(0, 0, 0.34)), vertex(V(0, 0, -0.34))
	local row = {}
	for i = 1, 10 do
		local r = if i % 2 == 1 then 1 else 0.49
		local a = (i - 1) * pi / 5
		row[i] = vertex(V(math.sin(a) * r, math.cos(a) * r, 0))
	end
	for i = 1, 10 do
		local j = i % 10 + 1
		triangle(front, row[j], row[i])
		triangle(back, row[i], row[j])
	end
end
return function(part)
	-- A device can exhaust its mesh budget while the hub is already loaded.
	for _, row in { { "Fir", fir(false) }, { "Mantle", fir(true) }, { "Star", star } } do
		local ok, built = pcall(generate, row[1], row[2])
		if not ok or not built then
			break
		end
	end
	return function(name, frame, size, color, parent)
		local t = templates[name]
		if t then
			return part(parent, name, frame * C(t.mid * size), size * t.size, color, nil, t.part:Clone())
		end
		-- Low-memory alternative built from rim-to-tip wedge pairs.
		if name == "Star" then
			-- Split each kite along its two diagonals. All twenty wedges share the
			-- same light state and match the point and valley radii of the mesh.
			local pieces = {}
			local low = size.Y * 0.49 * math.cos(pi / 5)
			local half = size.X * 0.49 * math.sin(pi / 5)
			for i = 0, 4 do
				local axis = frame * A(0, 0, i * tau / 5)
				for _, side in { -1, 1 } do
					for _, dy in { -low, size.Y - low } do
						local y = V(side, 0, 0)
						local z = V(0, -math.sign(dy), 0)
						local center = V(side * half / 2, low + dy / 2, 0)
						local pose = axis * CFrame.fromMatrix(center, y:Cross(z), y, z)
						local dims = V(0.16 * size.Z, half, math.abs(dy))
						table.insert(pieces, part(parent, name, pose, dims, color, nil, Instance.new("WedgePart")))
					end
				end
			end
			return pieces
		end
		local snow = name == "Mantle"
		for i = 0, 11 do
			local f = frame * A(0, i * tau / 12, 0)
			local y = if snow then 0.27 else 0.06
			local r = if snow then 0.86 else 1
			part(
				parent,
				name,
				f * C(0, size.Y * (1 + y) / 2, -size.Z * r * 0.5),
				size * V(0.53, 1 - y, r),
				color,
				nil,
				Instance.new("WedgePart")
			)
		end
	end
end
