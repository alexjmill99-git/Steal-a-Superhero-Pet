--!nonstrict
-- P09 Conductor Terrace · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("ConductorKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"ConductorTerrace": [["Balcony",0,0,78,1],["Balcony",30,0,78,1],["Balcony",60,0,78,1],["Balcony",90,0,78,1],["Balcony",120,0,78,1],["Balcony",150,0,78,1],["Balcony",180,0,78,1],["Balcony",210,0,78,1],["Balcony",240,0,78,1],["Balcony",270,0,78,1],["Balcony",300,0,78,1],["Balcony",330,0,78,1],["Lyre",0,0,74,1],["Lyre",90,0,74,1],["Lyre",180,0,74,1],["Lyre",270,0,74,1]]
}]==])

local ornaments = { Rib = true, Bay = true, Window = true, Coil = true }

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
