-- Scene 1 · Meet the adventurer (story-cinematics-plan.md). Rook sprints in from the tower, tells a
-- new player what happened and points at where they are going. The starter menu follows.
--
--   local result = Opening.Play()   yields; "finished", "skipped", "interrupted", "failed" or "busy"
--   Opening.SendOff()               after the choice: "Great pick!", then he runs ahead to the tower
--   Opening.Resident()              puts Rook at his spot by the tower doors, where he waves
--   Opening.Clear()                 removes Rook
--
-- Everything is placed from where the player stands, so all six plots work: Rook takes the clearest
-- lane toward the tower, and the cameras take whichever side of it has the better view.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Director = require(script.Parent.CinematicDirector)
local Guide = require(script.Parent.GuideNpc)

local Opening = {}

local player = Players.LocalPlayer
local vec = Vector3.new

local GAP = 6 -- studs between Rook and the player once he has stopped
local LANE, SHORTEST = 46, 16
local FAN = { 0, 8, -8, 16, -16, 26, -26, 38, -38, 52, -52, 70, -70 }
local HOME_SIDE, HOME_OUT = 13, 11 -- his spot, measured from the tower doors

local NAME = "Rook"
local LINES = {
	"There you are! I need your help!",
	"The Sealkeeper stole every pet and locked them in that tower.",
	"Ten bosses guard them. Beat the bosses, save the pets!",
	"You can't go alone. Pick a partner!",
}
-- The words have just been read as they typed, so a line moves on soon after it lands.
local HOLD = { 1, 1.2, 1.4, 1.9 }
local SEND_OFF = "Great pick! Meet me at the tower!"

local resident -- the Rook who stays in the world between scenes

-- He is never worth stopping the game for: without his model, the caller carries on alone.
local function settle(cframe)
	local ok, rook = pcall(Guide.new, { cframe = cframe })
	if ok then
		resident = rook
	else
		warn("[Opening] no Rook: " .. tostring(rook))
	end
	return resident
end

-- ── The place ─────────────────────────────────────────────────────────────────────────────────

local function flat(v)
	return vec(v.X, 0, v.Z)
end

local function towerDoor()
	local remote = ReplicatedStorage:FindFirstChild("TowerTravel")
	local at = remote and remote:GetAttribute("Entrance")
	if typeof(at) == "Vector3" then
		return at
	end
	local tower = workspace:FindFirstChild("Tower")
	local exterior = tower and tower:FindFirstChild("Exterior")
	local pivot = exterior and exterior:IsA("Model") and exterior:GetBoundingBox().Position
	return if pivot then vec(pivot.X, 0, pivot.Z - 90) else vec(0, 0, 264)
end

local function ignored()
	local list = {}
	for _, other in Players:GetPlayers() do
		table.insert(list, other.Character)
	end
	table.insert(list, workspace:FindFirstChild("EchowingCompanions"))
	table.insert(list, workspace:FindFirstChild("TutorialRoute"))
	table.insert(list, resident and resident.model)
	return list
end

-- Trees, presents and trim are not queryable, so casts pass straight through them. These are the
-- visible ones near a scene, as boxes.
local scenery = {}

local function survey(centre)
	table.clear(scenery)
	local skip = {}
	for _, item in ignored() do
		skip[item] = true
	end
	for _, top in workspace:GetChildren() do
		if not skip[top] then
			for _, part in top:GetDescendants() do
				if part:IsA("BasePart") and not part.CanQuery and part.Transparency < 0.85 then
					local size = part.Size.Magnitude
					if size > 2 and size < 60 and flat(part.Position - centre).Magnitude < 65 + size / 2 then
						table.insert(scenery, { part.CFrame, part.Size / 2 })
					end
				end
			end
		end
	end
end

local function sceneryAhead(from, direction, reach, radius)
	for _, box in scenery do
		local o, d = box[1]:PointToObjectSpace(from), box[1]:VectorToObjectSpace(direction)
		local half = box[2]
		local enter, leave = 0, reach
		for _, axis in { "X", "Y", "Z" } do
			local at, along, edge = o[axis], d[axis], half[axis] + radius
			if math.abs(along) < 1e-5 then
				if math.abs(at) > edge then
					leave = -1
				end
			else
				local a, b = (-edge - at) / along, (edge - at) / along
				enter, leave = math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
			end
			if enter > leave then
				break
			end
		end
		-- Starting inside one does not count: it is beside the subject, not between.
		if enter > 0 and enter <= leave then
			reach = enter
		end
	end
	return reach
end

-- How far a ball travels before it meets something the camera would show. Decoration that has no
-- collision still counts; invisible volumes do not.
local function clearance(from, to, radius)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	params.FilterDescendantsInstances = ignored()
	local reach = to - from
	local open = reach.Magnitude
	for _ = 1, 24 do
		local hit = workspace:Spherecast(from, radius, reach, params)
		if not hit then
			break
		elseif hit.Instance.Transparency < 0.85 then
			open = hit.Distance
			break
		end
		params:AddToFilter(hit.Instance)
	end
	return sceneryAhead(from, reach.Unit, open, radius)
end

local function groundAt(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = ignored()
	local hit = workspace:Raycast(position + vec(0, 6, 0), vec(0, -20, 0), params)
	return hit and hit.Position
end

-- The lane Rook runs in on: as close to the tower's direction as a clear run allows.
local function findLane(ground, toward)
	local best, bestScore
	for _, degrees in FAN do
		local direction = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(toward)
		local from = ground + direction * 3 + vec(0, 2.8, 0)
		local length = 3 + clearance(from, from + direction * (LANE - 3), 1.7)
		-- A run may not start over a drop.
		while length > SHORTEST do
			local floor = groundAt(ground + direction * length)
			if floor and math.abs(floor.Y - ground.Y) < 3 then
				break
			end
			length -= 4
		end
		local score = math.min(length, LANE) - math.abs(degrees) * 0.45
		if not best or score > bestScore then
			best, bestScore = { direction = direction, length = length, turn = degrees }, score
		end
	end
	return best
end

-- Camera places in the lane's own space: x to the camera's side, y up, z behind the player. Rook
-- stops at z = -GAP.
local PLACES = {
	{ vec(3.4, 4.8, 10), vec(0, 3, 0) },
	{ vec(4.4, 3.9, 7), vec(0, 3, 0) },
	{ vec(9, 1.5, -3.2), vec(0, 2.4, -3) },
	{ vec(5.4, 4.6, 3.6), vec(0.8, 3, 0) },
	{ vec(5.5, 4, -7.4), vec(1, 3, -2) },
	{ vec(9, 2.6, -2.2), vec(0, 3, -3) },
}

local function plan(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	local ground = groundAt(root.Position) or root.Position - vec(0, 3, 0)
	survey(ground)
	local door = towerDoor()
	local toward = flat(door - ground)
	toward = if toward.Magnitude > 1 then toward.Unit else flat(root.CFrame.LookVector).Unit
	local lane = findLane(ground, toward)
	local base = CFrame.lookAt(ground, ground + lane.direction)

	local side, most = 1, -1
	for _, try in { 1, -1 } do
		local open = 0
		for _, place in PLACES do
			local eye, look = place[1] * vec(try, 1, 1), place[2] * vec(try, 1, 1)
			local from, to = base * look, base * eye
			open += clearance(from, to, 0.5) / (to - from).Magnitude
		end
		if open > most + 0.05 then
			side, most = try, open
		end
	end
	return {
		root = root,
		ground = ground,
		door = door,
		toward = toward,
		lane = lane,
		base = base,
		side = side,
		open = most / #PLACES,
		rook = base * vec(0, 0, -GAP),
	}
end

-- A camera place, pulled in toward its subject when something stands in the way.
local function view(place, eye, look)
	local side = vec(place.side, 1, 1)
	local to, from = place.base * (eye * side), place.base * (look * side)
	local reach = to - from
	local open = clearance(from, to, 0.5)
	if open < reach.Magnitude - 0.1 then
		to = from + reach.Unit * math.max(open - 0.4, 2)
	end
	return to
end

local function spot(place, look)
	return place.base * (look * vec(place.side, 1, 1))
end

-- ── Scene 1 ───────────────────────────────────────────────────────────────────────────────────

-- The player turns to watch him come. Waits for the Director to have pinned the character.
local function faceLane(scene, place)
	local root, limit = place.root, os.clock() + 1.3
	while not root.Anchored and os.clock() < limit do
		scene:wait()
	end
	if not root.Anchored then
		return
	end
	local from, started = root.CFrame, os.clock()
	local to = CFrame.lookAt(from.Position, from.Position + place.lane.direction)
	repeat
		local u = math.min((os.clock() - started) / 0.35, 1)
		root.CFrame = from:Lerp(to, u * u * (3 - 2 * u))
		scene:wait()
	until u >= 1
end

local function run(scene, place)
	local rook = scene.rook
	local head = place.ground + vec(0, 4.4, 0)
	local function say(index, face, clip)
		rook:Speak(true)
		return scene:say(LINES[index], {
			face = face,
			clip = clip,
			hold = HOLD[index],
			typed = function()
				rook:Speak(false)
			end,
			box = { name = NAME, portrait = Guide.Portrait },
		})
	end

	-- 1 · Behind the player, already moving, as he sprints in waving.
	scene:spawn(faceLane, scene, place)
	rook:LookAt(head)
	rook:Express("Open")
	rook:Overlay("Wave")
	scene:shot({
		{ 0, view(place, vec(3.4, 4.8, 10), vec(0, 3, 0)), spot(place, vec(-0.6, 3, -14)), 56 },
		{ 2.4, view(place, vec(4.4, 3.9, 7), vec(0, 3, 0)), spot(place, vec(0, 2.7, -8)), 48 },
	}, { flowIn = true, flowOut = true })
	local there = false
	scene:spawn(function()
		there = rook:RunTo({ place.rook }, { skid = true, after = "Breath" })
		scene.arrived = true
	end)
	while not scene.planted and not scene.arrived do
		scene:wait()
	end

	-- 2 · Low, from the side: the skid and the catch of breath.
	rook:Overlay(nil)
	scene:shot({
		{ 0, view(place, vec(9, 1.5, -3.2), vec(0, 2.4, -3)), spot(place, vec(0, 2.6, -3.6)), 52 },
		{ 2.2, view(place, vec(8, 1.7, -3.6), vec(0, 2.4, -3)), spot(place, vec(0, 2.9, -3.4)), 50 },
	})
	while not scene.arrived do
		scene:wait()
	end
	if not there then
		rook:Place(CFrame.lookAt(place.rook, place.ground))
	end
	rook:Turn(-place.lane.direction, 0.3)
	rook:Express("Tired")
	scene:wait(1.05)

	-- 3 · Over the player's shoulder. A slow push covers both lines.
	local shoulder = view(place, vec(5.4, 4.6, 3.6), vec(0.8, 3, 0))
	scene:shot({
		{ 0, shoulder, spot(place, vec(0.5, 3.5, -6)), 46 },
		{ 9, shoulder:Lerp(spot(place, vec(0.6, 3.2, -6)), 0.13), spot(place, vec(0.4, 3.6, -6)), 43 },
	})
	rook:Express("Open")
	rook:Play("Talk")
	say(1, "Open", "Talk")
	rook:Express("Worried")
	rook:Play("Worried")
	say(2, "Worried", "Worried")

	-- 4 · The player's own avatar takes it in, with only the edge of Rook in the shot.
	scene:hush()
	scene:shot({
		{ 0, view(place, vec(5.6, 4, -7.6), vec(1, 3, -2)), spot(place, vec(-0.2, 2.9, 0)), 43 },
		{ 2.2, view(place, vec(5.2, 3.9, -6.8), vec(1, 3, -2)), spot(place, vec(0, 3, 0)), 43 },
	})
	scene:wait(0.2)
	local stop = Guide.Perform(player.Character, "React")
	if stop then
		scene:own(stop)
		scene:wait(1.95)
	else
		scene:wait(1)
	end

	-- 5 · He turns and points; the camera climbs the tower and holds.
	local tower = place.toward
	-- Low and close, off his shoulder: he stands against the sky on one side with his arm out, and the
	-- tower fills the other. The side with the clearer look at it wins; his pointing arm breaks a tie.
	local across = vec(-tower.Z, 0, tower.X)
	local chest = place.rook + vec(0, 3, 0)
	local stand, off, clearest = nil, across, -math.huge
	for _, side in { 1, -1 } do
		local from = chest + across * side * 5.4 - tower * 4.9 - vec(0, 1.5, 0)
		local reach = from - chest
		local open = clearance(chest, from, 0.5)
		if open < reach.Magnitude - 0.1 then
			from = chest + reach.Unit * math.max(open - 0.4, 3)
		end
		local seen = if side == 1 then 0.4 else 0
		for _, target in
			{ vec(-24, 14, 0), vec(24, 14, 0), vec(0, 14, 0), vec(-20, 55, 0), vec(20, 55, 0), vec(0, 90, 0) }
		do
			local at = place.door + across * target.X + vec(0, target.Y, 0)
			seen += clearance(from, from + (at - from).Unit * 60, 0.6) / 60
		end
		-- The player may not stand in the way.
		local toPlayer = flat(place.ground - from)
		if toPlayer.Unit:Dot((tower - across * side * 0.45).Unit) > 0.5 then
			seen -= 3
		end
		if seen > clearest then
			stand, off, clearest = from, across * side, seen
		end
	end
	local function up(degrees, turn)
		local a, b = math.rad(degrees), math.rad(turn)
		local ahead = tower * math.cos(b) - off * math.sin(b)
		return stand + (ahead * math.cos(a) + vec(0, math.sin(a), 0)) * 60
	end
	rook:LookAt(place.door + vec(0, 90, 0))
	rook:Turn(tower, 0.35)
	rook:Express("Determined")
	scene:shot({
		{ 0, stand, up(12, 30), 56 },
		{ 0.7, stand, up(13, 29), 56 },
		{ 2.8, stand + tower * 0.4, up(22, 22), 66 },
		{ 5, stand + tower * 0.7, up(23, 21), 65 },
	})
	scene:wait(0.25)
	rook:Play(if off == across then "Point" else "PointLeft") -- the arm nearer the camera
	say(3, "Determined", "Talk")
	scene:hush()

	-- 6 · A wagged finger, a leap they share, then his open hand as the camera swings in behind the player.
	rook:LookAt(head)
	rook:Turn(-place.lane.direction, 0.01)
	rook:Express("Smile")
	scene:shot({
		{ 0, view(place, vec(9, 2.6, -2.2), vec(0, 3, -3)), spot(place, vec(0, 3.4, -3)), 50 },
		{ 1.1, view(place, vec(8.8, 2.1, -2), vec(0, 3, -3)), spot(place, vec(0, 3.9, -3)), 57 },
		{ 1.7, view(place, vec(8.4, 2.1, -1.8), vec(0, 3, -3)), spot(place, vec(0, 4.1, -3)), 58 },
		{ 3.3, view(place, vec(5.2, 4.6, 3.2), vec(0.8, 3, 0)), spot(place, vec(-0.9, 3.4, -5)), 44 },
	})
	rook:Play("Rally", { after = "Idle" })
	scene:spawn(function()
		scene:wait(0.92)
		local rest = Guide.Perform(player.Character, "Hop")
		if rest then
			scene:own(rest)
		end
	end)
	say(4, "Open", "Talk")
	scene:hush()
end

function Opening.Play(options)
	options = options or {}
	if Director.Active() then
		return "busy"
	end
	Opening.Clear()
	local place
	local result, problem = Director.Play({
		name = "Opening",
		reduced = options.reduced,
		hidePet = true,
		returnTime = 0, -- through black: the starter menu opens behind it
		limit = 45,
		prepare = function(scene)
			local character = player.Character
			assert(character and character:FindFirstChild("HumanoidRootPart"), "no character")
			place = plan(character)
			scene.place = place
			local start = place.base * CFrame.new(0, 0, -math.max(place.lane.length, SHORTEST) - 1)
			local floor = groundAt(start.Position)
			scene.rook = scene:own(Guide.new({
				cframe = CFrame.lookAt(
					floor or start.Position,
					vec(place.ground.X, (floor or start.Position).Y, place.ground.Z)
				),
				onMark = function(mark)
					if mark == "Plant" then
						scene.planted = true
					end
				end,
			}))
		end,
		run = function(scene)
			run(scene, place)
		end,
	})
	-- He is still standing there when the menu's view of the base opens.
	if place and result ~= "interrupted" and settle(CFrame.lookAt(place.rook, place.ground)) then
		resident:LookAt(place.ground + vec(0, 4.4, 0))
	end
	return result, problem, place
end

-- ── After the choice ──────────────────────────────────────────────────────────────────────────

-- Beside the tower doors on the side nearer the plots he can reach, facing the plaza.
local function homeSpot()
	local door = towerDoor()
	survey(door)
	local tower = workspace:FindFirstChild("Tower")
	local exterior = tower and tower:FindFirstChild("Exterior")
	local centre = exterior and exterior:IsA("Model") and exterior:GetBoundingBox().Position or door + vec(0, 0, 100)
	local out = flat(door - centre)
	out = if out.Magnitude > 1 then out.Unit else vec(0, 0, -1)
	local across = vec(-out.Z, 0, out.X)
	local best, most = nil, -1
	for _, side in { 1, -1 } do
		for _, extra in { 0, 4, 8 } do
			local at = groundAt(door + across * side * (HOME_SIDE + extra) + out * HOME_OUT)
			if at then
				-- Room around him, and a clear view from the plaza.
				local chest, room = at + vec(0, 3, 0), 0
				for turn = 0, 315, 45 do
					local way = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(out)
					room += clearance(chest, chest + way * 6, 0.8)
				end
				room += clearance(chest, chest + out * 24, 0.8) - extra
				if room > most then
					best, most = at, room
				end
			end
		end
	end
	local at = best or door + out * HOME_OUT
	return CFrame.lookAt(at, at + out)
end

function Opening.Resident()
	Opening.Clear()
	local home = homeSpot()
	if settle(home) then
		resident:Home(home)
	end
	return resident
end

local function route(from, to)
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
	local ok = pcall(path.ComputeAsync, path, from + vec(0, 1, 0), to + vec(0, 1, 0))
	local points = {}
	if ok and path.Status == Enum.PathStatus.Success then
		for i, waypoint in path:GetWaypoints() do
			if i > 1 then
				table.insert(points, waypoint.Position)
			end
		end
	end
	if #points == 0 then
		points = { to }
	end
	return points
end

function Opening.SendOff(options)
	options = options or {}
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or Director.Active() then
		return "busy"
	end
	if not resident then
		local place = plan(character)
		if not settle(CFrame.lookAt(place.rook, place.ground)) then
			return "failed"
		end
	end
	local rook, home = resident, homeSpot()
	local at = rook:GroundCFrame()
	survey(at.Position)
	local points
	local result = Director.Play({
		name = "SendOff",
		reduced = options.reduced,
		returnTime = 0.55,
		limit = 12,
		run = function(scene)
			scene:spawn(function()
				points = route(at.Position, home.Position)
			end)
			local body = root.Position
			local gaze = flat(body - at.Position)
			gaze = if gaze.Magnitude > 0.5 then gaze.Unit else at.LookVector
			local across = vec(-gaze.Z, 0, gaze.X)
			local focus = at.Position + vec(0, 3, 0)
			local eye, open = nil, -1
			for _, side in { 1, -1 } do
				local try = focus + gaze * 9.4 + across * side * 5.4 + vec(0, 1.6, 0)
				local free = clearance(focus, try, 0.5)
				if free > open then
					eye, open = focus + (try - focus).Unit * math.max(free - 0.3, 3), free
				end
			end
			rook:Turn(gaze, 0.2)
			rook:LookAt(body + vec(0, 1.5, 0))
			rook:Express("Open")
			local aim = focus + vec(0, 1.1, 0)
			scene:shot({ { 0, eye, aim, 50 }, { 2.6, eye:Lerp(focus, 0.08), aim, 48 } })
			rook:Play("Cheer", { after = "Idle" })
			rook:Speak(true)
			scene:say(SEND_OFF, {
				face = "Open",
				clip = "Talk",
				hold = 1.1,
				typed = function()
					rook:Speak(false)
				end,
				box = { name = NAME, portrait = Guide.Portrait },
			})
			scene:hush()
		end,
	})
	rook:Speak(false)
	rook:Express("Smile")
	rook:LookAt(nil)
	-- The player is free again; he runs on ahead of them.
	task.spawn(function()
		if resident ~= rook then
			return
		end
		local arrived = rook:RunTo(points or { home.Position }, { skid = true })
		if arrived and resident == rook then
			rook:Home(home)
		end
	end)
	return result
end

function Opening.Clear()
	local old = resident
	resident = nil
	if old then
		old:Destroy()
	end
end

return Opening
