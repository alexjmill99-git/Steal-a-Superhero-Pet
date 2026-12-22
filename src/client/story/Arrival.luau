-- Connects Rook to a player's first visit (story-cinematics-plan.md, scene 1). TutorialController
-- owns when; this owns what plays, and that nothing here can hold the game up.
--
--   Arrival.Opening(done)   before the starter menu. True once it may open; false while the scene
--                           plays, and done() follows.
--   Arrival.SendOff(done)   after the choice. done() follows the goodbye, or at once without it.
--   Arrival.Returning()     a player who already has a starter: Rook waits by the tower doors.

local Players = game:GetService("Players")

local Arrival = {}

local player = Players.LocalPlayer
local BODY_LIMIT, SPLASH_LIMIT = 8, 4 -- seconds to wait for a character, then for the join screen
local OPENING_LIMIT, SENDOFF_LIMIT = 55, 16 -- past the scenes' own limits

local stage = "New" -- New | Playing | Played
local settled = false
local scenes

local function opening()
	if scenes == nil then
		local ok, result = pcall(function()
			return require(script.Parent.OpeningScene)
		end)
		if not ok then
			warn("[Arrival] " .. tostring(result))
		end
		scenes = ok and result
	end
	return scenes
end

-- Runs one scene and calls back exactly once: at its end, on an error, or at the limit.
local function run(name, limit, done)
	local over = false
	local function finish()
		if not over then
			over = true
			done()
		end
	end
	task.delay(limit, function()
		if not over then
			warn("[Arrival] " .. name .. " did not end")
			require(script.Parent.CinematicDirector).Skip()
			finish()
		end
	end)
	task.spawn(function()
		local ok, problem = pcall(function()
			local module = opening()
			if module then
				local result, reason = module[name]()
				if result == "failed" then
					warn("[Arrival] " .. name .. ": " .. tostring(reason))
				end
			end
		end)
		if not ok then
			warn("[Arrival] " .. name .. ": " .. tostring(problem))
		end
		finish()
	end)
end

local function bodyReady()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") ~= nil
end

-- The join screen waits to be told what comes next. The tutorial's cover is black behind it.
local function clearSplash()
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local splash = gui and gui:FindFirstChild("PrismJoin")
	if splash then
		splash:SetAttribute("Destination", "Opening")
		local limit = os.clock() + SPLASH_LIMIT
		while splash.Parent and os.clock() < limit do
			task.wait()
		end
	end
end

function Arrival.Playing()
	return stage == "Playing"
end

function Arrival.Opening(done)
	if stage ~= "New" then
		return stage == "Played"
	end
	stage, settled = "Playing", true
	task.spawn(function()
		local limit = os.clock() + BODY_LIMIT
		while not bodyReady() and os.clock() < limit do
			task.wait()
		end
		clearSplash()
		run("Play", OPENING_LIMIT, function()
			-- He would stand in front of the pets. The send-off brings him back.
			local module = opening()
			if module then
				pcall(module.Clear)
			end
			stage = "Played"
			done()
		end)
	end)
	return false
end

function Arrival.SendOff(done)
	if stage ~= "Played" then
		done()
		return
	end
	run("SendOff", SENDOFF_LIMIT, done)
end

function Arrival.Returning()
	if settled then
		return
	end
	settled = true
	task.delay(3, function()
		local module = opening()
		if module then
			pcall(module.Resident)
		end
	end)
end

return Arrival
