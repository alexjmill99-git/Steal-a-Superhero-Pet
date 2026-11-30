-- Main-place Play check for integrated batch pets. make_cloud_args.py writes play-seed.luau (MODE "seed")
-- and play-probe-<n>.luau (MODE "probe", up to 5 pets each) from this file with PETS filled in.
-- To check pets by hand, set MODE and PETS = { { id = "S53", skin = "ClearbellSkin", hover = 0.6, bones = 25 } }.
--
-- 1. Start Play in the main place (under a Studio turn).
-- 2. Run play-seed.luau on the Server. It returns at once and equips each pet in turn, one every STEP
--    seconds, through the Studio-only seed bridge.
-- 3. Run play-probe-1.luau, then play-probe-2.luau, on the Client straight away. Each waits for its
--    pets' followers, samples each for 1.2 s and returns one line per pet.
-- 4. Stop Play at once: a forgotten main-place Play blocks every agent's integration preflight.
--
-- A pet passes when its follower spawns from the skinned rig, at least one bone moves, its pivot sits
-- within 0.15 studs of the profile hover above the ground (0 = grounded) and no BlockArt part is visible.
local MODE = "probe"
local PETS = {}
local STEP = 7

if MODE == "seed" then
	local Players = game:GetService("Players")
	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	local bridge = game:GetService("ServerStorage"):WaitForChild("EchowingStudioBridge", 10)
	assert(bridge, "no EchowingStudioBridge (Studio Play only)")
	task.spawn(function()
		for _, pet in PETS do
			pcall(function()
				return bridge:Invoke("seed", player, { species = pet.id, level = 5, role = "Primary" })
			end)
			task.wait(STEP)
		end
	end)
	return string.format("seeding %d pets, one every %d s", #PETS, STEP)
end

local player = game:GetService("Players").LocalPlayer
local folder = workspace:WaitForChild("EchowingCompanions", 10)
local lines = {}
for _, pet in PETS do
	local skin
	local deadline = os.clock() + STEP + 4
	while os.clock() < deadline and not skin do
		for _, d in (folder and folder:GetDescendants() or {}) do
			if d:IsA("MeshPart") and d.Name == pet.skin then
				skin = d
				break
			end
		end
		if not skin then
			task.wait(0.25)
		end
	end
	if not skin then
		table.insert(lines, pet.id .. " FAIL follower never spawned from " .. pet.skin)
		continue
	end
	task.wait(0.8)
	local model = skin:FindFirstAncestorOfClass("Model")
	local bones = {}
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") then
			bones[b] = b.Transform
		end
	end
	task.wait(1.2)
	local total, moved = 0, 0
	for b, before in bones do
		total += 1
		local d = before:Inverse() * b.Transform
		local _, angle = d:ToAxisAngle()
		if d.Position.Magnitude > 1e-4 or math.abs(angle) > 1e-4 then
			moved += 1
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { model, player.Character }
	local pivot = model:GetPivot().Position
	local hit = workspace:Raycast(pivot + Vector3.yAxis * 2, -Vector3.yAxis * 40, params)
	local height = hit and pivot.Y - hit.Position.Y
	local art = 0
	local blockArt = model:FindFirstChild("BlockArt")
	if blockArt then
		for _, p in blockArt:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 1 then
				art += 1
			end
		end
	end
	local ok = moved > 0 and height ~= nil and math.abs(height - pet.hover) <= 0.15 and art == 0 and total == pet.bones
	table.insert(lines, string.format("%s %s mesh=%s bones=%d/%d moving=%d pivot=%s want=%.2f blockart=%d",
		pet.id, ok and "PASS" or "FAIL", skin.MeshId, total, pet.bones, moved,
		height and string.format("%.2f", height) or "no-ground", pet.hover, art))
end
return table.concat(lines, "\n")
