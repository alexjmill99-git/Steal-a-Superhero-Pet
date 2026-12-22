--!nonstrict
-- The server owns the first trip, including interrupted runs. Only animate
-- confirmed transitions. The guide and picker start on the same render.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local Progression = require(ReplicatedStorage.Shared.Progression)
local PetStats = require(ReplicatedStorage.Shared.Pets.Echowing)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Panel = require(script.Parent.ObjectivePanel)
local Waypoint = require(script.Parent.Waypoint)
local Spotlight = require(script.Parent.Spotlight)
local Arrival = require(script.Parent.Parent.story.Arrival)

local player = Players.LocalPlayer
local changed = Instance.new("BindableEvent")
local Controller = { Changed = changed.Event }

local function visibility(result)
	local net = ReplicatedStorage:FindFirstChild("EchowingNet")
	local signal = net and net:FindFirstChild("TripVisibility")
	if signal then
		pcall(function()
			signal:FireServer(result)
		end)
	end
end

local OBJECTIVE_DELAY = 0.2 -- the first objective appears 0.2 s after the world (Fresh 00:48.8–00:49.0)
-- Failure safety: the cover lifts by itself after this long. Twelve seconds, not six: a Studio profile
-- takes about nine to load, and at six the plot showed for three seconds before the pack screen.
local COVER_LIMIT = 12
local started = false
local startedAt: number? = nil
local live = true
local route = nil
local phase = "Loading" -- Loading | Pack | Handoff | Steps | Done
local packDone = false
local handoffUntil = 0
local shown = nil -- step index on screen (guidance and panel)
local guided = nil -- step index the guidance is aimed at
local preview = nil -- { index, progress }
local closeMenu = { { control = "Close", side = "left" } }
local finishedMenu
local completedMenu = { EquipBest = "Pets", Pen = "Pen", Health = "Upgrades" }
local armAt = 0
local lesson
local rebirthNav = { { control = "Rebirth", side = "right" } }
local rebirthAction = { { control = "RebirthAction", side = "top" } }
local rebirthSeen = false
local rebirthUntil = 0
local face = nil -- the version of the shown step on screen (Tutorial.At)
local presenters = {} -- step id → scene to play before it (Controller.Before)
local presented = {}
local marks = {} -- name → os.clock(), for the timing report

local function mark(name)
	if not marks[name] then
		marks[name] = os.clock()
	end
end

local function setPhase(nextPhase)
	if phase ~= nextPhase then
		phase = nextPhase
		mark(nextPhase)
		changed:Fire()
	end
end

-- The step arrives twice: as the player attribute (set the moment the server advances) and in
-- the profile snapshot (sent with every reply). Whichever changed last is the step.
local stepValue: number? = nil
local snapshotStep: number? = nil

local function readAttribute()
	local attribute = player:GetAttribute("TutorialStep")
	if type(attribute) == "number" then
		stepValue = attribute
	end
end

local function readSnapshot()
	local value = Roles.Snapshot().tutorial
	if value ~= snapshotStep then
		snapshotStep = value
		if type(value) == "number" and Roles.Snapshot().ready then
			stepValue = value
		end
	end
end

local function serverStep(): number
	return stepValue or 0
end

local function guardianDamage(zone: string): number
	for _, model in CollectionService:GetTagged("BatEnemy") do
		-- Spectators never feed the player's bar. During wake-up the target can
		-- still be nil, but the encounter owner is already authoritative.
		local owner = model:GetAttribute("EncounterOwner")
		local target = model:GetAttribute("EnemyTargetUserId")
		if
			model:GetAttribute("EnemyZone") == zone
			and model:GetAttribute("EnemyGuardian") == true
			and (owner == player.UserId or (not owner and target == player.UserId))
			and (not target or target == player.UserId)
		then
			local hp = tonumber(model:GetAttribute("EnemyHP"))
			local maxHp = tonumber(model:GetAttribute("EnemyMaxHP"))
			if hp and maxHp and maxHp > 0 and model:GetAttribute("EnemyRespawnAt") == nil then
				return math.clamp(1 - hp / maxHp, 0, 1)
			end
		end
	end
	return 0
end

local function barValue(def): (number, string?)
	if def.bar == "guardian" and def.pointer then
		return guardianDamage(def.pointer.zone)
	elseif def.bar == "level" then
		-- Power is what a kill adds, so every kill moves the bar.
		local power = player:GetAttribute("BatPower") or 0
		local level = math.min(player:GetAttribute("BatPlayerLevel") or 1, def.goal)
		return math.clamp(power / PetStats.PowerAtLevel(def.goal), 0, 1), "Level " .. level .. " / " .. def.goal
	end
	return 0
end

local function stepAt(index: number?)
	local def = index and Tutorial.Steps[index]
	return if def then Tutorial.At(def, player:GetAttribute("TowerFloor"), player:GetAttribute("TowerStage")) else nil
end

local function panelStep(index: number?)
	local def = stepAt(index)
	-- Hidden steps still need a destination when the player closes their menu.
	return if def and (not def.hidden or not route) then def else nil
end

local function aim(index: number?)
	guided = index
	local def = stepAt(index)
	face = def
	Spotlight.SetRoute(route)
	Waypoint.SetScreenHidden(route ~= nil)
	Panel.SetMenuHidden(route ~= nil)
	if not def then
		Waypoint.Set(nil)
		Spotlight.Set(nil)
		return
	end
	if finishedMenu and route == finishedMenu then
		Waypoint.Set(nil)
		Spotlight.Set(closeMenu)
		return
	end
	local pointer = def.pointer
	if pointer and pointer.kind == "hud" then
		Waypoint.Set(nil)
		Spotlight.Set(if not route or route == (pointer.route or "Pets") then pointer.chain else nil)
	else
		Waypoint.Set(pointer)
		Spotlight.Set(if def.panel and route == def.panel.route then def.panel.chain else nil)
	end
end

-- A story scene that plays between two objectives, once per visit. It may fail or hang: guidance
-- waits SCENE_LIMIT at most, and the next objective is already on the panel behind it.
local SCENE_LIMIT = 45
local function present(old, index)
	local id = Tutorial.Steps[index].id
	local scene = presenters[id]
	if not scene or presented[id] or not old or Tutorial.Index[old.id] ~= index - 1 then
		return nil
	end
	presented[id] = true
	return function()
		local finished = false
		task.spawn(function()
			local ok, err = pcall(scene)
			if not ok then
				warn("Tutorial scene " .. id .. " failed: " .. tostring(err))
			end
			finished = true
		end)
		local limit = os.clock() + SCENE_LIMIT
		while not finished and shown == index and os.clock() < limit do
			task.wait()
		end
	end
end

local function show(index: number)
	local old = shown and Tutorial.Get(shown)
	finishedMenu = if old and index > shown and completedMenu[old.id] == route then route else nil
	Waypoint.Set(nil)
	Spotlight.Set(nil)
	local visible = panelStep(index)
	local value = if visible then (barValue(visible)) else 0
	-- Entering the tower passes the free upgrade by. Only a claimed one earns the beat.
	local passed = old and old.id == "Health" and Progression.Rank(Roles.Snapshot(), "health") == 0
	if shown == nil or index < shown or passed then
		-- Rejoin, or the server sent the objective back (lost cargo): no completion beat.
		shown = index
		Panel.Show(visible, value)
		aim(index)
	elseif index > shown then
		-- One beat however far the step jumped; the newest step follows it.
		shown = index
		mark("Step" .. index)
		local scene = present(old, index)
		Panel.Complete(visible, value, function()
			if scene then
				scene()
			end
			if shown == index then
				-- The player may have changed floors during the beat.
				local latest = panelStep(index)
				if latest ~= visible then
					Panel.Show(latest, if latest then (barValue(latest)) else 0)
				end
				aim(index)
			end
		end)
	end
	changed:Fire()
end

local function clear()
	lesson, finishedMenu = nil, nil
	shown, guided, face = nil, nil, nil
	Panel.Hide()
	Waypoint.Set(nil)
	Spotlight.Set(nil)
end

-- The first rebirth hint is independent of onboarding. Later slots only have
-- the personal first-clear notice and the ordinary Upgrades / Worlds listings.
local function updateLesson(snapshot)
	local done = math.max(snapshot.rebirths or 0, player:GetAttribute("Rebirths") or 0)
	local ready = done == 0 and (snapshot.playerLevel or 1) >= Progression.RebirthLevel(0)
	local nextLesson
	if ready and (route == "Rebirth" or route == "Rebirth progress") then
		-- Opening the menu consumes its navigation hint. Even a quick Back or
		-- a delayed snapshot after Confirm must not restart the same cue.
		rebirthSeen, rebirthUntil = true, 0
		nextLesson = rebirthAction
	elseif ready and not route and player:GetAttribute("AtHome") and (not rebirthSeen or os.clock() < rebirthUntil) then
		if not rebirthSeen then
			rebirthSeen, rebirthUntil = true, os.clock() + 12
		end
		nextLesson = rebirthNav
	end
	Spotlight.SetRoute(route)
	if nextLesson == lesson then
		return
	end
	lesson = nextLesson
	Panel.Hide()
	if lesson == rebirthNav then
		Panel.SetMenuHidden(false)
		Panel.Show(
			{ id = "Rebirth", text = "Your first rebirth is ready", sub = "Open Rebirth to review the reset and boosts" },
			0
		)
	end
	Spotlight.Set(lesson)
end

local refresh
function refresh()
	if preview then
		return
	end
	if not live then
		clear()
		return
	end
	local snapshot = Roles.Snapshot()
	if not snapshot.ready or player.Presence == Enum.PlayerPresence.Loading then
		setPhase("Loading")
		clear()
		return
	end
	mark("Ready")
	if not snapshot.starter and not snapshot.owned and not next(snapshot.roster or {}) then
		packDone = false
		if phase ~= "Pack" then
			clear()
			-- Rook's opening scene comes first. The phase stays Loading, so Cover holds behind it.
			if not Arrival.Opening(refresh) then
				changed:Fire()
				return
			end
			setPhase("Pack")
		end
		return
	end
	if phase == "Pack" and not packDone then
		return -- the grant landed; the reveal is still on screen
	end
	if phase == "Handoff" and os.clock() < handoffUntil then
		return -- the world is up; the first objective follows OBJECTIVE_DELAY later
	end
	Arrival.Returning()
	local step = serverStep()
	if step < 1 or Tutorial.Done(step) then
		if phase == "Steps" and shown and shown < Tutorial.Complete then
			mark("Complete")
			-- Leave the newly restored controls free. The normal Rebirth tile
			-- remains available without a second spotlight on the same frame.
			rebirthSeen, rebirthUntil = true, 0
		end
		if phase ~= "Done" then
			clear()
		end
		setPhase("Done")
		if Tutorial.Done(step) then
			updateLesson(snapshot)
		end
		return
	end
	if phase ~= "Steps" then
		setPhase("Steps")
		mark("Control")
	end
	if shown ~= step then
		show(step)
	end
end

-- ── Public ─────────────────────────────────────────────────────────────────────────────────────

function Controller.Phase(): string
	return phase
end

-- Black over the world and HUD while the profile is still loading: a new player goes from the
-- loading screen to the picker without a glimpse of the plot. It lifts by itself after COVER_LIMIT.
function Controller.Cover(): boolean
	if live and phase == "Loading" and Arrival.Playing() then
		return true
	end
	return live and phase == "Loading" and startedAt ~= nil and os.clock() - startedAt < COVER_LIMIT
end

-- Offers, Rewards, the upgrade alert and menu tabs open after the pen lesson. The remaining steps
-- run beside them (ftue-fixes-plan.md C1).
function Controller.PostControls(): boolean
	return phase == "Done" or (phase == "Steps" and Tutorial.Settled(serverStep()))
end

-- Story scenes hook in here: Controller.Before("Bank", reveal), Controller.Before("Climb", teaser).
-- The scene runs after that step's predecessor completes on screen, and may yield until it is over.
function Controller.Before(id: string, scene: () -> ())
	assert(Tutorial.Index[id], "Unknown tutorial step " .. id)
	presenters[id] = scene
end

function Controller.StepId(): string?
	local def = phase == "Steps" and Tutorial.Steps[serverStep()]
	return if def then def.id else nil
end

local shopLesson = { Pen = "Pen", Trails = "Trail", Auras = "Aura" }
function Controller.SetRoute(nextRoute)
	if nextRoute == "StarterPack" then
		nextRoute = nil
	end
	if route == nextRoute then
		return
	end
	if route == "Pen" and phase == "Done" then
		visibility("PenClosed")
	end
	if live and phase == "Done" then
		local net = ReplicatedStorage:FindFirstChild("EchowingNet")
		local signal = net and net:FindFirstChild("TripVisibility")
		if signal and shopLesson[route] then
			signal:FireServer("LessonClose", shopLesson[route])
		end
		if signal and shopLesson[nextRoute] and nextRoute ~= "Pen" then
			signal:FireServer("LessonVisit", shopLesson[nextRoute])
		end
	end
	route = nextRoute
	finishedMenu = nil
	if preview then
		aim(preview.index)
	elseif phase == "Steps" then
		-- Showing the previous hidden objective would cancel Panel.Complete's
		-- pending handoff (e.g. closing Pets as Equip Best advances to Pen).
		if not route and guided and guided == shown and Tutorial.Steps[guided].hidden then
			Panel.Show(panelStep(guided), 0)
		end
		aim(guided)
	elseif phase == "Done" and live then
		updateLesson(Roles.Snapshot())
	else
		Panel.SetMenuHidden(route ~= nil)
	end
end

function Controller.SetLive(value: boolean)
	if live ~= value then
		live = value
		refresh()
	end
end

-- The starter reveal reports its beats for the timing report, then hands over to step 1.
function Controller.Mark(name: string)
	marks[name] = os.clock()
end

function Controller.PackDone()
	if packDone then
		return
	end
	packDone = true
	handoffUntil = math.huge
	setPhase("Handoff")
	marks.World = os.clock()
	-- "Great pick! Meet me at the tower!", then the first objective.
	Arrival.SendOff(function()
		handoffUntil = os.clock() + OBJECTIVE_DELAY
		task.delay(OBJECTIVE_DELAY + 0.01, function()
			refresh()
			marks.Objective = os.clock()
		end)
	end)
end

-- Fixture review: show a step's objective and guidance without a live profile.
function Controller.SetPreview(index: number?, progress: number?)
	local def = index and Tutorial.Steps[index]
	if not def then
		if preview then
			preview = nil
			clear()
			refresh()
		end
		return
	end
	preview = { index = index, progress = progress or 0 }
	shown = nil
	Panel.Show(panelStep(index), progress or 0)
	aim(index)
end

function Controller.Start()
	if started then
		return
	end
	started = true
	startedAt = os.clock()
	task.delay(COVER_LIMIT, function()
		changed:Fire()
	end)
	if RunService:IsStudio() then
		-- Studio test hook: tools read the live controller's state through this, because a command
		-- that requires the module gets its own copy.
		local hook = Instance.new("BindableFunction")
		hook.Name = "TutorialDebug"
		hook.OnInvoke = function()
			return game:GetService("HttpService"):JSONEncode(Controller.Debug())
		end
		hook.Parent = ReplicatedStorage
	end
	player:GetPropertyChangedSignal("Presence"):Connect(refresh)
	task.spawn(function()
		-- The check must be on screen the frame the beat asks for it, not when its image arrives.
		local Art = require(script.Parent.TutorialArt)
		local provider = game:GetService("ContentProvider")
		pcall(
			provider.PreloadAsync,
			provider,
			{ Art.ObjectiveCheck, Art.TargetArrow, Art.RouteChevron, Art.SpotlightHole }
		)
	end)
	Roles.Changed:Connect(function()
		readSnapshot()
		refresh()
	end)
	player:GetAttributeChangedSignal("TutorialStep"):Connect(function()
		readAttribute()
		refresh()
	end)
	readSnapshot()
	readAttribute()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0
		if preview then
			return
		end
		if live and phase == "Done" and Tutorial.Done(serverStep()) then
			updateLesson(Roles.Snapshot())
			if not route and not player:GetAttribute("TipsReady") and os.clock() > armAt then
				armAt = os.clock() + 1
				visibility("Arm")
			end
		elseif phase == "Steps" then
			if not shown then
				refresh()
				return
			end
			-- Coming Home or waking the guardian changes what the same step asks for. Leave a
			-- running completion beat alone: it aims at the new version itself.
			if guided == shown and stepAt(shown) ~= face then
				local def = panelStep(shown)
				Panel.Show(def, if def then (barValue(def)) else 0)
				aim(shown)
			end
			local def = panelStep(shown)
			if def then
				Panel.SetValue(barValue(def))
			end
			if serverStep() ~= shown then
				refresh()
			end
		end
	end)
	refresh()
end

function Controller.Debug()
	local times = table.clone(marks)
	return {
		phase = phase,
		serverStep = serverStep(),
		shown = shown,
		guided = guided,
		route = route,
		live = live,
		post = Controller.PostControls(),
		marks = times,
		panel = Panel.Debug(),
		waypoint = Waypoint.Debug(),
		spotlight = Spotlight.Debug(),
	}
end

return Controller
