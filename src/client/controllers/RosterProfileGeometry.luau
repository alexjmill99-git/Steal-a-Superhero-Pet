-- A physical vocabulary for authored cast scores, backed by the same part pool
-- as the first ten pets. Each action selects its own body and motion.
return function(g)
	local up = Vector3.yAxis
	local twoPi = 2 * math.pi
	local tauUnit = math.pi / 2
	local sin, cos, abs = math.sin, math.cos, math.abs
	local block, wedge, sphere, beam = g.block, g.wedge, g.sphere, g.beam
	local orient, lerp, smooth = g.orient, g.lerp, g.smooth
	local neon, glass, metal = Enum.Material.Neon, Enum.Material.Glass, Enum.Material.Metal
	local shapes = {}

	local function point(frame, x, y, z)
		return frame:PointToWorldSpace(Vector3.new(x, y, z))
	end

	local function edge(c, name, a, b, thickness, alpha)
		beam(c, name, a, b, thickness, thickness, c.ink.light, alpha or 0.09, neon)
	end

	local function path(c, name, f, points, weight, color, alpha, material)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			beam(c, name, point(f, a.X, a.Y, a.Z), point(f, b.X, b.Y, b.Z), weight, weight, color, alpha, material)
		end
	end

	local function elbow(c, name, f, w, h, d, outer, flat, alpha)
		local n = if c.reduced then 4 else 6
		local prev
		for i = 0, n do
			local a = lerp(-tauUnit, tauUnit, i / n)
			local x, y = w * 0.5 * sin(a), (flat and 0 or h * cos(a))
			local p = point(f, x, y, d * cos(a) * 0.45 * outer)
			if prev then
				if flat then
					beam(c, name, prev, p, 0.30, h, c.ink.body, alpha or 0.13, glass)
				else
					beam(c, name .. " Spine", prev, p, 0.24, 0.21, c.ink.dark, alpha or 0.15)
					edge(c, name .. " Lip", prev + up * 0.07, p + up * 0.07, 0.10, 0.13)
				end
			end
			prev = p
		end
	end

	local function ring(c, name, f, w, h, d, fraction, shape)
		local n = if c.reduced then 6 else 9
		local last
		for i = 0, n do
			local a = twoPi * i / n * fraction
			local p = point(f, w * 0.48 * sin(a), h * (cos(a) * 0.47 + 0.49), d * sin(a) * 0.48)
			if last then
				beam(c, name, last, p, shape or 0.18, shape or 0.18, c.ink.light, 0.12, neon)
			end
			last = p
		end
	end

	function shapes.Arc(c, name, f, w, h, d, index)
		elbow(c, name, f, w, h, d, 0.62 + index * 0.04, false, 0.07)
	end

	function shapes.Bell(c, name, f, w, h, d)
		local body = f * CFrame.new(0, h * 0.54, 0) * CFrame.Angles(0, 0, 0.28)
		wedge(c, name .. " Hollow Flare", body, Vector3.new(w * 0.85, h, d), c.ink.dark, 0.24, metal)
		elbow(c, name .. " Resonator Rim", f, w, h * 0.24, d, 0.88, false, 0.20)
	end

	function shapes.Dome(c, name, f, w, h, d)
		elbow(c, name .. " Span", f, w, h, d, 1, false)
		elbow(c, name .. " Offset Arch", f * CFrame.Angles(0, 0.91, 0), w * 0.81, h * 0.81, d * 0.77, -1, false, 0.29)
	end

	function shapes.Door(c, name, f, w, h, d, index)
		local turn = if index % 2 == 0 then 0.32 else -0.32
		local face = f * CFrame.Angles(0, turn, 0)
		block(
			c,
			name .. " Hinged Panel",
			face * CFrame.new(0, h * 0.53, 0),
			Vector3.new(w * 0.88, h, d * 0.31),
			c.ink.dark,
			0.14,
			metal
		)
		edge(c, name .. " Hinge", point(face, -w * 0.39, 0.02, -d * 0.19), point(face, -w * 0.39, h, -d * 0.19), 0.15)
	end

	function shapes.Double(c, name, f, w, h, d, index)
		local right = if index % 2 == 0 then 1 else -1
		wedge(
			c,
			name .. " Offset Body",
			f * CFrame.new(0, h * 0.42, -d * 0.24) * CFrame.Angles(0, 0.19 * right, 0.16),
			Vector3.new(w * 0.76, h * 0.84, d * 0.90),
			c.ink.dark,
			0.40,
			glass
		)
		block(
			c,
			name .. " Floating Head",
			f * CFrame.new(right * w * 0.21, h * 1.02, -d * 0.45),
			Vector3.new(w * 0.41, h * 0.40, d * 0.36),
			c.ink.body,
			0.35,
			glass
		)
		edge(
			c,
			name .. " Paw Stroke",
			point(f, -right * w * 0.42, h * 0.41, d * 0.18),
			point(f, right * w * 0.69, h * 0.28, -d * 0.61),
			0.14
		)
	end

	function shapes.Droplet(c, name, f, w, h, d)
		sphere(
			c,
			name .. " Swollen Drop",
			f * CFrame.new(0, h * 0.64, 0),
			Vector3.new(w * 0.92, h * 1.29, d * 0.99),
			c.ink.body,
			0.37,
			glass
		)
		edge(c, name .. " Meniscus", point(f, -w * 0.32, h * 0.14, -d * 0.30), point(f, w * 0.34, h * 0.14, -d * 0.30), 0.13, 0.22)
	end

	function shapes.Facet(c, name, f, w, h, d, i)
		local tilt = if i % 2 == 0 then 0.47 else -0.47
		local f2 = f * CFrame.new(0, h * 0.51, 0) * CFrame.Angles(0, tilt, 0.28)
		wedge(c, name .. " Refractive Plane", f2, Vector3.new(w, h, d), c.ink.body, 0.21, glass)
		edge(c, name .. " Refracted Tip", point(f2, -w * 0.44, -h * 0.45, d * 0.41), point(f2, w * 0.46, h * 0.42, -d * 0.40), 0.10)
	end

	function shapes.Floe(c, name, f, w, h, d)
		block(c, name .. " Floating Shelf", f * CFrame.new(0, h * 0.34, 0), Vector3.new(w, h * 0.64, d), c.ink.dark, 0.14, glass)
		wedge(
			c,
			name .. " Pale Shelf Lip",
			f * CFrame.new(0.11, h * 0.66, -d * 0.21),
			Vector3.new(w * 0.91, h * 0.52, d * 0.67),
			c.ink.body,
			0.16,
			glass
		)
		edge(
			c,
			name .. " Shelf Lamination",
			point(f, -w * 0.47, h * 0.54, -d * 0.49),
			point(f, w * 0.45, h * 0.54, -d * 0.43),
			0.15
		)
	end

	function shapes.Foil(c, name, f, w, h, d, i)
		g.blade(c, name .. " Tensioned Airfoil", f * CFrame.new(0, h * 0.35, 0), d, w, h, if i % 2 == 0 then 0.22 else -0.22)
	end

	function shapes.Fold(c, name, f, w, h, d)
		g.fold(c, name .. " Displaced Aperture", f * CFrame.new(0, h * 0.48, 0), w, h, d, 0.09)
	end

	function shapes.Fragment(c, name, f, w, h, d, i)
		local skew = if i % 2 == 0 then 0.39 else -0.30
		wedge(
			c,
			name .. " Fracture Chip",
			f * CFrame.new(0, h * 0.48, 0) * CFrame.Angles(0.19, skew, skew),
			Vector3.new(w * 0.50, h, d * 0.86),
			c.ink.body,
			0.14,
			glass
		)
		edge(c, name .. " Cleaved Edge", point(f, -w * 0.21, 0.03, -d * 0.35), point(f, w * 0.09, h * 0.97, d * 0.28), 0.11)
	end

	function shapes.Horizon(c, name, f, w, h, d)
		wedge(c, name .. " Low Bank", f * CFrame.new(0, h * 0.25, 0), Vector3.new(w, h * 0.57, d), c.ink.dark, 0.16)
		edge(c, name .. " Bright Horizon", point(f, -w * 0.49, h * 0.58, -d * 0.31), point(f, w * 0.49, h * 0.58, -d * 0.31), 0.16)
	end

	function shapes.Lattice(c, name, f, w, h, d)
		for i = 0, 2 do
			local y = h * i * 0.46
			edge(c, name .. " Lattice Rib", point(f, -w * 0.48, y, d * 0.36), point(f, w * 0.48, y, -d * 0.36), 0.11)
		end
		beam(
			c,
			name .. " Dark Crossing",
			point(f, -w * 0.44, 0, -d * 0.35),
			point(f, w * 0.45, h, d * 0.38),
			0.22,
			0.15,
			c.ink.dark,
			0.07
		)
	end

	function shapes.Ledge(c, name, f, w, h, d)
		block(c, name .. " Broad Terrace", f * CFrame.new(0, h * 0.26, 0), Vector3.new(w, h * 0.52, d), c.ink.dark, 0.07)
		block(
			c,
			name .. " Step Fragment",
			f * CFrame.new(-w * 0.08, h * 0.67, -d * 0.14),
			Vector3.new(w * 0.64, h * 0.39, d * 0.60),
			c.ink.body,
			0.10
		)
		edge(
			c,
			name .. " Raised Stress Mark",
			point(f, -w * 0.48, h * 0.48, -d * 0.51),
			point(f, w * 0.44, h * 0.44, -d * 0.48),
			0.11
		)
	end

	function shapes.Lens(c, name, f, w, h, d)
		g.lens(c, name .. " Focused Disc", f * CFrame.new(0, h * 0.53, 0), w, h, d * 0.58, 0.49)
	end

	function shapes.Lobe(c, name, f, w, h, d)
		elbow(c, name .. " Scalloped Face", f, w, h, d, -1, true)
		elbow(c, name .. " Crest Wake", f * CFrame.new(0, h * 0.54, -d * 0.27), w * 0.96, h * 0.21, d, 1, false, 0.14)
	end

	function shapes.Mast(c, name, f, w, h, d, i)
		local tilt = if i % 2 == 0 then 0.16 else -0.16
		local center = f * CFrame.new(0, h * 0.50, 0) * CFrame.Angles(0.19, 0, tilt)
		wedge(c, name .. " Rising Mast", center, Vector3.new(w * 0.39, h, d * 0.42), c.ink.dark, 0.18, metal)
		edge(c, name .. " Mast Feed", point(f, -w * 0.42, 0.09, -d * 0.17), point(f, w * 0.19, h * 0.98, 0), 0.12)
	end

	function shapes.Node(c, name, f, w, h, d)
		sphere(
			c,
			name .. " Charged Node",
			f * CFrame.new(0, h * 0.46, 0),
			Vector3.new(w * 0.51, h * 0.81, d * 0.66),
			c.ink.body,
			0.31,
			glass
		)
		edge(c, name .. " Node Axis", point(f, 0, h * 0.02, -d * 0.40), point(f, 0, h * 0.94, d * 0.31), 0.12, 0.07)
	end

	function shapes.Prism(c, name, f, w, h, d, i)
		local f2 = f * CFrame.new(0, h * 0.49, 0)
		wedge(c, name .. " Prism Base", f2, Vector3.new(w, h, d), c.ink.dark, 0.15, glass)
		wedge(
			c,
			name .. " Split Prism Face",
			f2 * CFrame.Angles(0.38, 0.23, (i % 3 - 1) * 0.42),
			Vector3.new(w * 0.65, h * 0.88, d * 0.88),
			c.ink.body,
			0.19,
			glass
		)
		edge(c, name .. " Prism Refraction", point(f, -w * 0.42, 0.12, d * 0.28), point(f, w * 0.36, h * 0.93, -d * 0.40), 0.14)
	end

	function shapes.Radiance(c, name, f, w, h, d)
		wedge(
			c,
			name .. " Radiant Plane",
			f * CFrame.new(0, h * 0.47, 0),
			Vector3.new(w * 0.95, h, d * 0.85),
			c.ink.body,
			0.33,
			glass
		)
		edge(c, name .. " Exposure Stroke", point(f, -w * 0.47, h * 0.75, d * 0.22), point(f, w * 0.47, h * 0.84, -d * 0.36), 0.19)
	end

	function shapes.Ribbon(c, name, f, w, h, d, i)
		local sign = if i % 2 == 0 then 1 else -1
		path(c, name .. " Stretched Ribbon", f, {
			Vector3.new(-w * 0.46, h * 0.28, d * 0.44),
			Vector3.new(-w * 0.23, h * 0.87, d * 0.07 * sign),
			Vector3.new(w * 0.18, h * 0.61, -d * 0.16),
			Vector3.new(w * 0.47, h * 0.28, -d * 0.44),
		}, 0.33, c.ink.body, 0.13, glass)
		edge(
			c,
			name .. " Ribbon Tension Edge",
			point(f, -w * 0.23, h * 0.93, d * 0.07 * sign),
			point(f, w * 0.40, h * 0.42, -d * 0.35),
			0.12,
			0.10
		)
	end

	function shapes.Ridge(c, name, f, w, h, d)
		wedge(c, name .. " Raised Ground Stratum", f * CFrame.new(0, h * 0.47, 0), Vector3.new(w * 0.95, h, d), c.ink.dark, 0.10)
		edge(c, name .. " Ridge Grain", point(f, -w * 0.45, h * 0.87, d * 0.48), point(f, w * 0.43, h * 0.87, d * 0.49), 0.13, 0.19)
	end

	function shapes.Ring(c, name, f, w, h, d, i)
		local cf = f * CFrame.Angles(0.24 * (i % 3), 0.39, 0.29)
		ring(c, name .. " Rotating Plane", cf, w, h, d, 0.96, 0.14)
		ring(c, name .. " Fine Rim", cf * CFrame.new(0, 0.05, 0.22), w * 0.88, h * 0.91, d, 0.70, 0.075)
	end

	function shapes.Shade(c, name, f, w, h, d)
		wedge(c, name .. " Solid Shadow Fold", f * CFrame.new(0, h * 0.50, 0), Vector3.new(w, h, d), c.ink.dark, 0.29)
		elbow(c, name .. " Penumbra", f * CFrame.new(0, 0, d * 0.21), w, h * 0.40, d, -0.78, false, 0.36)
	end

	function shapes.Slab(c, name, f, w, h, d)
		g.braced(c, name .. " Weighted Plate", f * CFrame.new(0, h * 0.45, 0), w, h, d)
	end

	function shapes.Spindle(c, name, f, w, h, d, i)
		local rotate = c.age * (2.4 + i * 0.23)
		local base = f * CFrame.new(0, h * 0.51, 0) * CFrame.Angles(rotate, 0, tauUnit)
		ring(c, name .. " Spindle Rim", base, h * 1.06, d * 0.79, w * 0.36, 1, 0.16)
		wedge(
			c,
			name .. " Axial Blade",
			f * CFrame.new(0, h * 0.45, 0) * CFrame.Angles(rotate, 0, 0),
			Vector3.new(w * 0.69, h * 0.75, d),
			c.ink.body,
			0.22,
			glass
		)
	end

	function shapes.Stalk(c, name, f, w, h, d, i)
		local lean = if i % 2 == 0 then 0.40 else -0.36
		local a = point(f, -w * lean * 0.32, 0.12, d * 0.23)
		local b = point(f, w * lean, h * 0.96, -d * 0.36)
		beam(c, name .. " Rising Stem", a, b, 0.22, 0.19, c.ink.body, 0.06)
		wedge(
			c,
			name .. " Bent Seed Head",
			orient(b, b - a) * CFrame.Angles(0.65, 0.20, lean),
			Vector3.new(w * 0.53, h * 0.37, d * 0.52),
			c.ink.light,
			0.18
		)
	end

	function shapes.Tether(c, name, f, w, h, d, i)
		local side = if i % 2 == 0 then 1 else -1
		path(c, name .. " Tension Route", f, {
			Vector3.new(-w * 0.45, 0.05, d * 0.44),
			Vector3.new(-w * 0.28, h * 0.92, -d * 0.25 * side),
			Vector3.new(w * 0.22, h * 0.32, d * 0.21 * side),
			Vector3.new(w * 0.45, 0.17, -d * 0.43),
		}, 0.17, c.ink.light, 0.11, neon)
	end

	function shapes.Trace(c, name, f, w, h, d, i)
		local cf = f * CFrame.new(if i % 2 == 0 then w * 0.12 else -w * 0.12, h * 0.14, 0)
		block(c, name .. " Stamped Trace", cf, Vector3.new(w * 0.68, math.min(0.43, h), d * 0.71), c.ink.dark, 0.29)
		for j = -1, 1 do
			edge(
				c,
				name .. " Stamping Pad",
				point(cf, w * j * 0.19, 0.27, -d * 0.25),
				point(cf, w * j * 0.22, 0.21, -d * 0.50),
				0.18,
				0.15
			)
		end
	end

	function shapes.Trellis(c, name, f, w, h, d, i)
		local turn = if i % 2 == 0 then 1 else -1
		g.wire(c, name .. " Conducting Teeth", f * CFrame.Angles(0.12, turn * 0.13, 0), w, h * 0.42, d * 0.87, d * 0.17, 4)
		beam(
			c,
			name .. " Binding Bar",
			point(f, -w * 0.47, h * 0.20, -d * 0.33),
			point(f, w * 0.45, h * 0.18, d * 0.28),
			0.20,
			0.20,
			c.ink.dark,
			0.14,
			metal
		)
	end

	function shapes.Veil(c, name, f, w, h, d, i)
		local side = if i % 2 == 0 then 1 else -1
		local frame = f * CFrame.new(0, h * 0.53, 0) * CFrame.Angles(side * 0.28, 0.15, side * 0.19)
		block(c, name .. " Curtain Fold", frame, Vector3.new(w * 0.83, h, d * 0.34), c.ink.dark, 0.42, glass)
		edge(
			c,
			name .. " Falling Seam",
			point(frame, -w * 0.38, h * 0.48, -d * 0.19),
			point(frame, w * 0.22, -h * 0.47, -d * 0.19),
			0.105,
			0.20
		)
	end

	function shapes.Vortex(c, name, f, w, h, d, i)
		local sign = if i % 2 == 0 then 1 else -1
		local prev
		for j = 0, 7 do
			local u = j / 7
			local a = u * twoPi * sign + c.age * 2.7 * sign
			local p = point(f, cos(a) * w * (0.11 + 0.36 * u), h * u, sin(a) * d * (0.17 + 0.31 * u))
			if prev then
				beam(c, name .. " Corkscrew Spine", prev, p, 0.25, 0.19, c.ink.dark, 0.12)
				edge(c, name .. " Vortex Lip", prev + up * 0.09, p + up * 0.09, 0.09)
			end
			prev = p
		end
	end

	function shapes.Wake(c, name, f, w, h, d)
		g.blade(c, name .. " Peeling Wake", f * CFrame.new(0, h * 0.35, 0) * CFrame.Angles(0.08, 0, 0.27), d, w * 0.61, h, -0.31)
		edge(c, name .. " Narrow Air Wake", point(f, -w * 0.21, h * 0.21, d * 0.52), point(f, w * 0.24, h * 0.48, -d * 0.48), 0.10)
	end

	function shapes.Wall(c, name, f, w, h, d)
		block(
			c,
			name .. " Dense Wall",
			f * CFrame.new(0, h * 0.48, 0),
			Vector3.new(w * 0.94, h * 0.76, d * 0.51),
			c.ink.dark,
			0.29,
			glass
		)
		wedge(
			c,
			name .. " Rolling Wall Crown",
			f * CFrame.new(0, h * 0.94, -d * 0.16),
			Vector3.new(w * 0.92, h * 0.58, d * 0.66),
			c.ink.body,
			0.29,
			glass
		)
		edge(
			c,
			name .. " Wall Leading Front",
			point(f, -w * 0.47, h * 0.85, -d * 0.30),
			point(f, w * 0.47, h * 0.85, -d * 0.30),
			0.14
		)
	end

	-- The motion envelope is sampled against server time. Angles, elevation
	-- and shape flex change within the footprint; the damage head itself uses
	-- the exact server centre or lane sweep.
	local motion = {}

	function motion.Blink(m, t, v)
		local hit = math.exp(-((t - 0.62 - v * 0.11) * 11) ^ 2)
		m.high, m.height, m.alpha = v * 0.21, 0.45 + 1.06 * hit, (1 - hit) * 0.48
	end

	function motion.Bloom(m, t, v)
		m.radial, m.height = 0.22 + smooth(t) * 0.69, 0.30 + smooth(t) * 0.76
		m.pitch, m.high = -0.73 * (1 - t), sin(t * math.pi) * (0.30 + 0.11 * v)
	end

	function motion.Converge(m, t, v)
		local sign = if v >= 0 then 1 else -1
		m.slide, m.turn = sign * (1 - t) * 0.54, sign * (1 - t) * 0.55
		m.radial, m.roll = lerp(0.96, 0.33, t), sign * lerp(0.41, -0.34, t)
	end

	function motion.Cross(m, t, v)
		local sign = if v >= 0 then 1 else -1
		m.high, m.yaw = (1 + sign) * 0.21 + sin(t * math.pi) * 0.22, sign * 0.66 * (1 - t * 1.6)
		m.slide, m.turn = sin(t * math.pi) * sign * 0.45, t * sign * 0.76
	end

	function motion.Drop(m, t, v)
		m.high = math.max(0.04, (1 - smooth(t * 1.60)) * (1.26 + (1 + v) * 0.33))
		m.pitch, m.height = lerp(-0.75, 0.25, t), lerp(1.25, 0.63, t)
	end

	function motion.Echo(m, t, v)
		local sign = if v >= 0 then 1 else -1
		local echo = sin(t * twoPi - sign * 0.70)
		m.high, m.slide, m.roll = 0.29 + echo * 0.24 + sign * 0.19, sign * 0.20 * echo, sign * echo * 0.43
		m.radial, m.depth = 0.57 + 0.18 * echo, 1 + echo * 0.30
	end

	function motion.Fracture(m, t, v)
		local opened = smooth((t - 0.31) / 0.56)
		m.radial, m.roll = 0.54 + opened * 0.30, opened * v * 1.34
		m.depth, m.high = 1.07 - opened * 0.55, sin(opened * math.pi) * (0.39 + 0.19 * abs(v))
	end

	function motion.Inward(m, t, v)
		m.radial = lerp(0.96, 0.12, smooth(t))
		m.slide, m.pitch = -v * t * 0.31, 0.59 * t
		m.turn, m.height = 0.32 * t * -v, 0.70 + (1 - t) * 0.55
	end

	function motion.Launch(m, t, v)
		m.radial, m.high = 0.67 + t * 0.24, (1 - t) * (0.12 + 0.14 * (1 - abs(v)))
		m.pitch, m.breadth, m.depth = -0.28 + t * 0.34, 0.87 + t * 0.13, 0.80 + t * 0.21
	end

	function motion.Layer(m, t, v, i)
		local phase = math.clamp(t * 1.55 - (i % 3) * 0.27, 0, 1)
		m.high, m.radial = (1 - phase) * (0.74 + (i % 3) * 0.34), 0.50 + 0.39 * phase
		m.height, m.yaw = 0.69 + i % 3 * 0.18, v * 0.27 + phase * 0.22
	end

	function motion.Leap(m, t, v)
		local jump = abs(sin(t * (math.pi + abs(v) * 0.7)))
		m.high, m.pitch, m.radial = jump * 0.92, 0.78 * cos(t * math.pi), 0.49 + t * 0.45
		m.roll = v * 0.42 * jump
	end

	function motion.Occlude(m, t, v, i)
		local shut = sin(t * math.pi)
		m.radial, m.yaw, m.high = lerp(0.89, 0.43, shut), v * 0.69 * shut, 0.35 + shut * (0.47 + i % 3 * 0.13)
		m.pitch, m.height = tauUnit * (1 - shut) * (0.34 + 0.19 * abs(v)), 0.80 + shut * 0.29
	end

	function motion.Oppose(m, t, v)
		local sign = if v >= 0 then 1 else -1
		m.slide, m.turn, m.radial = sign * lerp(0.56, -0.32, t), sign * lerp(0.72, -0.43, t), 0.70 + t * 0.19
		m.roll, m.high = sign * lerp(-0.45, 0.37, t), (sign + 1) * 0.22
	end

	function motion.Orbit(m, t, v, i)
		local spin = t * twoPi * (0.48 + (i % 2) * 0.16)
		m.turn, m.slide, m.yaw = spin, sin(spin + v * twoPi) * 0.30, tauUnit - spin * 0.25
		m.radial, m.high, m.roll = 0.48 + i % 3 * 0.17, 0.32 + cos(spin + v * math.pi) * 0.23, sin(spin) * 0.60
	end

	function motion.Outward(m, t, v)
		m.radial, m.depth, m.height = 0.30 + smooth(t) * 0.64, 0.75 + t * 0.38, 0.60 + t * 0.42
		m.pitch, m.yaw = -0.55 + 0.82 * t, v * 0.44
	end

	function motion.Pause(m, t, v)
		local press = smooth((t - 0.49) / 0.31)
		m.high, m.radial, m.pitch = (1 - press) * (0.67 + v * 0.24), 0.66 + press * 0.25, 0.72 - press * 0.98
		m.breadth = 0.63 + press * 0.37
	end

	function motion.Peel(m, t, v)
		local peel = smooth((t + v * 0.24 - 0.08) / 0.87)
		m.high, m.pitch, m.depth = sin(peel * math.pi) * 0.83, -1.10 * peel, 0.93 + 0.25 * peel
		m.slide, m.roll = v * peel * 0.34, v * peel * 0.64
	end

	function motion.Pitch(m, t, v)
		local click = smooth(t) * twoPi * 0.63
		m.pitch, m.high, m.radial = click * 0.72, 0.27 + sin(click) * 0.23, 0.77 + 0.13 * sin(click)
		m.turn, m.yaw = v * 0.14 + click * 0.13, v * 0.52
	end

	function motion.Pluck(m, t, v)
		local response = sin(t * twoPi * 1.4 + v * 2.51) * (1 - t * 0.76)
		m.height, m.high, m.roll = 0.80 + response * 0.21, 0.19 + response * 0.14, response * 0.44
		m.radial, m.breadth = 0.75 + response * 0.16, 0.72 + response * 0.24
	end

	function motion.Rake(m, t, v)
		m.yaw, m.turn = lerp(-0.69, 0.60, smooth(t)) + 0.19 * v, v * t * 0.40
		m.radial, m.roll, m.high = 0.52 + t * 0.40, -0.48 + t * 0.50, 0.29 * (1 - abs(v))
	end

	function motion.Rebound(m, t, v)
		local fall = 1 - abs(1 - 2 * t)
		m.radial, m.high, m.height = 0.47 + 0.44 * smooth(t), fall * (0.65 + v * 0.22), 0.67 + fall * 0.66
		m.pitch, m.roll = cos(t * twoPi) * 0.79, v * 0.44
	end

	function motion.Return(m, t, v)
		m.radial, m.pitch, m.yaw = 0.95 - 0.62 * smooth(t), -0.52 + t * 0.94, v * 0.61
		m.high, m.depth = sin(t * math.pi) * 0.34, 1.19 - t * 0.43
	end

	function motion.Rise(m, t, v)
		local raised = smooth(t + v * 0.14)
		m.high, m.height, m.pitch = raised * (0.53 + 0.27 * v), 0.26 + raised * 0.93, -0.73 * (1 - raised)
		m.radial = 0.67 + raised * 0.21
	end

	function motion.Roll(m, t, v)
		local spin = t * twoPi + v * 0.57
		m.pitch, m.high, m.depth, m.radial = spin, 0.22 + abs(sin(spin)) * 0.50, 0.86 + cos(spin) * 0.23, 0.65 + t * 0.21
	end

	function motion.Scatter(m, t, v, i)
		local rise = sin(t * math.pi) * (0.25 + (i % 4) * 0.22)
		m.radial, m.high, m.roll = 0.24 + (i % 3) * 0.20 + t * 0.13, 0.35 + rise, sin(i * 2.4) * t
		m.turn, m.height = i * 0.51 * t, 0.60 + (i % 4) * 0.14
	end

	function motion.Shutter(m, t, v)
		local open = smooth((t + 0.14 * v) * 1.33)
		m.yaw, m.roll, m.pitch = tauUnit * (1 - open) * (if v >= 0 then 1 else -1), v * 0.30, open * 0.35
		m.breadth, m.radial = 0.34 + open * 0.66, 0.77 + open * 0.14
	end

	function motion.Stagger(m, t, v, i)
		local offset = smooth(t * 1.66 - (i % 4) * 0.20)
		m.high, m.depth, m.radial = sin(offset * math.pi) * 0.62, 0.65 + offset * 0.61, 0.49 + offset * 0.40
		m.yaw, m.alpha = v * (0.38 - offset * 0.30), (1 - offset) * 0.29
	end

	function motion.Stretch(m, t, v)
		m.depth, m.breadth, m.height = 0.51 + smooth(t) * 0.90, 0.65 + t * 0.31, 1.26 - 0.55 * t
		m.radial, m.roll = 0.52 + t * 0.40, v * 0.42 * (1 - t)
	end

	function motion.Switch(m, t, v, i)
		local switched = if t + 0.06 * v < 0.46 then -1 else 1
		m.slide, m.turn, m.pitch = v * 0.44 * switched, switched * (0.22 + abs(v) * 0.31), switched * 0.44
		m.high, m.alpha = (i % 2) * 0.29, (1 - math.min(1, abs(t - 0.46) * 12)) * 0.29
	end

	function motion.Weave(m, t, v, i)
		local sway = sin(t * twoPi * 1.5 + v * 2.1 + (i % 2) * 1.8)
		m.slide, m.turn, m.roll = sway * 0.66, sway * 0.45, sway * 0.49
		m.high, m.radial, m.yaw = 0.22 + abs(sway) * 0.50, 0.74 + sway * 0.10, sway * 0.68
	end

	function motion.Whip(m, t, v)
		local curl = sin(t * math.pi) * 0.81
		m.roll, m.yaw, m.depth, m.radial = (1 - 2 * t) * 0.79, v * curl, 1.12 + curl * 0.29, 0.45 + t * 0.49
		m.slide, m.pitch = v * curl * 0.39, -0.31 * curl
	end

	local function sample(m, choreography, t, v, i)
		m.pitch, m.yaw, m.roll = 0, 0, 0
		m.radial, m.turn, m.slide, m.high = 0.78, 0, 0, 0.18
		m.breadth, m.height, m.depth, m.alpha = 1, 1, 1, 0
		motion[choreography](m, math.clamp(t, 0, 1), v, i)
	end

	local function poseFrame(f, m)
		return f * CFrame.Angles(m.pitch, m.yaw, m.roll)
	end

	local function shape(c, profile, frame, w, h, d, index, alpha)
		local original = c.fade
		c.fade = math.min(0.95, original + alpha * (1 - original))
		shapes[profile.silhouette](c, profile.name, frame, w, h, d, index)
		c.fade = original
	end

	local function count(c)
		return if c.reduced then math.max(3, math.ceil(c.profile.pieces * 0.66)) else c.profile.pieces
	end

	local function renderLane(c, pointAt, direction, half, progress, trail, beat, pass)
		local profile = c.profile
		local width = 2 * half
		if width < 0.03 then
			return orient(pointAt + up * 0.14, direction)
		end
		local n = count(c)
		local frame = orient(pointAt + up * 0.13, direction)
		local leading
		for i = 1, n do
			local v = (i - 0.5) * 2 / n - 1
			local figure = c.figure
			sample(figure, profile.choreography, progress + ((beat or 1) - 1) * 0.05, v, i + (pass or 0) - 1)
			local lateral = math.clamp(v + figure.slide * (1 - abs(v)), -0.90, 0.90)
			local x = lateral * half
			local gap = math.max(0.10, math.min(width / n * 1.09, (half - abs(x)) * 1.88))
			local height = profile.rise * figure.height
			local f = poseFrame(frame * CFrame.new(x, height * figure.high * 0.56, abs(v) * figure.turn), figure)
			shape(c, profile, f, gap * figure.breadth, height, profile.depth * figure.depth, i, figure.alpha)
			if i == math.ceil(n * 0.5) then
				leading = f
			end
		end
		-- Sample the earlier head to leave a separated physical wake.
		if (pointAt - trail).Magnitude > 0.14 then
			for _, sign in ipairs({ -1, 1 }) do
				local side = frame.RightVector * half * sign
				beam(
					c,
					profile.name .. " Separated Wake",
					trail + side * 0.71 + up * 0.24,
					pointAt + side * 0.90 + up * math.min(profile.rise * 0.28, 0.74),
					0.095,
					0.12,
					c.ink.body,
					0.34,
					neon
				)
			end
		end
		return leading or frame
	end

	local function tunedPeal(c)
		local beat = c.beat
		local times = c.release.beatTimes or {}
		local interval = (times[beat + 1] or (c.plantedAt + 0.32)) - c.plantedAt
		local phase = math.clamp(c.hitAge / math.max(0.08, interval), 0, 1)
		local energy = 1 - smooth(phase)
		local primary
		for i = 1, 7 do
			local a = (i - 1) * twoPi / 7 - tauUnit
			local sounding = not c.waiting and i == beat
			local prev = not c.waiting and i == beat - 1
			local height = 0.54 + i * 0.10 + (if sounding then energy * (0.98 + i * 0.16) else 0)
			local position = g.spokes(c, c.center, a, c.radius * 0.72, 0.16)
			local f = orient(position, position - c.center)
			-- The full and reduced scores retain seven actual resonators.
			-- Only the calling bell gets its broad doubled air crescent.
			if sounding then
				shapes.Bell(c, "Sevenbell Tune " .. i, f, 2.95, height, 1.83)
				elbow(
					c,
					"Separated Tune Echo",
					f * CFrame.new(0, -height * 0.12, 0.89),
					2.25,
					height * 0.51,
					1.35,
					0.61,
					false,
					0.27
				)
				primary = CFrame.new(position + up * height * 0.41) * f.Rotation
			else
				local fade = if c.waiting then 0.56 else (if prev then 0.37 else 0.61)
				beam(c, "Set Sevenbell Resonator", position, position + up * height, 0.28, 0.24, c.ink.body, fade, metal)
			end
		end
		if not c.waiting then
			g.rim(
				c,
				"Sevenbell Shared Beat",
				c.center,
				c.radius * lerp(0.95, 0.76, phase),
				0.28 + energy * 0.53,
				0,
				twoPi,
				if c.reduced then 12 else 18,
				0.17,
				c.ink.light,
				0.15 + 0.44 * phase
			)
		end
		return primary or orient(c.center + up * 0.35, c.direction)
	end

	local function seventhInterval(c)
		if c.waiting then
			local release = c.release.releaseAt
			local prelude = math.max(0.06, c.plantedAt - release)
			local step = prelude / 6
			local head = c.center
			for i = 1, 6 do
				local progress = (c.now - release - (i - 1) * step) / step
				if progress >= 0 and progress < 1 then
					local height = 0.25 + 0.09 * i
					local radius = c.radius * lerp(0.22, 0.96, smooth(progress))
					g.rim(
						c,
						"Seventh Interval Pre-ring " .. i,
						c.center,
						radius,
						height,
						0,
						twoPi,
						if c.reduced then 12 else 18,
						0.09,
						c.ink.body,
						0.60 + 0.18 * progress
					)
					head = g.spokes(c, c.center, i * 0.56, radius, height)
				end
			end
			return orient(head, head - c.center)
		end
		local crest = 1 - smooth(c.hitAge / 0.66)
		g.rim(
			c,
			"Seventh Interval Downbeat",
			c.center,
			c.radius * 0.97,
			0.35 + crest * 1.18,
			0,
			twoPi,
			if c.reduced then 14 else 20,
			0.20 + crest * 0.13,
			c.ink.light,
			0.12
		)
		g.rim(
			c,
			"Seventh Interval Wake",
			c.center,
			c.radius * 0.79,
			0.29,
			0,
			twoPi,
			if c.reduced then 11 else 17,
			0.11,
			c.ink.dark,
			0.27
		)
		if crest > 0.05 then
			for i = 1, 7 do
				local angle = i * twoPi / 7
				local p = g.spokes(c, c.center, angle, c.radius * 0.84, 0.22)
				shapes.Bell(c, "Seventh Interval Raised Crown", orient(p, p - c.center), 3.44, 1.21 + crest * 2.19, 2.77)
			end
		end
		return orient(c.center + up * (0.41 + crest), c.direction)
	end

	local function renderArea(c)
		local profile = c.profile
		if c.move.id == "S50SevenbellToll" then
			return tunedPeal(c)
		elseif c.move.id == "S50SeventhInterval" then
			return seventhInterval(c)
		end
		local sector = c.move.sector ~= nil
		local center = if sector then (c.release.groundOrigin or c.release.areaOrigin) else c.center
		local reach = c.radius
		local started = if c.waiting then c.arrival else 1
		local after = if c.waiting then 0 else math.clamp(c.hitAge / (0.28 + profile.slot * 0.11), 0, 1)
		local n = count(c)
		local leading
		for i = 1, n do
			local v = (i - 0.5) * 2 / n - 1
			local f = c.figure
			-- Drop and pitch reach first contact on the server beat. Orbital and
			-- spreading motions can continue peeling away during visual recovery.
			local t = if profile.choreography == "Drop" then started * 0.72 + after * 0.28 else started * 0.62 + after * 0.38
			sample(f, profile.choreography, t, v, i + (c.beat - 1) * 2)
			local sweepAngle = if sector
				then math.clamp(v * c.half * 0.94 + f.turn * (1 - abs(v)) * 0.33, -c.half, c.half)
				else v * math.pi + f.turn
			local radius = reach * math.clamp(f.radial, 0.08, 0.95)
			if sector then
				radius *= started
			end
			local height = profile.rise * f.height
			local p = g.spokes(c, center, sweepAngle, radius, 0.10 + height * f.high * 0.61)
			local radial = g.flat(p - center, c.direction)
			local out = poseFrame(orient(p, radial), f)
			local span = if sector then c.half * 2 else twoPi
			local chord = math.max(0.55, 2 * radius * sin(span / n * 0.52))
			local w = math.min(chord * f.breadth, 4.3 + profile.slot * 0.31)
			shape(c, profile, out, w, height, profile.depth * f.depth, i, f.alpha)
			if i == math.ceil(n * 0.5) then
				leading = out
			end
		end
		if not c.waiting then
			-- Dim previous radius remains physically separated beneath the head.
			local wakeRadius = reach * (if sector then 0.57 + after * 0.24 else 0.47 + after * 0.30)
			g.rim(
				c,
				profile.name .. " First Wake",
				center,
				wakeRadius,
				0.24,
				if sector then -c.half * 0.89 else 0,
				if sector then c.half * 1.68 else twoPi,
				if c.reduced then 8 else 13,
				0.105,
				c.ink.dark,
				0.36
			)
		end
		return leading or orient(center, c.direction)
	end

	local function renderSource(c, frame, progress, traveling)
		local profile = c.profile
		local f = c.figure
		sample(f, profile.choreography, progress * 0.71, -0.37, 1)
		local amount = lerp(0.41, 1.05, progress)
		local w = amount * math.clamp(profile.depth * 0.52, 0.78, 2.12)
		local h = amount * math.clamp(profile.rise * 0.55, 0.65, 2.24)
		local d = amount * math.clamp(profile.depth * 0.69, 0.72, 2.33)
		if not traveling and profile.family.paired and c.accept.actor ~= "Player" then
			local a, b = c.socket("CastOriginL"), c.socket("CastOriginR")
			for index, source in ipairs({ a or frame, b or frame }) do
				local sign = if index == 1 then -1 else 1
				local posed = source * CFrame.new(0, 0, -0.30 * amount) * CFrame.Angles(f.pitch, sign * f.yaw, sign * f.roll)
				shape(c, profile, posed, w * 0.70, h * 0.74, d, index, 0.14)
			end
		else
			local f2 = frame * CFrame.new(0, -h * 0.19, -0.29 * amount)
			shape(c, profile, poseFrame(f2, f), w, h, d, 1, 0.12)
		end
	end

	local function plantedLane(c, sweep, direction, half)
		local countAt = if c.reduced then 4 else 6
		local span = sweep.finish - sweep.start
		local head
		for i = 1, countAt do
			local pointAt = sweep.start:Lerp(sweep.finish, (i - 0.5) / countAt)
			local frame = renderLane(c, pointAt, direction, half, 0.66 + i * 0.022, pointAt - span / countAt * 0.55, sweep.beat, i)
			if i == math.ceil(countAt * 0.5) then
				head = frame
			end
		end
		return head
	end

	return {
		DrawLane = renderLane,
		DrawArea = renderArea,
		DrawSource = renderSource,
		PlantLane = plantedLane,
	}
end
