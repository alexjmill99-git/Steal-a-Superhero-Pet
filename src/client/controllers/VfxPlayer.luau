-- Plays authored effect templates from ReplicatedStorage.EchowingVFX.
--
-- Play(name, cframe, options) takes a pooled clone, places it and schedules each emitter's
-- Emit(EmitCount) after its EmitDelay against the cast's server clock. Layers whose time has
-- passed when a cast arrives late are skipped. Clones are recycled only after the template's
-- Lifetime, because destroying or moving a parent straight after Emit deletes its particles.
--
-- options: { at = server time of layer zero, scale = number, quality = 1..3, follow = function
--            returning a CFrame each frame, seed = number }
-- Quality: 3 plays every layer; 2 halves EmitCount and drops Tier-3 layers; 1 keeps only Tier-1
-- layers (silhouette and terminal flash). Fleck layers share a 72-particle cap (effects.md).
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local isStudio = RunService:IsStudio()

local Templates = require(script.Parent.EchowingVfxTemplates)

local VfxPlayer = {}
local FLECK_CAP = 72
local PARK = CFrame.new(0, -2000, 0)
local folder, liveFolder
local pools = {}
local live = {}
local followers = {}
local flecks = {} -- { count, expiresAt }
local warmed = false
local libraries = {} -- extra template folders searched after EchowingVFX (AddLibrary)

local function now()
	return workspace:GetServerTimeNow()
end

local function source()
	if not folder or not folder.Parent then
		folder = ReplicatedStorage:FindFirstChild("EchowingVFX")
		if not folder then
			-- Authored templates are missing from this place; build the reproducible defaults.
			folder = Templates.Create()
			folder.Parent = ReplicatedStorage
		else
			Templates.EnsureSonar(folder)
			-- Older places already contain the hand-tuned template with an empty contact sheet.
			local hit = folder:FindFirstChild("HitSpark")
			local pop = hit and hit:FindFirstChild("Pop", true)
			if pop and pop:IsA("ParticleEmitter") and pop.Texture == "" then
				Templates.BindHitBurst(pop)
			end
		end
	end
	return folder
end

local function container()
	if not liveFolder or not liveFolder.Parent then
		liveFolder = Instance.new("Folder")
		liveFolder.Name = "EchowingVFXLive"
		liveFolder.Parent = workspace
	end
	return liveFolder
end

local function fleckBudget(count)
	local clock = now()
	local used = 0
	for index = #flecks, 1, -1 do
		local entry = flecks[index]
		if entry.expiresAt <= clock then
			table.remove(flecks, index)
		else
			used += entry.count
		end
	end
	return math.max(0, math.min(count, FLECK_CAP - used))
end

local function scaleSequence(sequence, scale)
	local keys = {}
	for _, key in sequence.Keypoints do
		table.insert(keys, NumberSequenceKeypoint.new(key.Time, key.Value * scale, key.Envelope * scale))
	end
	return NumberSequence.new(keys)
end

local function prepare(clone)
	local entry = { model = clone, emitters = {}, trails = {}, beams = {}, parts = {} }
	for _, item in clone:GetDescendants() do
		if item:IsA("ParticleEmitter") then
			table.insert(entry.emitters, { emitter = item, size = item.Size, speed = item.Speed })
		elseif item:IsA("Trail") then
			table.insert(entry.trails, item)
		elseif item:IsA("Beam") then
			table.insert(entry.beams, item)
		elseif item:IsA("BasePart") then
			entry.parts[item.Name] = item
		end
	end
	return entry
end

local function acquire(name)
	local pool = pools[name]
	if not pool then
		pool = {}
		pools[name] = pool
	end
	local entry = table.remove(pool)
	if entry then
		return entry
	end
	local template = source():FindFirstChild(name)
	if not template then
		for _, library in libraries do
			template = library.Parent and library:FindFirstChild(name)
			if template then
				break
			end
		end
	end
	if not template then
		return nil
	end
	local clone = template:Clone()
	clone:PivotTo(PARK)
	clone.Parent = container()
	entry = prepare(clone)
	entry.name = name
	entry.lifetime = template:GetAttribute("Lifetime") or 0.5
	return entry
end

local function recycle(entry)
	if entry.recycled then
		return
	end
	entry.recycled = true
	live[entry] = nil
	followers[entry] = nil
	for _, row in entry.emitters do
		row.emitter:Clear()
	end
	for _, item in entry.trails do
		item.Enabled = false
		item:Clear()
	end
	for _, item in entry.beams do
		item.Enabled = false
	end
	entry.model:PivotTo(PARK)
	table.insert(pools[entry.name], entry)
end

local Handle = {}
Handle.__index = Handle

-- Clear particles and trails now and return the clone to the pool.
function Handle:Stop()
	if not self.entry.recycled and self.entry.token == self.token then
		recycle(self.entry)
	end
end

-- Stop emitting new trail segments but let live particles finish; recycle after Lifetime.
function Handle:Release()
	local entry = self.entry
	if entry.recycled or entry.token ~= self.token then
		return
	end
	for _, item in entry.trails do
		item.Enabled = false
	end
	for _, item in entry.beams do
		item.Enabled = false
	end
	followers[entry] = nil
	local token = self.token
	task.delay(entry.lifetime, function()
		if entry.token == token then
			recycle(entry)
		end
	end)
end

function Handle:SetCFrame(cframe)
	if not self.entry.recycled and self.entry.token == self.token then
		self.entry.model:PivotTo(cframe)
	end
end

function Handle:Part(name)
	return self.entry.parts[name]
end

function Handle:Alive()
	return not self.entry.recycled and self.entry.token == self.token
end

function Handle:Model()
	return self.entry.model
end

function VfxPlayer.Play(name, cframe, options)
	options = options or {}
	local entry = acquire(name)
	if not entry then
		return nil
	end
	entry.recycled = false
	entry.token = (entry.token or 0) + 1
	local token = entry.token
	live[entry] = true
	entry.model:PivotTo(cframe)
	local quality = options.quality or 3
	local scale = options.scale or 1
	local start = options.at or now()
	local clock = now()
	for _, row in entry.emitters do
		local emitter = row.emitter
		local tier = emitter:GetAttribute("Tier") or 1
		local count = emitter:GetAttribute("EmitCount") or 1
		local delay = emitter:GetAttribute("EmitDelay") or 0
		-- A ChainLoop sheet is emitted by VfxTemplates.SetLooping's cycle, never by Play.
		if tier <= quality and not emitter:GetAttribute("ChainLoop") then
			if quality == 2 then
				count = math.max(1, math.floor(count / 2 + 0.5))
			end
			emitter.Size = if scale == 1 then row.size else scaleSequence(row.size, scale)
			emitter.Speed = if scale == 1
				then row.speed
				else NumberRange.new(row.speed.Min * scale, row.speed.Max * scale)
			local due = start + delay
			local fire = function()
				if entry.token ~= token or entry.recycled then
					return
				end
				local amount = count
				if emitter:GetAttribute("Fleck") then
					amount = fleckBudget(count)
					table.insert(flecks, { count = amount, expiresAt = now() + emitter.Lifetime.Max })
				end
				if amount > 0 then
					emitter:Emit(amount)
					if isStudio and emitter:GetAttribute("TraceEmission") then
						emitter:SetAttribute("LastEmitCount", amount)
						emitter:SetAttribute("LastEmitAt", now())
					end
				end
			end
			if due <= clock + 1 / 120 then
				-- Late arrival: skip a layer whose moment has clearly passed.
				if clock - due <= 0.05 then
					fire()
				end
			else
				task.delay(due - clock, fire)
			end
		end
	end
	for _, item in entry.trails do
		item:Clear()
		item.Enabled = (item:GetAttribute("Tier") or 1) <= quality
	end
	for _, item in entry.beams do
		item.Enabled = false -- beams are enabled by the score once it has placed their attachments
	end
	if options.follow then
		followers[entry] = options.follow
	end
	if not options.manual then
		task.delay(math.max(entry.lifetime, (start - clock) + entry.lifetime), function()
			if entry.token == token then
				recycle(entry)
			end
		end)
	end
	return setmetatable({ entry = entry, token = token }, Handle)
end

-- Count of live clones and enabled beams/trails, for the cleanup check.
function VfxPlayer.Stats()
	local clones, beams, trails = 0, 0, 0
	for entry in live do
		clones += 1
		for _, item in entry.beams do
			beams += if item.Enabled then 1 else 0
		end
		for _, item in entry.trails do
			trails += if item.Enabled then 1 else 0
		end
	end
	return { clones = clones, beams = beams, trails = trails }
end

local function warmTemplates(templates)
	task.spawn(function()
		local assets = {}
		for _, template in templates do
			local entry = acquire(template.Name)
			if entry then
				for _, row in entry.emitters do
					row.emitter:Emit(1)
					if row.emitter.Texture ~= "" then
						table.insert(assets, row.emitter)
					end
				end
				for _, item in entry.beams do
					if item.Texture ~= "" then
						table.insert(assets, item)
					end
				end
				task.delay(0.6, function()
					entry.recycled = false
					recycle(entry)
				end)
			end
		end
		if #assets > 0 then
			pcall(ContentProvider.PreloadAsync, ContentProvider, assets)
		end
	end)
end

-- Pre-warm: clone each template once far below the map, emit one particle per emitter and
-- preload the textures, so the first live burst is not missing.
function VfxPlayer.Warm()
	if warmed then
		return
	end
	warmed = true
	local templates = source():GetChildren()
	for _, library in libraries do
		for _, template in library:GetChildren() do
			table.insert(templates, template)
		end
	end
	warmTemplates(templates)
	RunService:BindToRenderStep("EchowingVfxFollow", Enum.RenderPriority.Character.Value + 4, function()
		for entry, follow in followers do
			local frame = follow()
			if frame then
				entry.model:PivotTo(frame)
			end
		end
	end)
end

-- Register another template folder (e.g. ReplicatedStorage.FeedbackVFX). Play resolves a name in
-- EchowingVFX first, then in libraries in the order added. Warm also warms library templates.
function VfxPlayer.AddLibrary(library)
	if typeof(library) == "Instance" and not table.find(libraries, library) then
		table.insert(libraries, library)
		if warmed then
			-- Warm already ran (EchowingEffects starts first); warm the late library now.
			warmTemplates(library:GetChildren())
		end
	end
end

return VfxPlayer
