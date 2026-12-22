-- The gloves, jacket sleeves and hip pocket of the pack opening. They are uploaded,
-- skinned meshes (tools/pack_hands), so they need none of the device's editable mesh memory.
-- One bone carries each ring of a finger that moves on its own. The grips are the ones
-- the December 20 hands used, to the same millimeter.
local RS = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local View = require(script.Parent.PackOpeningView)
local A, E, sat, off, optical, lensFrame = View.A, View.E, View.sat, View.off, View.optical, View.lensFrame
local C, V = CFrame.new, Vector3.new

-- A ring's frame: its center, with the finger's direction and the roll the grip was drawn with.
local function frame(point, axis)
	local dir = axis.Unit
	local w = dir:Cross(Vector3.yAxis).Unit
	return CFrame.fromMatrix(point, dir, w:Cross(dir), w)
end

-- Bone name to frame, in the right hand's space.
local function shape(spread, thumb, curl)
	local rings = {}
	for j = 1, 4 do
		local i = j - 1
		local mcp = V(0.341 + 0.024 * i, 0.234 - 0.193 * i, -0.251 - 0.009 * i)
		local s = sat(spread * (1.035 + 0.07 * i))
		local len = ({ 0.923, 0.973, 0.904, 0.721 })[j]
		local splay = (i - 1.51) * 4.4 * s
		local lift = 15 * s
		local knuckle = A(0, -13.7 - 1.75 * i - (14 + i * 3) * s, -1.6 + 1.38 * i - lift + splay)
		local middle = knuckle * A(0, 18 + i * 1.23 + (58 + 7.9 * i) * s, 4 * s)
		local distal = middle * A(0, 12 + 1.36 * i + (43 + i * 1.8) * s, 6 * s)
		-- The index folds up behind the thumb pad. The other three fingers
		-- curl progressively farther in, with the little finger closing last.
		if curl > 0 then
			local fold = E(curl, 0.052 * i, 0.895 + 0.034 * i)
			if j == 1 then
				knuckle = knuckle:Lerp(A(0, -29, 14), fold)
				middle = middle:Lerp(A(0, 44, 10), fold)
				distal = distal:Lerp(A(0, 112, 14), fold)
			else
				knuckle = knuckle:Lerp(A(0, -12 + 2 * i, 6 - 2.5 * i), fold)
				middle = middle:Lerp(A(0, 72 + 8 * i, 11 - 2 * i), fold)
				distal = distal:Lerp(A(0, 141 + 11 * i, 4 - i), fold)
			end
		end
		local a, b, c = knuckle * V(-len * 0.47, 0, 0), middle * V(-len * 0.276, 0, 0), distal * V(-len * 0.254, 0, 0)
		local pip = mcp + a
		local dip = pip + b
		local k, l = a.Unit + b.Unit, b.Unit + c.Unit
		local name = "D" .. j .. "_"
		rings[name .. "A"] = frame(mcp, a)
		rings[name .. "4"] = frame(pip - 0.17 * a, k)
		rings[name .. "5"] = frame(pip - 0.039 * a, k)
		rings[name .. "6"] = frame(pip + 0.055 * b, k)
		rings[name .. "B"] = frame(pip + 0.38 * b, b)
		rings[name .. "8"] = frame(dip - 0.19 * b, l)
		rings[name .. "9"] = frame(dip - 0.048 * b, l)
		rings[name .. "10"] = frame(dip + 0.069 * c, l)
		rings[name .. "C"] = frame(dip, c)
	end
	-- The opposing thumb slides on the printed face, so its segments change length.
	local base = V(0.753, -0.269, -0.015)
	local pip = V(0.483, -0.143 - 0.06 * spread, 0.153 + 0.056 * spread)
	local dip = V(0.219 - 0.028 * thumb, -0.041 - 0.171 * spread + 0.087 * thumb, 0.169 + 0.137 * spread)
	local tip = V(
		-0.123 - 0.04 * thumb + 0.101 * spread,
		0.037 - 0.303 * spread + 0.136 * thumb,
		0.078 + 0.131 * spread
	)
	local a, b, c = pip - base, dip - pip, tip - dip
	local k, l = a.Unit + b.Unit, b.Unit + c.Unit
	for i, row in {
		{ base - 0.139 * a.Unit, a },
		{ base, a },
		{ base + 0.52 * a, a },
		{ pip - 0.17 * a, k },
		{ pip - 0.039 * a, k },
		{ pip + 0.055 * b, k },
		{ pip + 0.38 * b, b },
		{ dip - 0.19 * b, l },
		{ dip - 0.048 * b, l },
		{ dip + 0.069 * c, l },
		{ dip + 0.327 * c, c },
		{ dip + 0.613 * c, c },
		{ dip + 0.79 * c, c },
		{ dip + 0.926 * c, c },
		{ tip, c },
	} do
		rings["D5_" .. i] = frame(row[1], row[2])
	end
	return rings
end
local rest = {}
for name, at in shape(0, 0, 0) do
	rest[name] = at:Inverse()
end

local function hand(glove, side, sleeve)
	local joints = {}
	for _, bone in glove:GetDescendants() do
		if bone:IsA("Bone") and rest[bone.Name] then
			local center = bone:GetAttribute("Center")
			joints[bone.Name] = { bone = bone, center = C(center), inverse = C(-center) }
		end
	end
	local origin, tail = glove:GetAttribute("Origin"), sleeve:GetAttribute("Origin")
	local lastSpread, lastThumb, lastCurl = 0, 0, 0
	local elbow = V(3.7 * side, -3.35, -2.5)
	return function(view, cf, spread, roll, dt, thumb, curl)
		curl = curl or 0
		if
			math.abs(lastSpread - spread) > 0.005
			or math.abs(lastThumb - thumb) > 0.01
			or math.abs(lastCurl - curl) > 0.004
		then
			lastSpread, lastThumb, lastCurl = spread, thumb, curl
			for name, now in shape(spread, thumb, curl) do
				local joint = joints[name]
				local x, y, z, xx, yx, zx, xy, yy, zy, xz, yz, zz = (now * rest[name]):GetComponents()
				-- The left hand is the right one in a mirror.
				local move = C(side * x * optical, y * optical, z * optical,
					xx, side * yx, side * zx, side * xy, yy, zy, side * xz, yz, zz)
				joint.bone.Transform = joint.inverse * move * joint.center
			end
		end
		local wrist = cf * V(0.852 * side, -0.425, -0.067)
		local desired = V(side * (3.88 + 0.12 * math.abs(wrist.X)), -3.284 + math.max(0, wrist.Y) * 0.38, -2.852)
		elbow = elbow:Lerp(desired, 1 - math.exp(-dt * 9))
		local y = (wrist - elbow).Unit
		local x = y:Cross(Vector3.zAxis).Unit
		glove.CFrame = lensFrame(view * cf) * origin
		sleeve.CFrame = lensFrame(view * CFrame.fromMatrix(wrist, x, y) * A(0, side * roll, 0)) * tail
	end
end

local Hands = {}
local PIECES = { "PackGloveLeft", "PackGloveRight", "PackSleeve", "PackPocket" }

-- Yields until every mesh has arrived. Returns nil and a reason if one cannot.
function Hands.build()
	local kit = RS:WaitForChild("PackHandsKit", 10)
	if not kit then
		return nil, "Kit"
	end
	local pieces, wanted = {}, {}
	for _, name in PIECES do
		local piece = kit:WaitForChild(name, 5)
		if not piece then
			return nil, "Kit"
		end
		pieces[name] = piece
		table.insert(wanted, piece)
	end
	local lost = {}
	ContentProvider:PreloadAsync(wanted, function(id, status)
		lost[id] = status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut
	end)
	for _, piece in wanted do
		-- The knit texture is optional. The vertex colors work without it.
		if lost[piece.MeshId] then
			return nil, "Download"
		end
	end
	local model = Instance.new("Model")
	model.Name = "First person"
	local function place(name)
		local part = pieces[name]:Clone()
		part.CFrame = off
		part.Parent = model
		return part
	end
	local pocket, origin = place("PackPocket"), pieces.PackPocket:GetAttribute("Origin")
	return {
		model = model,
		left = hand(place("PackGloveLeft"), -1, place("PackSleeve")),
		right = hand(place("PackGloveRight"), 1, place("PackSleeve")),
		pocket = function(cf)
			pocket.CFrame = if cf then lensFrame(cf) * origin else off
		end,
	}
end

return Hands
