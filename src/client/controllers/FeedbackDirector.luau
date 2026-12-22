--!nonstrict

-- Feedback director (build/phases/15a §2, §3, §12). Connects ReplicatedStorage.FeedbackNet.Receipt,
-- drops ids it has already presented (bounded memory of 512) and fans each receipt out to the
-- presenter modules in src/client/feedback by name. Presenters only present: the server has
-- already applied every result, and nothing here calls a remote that grants.
--
-- Each presenter module exposes Present(receipt). A presenter that has not landed yet is skipped
-- with one warning, so the implementation slices can land independently.
--
-- Debug (Studio captures; presentation only, no grant):
--   FeedbackDirector.Debug.Fire(kind, payload) → receipt   synthesizes id/seq/at and presents
--   FeedbackDirector.Debug.State() → { counts, flags, settings, pools, presenters, … }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local VfxPlayer = require(script.Parent.VfxPlayer)

local feedback = script.Parent.Parent:WaitForChild("feedback")
local Flags = require(feedback:WaitForChild("Flags"))
local Settings = require(feedback:WaitForChild("Settings"))
local Sound = require(feedback:WaitForChild("Sound"))
local Store = require(feedback:WaitForChild("Store"))
local WorldText = require(feedback:WaitForChild("WorldText"))
local VfxTemplates = require(feedback:WaitForChild("VfxTemplates"))

local FeedbackDirector = {}

-- Kind → presenter modules, in call order. Store runs first for KillReward so its holds exist
-- before Loot starts releasing them as pieces arrive.
local ROUTES = {
	KillReward = { "Store", "Loot", "Floaters" },
	Level = { "Floaters", "Store" },
	TrainingTick = { "Floaters", "World" },
	ChestReady = { "Loot", "RewardProps" },
	ChestOpened = { "Loot", "RewardProps" },
	Banked = { "Flights", "Store" },
	HubPacksGranted = { "ActivityFeedback" },
	PurchaseGranted = { "ActivityFeedback" },
	Teleport = { "World", "ScreenFx" },
	Death = { "World", "ScreenFx", "Toasts" },
	GateOpened = { "World", "Toasts" },
	ZoneEntered = { "Toasts" },
	Notice = { "Toasts" },
	Placed = { "Flights", "Toasts" },
	Evolved = { "Flights" },
	ShardChange = { "ActivityFeedback" },
	Upgraded = { "Toasts", "World" },
	GearChanged = { "Toasts" },
	Reborn = { "Store", "ScreenFx", "World", "Toasts" },
}
FeedbackDirector.Routes = ROUTES

local MEMORY = 512
local seenIds = {} -- [id] = true
local seenOrder = {}
local presenters = {} -- [name] = module | false
local missing = {} -- [name] = true once warned
local counts = { received = 0, presented = 0, duplicates = 0, rejected = 0, debug = 0, failed = 0 }
local byKind = {}
local lastReceipt
local debugSeq = 0
local started = false

local function remember(id: string): boolean
	if seenIds[id] then
		return false
	end
	seenIds[id] = true
	table.insert(seenOrder, id)
	if #seenOrder > MEMORY then
		seenIds[table.remove(seenOrder, 1)] = nil
	end
	return true
end

local function presenter(name: string)
	local cached = presenters[name]
	if cached ~= nil then
		return cached or nil -- false: failed to load once, never retried
	end
	local module = feedback:FindFirstChild(name)
	if not (module and module:IsA("ModuleScript")) then
		if not missing[name] then
			missing[name] = true
			warn(("[FeedbackDirector] presenter %s has not landed; skipping it"):format(name))
		end
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok or type(result) ~= "table" or type(result.Present) ~= "function" then
		if not missing[name] then
			missing[name] = true
			warn(("[FeedbackDirector] presenter %s has no Present: %s"):format(name, tostring(result)))
		end
		presenters[name] = false
		return nil
	end
	presenters[name] = result
	return result
end

local function present(receipt)
	local route = ROUTES[receipt.kind]
	if not route then
		return
	end
	counts.presented += 1
	byKind[receipt.kind] = (byKind[receipt.kind] or 0) + 1
	lastReceipt = receipt
	for _, name in route do
		local module = presenter(name)
		if module then
			-- Each presenter runs on its own thread so one failure or yield never blocks the rest.
			task.spawn(function()
				local ok, err = pcall(module.Present, receipt)
				if not ok then
					counts.failed += 1
					warn(("[FeedbackDirector] %s.Present(%s) failed: %s"):format(name, receipt.kind, tostring(err)))
				end
			end)
		end
	end
end

local function onReceipt(receipt)
	counts.received += 1
	if type(receipt) ~= "table" or not Contract.IsKind(receipt.kind) or type(receipt.id) ~= "string" then
		counts.rejected += 1
		return
	end
	if not remember(receipt.id) then
		counts.duplicates += 1
		return
	end
	-- The automatic join snapshot can arrive before the session exists. The
	-- splash owns this wait; a queued error would outlive it on the first HUD.
	if receipt.kind == "Notice" and receipt.code == "Snapshot" and receipt.text == "Loading your pets…" then
		return
	end
	present(receipt)
end

-- ── Debug (presentation-only path; say so in the review log) ──────────────────────────────────

FeedbackDirector.Debug = {}

function FeedbackDirector.Debug.Fire(kind: string, payload)
	if not Contract.IsKind(kind) then
		warn(("[FeedbackDirector] Debug.Fire: unknown kind %s"):format(tostring(kind)))
		return nil
	end
	debugSeq += 1
	local receipt = if type(payload) == "table" then table.clone(payload) else {}
	receipt.kind = kind
	receipt.id = "debug:" .. HttpService:GenerateGUID(false)
	receipt.seq = -debugSeq
	receipt.at = workspace:GetServerTimeNow()
	receipt.debug = true
	counts.debug += 1
	remember(receipt.id)
	present(receipt)
	return receipt
end

function FeedbackDirector.Debug.State()
	local loaded, absent = {}, {}
	local extra = {}
	for name, module in presenters do
		if module then
			table.insert(loaded, name)
			if type(module.DebugState) == "function" then
				local ok, value = pcall(module.DebugState)
				extra[name] = if ok then value else tostring(value)
			end
		end
	end
	for name in missing do
		table.insert(absent, name)
	end
	table.sort(loaded)
	table.sort(absent)
	return {
		started = started,
		counts = table.clone(counts),
		byKind = table.clone(byKind),
		remembered = #seenOrder,
		lastKind = lastReceipt and lastReceipt.kind,
		lastId = lastReceipt and lastReceipt.id,
		presenters = loaded,
		missingPresenters = absent,
		presenterState = extra,
		flags = Flags.All(),
		settings = Settings.Snapshot(),
		worldText = WorldText.State(),
		store = Store.State(),
		sound = Sound.State(),
		vfx = VfxPlayer.Stats(),
		vfxTemplates = VfxTemplates.Report(),
	}
end

-- ── Lifecycle ──────────────────────────────────────────────────────────────────────────────────

function FeedbackDirector.Init() end

function FeedbackDirector.Start()
	if started then
		return
	end
	started = true
	Flags.Start()
	Settings.Start()
	Sound.Init()
	Store.Start()
	-- Templates read FeedbackNet's FeedbackVfxLocalSheets flag in Studio, so build them once the
	-- server folder has replicated (or after 5 s without it).
	task.spawn(function()
		ReplicatedStorage:WaitForChild(Contract.Folder, 5)
		VfxPlayer.AddLibrary(VfxTemplates.Ensure())
	end)
	-- Studio command-bar code gets its own copy of every ModuleScript, so Debug.* called from there
	-- sees empty state. This instance-based bridge reaches the running copy across contexts.
	if game:GetService("RunService"):IsStudio() then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FeedbackDebug"
		bridge.OnInvoke = function(command, ...)
			if command == "Fire" then
				local receipt = FeedbackDirector.Debug.Fire(...)
				return receipt and receipt.id
			elseif command == "State" then
				return FeedbackDirector.Debug.State()
			elseif command == "Presenter" then
				local module = presenter((...))
				return module and type(module.DebugState) == "function" and module.DebugState() or nil
			elseif command == "Debug" then
				-- ("Debug", presenter, fn, ...) calls presenter.Debug[fn](...) in the running copy.
				local name, fn = ...
				local module = presenter(name)
				local hook = module and type(module.Debug) == "table" and module.Debug[fn]
				return if type(hook) == "function" then hook(select(3, ...)) else nil
			end
			return nil
		end
		bridge.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts")
	end
	-- Load every routed presenter now so persistent watchers (beacon and gate loops, carry
	-- count, low-HP monitor) run before the first receipt. A presenter may expose Start().
	task.defer(function()
		local names = {}
		for _, route in ROUTES do
			for _, name in route do
				names[name] = true
			end
		end
		for name in names do
			local module = presenter(name)
			if module and type(module.Start) == "function" then
				local ok, err = pcall(module.Start)
				if not ok then
					warn(("[FeedbackDirector] %s.Start failed: %s"):format(name, tostring(err)))
				end
			end
		end
	end)
	-- The server creates FeedbackNet in its Init; wait off the bootstrap thread.
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild(Contract.Folder)
		local remote = net:WaitForChild(Contract.Remote)
		remote.OnClientEvent:Connect(onReceipt)
	end)
end

return FeedbackDirector
