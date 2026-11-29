-- Review camera for batch Play recordings (batch pipeline S6). Run once per Play session in
-- the Client datamodel of the PRIVATE duplicate through execute_luau.
-- Frames the local player's equipped pet from a front three-quarter at a distance that
-- keeps the whole creature and the avatar in view, and hides the HUD. Set
-- workspace:SetAttribute("ReviewCamera", false) to hand the camera back.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local cam = workspace.CurrentCamera
for _, g in player.PlayerGui:GetChildren() do
	if g:IsA("ScreenGui") then
		g:SetAttribute("ReviewWasEnabled", g.Enabled)
		g.Enabled = false
	end
end
workspace:SetAttribute("ReviewCamera", true)
local smoothed
RunService:UnbindFromRenderStep("BatchReviewCamera")
RunService:BindToRenderStep("BatchReviewCamera", Enum.RenderPriority.Camera.Value + 1, function()
	if not workspace:GetAttribute("ReviewCamera") then
		RunService:UnbindFromRenderStep("BatchReviewCamera")
		cam.CameraType = Enum.CameraType.Custom
		for _, g in player.PlayerGui:GetChildren() do
			if g:IsA("ScreenGui") and g:GetAttribute("ReviewWasEnabled") ~= nil then
				g.Enabled = g:GetAttribute("ReviewWasEnabled")
			end
		end
		return
	end
	local pet
	for _, m in workspace:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("OwnerUserId") == player.UserId and m:GetAttribute("SpeciesId") and m.Parent and m.Parent.Name ~= "Pen" then
			pet = m
			break
		end
	end
	if not pet then
		return
	end
	local cf, size = pet:GetBoundingBox()
	local reach = math.max(size.X, size.Y, size.Z)
	local look = pet:GetPivot().LookVector
	local side = pet:GetPivot().RightVector
	local focus = cf.Position
	local eye = focus + (look * 1.1 + side * 0.9 + Vector3.new(0, 0.55, 0)).Unit * (reach * 1.5 + 3)
	smoothed = if smoothed then smoothed:Lerp(eye, 0.12) else eye
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(smoothed, focus)
end)
return "review camera on"
