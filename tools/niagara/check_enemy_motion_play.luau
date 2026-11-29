-- Run as a Client command in Studio Play with an isolated, quiet camera. The normal renderer
-- plays every roster move at both detail levels. Read LocalPlayer.EnemyMotionReview for results.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
assert(RunService:IsStudio() and RunService:IsClient(), "Run on the Studio Play client")
local player = Players.LocalPlayer
local fx = require(player.PlayerScripts.Client.controllers.EnemyCastFx)
local roster = require(game.ReplicatedStorage.Shared.Enemies.Roster)
local originalReduced = player:GetAttribute("ReducedEffects")
local originalQuality = player:GetAttribute("EffectsQuality")
local camera = workspace.CurrentCamera
local distance = math.clamp((camera.Focus.Position - camera.CFrame.Position).Magnitude, 12, 48)
local focus = camera.CFrame.Position + camera.CFrame.LookVector * distance
local ground = workspace:Raycast(focus + Vector3.yAxis * 7, -Vector3.yAxis * 35)
local origin = if ground then ground.Position else focus
local report = { checked = 0, failures = {}, loadFailures = {}, finished = false }
local function save()
	player:SetAttribute("EnemyMotionReview", HttpService:JSONEncode(report))
end
local function run()
	local missing = fx.Debug().missing
	assert(#missing == 0, "Missing enemy motion profiles: " .. table.concat(missing, ", "))
	local images = {}
	for _, family in fx.Textures do
		for look in family.files do
			local id = family[look]
			assert(id and id:match("^rbxassetid://%d+$"), "Missing group image for " .. family.files[look])
			local label = Instance.new("ImageLabel")
			label.Image = id
			table.insert(images, label)
		end
	end
	ContentProvider:PreloadAsync(images, function(id, status)
		if status ~= Enum.AssetFetchStatus.Success then
			table.insert(report.loadFailures, id .. " " .. status.Name)
		end
	end)
	for _, image in images do
		image:Destroy()
	end
	local keys = {}
	for key in roster.Moves do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, reduced in { false, true } do
		player:SetAttribute("EffectsQuality", if reduced then "Low" else "High")
		player:SetAttribute("ReducedEffects", reduced)
		for start = 1, #keys, 3 do
			local batch = {}
			local duration = 0
			for i = start, math.min(start + 2, #keys) do
				local move = roster.Moves[keys[i]]
				local floor = origin + Vector3.xAxis * ((i - start - 1) * 15)
				local guardian = roster.Templates[move.key:match("^[^.]+")].guardian
				local key = fx.Preview(move.key, floor, -Vector3.zAxis, floor - Vector3.zAxis * 12, guardian)
				local row = { key = key, name = move.key, parts = {} }
				for index, part in move.parts do
					duration = math.max(duration, move.windup + (part.beat or 0) + 0.82)
					row.parts[index] = {}
				end
				table.insert(batch, row)
			end
			local untilTime = os.clock() + duration
			repeat
				RunService.RenderStepped:Wait()
				for _, row in batch do
					local state = fx.Debug(row.key)
					row.windup = row.windup or state.windup
					for index, part in state.parts do
						for field, visible in part do
							if visible then
								row.parts[index][field] = true
							end
						end
					end
				end
			until os.clock() >= untilTime
			for _, row in batch do
				local label = row.name .. (if reduced then " (reduced)" else " (full)")
				if not row.windup then
					table.insert(report.failures, label .. " wind-up crest")
				end
				for i, part in row.parts do
					for _, field in { "head", "crest", "ground", "wake" } do
						if not part[field] then
							table.insert(report.failures, label .. " part " .. i .. " " .. field)
						end
					end
				end
				fx.CancelPreview(row.key)
				report.checked += 1
			end
			save()
		end
	end
end
assert(player:GetAttribute("EnemyMotionReviewRunning") ~= true, "Review is already running")
player:SetAttribute("EnemyMotionReviewRunning", true)
save()
task.spawn(function()
	local ok, err = pcall(run)
	if not ok then
		table.insert(report.failures, tostring(err))
	end
	player:SetAttribute("ReducedEffects", originalReduced)
	player:SetAttribute("EffectsQuality", originalQuality)
	player:SetAttribute("EnemyMotionReviewRunning", nil)
	report.finished = true
	save()
end)
