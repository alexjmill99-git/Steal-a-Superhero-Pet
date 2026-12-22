--!nonstrict
-- P09 Rime Array · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("RimeKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"RimeArray": [["IceBay",0,0,77,1],["Refractor",0,41,90,1.34],["IceBay",45,0,77,1],["Refractor",45,41,90,1.34],["IceBay",90,0,77,1],["Refractor",90,41,90,1.34],["IceBay",135,0,77,1],["Refractor",135,41,90,1.34],["IceBay",180,0,77,1],["Refractor",180,41,90,1.34],["IceBay",225,0,77,1],["Refractor",225,41,90,1.34],["IceBay",270,0,77,1],["Refractor",270,41,90,1.34],["IceBay",315,0,77,1],["Refractor",315,41,90,1.34]]
}]==])

local ornaments = {
	Fin = true,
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
