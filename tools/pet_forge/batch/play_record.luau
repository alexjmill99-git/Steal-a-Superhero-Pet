-- Batch Play recorder timeline (batch pipeline S6). A ModuleScript: prepare_private.py ships it
-- as ReplicatedStorage.Shared.BatchReview.PlayRecord in the PRIVATE duplicate. During Play, in
-- the Server datamodel, run through execute_luau (options override the DEFAULTS below):
--   return require(game.ReplicatedStorage.Shared.BatchReview.PlayRecord)({ species = "S01", phase = "move" })
-- It returns at once and runs in the background; poll ServerStorage:GetAttribute("BatchRecord")
-- (JSON) until done = true.
--
-- Agent loop per batch: run play_camera.luau once on the Client, then for each species and
-- each phase (move, recovery, casts; casts may repeat until every slot has released):
--   video_capture(Client, start) -> execute this with CONFIG.species/phase -> poll until
--   done -> video_capture(stop) -> grid.py video <sheet> <mp4> 4 <marker times>
-- Each pet runs: idle, travel with a left and a right turn, recovery (pet down at home,
-- then healed), and autonomous casts against real field enemies until every listed cast
-- slot has released at least once or CONFIG.castTimeout passes. Markers carry
-- DateTime unix seconds, the same clock as the cast ledger and the video frame_times.
-- For the autonomous S7 gate, start play_probe.luau on the Client first: it samples the
-- follower until workspace attribute BatchRecordState reads "done". Save this phase's final
-- BatchRecord JSON and the probe's JSON side by side for play_gate.py. Server errors logged
-- during the phase are kept in state.errors.
local DEFAULTS = {
	species = "S01",
	phase = "move", -- "move" | "recovery" | "casts"; one video per phase (capture caps at 30 s)
	slots = { 1, 2, 3, 4, 5 }, -- cast slots that must release on camera
	home = nil, -- Vector3; nil = where the character stands now (beside the plot)
	field = Vector3.new(-27, 4, 284), -- standing point facing the first field pack
	fieldLook = Vector3.new(-27, 4, 300),
	idle = 4,
	recovery = 5,
	castTimeout = 25,
}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

return function(opts)
	local CONFIG = table.clone(DEFAULTS)
	for k, v in opts or {} do
		CONFIG[k] = v
	end
	local bridge = game.ServerStorage:WaitForChild("EchowingStudioBridge")
	local player = Players:GetPlayers()[1]
	local state = { species = CONFIG.species, phase = CONFIG.phase, markers = {}, casts = {}, errors = {}, done = false }
	workspace:SetAttribute("BatchRecordState", "running")
	workspace:SetAttribute("BatchRecordMarkers", "[]") -- replicated, so play_probe.luau can window its samples
	local errorConn = game:GetService("LogService").MessageOut:Connect(function(msg, kind)
		if kind == Enum.MessageType.MessageError and #state.errors < 20 then
			table.insert(state.errors, string.sub(msg, 1, 300))
		end
	end)
	local function now()
		return DateTime.now().UnixTimestampMillis / 1000
	end
	local function mark(name)
		table.insert(state.markers, { name = name, t = now() })
		workspace:SetAttribute("BatchRecordMarkers", HttpService:JSONEncode(state.markers))
		game.ServerStorage:SetAttribute("BatchRecord", HttpService:JSONEncode(state))
	end

	local function walk(hum, p)
		hum:MoveTo(p)
		local t = os.clock()
		while (hum.RootPart.Position - p).Magnitude * 1 > 2.5 and os.clock() - t < 4 do
			task.wait(0.1)
		end
	end

	task.spawn(function()
		local ok, err = pcall(function()
			local char = player.Character or player.CharacterAdded:Wait()
			local hum = char:WaitForChild("Humanoid")
			local home = CONFIG.home or char:GetPivot().Position
			local toward = ((CONFIG.field - home) * Vector3.new(1, 0, 1)).Unit
			if CONFIG.phase == "move" then -- about 20 s: idle, travel, left turn, right turn, stop
				char:PivotTo(CFrame.lookAt(home, home + toward))
				bridge:Invoke("seed", player, { species = CONFIG.species, level = 5, role = "Primary" })
				task.wait(1.5)
				mark("idle")
				task.wait(CONFIG.idle)
				mark("travel")
				local left = Vector3.new(toward.Z, 0, -toward.X)
				walk(hum, home + toward * 10)
				mark("turn_left")
				walk(hum, home + toward * 10 + left * 8)
				walk(hum, home + toward * 18 + left * 8)
				mark("turn_right")
				walk(hum, home + toward * 18)
				walk(hum, home + toward * 24)
				mark("stop")
				task.wait(2)
			elseif CONFIG.phase == "recovery" then -- about 10 s: pet down at home, then healed
				char:PivotTo(CFrame.lookAt(home, home + toward))
				bridge:Invoke("seed", player, { species = CONFIG.species, level = 5, role = "Primary", petHP = 0 })
				mark("recovery")
				task.wait(CONFIG.recovery)
				bridge:Invoke("seed", player, { species = CONFIG.species, level = 5, role = "Primary", petHP = 100 })
				mark("healed")
				task.wait(3)
			else -- "casts": at most CONFIG.castTimeout (keep under the 30 s capture cap)
				char:PivotTo(CFrame.lookAt(CONFIG.field, CONFIG.fieldLook))
				bridge:Invoke("clearLedger")
				mark("casts")
				local need = {}
				for _, s in CONFIG.slots do
					need[s] = true
				end
				-- A slot counts once a ledger entry has both released and landed; until then keep
				-- the latest partial entry so a cast still winding up is not recorded as a miss.
				local partial = {}
				local function row(e)
					return { slot = e.slot, accepted = e.acceptedAt, released = e.releasedAt, impact = e.impactAt, target = e.target }
				end
				local deadline = os.clock() + CONFIG.castTimeout
				while next(need) and os.clock() < deadline do
					task.wait(0.5)
					for _, e in bridge:Invoke("ledger") do
						if e.kit == CONFIG.species and e.slot and need[e.slot] then
							if e.releasedAt and e.impactAt then
								need[e.slot] = nil
								partial[e.slot] = nil
								table.insert(state.casts, row(e))
							else
								partial[e.slot] = row(e)
							end
						end
					end
				end
				task.wait(1.5)
				state.missing = {}
				for s in need do
					table.insert(state.missing, s)
					if partial[s] then
						table.insert(state.casts, partial[s])
					end
				end
			end
			mark("end")
		end)
		state.error = if ok then nil else tostring(err)
		errorConn:Disconnect()
		state.done = true
		workspace:SetAttribute("BatchRecordState", "done")
		game.ServerStorage:SetAttribute("BatchRecord", HttpService:JSONEncode(state))
	end)
	return "started " .. CONFIG.species
end
