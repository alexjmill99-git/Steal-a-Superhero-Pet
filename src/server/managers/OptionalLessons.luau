-- Owner: Version B. No rewards, spending, travel or inventory writes live here.
local Shared = game.ReplicatedStorage.Shared
local Tutorial = require(Shared.Tutorial)
local P = require(Shared.Progression)
local Profile = require(script.Parent.PetRoleProfile)
local Analytics = require(script.Parent.ProgressionAnalytics)
local Lessons = {}
local vendors = { Trail = "TrailCounter", Aura = "AuraCounter" }

local function signal(s, key, action)
	Analytics.Journey(s.player, "OptionalLesson", key, action)
end

local function set(s, name, value)
	if s.player:GetAttribute(name) ~= value then s.player:SetAttribute(name, value) end
end

local function clear(s)
	local l = s.lessons
	l.active, l.offer, l.displayed = nil, nil, nil
	set(s, "LessonOffer", nil)
	set(s, "LessonGuide", nil)
end

function Lessons.Load(s, state)
	s.lessons = { history = table.clone(state.lessonHistory or {}) }
end

function Lessons.Merge(s, draft)
	if s.lessons then draft.lessonHistory = table.clone(s.lessons.history) end
end

local function eligible(s, key)
	local l, state = s.lessons, s.state
	if l.history[key] then return false end
	if key == "Pen" then return not l.history.PenSkipped and (l.gain or 0) > 0 end
	local trail = key == "Trail"
	local items = if trail then P.Trails else P.Auras
	local gear = if trail then state.trails else state.auras
	if not gear.owned[items[1].id] then return false end
	for i, item in items do
		if i > 1 and gear.owned[item.id] then return false end
	end
	return (s.player:GetAttribute("BatCash") or 0) >= items[2].price
end

-- Called on the same home/field transition as the existing post-tutorial hints.
function Lessons.Step(s, assignBest)
	local l = s.lessons
	if not l or not s.armed or not Tutorial.Done(s.tutorialStep) then return end
	if not s.hub or s.packOffer then
		l.pending = nil
		if l.active or l.offer then clear(s) end
		if s.inField then
			l.vendorShown, l.penShown, l.inside = nil, nil, nil
		end
		return
	end
	-- The local touch ring can open before the matching movement reaches the server.
	-- Retry only that open shop, keeping the physical radius unchanged.
	if l.pending then
		if os.clock() <= l.pending.untilTime then
			Lessons.Visit(s, l.pending.key)
		else
			l.pending = nil
		end
	end
	if s.busy then return end
	if l.revision ~= s.state.revision then
		l.revision, l.gain = s.state.revision, 0
		if l.history.Pack and not l.history.Pen then
			-- Run the real planner on an isolated copy, including full pens and team exclusions.
			local plan = Profile.Copy(s.state)
			assignBest(plan)
			l.gain = math.max(0, Profile.Rate(plan) - Profile.Rate(s.state))
		end
		set(s, "LessonGain", l.gain)
	end
	if l.active then
		if eligible(s, l.active) then return end
		clear(s)
	end
	if l.offer then
		if eligible(s, l.offer) and not (l.offer ~= "Pen" and not l.penShown and eligible(s,"Pen")) then return end
		clear(s)
	end
	if l.inside then return end
	if not l.penShown and eligible(s, "Pen") then
		l.offer = "Pen"
	elseif not l.vendorShown and not l.penShown then
		local first = if l.lastVendor == "Trail" then "Aura" else "Trail"
		local second = if first == "Trail" then "Aura" else "Trail"
		if eligible(s, first) then l.offer = first
		elseif eligible(s, second) then l.offer = second end
	end
	set(s, "LessonOffer", l.offer)
end

local function atVendor(s, key)
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	local court = hub and hub:FindFirstChild("VendorCourt")
	local counter = court and court:FindFirstChild(vendors[key])
	local root = s.player.Character and s.player.Character:FindFirstChild("HumanoidRootPart")
	if not counter or not root then return false end
	for _, name in { "InteractionRing", "CounterHull" } do
		local part = counter:FindFirstChild(name)
		-- Derived from the 12-stud vendor prompt with a small replication allowance.
		if part and (part.Position - root.Position).Magnitude <= 16 then return true end
	end
	return false
end

local function remember(s, key, flag, label)
	local h = s.lessons.history
	if h[flag] then return end
	h[flag] = true
	s.dirtyAt = os.clock()
	signal(s, key, label)
end

function Lessons.Visit(s, key)
	local l = s.lessons
	if not l or not s.armed or not s.hub or l.inside == key then return end
	if key ~= "Pen" and not atVendor(s, key) then return end
	l.inside, l.pending = key, nil
	local mode = if l.active == key then "Guided" else "Independent"
	remember(s, key, key..mode.."Visit", mode.."Visit")
	if l.offer == key then clear(s) end
end

function Lessons.Input(s, name, key)
	local l = s.lessons
	if not l or not s.armed or not s.hub or (key ~= "Pen" and not vendors[key]) then return end
	if name == "LessonVisit" and vendors[key] then
		-- Proposal: give the next replicated position up to one second to arrive.
		l.pending = { key = key, untilTime = os.clock() + 1 }
		Lessons.Visit(s, key)
	elseif name == "LessonClose" then
		if l.pending and l.pending.key == key then
			Lessons.Visit(s, key)
			l.pending = nil
		end
		if l.inside == key then l.inside = nil end
		if l.active == key then clear(s) end
	elseif name == "LessonDismiss" and (l.active == key or l.offer == key) then
		signal(s, key, if l.active then "Stopped" else "Dismissed")
		clear(s)
	elseif l.offer == key and eligible(s, key) then
		if name == "LessonSeen" and not l.displayed then
			l.displayed = true
			if key == "Pen" then l.penShown = true
			else l.vendorShown, l.lastVendor = true, key end
			signal(s, key, "Shown")
		elseif name == "LessonStart" and l.displayed then
			clear(s)
			l.active = key
			set(s, "LessonGuide", key)
			signal(s, key, "Accepted")
		end
	end
end

-- A skipped lesson is not an assignment. Do not offer it again on the next visit.
function Lessons.Prepare(s, before, draft, action, opened)
	local history = draft.lessonHistory
	if not history then return end
	if action == "SkipPen" then
		history.PenSkipped = true
		return
	end
	if opened and (before.starterOpening or before.guaranteedEpic or Tutorial.Done(before.tutorial)) then
		history.Pack = true
	end
	local key
	if action == "Assign" or action == "AssignBest" then
		for slot, species in draft.places do
			if before.places[slot] ~= species then key = "Pen" break end
		end
	elseif action == "BuyTrail" or action == "BuyAura" then
		local trail = action == "BuyTrail"
		local old = if trail then before.trails else before.auras
		local new = if trail then draft.trails else draft.auras
		local row = (if trail then P.TrailById else P.AuraById)[new.equipped]
		if row and row.price > 0 and not old.owned[row.id] then key = if trail then "Trail" else "Aura" end
	end
	if not key then return end
	local l = s.lessons
	local mode = if l.active == key then "Guided" elseif l.inside == key or key == "Pen" then "Independent" else "Other"
	history[key] = true
	history[key..mode.."Action"] = true
end

function Lessons.Saved(s, saved)
	local l = s.lessons
	if not l then return end
	local flags = saved.lessonHistory or {}
	for _, key in { "Pen", "Trail", "Aura" } do
		for _, mode in { "Guided", "Independent", "Other" } do
			local flag = key..mode.."Action"
			if flags[flag] and not l.history[flag] then
				local result = if key == "Pen" then "Assignment" else "Purchase"
				signal(s, key, mode..result)
				if not l.history[key] then signal(s, key, "FirstManual"..result) end
			end
		end
		if flags[key] and (l.active == key or l.offer == key) then clear(s) end
	end
	for k in flags do l.history[k] = true end
end

return Lessons
