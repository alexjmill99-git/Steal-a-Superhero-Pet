-- Local daylight only. Leave cast exposure and the tutorial's replacement sky alone.
local Lighting = game:GetService("Lighting")
-- Sun and sky fill for the hub. Plain light costs nothing, so low graphics and Reduced Effects keep it.
local HUB = {
	Brightness = 2.75,
	Ambient = Color3.fromRGB(143, 139, 163),
	OutdoorAmbient = Color3.fromRGB(174, 168, 192),
}
-- The place's own values, read before anything can restyle them.
while Lighting:FindFirstChild("CinematicSky") do
	task.wait(0.2)
end
local usual = { Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient }
-- Ability casts restyle the same Lighting values. Their arbiter keeps the place's own values and
-- puts them back when the last holder leaves, so tower floors never inherit the hub's light.
local SkySetPiece = require(script.Parent:WaitForChild("controllers"):WaitForChild("SkySetPiece"))
local player = game:GetService("Players").LocalPlayer
local bloom = Lighting:FindFirstChild("GateHighlights")
local original = if bloom then { bloom.Intensity, bloom.Size, bloom.Threshold } else nil
local sky = Lighting:FindFirstChild("ExpeditionSky")
local faces = {}
if sky then
	for _, face in { "Ft", "Bk", "Lf", "Rt", "Up", "Dn" } do
		local key = "Skybox" .. face
		faces[key] = { sky[key], "rbxasset://textures/sky/sky512_" .. face:lower() .. ".tex" }
	end
end
local cloudy = false
local function setSky(active)
	if not sky or cloudy == active then
		return
	end
	cloudy = active
	for key, pair in faces do
		if sky[key] == pair[if active then 1 else 2] then
			sky[key] = pair[if active then 2 else 1]
		end
	end
end
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "CircuitDaylight"
grade.Enabled = false
grade.Parent = Lighting

local sun
local function near(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
end
-- How far the live light sits between the place's own values and the hub's: 0 to 1, or nil when
-- something else is styling it.
local function mix()
	local w = (Lighting.Brightness - usual.Brightness) / (HUB.Brightness - usual.Brightness)
	if w > -0.002 and w < 1.002 and near(Lighting.Ambient, usual.Ambient:Lerp(HUB.Ambient, w)) then
		return w
	end
	return nil
end
-- Returns false when the light is not ready to take over yet.
local function shine(weight, staged)
	if weight <= 0 then
		if sun then
			sun:Pop()
			sun = nil
		end
		return true
	end
	if not sun then
		sun = SkySetPiece.Push("Hub")
		-- S19 and S52 write to Lighting directly. Joining halfway through one would record its dark sky
		-- as the place's own, so wait until it has put the light back.
		if math.abs(sun:Base("Lighting", "Brightness") - usual.Brightness) > 0.001
			or not near(sun:Base("Lighting", "Ambient"), usual.Ambient)
			or not near(sun:Base("Lighting", "OutdoorAmbient"), usual.OutdoorAmbient)
		then
			sun:Pop()
			sun = nil
			return false
		end
	end
	local target = {}
	for key, value in HUB do
		-- The tutorial scene sets both ambient colors itself. It only needs the usual sun back.
		if not staged or key == "Brightness" then
			local base = usual[key]
			local w = if staged then 0 else weight
			target[key] = if type(value) == "number" then base + (value - base) * w else base:Lerp(value, w)
		end
	end
	sun:Set({ Lighting = target })
	return true
end

-- Modulate the existing pass; a second bloom would compound bright storefronts.
local function apply(weight)
	grade.Enabled = weight > 0
	grade.Saturation = 0.26 * weight
	grade.Contrast = 0.06 * weight
	grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 250, 240), weight)
	if bloom and original then
		bloom.Intensity = original[1] + (0.155 - original[1]) * weight
		bloom.Size = original[2] + (16 - original[2]) * weight
		bloom.Threshold = original[3] + (1.55 - original[3]) * weight
	end
end

local previous = 0
local lit = 0
local wasStaged = false
local elapsed = 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.08 then
		return
	end
	elapsed = 0
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local weight = 0
	local staged = Lighting:FindFirstChild("CinematicSky") ~= nil
	if staged ~= wasStaged then
		wasStaged = staged
		if staged then
			if sun then
				shine(lit, true)
			end
		else
			lit = -1 -- the scene gave its light back; settle to wherever the avatar now stands
		end
	end
	if root and not staged then
		local p = root.Position
		local margin = math.min(166 - math.abs(p.X), p.Z + 64, 260 - p.Z, 90 - math.abs(p.Y))
		local t = math.clamp(margin / 24, 0, 1)
		weight = t * t * (3 - 2 * t)
	end
	-- Hysteresis avoids repeatedly changing sky faces on the approach to the gate.
	setSky(weight > (if cloudy then 0.01 else 0.12))
	if lit ~= weight and not staged then
		lit = if shine(weight, false) then weight else -1
	end
	-- S19 and S52 also write back the light they found. If one starts on one side of the gate and ends
	-- on the other, it hands over the wrong light, so set the right one again.
	if not staged and lit >= 0 then
		local w = mix()
		if w and math.abs(w - lit) > 0.01 then
			if sun then
				shine(lit, false)
			else
				for key, value in usual do
					(Lighting :: any)[key] = value
				end
			end
		end
	end
	if player:GetAttribute("ReducedEffects") or player:GetAttribute("EffectsQuality") == "Low" then
		weight = 0
	end
	if previous ~= weight then
		previous = weight
		apply(weight)
	end
end)
