--!nonstrict
-- P09 Cinder Works · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("CinderKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"CinderWorks": [["Bay",0,0,78,1],["Crucible",0,44,96,1.04],["Bay",45,0,78,1],["Crucible",45,44,96,1.04],["Bay",90,0,78,1],["Crucible",90,44,96,1.04],["Bay",135,0,78,1],["Crucible",135,44,96,1.04],["Bay",180,0,78,1],["Crucible",180,44,96,1.04],["Bay",225,0,78,1],["Crucible",225,44,96,1.04],["Bay",270,0,78,1],["Crucible",270,44,96,1.04],["Bay",315,0,78,1],["Crucible",315,44,96,1.04]]
}]==])

local ornaments = {
	Stack = true,
	Rim = true,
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
