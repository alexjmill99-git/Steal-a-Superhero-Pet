-- Inkwake's rest sculpt. All coordinates are in studs, in the follower's local frame.
-- The eight paths start at the oral crown. Each point marks a change of bend or taper.
local Inkwake = {}
local v = Vector3.new
local up = Vector3.yAxis

-- Sampled from the transparent S28 character print, excluding the scenic background.
local wine = Color3.fromHex("692D50")
local plum = Color3.fromHex("763455")
local rose = Color3.fromHex("A96183")
local blush = Color3.fromHex("BB7598")
local teal = Color3.fromHex("5BA593")
local seaGlass = Color3.fromHex("77B6A1")
local deepTeal = Color3.fromHex("316D69")
local ivory = Color3.fromHex("FAE1C7")
local cupWell = Color3.fromHex("CCAC94")
local ink = Color3.fromHex("281529")

-- Broad anterior arms carry the head, side arms stagger their lifted wrists, and the
-- rear pair rises behind the mantle. The mirrored pairs have different tip poses.
local arms = {
	{
		v(-0.41, 1.70, -0.76),
		v(-0.56, 1.15, -1.42),
		v(-0.79, 0.68, -2.05),
		v(-1.04, 0.53, -2.71),
		v(-1.48, 0.7, -3.2),
		v(-1.91, 0.96, -3.52),
		v(-2.15, 1.39, -3.73),
		v(-2.04, 1.7, -3.97),
		v(-1.74, 1.77, -4.04),
		v(-1.58, 1.57, -3.93),
	},
	{
		v(0.40, 1.72, -0.73),
		v(0.54, 1.23, -1.42),
		v(0.77, 0.72, -2.04),
		v(1.07, 0.52, -2.66),
		v(1.59, 0.64, -3.12),
		v(1.99, 0.98, -3.4),
		v(2.17, 1.43, -3.66),
		v(2.0, 1.8, -3.87),
		v(1.66, 1.76, -3.94),
		v(1.51, 1.49, -3.84),
	},
	{
		v(-0.75, 1.78, -0.43),
		v(-1.28, 1.22, -0.84),
		v(-1.86, 0.81, -1.27),
		v(-2.52, 0.75, -1.56),
		v(-3.03, 1.01, -1.55),
		v(-3.45, 1.47, -1.36),
		v(-3.78, 1.93, -1.44),
		v(-4.04, 2.11, -1.74),
		v(-4.01, 1.99, -2.04),
		v(-3.76, 1.76, -2.12),
	},
	{
		v(0.77, 1.79, -0.39),
		v(1.25, 1.34, -0.82),
		v(1.82, 0.91, -1.19),
		v(2.46, 0.95, -1.51),
		v(2.98, 1.4, -1.57),
		v(3.36, 1.93, -1.86),
		v(3.36, 2.46, -2.18),
		v(3.12, 2.73, -2.42),
		v(2.83, 2.63, -2.4),
		v(2.68, 2.37, -2.28),
	},
	{
		v(-0.89, 1.88, 0.08),
		v(-1.43, 1.41, 0.30),
		v(-2.08, 1.16, 0.56),
		v(-2.68, 1.30, 0.74),
		v(-3.11, 1.83, 1.01),
		v(-3.48, 2.41, 1.23),
		v(-3.94, 2.78, 1.18),
		v(-4.25, 2.78, 0.93),
		v(-4.32, 2.52, 0.64),
		v(-4.09, 2.29, 0.52),
	},
	{
		v(0.89, 1.89, 0.14),
		v(1.46, 1.45, 0.32),
		v(2.06, 1.20, 0.59),
		v(2.67, 1.26, 0.83),
		v(3.16, 1.67, 0.77),
		v(3.51, 2.17, 0.49),
		v(3.87, 2.49, 0.37),
		v(4.18, 2.48, 0.55),
		v(4.26, 2.22, 0.83),
		v(4.07, 1.99, 0.96),
	},
	{
		v(-0.65, 1.92, 0.59),
		v(-1.09, 1.57, 1.15),
		v(-1.49, 1.49, 1.79),
		v(-1.80, 1.76, 2.34),
		v(-2.02, 2.37, 2.78),
		v(-2.04, 3.05, 3.09),
		v(-2.28, 3.58, 3.3),
		v(-2.7, 3.72, 3.36),
		v(-2.99, 3.53, 3.19),
		v(-2.98, 3.23, 2.98),
	},
	{
		v(0.55, 1.93, 0.64),
		v(1.00, 1.62, 1.27),
		v(1.34, 1.56, 1.89),
		v(1.63, 1.90, 2.47),
		v(1.73, 2.64, 2.83),
		v(1.74, 3.38, 3.17),
		v(2.01, 3.88, 3.39),
		v(2.42, 4.06, 3.41),
		v(2.71, 3.87, 3.21),
		v(2.69, 3.54, 3.05),
	},
}
local widths = { 1.02, 0.91, 0.80, 0.70, 0.59, 0.47, 0.36, 0.25, 0.135 }
local thicknesses = { 0.78, 0.69, 0.58, 0.49, 0.41, 0.33, 0.25, 0.175, 0.10 }
local function roundTile(g, group, name, point, normal, diameter, thickness, color)
	local reference = if math.abs(normal.Y) > 0.95 then Vector3.zAxis else up
	local z = normal:Cross(reference).Unit
	local cf = CFrame.fromMatrix(point, normal, z:Cross(normal), z)
	local tile = g.block(group, name, cf, v(thickness, diameter, diameter), color)
	tile.Shape = Enum.PartType.Cylinder
	return tile
end

local function arm(g, index, path)
	local side = if index % 2 == 0 then 1 else -1
	local name = "Tendril" .. index
	local mid, tip = name .. "Mid", name .. "Tip"
	g.group(name, "Body", path[1])
	g.group(mid, name, path[4])
	g.group(tip, mid, path[7])
	for segment = 1, #path - 1 do
		local a, b = path[segment], path[segment + 1]
		local tangent = (b - a).Unit
		local group = if segment < 4 then name elseif segment < 7 then mid else tip
		local roll = math.clamp((segment - 1) / 4, 0, 1)
		local ventralZ = if index == 7
			then -0.30 + 1.23 * roll
			elseif index == 6 then -0.30 + 0.54 * roll
			else -0.30 - 0.79 * roll
		local normal = v(side * (0.24 + 0.66 * roll), -0.94 + 1.24 * roll, ventralZ)
		normal -= tangent * normal:Dot(tangent)
		if normal.Magnitude < 0.08 then
			normal = tangent:Cross(up)
		end
		normal = normal.Unit
		local axisX = tangent:Cross(-normal).Unit
		local center = a:Lerp(b, 0.5)
		local frame = CFrame.fromMatrix(center, axisX, -normal, -tangent)
		local w, h = widths[segment], thicknesses[segment]
		local length = (b - a).Magnitude
		local overlap = math.min(w * 0.51, 0.32)
		local pigment = if segment < 3 then wine elseif segment < 7 then plum else Color3.fromHex("884469")
		if segment == #path - 1 then
			g.wedge(group, "Returning hook", frame * CFrame.new(0, h * 0.05, 0), v(w, h, length + overlap), pigment)
		else
			g.block(
				group,
				"Arm back " .. segment,
				frame * CFrame.new(0, h * 0.13, 0),
				v(w * 0.90, h * 0.75, length + overlap),
				pigment,
				segment == 2 or segment == 4
			)
			-- Narrowing top plates bevel the dorsal outline around the root and wrist.
			if segment == 1 or segment == 3 or segment == 5 or segment == 7 then
				g.block(
					group,
					"Dorsal bevel " .. segment,
					frame * CFrame.new(0, h * 0.40, 0.02),
					v(w * 0.63, h * 0.27, length + overlap * 0.5),
					if segment == 5 then rose else pigment
				)
			end
			g.block(
				group,
				"Sucker bed " .. segment,
				frame * CFrame.new(0, -h * 0.255, 0),
				v(w * 0.88, h * 0.36, length + overlap * 0.82),
				if segment > 4 then seaGlass else teal
			)
			local diameter = math.min(w * 0.52, length * 0.69)
			local rimHeight = math.max(0.045, diameter * 0.22)
			local stagger = if segment % 2 == 1 then 0.12 else -0.12
			local cup = center + normal * (h * 0.435 + rimHeight * 0.36) + axisX * w * stagger
			roundTile(g, group, "Sucker rim " .. segment, cup, normal, diameter, rimHeight, ivory)
			if segment <= 5 then
				roundTile(
					g,
					group,
					"Sucker well " .. segment,
					cup + normal * (rimHeight * 0.5 + 0.005),
					normal,
					diameter * 0.50,
					0.018,
					cupWell
				)
			end
		end
	end
end

-- Successive elliptical sections are wider through the upper back. Adjacent courses
-- overlap along the slope. Staggering the seams keeps the hood continuous on turns.
-- Height, lateral and rearward offset, horizontal radii.
local hood = {
	{ 2.02, 0.00, 0.05, 0.74, 0.68 },
	{ 2.57, -0.03, 0.13, 1.04, 0.94 },
	{ 3.08, -0.09, 0.28, 1.48, 1.30 },
	{ 3.70, -0.15, 0.49, 1.78, 1.54 },
	{ 4.30, -0.22, 0.68, 1.90, 1.61 },
	{ 4.87, -0.30, 0.85, 1.74, 1.51 },
	{ 5.37, -0.36, 1.02, 1.43, 1.28 },
	{ 5.76, -0.38, 1.10, 0.96, 0.92 },
	{ 5.96, -0.37, 1.12, 0.49, 0.49 },
}

local function ringPoint(course, angle)
	return v(course[2] + math.sin(angle) * course[4], course[1], course[3] - math.cos(angle) * course[5])
end

local hoodMid = Color3.fromHex("78395D")
local hoodLit = Color3.fromHex("864265")
local hoodBack = Color3.fromHex("6A3154")
local panels = 12
local halfArc = math.pi / panels

local function mantle(g)
	local frontMarks = {
		[3] = { [1] = 0.25, [12] = 0.20 },
		[4] = { [1] = 0.40, [2] = 0.26, [3] = 0.19, [11] = 0.24, [12] = 0.32 },
		[5] = { [2] = 0.21, [4] = 0.32, [8] = 0.27, [10] = 0.22, [11] = 0.17 },
		[6] = { [3] = 0.18, [7] = 0.21, [9] = 0.32 },
	}
	for band = 1, #hood - 1 do
		local lower, upper = hood[band], hood[band + 1]
		local y = (lower[1] + upper[1]) * 0.5
		local center = v((lower[2] + upper[2]) * 0.5, y, (lower[3] + upper[3]) * 0.5)
		-- An inset oval under each ring fills the join between its angled plates.
		local core = g.block(
			"Mantle",
			"Hood heart " .. band,
			CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2),
			v(upper[1] - lower[1] + 0.018, math.min(lower[4], upper[4]) * 1.91, math.min(lower[5], upper[5]) * 1.91),
			hoodBack
		)
		core.Shape = Enum.PartType.Cylinder
		for sector = 1, panels do
			local angle = (sector - 1) * 2 * halfArc + (if band % 2 == 0 then 0.21 else 0)
			local low = ringPoint(lower, angle)
			local high = ringPoint(upper, angle)
			local tangent = (ringPoint(upper, angle + halfArc) - ringPoint(upper, angle - halfArc)).Unit
			local slope = high - low
			local rise = (slope - tangent * slope:Dot(tangent)).Unit
			local faceNormal = tangent:Cross(rise)
			local frame = CFrame.fromMatrix(low:Lerp(high, 0.5), tangent, rise, faceNormal)
			local topWidth = (ringPoint(upper, angle + halfArc) - ringPoint(upper, angle - halfArc)).Magnitude
			local baseWidth = (ringPoint(lower, angle + halfArc) - ringPoint(lower, angle - halfArc)).Magnitude
			local narrowWidth = math.min(baseWidth, topWidth)
			local wideWidth = math.max(baseWidth, topWidth)
			local width = narrowWidth + (wideWidth - narrowWidth) * 0.66
			local fill = if band <= 2
				then wine
				elseif sector <= 3 or sector >= 11 then hoodLit
				elseif band == 7 then hoodMid
				else hoodBack
			g.block(
				"Mantle",
				"Hood facet " .. band .. "." .. sector,
				frame,
				v(width + 0.018, slope.Magnitude + 0.022, 0.095),
				fill
			)
			local diameter = frontMarks[band] and frontMarks[band][sector]
			if diameter then
				local n = -faceNormal
				local spot =
					frame:PointToWorldSpace(v((sector % 3 - 1) * width * 0.19, (sector % 2 - 0.5) * 0.17, -0.050))
				roundTile(
					g,
					"Mantle",
					"Rose chromatophore",
					spot,
					n,
					diameter,
					0.044,
					if band == 4 then blush else rose
				)
			elseif band == 7 and sector % 3 == 1 then
				roundTile(
					g,
					"Mantle",
					"Hood shoulder stud",
					frame:PointToWorldSpace(v(0, 0, -0.073)),
					-faceNormal,
					0.27,
					0.08,
					fill
				)
			end
		end
	end
	local cap = g.block(
		"Mantle",
		"Crown cap",
		CFrame.new(-0.37, 5.966, 1.12) * CFrame.Angles(0, 0, math.pi / 2),
		v(0.09, 0.95, 0.95),
		hoodMid
	)
	cap.Shape = Enum.PartType.Cylinder
	roundTile(g, "Mantle", "Crown stud", v(-0.37, 6.043, 1.12), up, 0.27, 0.07, hoodMid)
end

local function head(g)
	g.block("Body", "Oral crown", v(0, 1.89, -0.06), v(1.63, 0.58, 1.60), wine)
	g.block("Body", "Front web", v(0, 1.86, -0.59), v(1.14, 0.44, 0.68), ivory)
	g.block("Body", "Nuchal collar", v(0, 2.17, -0.10), v(1.66, 0.47, 1.35), plum)
	g.group("Head", "Body", v(0, 2.68, -0.41))
	g.block("Head", "Cranial bridge", v(0, 3.04, -0.81), v(1.70, 1.00, 0.71), hoodMid)
	-- These short courses form an unprinted, rounded backing under the single
	-- transparent species decal. All face detail comes from that original texture.
	local backing = {
		-- height centre, plate height, width, colour, front edge
		{ 3.65, 0.26, 1.47, hoodMid, -1.30 },
		{ 3.44, 0.21, 2.01, plum, -1.35 },
		{ 3.22, 0.26, 2.40, Color3.fromHex("D9B7AA"), -1.39 },
		{ 2.96, 0.31, 2.46, Color3.fromHex("EDD1BA"), -1.39 },
		{ 2.70, 0.25, 2.05, ivory, -1.37 },
		{ 2.51, 0.19, 1.51, ivory, -1.34 },
		{ 2.35, 0.17, 0.96, Color3.fromHex("E6C7B0"), -1.29 },
	}
	for i, course in backing do
		local y, h, w, color, front = table.unpack(course)
		local rear = -0.67
		g.block("Head", "Face backing " .. i, v(0, y, (front + rear) * 0.5), v(w, h + 0.035, rear - front), color)
	end
	for _, side in { -1, 1 } do
		g.block(
			"Head",
			"Mantle collar fold",
			CFrame.new(side * 1.04, 3.11, -0.86) * CFrame.Angles(0, -side * 0.41, side * 0.21),
			v(0.47, 0.75, 0.57),
			plum
		)
		g.stroke("Head", "Ventral fold", v(side * 0.62, 2.49, -0.84), v(side * 0.76, 1.91, -0.68), 0.28, 0.28, ivory)
	end
	local face = v(0, 2.96, -1.458)
	g.face("Head", face, v(2.94, 1.91, 0.018), ivory)
	g.socket("PortraitAim", "Head", face + v(0, 0.18, -0.02))
end

local function siphon(g)
	-- The funnel swings from the cheek; both the final barrel and its attachment
	-- move with the same Emitter joint during the S28 release stroke.
	local from = v(0.76, 2.62, -0.74)
	local bend = v(1.06, 2.52, -1.01)
	local lip = v(1.26, 2.55, -1.49)
	local aim = (lip - bend).Unit
	g.group("FaceJaw", "Head", from)
	g.stroke("FaceJaw", "Siphon cheek root", from, bend, 0.53, 0.47, ivory)
	g.group("Emitter", "FaceJaw", bend)
	roundTile(
		g,
		"Emitter",
		"Tapered siphon barrel",
		bend:Lerp(lip, 0.46),
		aim,
		0.45,
		(lip - bend).Magnitude + 0.09,
		ivory
	)
	roundTile(g, "Emitter", "Siphon rolled lip", lip, aim, 0.53, 0.15, seaGlass)
	roundTile(g, "Emitter", "Siphon bore", lip + aim * 0.078, aim, 0.33, 0.018, deepTeal)
	roundTile(g, "Emitter", "Siphon throat", lip + aim * 0.090, aim, 0.21, 0.012, ink)
	local source = lip + aim * 0.104
	local lateral = aim:Cross(up).Unit
	g.socket("CastOrigin", "Emitter", source)
	for _, side in { -1, 1 } do
		local group = if side < 0 then "EmitterL" else "EmitterR"
		local point = source + lateral * (0.13 * side)
		g.group(group, "Emitter", point)
		g.socket(if side < 0 then "CastOriginL" else "CastOriginR", group, point)
	end
end

function Inkwake.Build(g, id)
	assert(id == "S28", "Inkwake sculpt requires S28")
	g.group("Body", nil, v(0, 1.89, 0.08))
	g.group("Mantle", "Body", v(0, 2.24, 0.12))
	mantle(g)
	head(g)
	for index, path in arms do
		arm(g, index, path)
	end
	siphon(g)
	return g.model
end

return Inkwake
