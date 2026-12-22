--!nonstrict
-- P08 • Bridge Village + Solar Terraces. Blender kit r1, hard edges, 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("TerraceKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"RelayGrove": [["House",0,32,84,1],["GroveBay",0,0,0,1],["GroveCrossing",22.5,33,88,1],["House",45,32,84,1],["GroveBay",45,0,0,1],["GroveCrossing",67.5,33,88,1],["House",90,32,84,1],["GroveBay",90,0,0,1],["GroveCrossing",112.5,33,88,1],["House",135,32,84,1],["GroveBay",135,0,0,1],["GroveCrossing",157.5,33,88,1],["House",180,32,84,1],["GroveBay",180,0,0,1],["GroveCrossing",202.5,33,88,1],["House",225,32,84,1],["GroveBay",225,0,0,1],["GroveCrossing",247.5,33,88,1],["House",270,32,84,1],["GroveBay",270,0,0,1],["GroveCrossing",292.5,33,88,1],["House",315,32,84,1],["GroveBay",315,0,0,1],["GroveCrossing",337.5,33,88,1]],
	"SunwellBasin": [["Terrace",0,0,0,1],["Lintel",0,0,0,1],["Sundial",0,60,83,1.72],["Watchtower",45,0,0,1],["Palm",33.9,28,85,1.26],["Palm",56.1,28,85,1.26],["Terrace",90,0,0,1],["Lintel",90,0,0,1],["Sundial",90,60,83,1.72],["Watchtower",135,0,0,1],["Palm",123.9,28,85,1.26],["Palm",146.1,28,85,1.26],["Terrace",180,0,0,1],["Lintel",180,0,0,1],["Sundial",180,60,83,1.72],["Watchtower",225,0,0,1],["Palm",213.9,28,85,1.26],["Palm",236.1,28,85,1.26],["Terrace",270,0,0,1],["Lintel",270,0,0,1],["Sundial",270,60,83,1.72],["Watchtower",315,0,0,1],["Palm",303.9,28,85,1.26],["Palm",326.1,28,85,1.26]]
}]==])

local ornaments = {
	Rib = true,
	Bay = true,
	Window = true,
	House = true,
	Roof = true,
	Lantern = true,
	Canopy = true,
	Bezel = true,
	Face = true,
}

function kit.install(tower, root)
	local exterior = tower:WaitForChild("Exterior")
	for zone, layout in layouts do
		local original = exterior:WaitForChild(zone)
		local name = zone .. "Facade"
		if root:FindFirstChild(name) then
			continue
		end
		local wall = Instance.new("Model")
		wall.Name = name
		local pivot = original:GetPivot()
		wall.WorldPivot = pivot
		for _, entry in layout do
			local key, yaw, y, radius, scale = table.unpack(entry)
			local m = kit[key]:Clone()
			if scale ~= 1 then
				m:ScaleTo(scale)
			end
			m:PivotTo(pivot * CFrame.Angles(0, math.rad(yaw + 180), 0) * CFrame.new(0, y, radius))
			m.Parent = wall
		end
		local hidden = {}
		local function hide(p)
			if p:IsA("BasePart") and ornaments[p.Name] and hidden[p] == nil then
				hidden[p] = p.LocalTransparencyModifier
				p.LocalTransparencyModifier = 1
			end
		end
		local connection = original.ChildAdded:Connect(hide)
		for _, p in original:GetChildren() do
			hide(p)
		end
		wall.Destroying:Connect(function()
			connection:Disconnect()
			for p, value in hidden do
				if p.Parent and p.LocalTransparencyModifier == 1 then
					p.LocalTransparencyModifier = value
				end
			end
		end)
		wall.Parent = root
	end
end

return function()
	return kit
end
