--!nonstrict
-- P09 Seal Spire · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("SealKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"SealSpire": [["Foundation",0,0,0,1],["Column",15,34,64,1],["Column",45,34,64,1],["Column",75,34,64,1],["Column",105,34,64,1],["Column",135,34,64,1],["Column",165,34,64,1],["Column",195,34,64,1],["Column",225,34,64,1],["Column",255,34,64,1],["Column",285,34,64,1],["Column",315,34,64,1],["Column",345,34,64,1],["Vault",0,34,61.82,1],["Vault",30,34,61.82,1],["Vault",60,34,61.82,1],["Vault",90,34,61.82,1],["Vault",120,34,61.82,1],["Vault",150,34,61.82,1],["Vault",180,34,61.82,1],["Vault",210,34,61.82,1],["Vault",240,34,61.82,1],["Vault",270,34,61.82,1],["Vault",300,34,61.82,1],["Vault",330,34,61.82,1],["Pennon",30,59,65,1.2],["Pennon",60,59,65,1.2],["Pennon",120,59,65,1.2],["Pennon",150,59,65,1.2],["Pennon",210,59,65,1.2],["Pennon",240,59,65,1.2],["Pennon",300,59,65,1.2],["Pennon",330,59,65,1.2],["Ray",0,108,58,1],["Ray",30,108,58,0.76],["Ray",60,108,58,0.76],["Ray",90,108,58,1],["Ray",120,108,58,0.76],["Ray",150,108,58,0.76],["Ray",180,108,58,1],["Ray",210,108,58,0.76],["Ray",240,108,58,0.76],["Ray",270,108,58,1],["Ray",300,108,58,0.76],["Ray",330,108,58,0.76],["EmeraldStone",0,124,80,1],["EmeraldStone",90,124,80,1],["EmeraldStone",180,124,80,1],["EmeraldStone",270,124,80,1],["Temple",49,71,143,1.35],["Temple",139,83,143,1.35],["Temple",229,71,143,1.35],["Temple",319,83,143,1.35]]
}]==])

local ornaments = { Rib = true, Column = true, Seal = true, Capital = true, Reveal = true, Seat = true, Collar = true }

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
