--!nonstrict
-- P09 Meridian Span · Blender kit r1. 200 steps per stud.
-- Exterior layout rows are model, yaw, height, radius and scale. Local Y up, outward +Z.
local kit: { [string]: any } = require(script.Parent:WaitForChild("KitArt"))("MeridianKit")
local layouts = game:GetService("HttpService"):JSONDecode([==[{
	"MeridianReach": [["Window",0,0,78,1],["Pier",22.5,0,78,1],["Pennon",22.5,71,85,1.2],["Window",45,0,78,1],["Pier",67.5,0,78,1],["Pennon",67.5,71,85,1.2],["Window",90,0,78,1],["Pier",112.5,0,78,1],["Pennon",112.5,71,85,1.2],["Window",135,0,78,1],["Pier",157.5,0,78,1],["Pennon",157.5,71,85,1.2],["Window",180,0,78,1],["Pier",202.5,0,78,1],["Pennon",202.5,71,85,1.2],["Window",225,0,78,1],["Pier",247.5,0,78,1],["Pennon",247.5,71,85,1.2],["Window",270,0,78,1],["Pier",292.5,0,78,1],["Pennon",292.5,71,85,1.2],["Window",315,0,78,1],["Pier",337.5,0,78,1],["Pennon",337.5,71,85,1.2],["Rim",0,0,0,1],["Transit",0,56,0,1],["Satellite",44,56,124,1]]
}]==])

local ornaments = { Rib = true, Bay = true, Window = true, Orbit = true }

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
			if key == "Satellite" then
				local axis = pivot * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(16))
				local phase = math.rad(yaw)
				local function place()
					m:PivotTo(axis * CFrame.Angles(0, phase, 0) * CFrame.new(0, 0, radius))
				end
				place()
				if game:GetService("RunService"):IsClient() then
					local motion = game:GetService("RunService").Heartbeat:Connect(function(dt)
						phase = (phase + dt * math.rad(9)) % (2 * math.pi)
						place()
					end)
					m.Destroying:Once(function()
						motion:Disconnect()
					end)
				end
			else
				m:PivotTo(pivot * CFrame.Angles(0, math.rad(yaw + 180), 0) * CFrame.new(0, y, radius))
			end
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
