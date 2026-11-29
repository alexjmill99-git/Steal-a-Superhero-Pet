-- Client probe for the autonomous S7 gate (batch pipeline, autonomous mode). A ModuleScript:
-- prepare_private.py ships it as ReplicatedStorage.Shared.BatchReview.PlayProbe in the PRIVATE
-- duplicate. Just before starting a PlayRecord phase on the Server, run in the Client datamodel:
--   return require(game.ReplicatedStorage.Shared.BatchReview.PlayProbe)({ species = "S01" })
-- It returns at once and samples in the background:
--   * the equipped follower's horizontal distance to the avatar's root
--   * every Bone's Transform rotation angle in degrees (PetController writes these on the client)
--   * client error messages
-- and, once per run, a static audit:
--   * world UI under the follower (BillboardGui / SurfaceGui MaxDistance and sizing)
--   * the species' card portraits from the shared PetHolo renderer, 4:5 and 2:3
-- Sampling starts when workspace attribute BatchRecordState reads "running" and stops when it
-- reads "done" (set by play_record.luau), or after CONFIG.maxSeconds. To keep agent tokens
-- low the probe summarises its samples per window between the recorder's markers (replicated
-- through workspace attribute BatchRecordMarkers): sample count, follower presence, largest
-- distance and each bone's angle range. Raw samples are kept only with CONFIG.keepSamples.
-- Read the result (about 1 KB) with:
--   return workspace.CurrentCamera:FindFirstChild("BatchProbe").Value
-- and save it next to the phase's BatchRecord JSON for play_gate.py.
local DEFAULTS = {
	species = "S01",
	hz = 5,
	startTimeout = 15,
	maxSeconds = 40,
	keepSamples = false,
}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local LogService = game:GetService("LogService")

return function(opts)
	local CONFIG = table.clone(DEFAULTS)
	for k, v in opts or {} do
		CONFIG[k] = v
	end
	local player = Players.LocalPlayer
	local cam = workspace.CurrentCamera

	local out = cam:FindFirstChild("BatchProbe") or Instance.new("StringValue")
	out.Name = "BatchProbe"
	out.Parent = cam
	local state = { species = CONFIG.species, bones = {}, errors = {}, done = false }
	local samples = {}
	local function flush()
		out.Value = HttpService:JSONEncode(state)
	end
	flush()

	local function now()
		return DateTime.now().UnixTimestampMillis / 1000
	end
	local function round(x, n)
		local m = 10 ^ n
		return math.floor(x * m + 0.5) / m
	end

	local function follower()
		for _, m in workspace:GetDescendants() do
			if
				m:IsA("Model")
				and m:GetAttribute("OwnerUserId") == player.UserId
				and m:GetAttribute("SpeciesId") == CONFIG.species
				and m.Parent
				and m.Parent.Name ~= "Pen"
			then
				return m
			end
		end
		return nil
	end

	local function boneAngle(b)
		local _, angle = b.Transform:ToAxisAngle()
		return round(math.deg(math.abs(angle)), 2)
	end

	local function auditUi(pet)
		local rows, seen = {}, {}
		local function check(g)
			if seen[g] then
				return
			end
			seen[g] = true
			local row = { path = g:GetFullName(), class = g.ClassName, maxDistance = g.MaxDistance, ok = true, why = {} }
			if not (g.MaxDistance > 0 and g.MaxDistance < 10000) then
				row.ok = false
				table.insert(row.why, "MaxDistance not finite")
			end
			if g:IsA("BillboardGui") then
				local s = g.Size
				row.size = { s.X.Scale, s.X.Offset, s.Y.Scale, s.Y.Offset }
				if s.X.Offset ~= 0 or s.Y.Offset ~= 0 then
					row.ok = false
					table.insert(row.why, "pixel offset in Size")
				end
			end
			table.insert(rows, row)
		end
		for _, g in pet:GetDescendants() do
			if g:IsA("BillboardGui") or g:IsA("SurfaceGui") then
				check(g)
			end
		end
		-- Guis parented elsewhere but adorned to the follower.
		for _, g in player.PlayerGui:GetDescendants() do
			if (g:IsA("BillboardGui") or g:IsA("SurfaceGui")) and g.Adornee and g.Adornee:IsDescendantOf(pet) then
				check(g)
			end
		end
		-- Keep the reply small: a count, plus full rows only for failures.
		local failed = {}
		for _, row in rows do
			if not row.ok then
				table.insert(failed, row)
			end
		end
		return { count = #rows, failed = failed }
	end

	local function auditPortraits()
		local result = {}
		local ok, err = pcall(function()
			local Holo = require(player.PlayerScripts:WaitForChild("Client", 5).ui.PetHolo)
			for _, tall in { false, true } do
				local key = if tall then "tall" else "card"
				local want = if tall then Holo.packAspect else Holo.aspect
				local uri, _, rect, painted = Holo.front(CONFIG.species, tall)
				local aspect = if rect and rect.Y > 0 then rect.X / rect.Y else nil
				result[key] = {
					uri = uri ~= nil and uri ~= "",
					painted = painted == true,
					aspect = aspect and round(aspect, 4),
					want = round(want, 4),
				}
			end
		end)
		if not ok then
			result.error = tostring(err)
		end
		return result
	end

	local errorConn = LogService.MessageOut:Connect(function(msg, kind)
		if state.sampling and kind == Enum.MessageType.MessageError and #state.errors < 20 then
			table.insert(state.errors, string.sub(msg, 1, 300))
		end
	end)

	task.spawn(function()
		local t0 = os.clock()
		while workspace:GetAttribute("BatchRecordState") ~= "running" and os.clock() - t0 < CONFIG.startTimeout do
			task.wait(0.05)
		end
		state.started = workspace:GetAttribute("BatchRecordState") == "running"
		state.sampling = true
		local stop = os.clock() + CONFIG.maxSeconds
		local audited = false
		while os.clock() < stop and workspace:GetAttribute("BatchRecordState") ~= "done" do
			local pet = follower()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local s = { t = round(now(), 3) }
			if pet and root then
				local d = (pet:GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
				s.dist = round(d.Magnitude, 3)
				local angles = {}
				for _, b in pet:GetDescendants() do
					if b:IsA("Bone") then
						angles[b.Name] = boneAngle(b)
						state.bones[b.Name] = true
					end
				end
				s.bones = angles
				if not audited then
					task.wait(0.5) -- labels are built a moment after the follower spawns
					state.ui = auditUi(pet)
					state.portraits = auditPortraits()
					audited = true
				end
			end
			table.insert(samples, s)
			task.wait(1 / CONFIG.hz)
		end
		state.sampling = false
		errorConn:Disconnect()
		state.timedOut = workspace:GetAttribute("BatchRecordState") ~= "done"
		local ok, markers = pcall(HttpService.JSONDecode, HttpService, workspace:GetAttribute("BatchRecordMarkers") or "[]")
		markers = if ok then markers else {}
		state.windows = {}
		for i = 1, #markers - 1 do
			local w = { from = markers[i].name, to = markers[i + 1].name, n = 0, present = 0, ranges = {} }
			local lo, hi = {}, {}
			for _, s in samples do
				if s.t >= markers[i].t and s.t <= markers[i + 1].t then
					w.n += 1
					if s.dist then
						w.present += 1
						w.maxDist = math.max(w.maxDist or 0, s.dist)
						for name, a in s.bones do
							lo[name] = math.min(lo[name] or a, a)
							hi[name] = math.max(hi[name] or a, a)
						end
					end
				end
			end
			for name in lo do
				w.ranges[name] = round(hi[name] - lo[name], 2)
			end
			table.insert(state.windows, w)
		end
		state.sampleCount = #samples
		if CONFIG.keepSamples then
			state.samples = samples
		end
		state.done = true
		flush()
	end)
	return "probe started " .. CONFIG.species
end
