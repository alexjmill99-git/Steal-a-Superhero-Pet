--!strict
-- Turns the Meridian Reach orrery rings on the client (tools/world_zones/meridian.py, zone 9).
--
-- Each ring is an anchored MeshPart with OrreryRing = true and SpinDegreesPerSecond. It spins about
-- its own tilted axis from the CFrame the server streamed in. The server never moves the rings, so
-- this local motion is never overwritten, and a ring that streams out and back in restarts from its
-- authored pose. The rings only turn while the camera is near enough to see them.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OrreryController = {}

local VISIBLE_RANGE = 700 -- studs from the camera to a ring; the tower is ~45 studs tall

type Ring = { part: BasePart, base: CFrame, rate: number }
local rings: { [BasePart]: Ring } = {}

local function track(item: Instance)
	if not item:IsA("BasePart") or item:GetAttribute("OrreryRing") ~= true then
		return
	end
	local rate = item:GetAttribute("SpinDegreesPerSecond")
	if type(rate) ~= "number" or rate == 0 then
		return
	end
	rings[item] = { part = item, base = item.CFrame, rate = math.rad(rate) }
	item.Destroying:Connect(function()
		rings[item] = nil
	end)
	item.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			rings[item] = nil
		end
	end)
end

local function step()
	local camera = Workspace.CurrentCamera
	if not camera or next(rings) == nil then
		return
	end
	local eye = camera.CFrame.Position
	local now = Workspace:GetServerTimeNow()
	for part, ring in rings do
		if (part.Position - eye).Magnitude <= VISIBLE_RANGE then
			part.CFrame = ring.base * CFrame.Angles(0, (now * ring.rate) % (2 * math.pi), 0)
		end
	end
end

function OrreryController.Init() end

function OrreryController.Start()
	task.spawn(function()
		local world = Workspace:WaitForChild("WorldReview")
		local regions = world:WaitForChild("Regions")
		local region = regions:WaitForChild("MeridianReach")
		region.DescendantAdded:Connect(track)
		for _, item in region:GetDescendants() do
			track(item)
		end
		RunService.RenderStepped:Connect(step)
	end)
end

return OrreryController
